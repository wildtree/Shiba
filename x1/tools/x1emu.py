#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
x1emu.py - Sharp X1 (CZ-800C 相当) のエミュレータ (テスト用)

柴犬陣取り X1 版を検査するためのもので、ゲームが使うところだけを模擬する。
動きは emu (RetroPCEmu) の machines/x1.toml と crates/emu-chips/src/x1.rs,
mb8877.rs に合わせてある。

  ・メモリ: 64KB の RAM。IPL ROM は持たず、起動は IPL の代わりに
    起動セクタのヘッダを読んで本体を読み込む (boot_ipl)
  ・I/O は 16 ビットのアドレス
      0700h/0701h YM2151 (FM 音源ボード。fm=False で「なし」)
      0704h-0707h Z80 CTC (書いた値を覚えるだけ)
      0FF8h-0FFBh MB8877 / 0FFCh ドライブ・面・モーター
      1000h-1200h パレット / 1300h プライオリティ
      1800h/1801h CRTC (HD46505)
      1900h       サブ CPU (キーボード)
      1A00h-1A03h 8255 (ポート B: 7 V-DISP, 6 サブ CPU 受け取り待ち, 5 サブ CPU 出力なし,
                  4 IPL オフ, 2 V-SYNC, 0 BREAK)
      1B00h/1C00h PSG (データ / アドレス)
      1D00h/1E00h IPL ROM オン / オフ
      2000h-27FFh 属性 / 3000h-37FFh テキスト / 4000h-FFFFh グラフィック (青 赤 緑)
  ・8255 ポート C bit5 が 1 -> 0 になると同時書き込み (以後の I/O 書き込みはすべて
    グラフィック VRAM へ。0000h- 3 面 / 4000h- 赤緑 / 8000h- 青緑 / C000h- 青赤)。
    I/O を読むと終わる。

使い方:
    python x1emu.py disk.d88 [disk2.d88] --frames 300 --png out.png
"""

import argparse
import os
import sys
import zlib

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import d88 as d88mod   # noqa: E402
import z80cpu          # noqa: E402

CPU_HZ = 4000000
FRAME_CYCLES = CPU_HZ // 60     # 検査の道具は 60Hz のフレームで数える (ゲームも 60Hz にそろえている)
US = CPU_HZ // 1000000          # 1 マイクロ秒のサイクル数
MS = CPU_HZ // 1000
CHAR_CLOCK = 42954545.0 / 24    # 80 桁のときの文字クロック

FONT_DEFAULT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', '..',
                            'emu', 'machines', 'roms', 'x1', 'FNT0808.X1')

# デジタル 8 色 (bit0 青, bit1 赤, bit2 緑)
RGB8 = [((255 if c & 2 else 0), (255 if c & 4 else 0), (255 if c & 1 else 0)) for c in range(8)]


# ==========================================================================
# サブ CPU (80C49) - emu の x1_sub と同じ手順
# ==========================================================================

# ゲームキー (E3h) のビット: 3 バイト, それぞれ bit7 から
GAMEKEYS = [
    ['q', 'w', 'e', 'a', 'd', 'z', 'x', 'c'],
    ['num7', 'num4', 'num1', 'num8', 'num2', 'num9', 'num6', 'num3'],
    ['esc', '1', 'num-', 'num+', 'num*', 'tab', 'space', 'return'],
]

# キーの名前 -> (コード, テンキーか)。文字キーは小文字のコードを出す (SHIFT なし)
KEYCODES = {
    'return': (0x0D, False), 'space': (0x20, False), 'esc': (0x1B, False),
    'tab': (0x09, False), 'bs': (0x08, False),
    'right': (0x1C, False), 'left': (0x1D, False), 'up': (0x1E, False), 'down': (0x1F, False),
    'num-': (0x2D, True), 'num+': (0x2B, True), 'num*': (0x2A, True),
}
for _c in 'abcdefghijklmnopqrstuvwxyz':
    KEYCODES[_c] = (ord(_c), False)
for _d in '0123456789':
    KEYCODES[_d] = (ord(_d), False)
    KEYCODES['num' + _d] = (ord(_d), True)

SUB_PARAMS = {0xD0: 6, 0xD1: 6, 0xD2: 6, 0xD3: 6, 0xD4: 6, 0xD5: 6, 0xD6: 6, 0xD7: 6,
              0xE4: 1, 0xE7: 1, 0xE9: 1, 0xEC: 3, 0xEE: 3}


class Sub:
    DELAY = 40 * US

    def __init__(self, m):
        self.m = m
        self.held = []              # 押されているキー (押した順)
        self.inbuf = 0
        self.ibf = False            # 1: まだ受け取っていない
        self.outbuf = 0
        self.obf = True             # True: 読むものがない
        self.resp = []
        self.cmd = None
        self.params = []
        self.want = 0
        self.keydata = [0xFF, 0x00]
        self.fifo = []
        self.t_proc = None
        self.t_out = None
        self.log = []

    def flags(self):
        return 0xFF                 # 修飾キーは使わない (すべて離れている)

    def key_down(self, name):
        if name in self.held:
            return
        self.held.append(name)
        if name in KEYCODES:
            code, ten = KEYCODES[name]
            f = self.flags() & ~0x40
            if ten:
                f &= ~0x80
            self.fifo.append((f, code))

    def key_up(self, name):
        if name in self.held:
            self.held.remove(name)
            self.fifo.append((0xFF, 0x00))

    def game_keys(self):
        out = []
        for names in GAMEKEYS:
            v = 0
            for i, n in enumerate(names):
                if n in self.held:
                    v |= 0x80 >> i
            out.append(v)
        return out

    def write(self, v):
        self.inbuf = v
        self.ibf = True
        self.t_proc = self.m.cpu.cycles + self.DELAY

    def read(self):
        v = self.outbuf
        self.obf = True
        self.pump()
        return v

    def pump(self):
        if self.obf and self.resp and self.t_out is None:
            self.t_out = self.m.cpu.cycles + self.DELAY

    def execute(self):
        c, p = self.cmd, self.params
        self.log.append((c, list(p)))
        if c == 0xE3:
            self.resp += self.game_keys()
        elif c == 0xE6:
            while self.fifo:
                self.keydata = list(self.fifo.pop(0))
            self.resp += self.keydata
        elif c == 0xE4:
            self.fifo = []
        elif c in range(0xD8, 0xE0):
            self.resp += [0] * 6
        elif c in (0xE8, 0xEA, 0xEB):
            self.resp.append(0)
        elif c in (0xED, 0xEF):
            self.resp += [0, 0, 0]

    def tick(self, now):
        if self.t_proc is not None and now >= self.t_proc:
            self.t_proc = None
            if self.ibf:
                self.ibf = False
                v = self.inbuf
                if self.want > 0:
                    self.params.append(v)
                    self.want -= 1
                    if self.want == 0:
                        self.execute()
                else:
                    self.cmd = v
                    self.resp = []
                    self.params = []
                    self.want = SUB_PARAMS.get(v, 0)
                    if self.want == 0:
                        self.execute()
                self.pump()
        if self.t_out is not None and now >= self.t_out:
            self.t_out = None
            if self.obf and self.resp:
                self.outbuf = self.resp.pop(0)
                self.obf = False


# ==========================================================================
# MB8877 (emu の mb8877.rs と同じく、データは 1 バイトずつ DRQ を待つ)
# ==========================================================================

class FDC:
    BYTE = 32 * US
    SEARCH = 500 * US
    REV = 200 * MS

    def __init__(self, m, disks):
        self.m = m
        self.disks = list(disks) + [None] * (4 - len(disks))
        self.cyl = [0, 0, 0, 0]
        self.status = 0
        self.track = 0
        self.sector = 1
        self.data = 0
        self.command = 0
        self.cmd = None             # None / 'type1' / 'read' / 'write'
        self.ctl = 0                # 0FFCh
        self.step_in = True
        self.t_event = None
        self.ev = None
        self.buf = b''
        self.pos = 0
        self.target = None
        self.log = []
        self.rnf_reads = 0

    def drive(self):
        return self.ctl & 3

    def side(self):
        return (self.ctl >> 4) & 1

    def motor(self):
        return bool(self.ctl & 0x80)

    def ready(self):
        return self.motor() and self.disks[self.drive()] is not None

    def status_value(self):
        st = self.status
        if not self.ready():
            st |= 0x80
        else:
            st &= ~0x80
        if self.cmd in (None, 'type1'):
            st &= ~(0x40 | 0x04 | 0x02)
            if self.cyl[self.drive()] == 0:
                st |= 0x04
        return st

    def schedule(self, delay, ev):
        self.t_event = self.m.cpu.cycles + delay
        self.ev = ev

    def finish(self, extra):
        self.status = (self.status & ~0x03) | extra
        self.t_event = None
        self.ev = None

    def write_cmd(self, v):
        if v & 0xF0 == 0xD0:
            if not (self.status & 1) or self.cmd is None:
                self.cmd = 'type1'
                self.status = 0x20
            self.status &= ~0x03
            self.t_event = None
            self.command = v
            return
        if self.status & 1:
            return
        self.command = v
        d = self.drive()
        self.log.append(('cmd', v, d, self.track, self.sector, self.side()))
        if v & 0x80 == 0:
            self.cmd = 'type1'
            self.status = 0x21
            cyl = self.cyl[d]
            op = v >> 4
            if op == 0:
                steps, din = cyl, False
            elif op == 1:
                steps, din = abs(self.data - self.track), self.data > self.track
            elif op in (2, 3):
                steps, din = 1, self.step_in
            elif op in (4, 5):
                steps, din = 1, True
            else:
                steps, din = 1, False
            self.step_in = din
            self.cyl[d] = min(83, cyl + steps) if din else max(0, cyl - steps)
            if op == 0:
                self.track = 0
            elif op == 1:
                self.track = self.data
            elif v & 0x10:
                self.track = (self.track + (1 if din else -1)) & 0xFF
            rate = [6, 12, 20, 30][v & 3] * MS
            self.schedule(steps * rate + (15 * MS if v & 4 else 0) + 50 * US, 'type1')
            return
        self.status = 0x01
        self.pos = 0
        self.target = None
        op = v & 0xF0
        if op in (0x80, 0x90):
            self.cmd = 'read'
        elif op in (0xA0, 0xB0):
            self.cmd = 'write'
        else:
            self.cmd = 'other'
            self.finish(0x10)
            return
        if not self.ready():
            self.finish(0x80)
            return
        self.schedule((15 * MS if v & 4 else 0) + self.SEARCH, 'search')

    def logical_track(self):
        return self.cyl[self.drive()] * 2 + self.side()

    def find(self):
        disk = self.disks[self.drive()]
        if disk is None:
            return None
        t = self.logical_track()
        # D88 のセクタの C は トラック番号 / 2 (シリンダ) として作られている前提
        if self.track != self.cyl[self.drive()]:
            return None
        sec = disk.get(t, self.sector)
        return sec

    def event(self):
        ev = self.ev
        self.t_event = None
        self.ev = None
        if ev == 'type1':
            self.status = 0x20
            self.finish(0)
        elif ev == 'search':
            if not self.ready():
                self.finish(0x80)
                return
            sec = self.find()
            if sec is None:
                self.rnf_reads += 1
                self.schedule(5 * self.REV, 'rnf')
                return
            if self.cmd == 'read':
                self.buf = bytes(sec)
            else:
                self.buf = bytearray(len(sec))
            self.pos = 0
            self.schedule(self.BYTE, 'byte')
        elif ev == 'rnf':
            self.finish(0x10)
        elif ev == 'byte':
            if self.cmd == 'read':
                self.data = self.buf[self.pos]
            self.status |= 0x02
        elif ev == 'done':
            self.finish(0)

    def transferred(self):
        if not (self.status & 0x02):
            return
        self.status &= ~0x02
        if self.cmd == 'write':
            self.buf[self.pos] = self.data
        self.pos += 1
        if self.pos >= len(self.buf):
            if self.cmd == 'write':
                disk = self.disks[self.drive()]
                disk.put(self.logical_track(), self.sector, bytes(self.buf))
                self.log.append(('wrote', self.drive(), self.logical_track(), self.sector))
            self.schedule(50 * US, 'done')
        else:
            self.schedule(self.BYTE, 'byte')

    def read(self, reg):
        if reg == 0:
            return self.status_value()
        if reg == 1:
            return self.track
        if reg == 2:
            return self.sector
        v = self.data
        if self.cmd == 'read':
            self.transferred()
        return v

    def write(self, reg, v):
        if reg == 0:
            self.write_cmd(v)
        elif reg == 1:
            self.track = v
        elif reg == 2:
            self.sector = v
        else:
            self.data = v
            if self.cmd == 'write':
                self.transferred()

    def tick(self, now):
        if self.t_event is not None and now >= self.t_event:
            self.event()


# ==========================================================================
# 本体
# ==========================================================================

class X1:
    def __init__(self, disk=None, disk2=None, fm=True, font=FONT_DEFAULT, verbose=0):
        self.verbose = verbose
        self.ram = bytearray(0x10000)
        self.ipl_on = False
        self.gv = bytearray(0xC000)     # 青 4000h 赤 8000h 緑 C000h の順
        self.text = bytearray(0x800)
        self.attr = bytearray(0x800)
        self.pcg = bytearray(0x1800)
        self.pal = [0xAA, 0xCC, 0xF0]   # 色 n = (bit n of 1000h, 1100h, 1200h)
        self.pri = 0
        self.crtc = [0x6B, 0x50, 0x59, 0x38, 0x1F, 0x02, 0x19, 0x1C,
                     0x00, 0x07, 0, 0, 0, 0, 0, 0, 0, 0]
        self.crtc_addr = 0
        self.ppi_c = 0
        self.dam = False
        self.psg_addr = 0
        self.psg = bytearray(16)
        self.psg_log = None
        self.joy = 0                    # bit0 上 1 下 2 左 3 右 4 トリガ1 5 トリガ2
        self.fm = fm
        self.opm_addr = 0
        self.opm = bytearray(256)
        self.opm_flag_a = False
        self.opm_log = None
        self.ctc = []
        self.io_unknown = {}
        self.font = bytearray(0x800)
        if font and os.path.exists(font):
            with open(font, 'rb') as f:
                d = f.read()
            self.font[:len(d)] = d[:0x800]
        self.disk = disk or d88mod.blank_2d()
        self.disk2 = disk2
        self.fdc = FDC(self, [self.disk, disk2])
        self.sub = Sub(self)
        self.cpu = z80cpu.Z80(self)
        self.frame = 0
        self.frame_start = 0
        self.dam_writes = 0
        self.retime()

    # ------------------------------------------------------------------ 画面のタイミング

    def rasters(self):
        return (self.crtc[9] & 0x1F) + 1

    def timing(self):
        """(1 ラインのサイクル数, 全ライン, 表示ライン, VSYNC 開始, VSYNC ライン数)"""
        div = 48.0 if self.ppi_c & 0x40 else 24.0
        chars = max(16.0, self.crtc[0] + 1.0)
        line = chars / (42954545.0 / div) * CPU_HZ
        r = self.rasters()
        total = min(1024, max(64, ((self.crtc[4] & 0x7F) + 1) * r + (self.crtc[5] & 0x1F)))
        disp = min(total, (self.crtc[6] & 0x7F) * r)
        vs = min(total - 1, (self.crtc[7] & 0x7F) * r)
        vlen = (self.crtc[3] >> 4) or 16
        return line, total, disp, vs, vlen

    def retime(self):
        self._timing = self.timing()
        line, total = self._timing[0], self._timing[1]
        self._fc = int(line * total)

    def frame_cycles(self):
        return self._fc

    def beam(self):
        line, total, disp, vs, vlen = self._timing
        t = (self.cpu.cycles - self.frame_start) % self._fc
        ln = int(t / line)
        vdisp = ln < disp
        vsync = vs <= ln < min(total - 1, vs + vlen)
        return vdisp, vsync

    # ------------------------------------------------------------------ メモリ

    def rb(self, a):
        return self.ram[a & 0xFFFF]

    def wb(self, a, v):
        self.ram[a & 0xFFFF] = v & 0xFF

    # ------------------------------------------------------------------ I/O

    def gv_write(self, port, v):
        a = port & 0x3FFF
        planes = ((0, 1, 2), (1, 2), (0, 2), (0, 1))[port >> 14]
        for p in planes:
            self.gv[p * 0x4000 + a] = v

    def in_port(self, p):
        p &= 0xFFFF
        if self.dam:
            self.dam = False
        hi = p >> 8
        if p >= 0x4000:
            return self.gv[p - 0x4000]
        if 0x3000 <= p < 0x3800:
            return self.text[p & 0x7FF]
        if 0x2000 <= p < 0x2800:
            return self.attr[p & 0x7FF]
        if hi == 0x07:
            if not self.fm:
                return 0xFF
            if p & 0xFF == 0x01:
                return 0x01 if self.opm_flag_a else 0x00   # ビジーではない / タイマー A
            return 0xFF
        if 0x0FF8 <= p <= 0x0FFB:
            if self.fdc.t_event is not None:
                self.fdc.tick(self.cpu.cycles)
            return self.fdc.read(p - 0x0FF8)
        if hi == 0x19:
            self.sub.tick(self.cpu.cycles)
            return self.sub.read()
        if hi == 0x1A:
            reg = p & 3
            if reg == 1:
                self.sub.tick(self.cpu.cycles)
            if reg == 1:
                vdisp, vsync = self.beam()
                v = 0x01                # BREAK は押されていない
                v |= (1 if vsync else 0) << 2
                v |= (0 if self.ipl_on else 1) << 4
                v |= (1 if self.sub.obf else 0) << 5
                v |= (1 if self.sub.ibf else 0) << 6
                v |= (1 if vdisp else 0) << 7
                return v
            if reg == 2:
                return self.ppi_c
            return 0xFF
        if hi == 0x1B:
            r = self.psg_addr
            if r == 14:
                j = self.joy
                return ~((j & 0x0F) | ((j >> 4 & 3) << 5)) & 0xFF
            if r == 15:
                return 0xFF
            return self.psg[r & 15]
        self.io_unknown[('in', p)] = self.io_unknown.get(('in', p), 0) + 1
        return 0xFF

    def out_port(self, p, v):
        p &= 0xFFFF
        v &= 0xFF
        if self.dam:
            self.dam_writes += 1
            self.gv_write(p, v)
            return
        hi = p >> 8
        if p >= 0x4000:
            self.gv[p - 0x4000] = v
            return
        if 0x3000 <= p < 0x3800:
            self.text[p & 0x7FF] = v
            return
        if 0x2000 <= p < 0x2800:
            self.attr[p & 0x7FF] = v
            return
        if hi == 0x07:
            if not self.fm:
                return
            r = p & 0xFF
            if r == 0x00:
                self.opm_addr = v
            elif r == 0x01:
                self.opm[self.opm_addr] = v
                if self.opm_addr == 0x14:
                    if v & 0x10:
                        self.opm_flag_a = False
                    if v & 0x05 == 0x05:
                        self.opm_flag_a = True      # すぐにあふれたことにする
                if self.opm_log is not None:
                    self.opm_log.append((self.cpu.cycles, self.opm_addr, v))
            elif 4 <= r <= 7:
                self.ctc.append((r - 4, v))
            return
        if 0x0FF8 <= p <= 0x0FFB:
            self.fdc.write(p - 0x0FF8, v)
            return
        if p == 0x0FFC:
            self.fdc.ctl = v
            return
        if 0x1000 <= p < 0x1300:
            self.pal[hi - 0x10] = v
            return
        if hi == 0x13:
            self.pri = v
            return
        if 0x1500 <= p < 0x1800:
            # PCG はビームのいる文字に書く。検査では文字 PCG_CODE に書いたことにする
            return
        if hi == 0x18:
            if p & 1 == 0:
                self.crtc_addr = v & 31
            elif self.crtc_addr < 18:
                self.crtc[self.crtc_addr] = v
                self.retime()
            return
        if hi == 0x19:
            self.sub.write(v)
            return
        if hi == 0x1A:
            reg = p & 3
            old = self.ppi_c
            if reg == 2:
                self.ppi_c = v
            elif reg == 3:
                if v & 0x80:
                    self.ppi_c = 0
                else:
                    bit = (v >> 1) & 7
                    if v & 1:
                        self.ppi_c |= 1 << bit
                    else:
                        self.ppi_c &= ~(1 << bit)
            if old & 0x20 and not self.ppi_c & 0x20:
                self.dam = True
            if (old ^ self.ppi_c) & 0x40:
                self.retime()
            return
        if hi == 0x1B:
            self.psg[self.psg_addr & 15] = v
            if self.psg_log is not None:
                self.psg_log.append((self.cpu.cycles, self.psg_addr, v))
            return
        if hi == 0x1C:
            self.psg_addr = v
            return
        if hi == 0x1D:
            self.ipl_on = True
            return
        if hi == 0x1E:
            self.ipl_on = False
            return
        self.io_unknown[('out', p)] = self.io_unknown.get(('out', p), 0) + 1

    # ------------------------------------------------------------------ キー

    # PC-8801 版の検査の道具が使うキーマトリクスの (ポート, ビット) も受け付ける
    MATRIX = {(0x0A, 1): 'down', (0x0A, 2): 'left', (0x08, 2): 'right', (0x08, 1): 'up',
              (0x09, 6): 'space', (0x01, 7): 'return', (0x09, 7): 'esc', (0x05, 2): 'z',
              (0x05, 0): 'x', (0x04, 0): 'p', (0x03, 5): 'm', (0x04, 4): 't', (0x04, 2): 'r',
              (0x00, 2): 'num2', (0x00, 4): 'num4', (0x00, 6): 'num6', (0x01, 0): 'num8'}

    def keyname(self, a):
        if len(a) == 2:
            return self.MATRIX[tuple(a)]
        return a[0]

    def key_down(self, *a):
        self.sub.key_down(self.keyname(a))

    def key_up(self, *a):
        self.sub.key_up(self.keyname(a))

    def keys_clear(self):
        for n in list(self.sub.held):
            self.sub.key_up(n)

    # ------------------------------------------------------------------ 起動

    def boot_ipl(self):
        """IPL の代わり: 起動セクタのヘッダどおりに本体を読み込んで飛ぶ。"""
        hdr = self.disk.get(0, 1)
        if hdr is None or hdr[0] != 0x01:
            raise RuntimeError("起動できるディスクではありません")
        size = hdr[0x12] | hdr[0x13] << 8
        load = hdr[0x14] | hdr[0x15] << 8
        exe = hdr[0x16] | hdr[0x17] << 8
        start = hdr[0x1E] | hdr[0x1F] << 8
        n = (size + 255) // 256
        data = bytearray()
        for i in range(n):
            lba = start + i
            data += self.disk.get(lba // 16, lba % 16 + 1)
        self.ram[load:load + size] = data[:size]
        self.ipl_on = False
        self.cpu.pc = exe
        self.cpu.sp = 0
        return load, size, exe

    # ------------------------------------------------------------------ 実行

    def run_cycles(self, n):
        end = self.cpu.cycles + n
        cpu = self.cpu
        sub = self.sub
        fdc = self.fdc
        step = cpu.step
        while cpu.cycles < end:
            now = cpu.cycles
            if sub.t_proc is not None or sub.t_out is not None:
                sub.tick(now)
            if fdc.t_event is not None:
                fdc.tick(now)
            step()

    def run_frames(self, n):
        """X1 の画面 n 枚ぶん (61.9Hz) 動かす。CPU を直接進めたあとでもずれない。"""
        self.run_cycles(n * self._fc)
        self.frame += n

    # ------------------------------------------------------------------ 画面

    def render(self):
        """640x200 の RGB の行の並び。"""
        cols = max(1, min(80, self.crtc[1]))
        rows = max(1, self.crtc[6] & 0x7F)
        r = self.rasters()
        start = ((self.crtc[12] & 0x3F) << 8) | self.crtc[13]
        gcol = []
        for k in range(8):
            b = (self.pal[0] >> k) & 1
            rr = (self.pal[1] >> k) & 1
            g = (self.pal[2] >> k) & 1
            gcol.append(RGB8[b | rr << 1 | g << 2])
        out = [[(0, 0, 0)] * 640 for _ in range(200)]
        cw = 1 if cols > 40 else 2
        for row in range(rows):
            for yi in range(r):
                y = row * r + yi
                if y >= 200:
                    break
                for col in range(cols):
                    cell = (start + row * cols + col) & 0x7FF
                    code = self.text[cell]
                    at = self.attr[cell]
                    colour = at & 7
                    gl = yi
                    if gl < 8:
                        if at & 0x20:
                            i = code * 8 + gl
                            tb, tr, tg = self.pcg[i], self.pcg[0x800 + i], self.pcg[0x1000 + i]
                        else:
                            fb = self.font[code * 8 + gl]
                            tb = tr = tg = fb
                    else:
                        tb = tr = tg = 0
                    ga = (cell + (yi & 7) * 0x800) & 0x3FFF
                    gb, gr, gg = self.gv[ga], self.gv[0x4000 + ga], self.gv[0x8000 + ga]
                    for xi in range(8):
                        m = 0x80 >> xi
                        tp = (1 if tb & m else 0) | (2 if tr & m else 0) | (4 if tg & m else 0)
                        if at & 0x08:
                            tp ^= 7
                        tp &= colour
                        gp = (1 if gb & m else 0) | (2 if gr & m else 0) | (4 if gg & m else 0)
                        c = RGB8[tp] if tp and not (self.pri >> gp) & 1 else gcol[gp]
                        x = (col * 8 + xi) * cw
                        for dx in range(cw):
                            if x + dx < 640:
                                out[y][x + dx] = c
        return out

    def save_png(self, path):
        rows = self.render()
        raw = bytearray()
        for y in range(200):
            line = bytearray()
            for (r, g, b) in rows[y]:
                line += bytes((r, g, b))
            for _ in range(2):
                raw += b'\x00' + line
        with open(path, 'wb') as f:
            f.write(png_bytes(640, 400, bytes(raw)))

    def pixel(self, x, y):
        """グラフィックの色番号 (パレットを通す前) を返す。"""
        a = (y & 7) * 0x800 + (y >> 3) * 80 + (x >> 3)
        m = 0x80 >> (x & 7)
        return ((1 if self.gv[a] & m else 0) | (2 if self.gv[0x4000 + a] & m else 0)
                | (4 if self.gv[0x8000 + a] & m else 0))


def png_bytes(w, h, raw_rgb_with_filter):
    def chunk(tag, data):
        c = tag + data
        return (len(data).to_bytes(4, 'big') + c
                + (zlib.crc32(c) & 0xFFFFFFFF).to_bytes(4, 'big'))
    hdr = (w.to_bytes(4, 'big') + h.to_bytes(4, 'big')
           + bytes((8, 2, 0, 0, 0)))
    return (b'\x89PNG\r\n\x1a\n'
            + chunk(b'IHDR', hdr)
            + chunk(b'IDAT', zlib.compress(raw_rgb_with_filter, 6))
            + chunk(b'IEND', b''))


def main(argv=None):
    ap = argparse.ArgumentParser()
    ap.add_argument('disk')
    ap.add_argument('disk2', nargs='?')
    ap.add_argument('--frames', type=int, default=180)
    ap.add_argument('--png')
    ap.add_argument('--nofm', action='store_true')
    args = ap.parse_args(argv)
    disk = d88mod.Disk.load(args.disk)
    disk2 = d88mod.Disk.load(args.disk2) if args.disk2 else None
    m = X1(disk=disk, disk2=disk2, fm=not args.nofm)
    m.boot_ipl()
    m.run_frames(args.frames)
    if args.png:
        m.save_png(args.png)
    print("frame=%d pc=%04X io_unknown=%s" % (m.frame, m.cpu.pc, dict(list(m.io_unknown.items())[:10])))
    return 0


if __name__ == '__main__':
    sys.exit(main())
