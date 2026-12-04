#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
emumcp.py - emu (RetroPCEmu) の MCP サーバー (emu-mcp) を Python から動かす

FM-7 版の検査に使う。emu-mcp を子プロセスで起動し、標準入出力で JSON-RPC を
やり取りする (1 行 1 メッセージ)。

    from emumcp import Emu
    e = Emu()
    e.start('fm7.toml', media={'fdd0': 'SHIBA7.D77'})
    e.run(3000)
    e.screenshot('s.png')
    print(e.read(0xFC80, 16))
"""

import base64
import json
import os
import re
import subprocess

EMU_DIR = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)),
                                        '..', '..', '..', 'emu'))
EMU_MCP = os.environ.get('EMU_MCP') or os.path.join(EMU_DIR, 'target', 'release', 'emu-mcp.exe')


class EmuError(Exception):
    pass


class Emu:
    def __init__(self, exe=EMU_MCP, cwd=EMU_DIR):
        self.p = subprocess.Popen([exe], cwd=cwd, stdin=subprocess.PIPE,
                                  stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
        self.id = 0
        self.call_raw('initialize', {'protocolVersion': '2024-11-05', 'capabilities': {},
                                     'clientInfo': {'name': 'shiba-fm7', 'version': '1'}})
        self.notify('notifications/initialized')

    def close(self):
        try:
            self.p.stdin.close()
            self.p.wait(timeout=5)
        except Exception:
            self.p.kill()

    def __enter__(self):
        return self

    def __exit__(self, *a):
        self.close()

    # ------------------------------------------------------------- JSON-RPC

    def notify(self, method, params=None):
        msg = {'jsonrpc': '2.0', 'method': method}
        if params is not None:
            msg['params'] = params
        self.p.stdin.write((json.dumps(msg) + '\n').encode('utf-8'))
        self.p.stdin.flush()

    def call_raw(self, method, params):
        self.id += 1
        msg = {'jsonrpc': '2.0', 'id': self.id, 'method': method, 'params': params}
        self.p.stdin.write((json.dumps(msg) + '\n').encode('utf-8'))
        self.p.stdin.flush()
        while True:
            line = self.p.stdout.readline()
            if not line:
                raise EmuError('emu-mcp が終わりました')
            r = json.loads(line)
            if r.get('id') == self.id:
                if 'error' in r:
                    raise EmuError(r['error'])
                return r['result']

    def tool(self, name, **args):
        r = self.call_raw('tools/call', {'name': name, 'arguments': args})
        texts = [c['text'] for c in r.get('content', []) if c.get('type') == 'text']
        images = [c['data'] for c in r.get('content', []) if c.get('type') == 'image']
        if r.get('isError'):
            raise EmuError('\n'.join(texts))
        return '\n'.join(texts), images

    # ------------------------------------------------------------- 便利な形

    def start(self, machine, media=None, switches=None):
        args = {'machine': machine}
        if media:
            args['media'] = {k: os.path.abspath(v) for k, v in media.items()}
        if switches:
            args['switches'] = switches
        return self.tool('start', **args)[0]

    def run(self, ms):
        return self.tool('run', ms=int(ms))[0]

    def screenshot(self, path):
        txt, imgs = self.tool('screenshot', path=os.path.abspath(path))
        return path

    def read(self, addr, length=256, space=None):
        args = {'addr': addr, 'length': length}
        if space:
            args['space'] = space
        txt, _ = self.tool('read_memory', **args)
        out = bytearray()
        for line in txt.splitlines():
            m = re.match(r'^\s*(?:\S+:)?([0-9A-Fa-f]{4,8})[:\s]+((?:[0-9A-Fa-f]{2}\s+)+)', line)
            if m:
                out += bytes(int(x, 16) for x in m.group(2).split())
        return bytes(out[:length])

    def write(self, addr, data, space=None):
        args = {'addr': addr, 'bytes': list(data)}
        if space:
            args['space'] = space
        return self.tool('write_memory', **args)[0]

    def key(self, keys, action='tap', hold_ms=80):
        return self.tool('key', keys=keys, action=action, hold_ms=hold_ms)[0]

    def registers(self, cpu=0):
        return self.tool('registers', cpu=cpu)[0]

    def info(self):
        return self.tool('info')[0]
