#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
build.py - 柴犬陣取り FM-7 版をアセンブルして起動可能な .D77 を作る

    python tools/build.py [-o SHIBA7.D77] [--keep-records [D77]]

手順
  1. src/sub.asm (サブ CPU の描画プログラム, C000h-) をアセンブルして
     src/gen_sub.asm (DB の並び) にする
  2. src/main.asm (メイン CPU の本体, 0400h-) をアセンブルする
  3. 本体のセクタ数から src/gen_size.asm を作り、src/boot.asm (起動セクタ) を組む
  4. 2D の D77 (D88 と同じ形) を組み立てる
       トラック 0 セクタ 1      : 起動セクタ (BASIC モードは 0100h、DOS モードは 0300h に読まれる)
       トラック 0 セクタ 2 以降 : 本体 (起動セクタが 0400h に読む)
       トラック 78 セクタ 1     : ハイスコアと実績 (tools/records.py)
"""

import argparse
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
SRC = os.path.join(ROOT, 'src')
sys.path.insert(0, HERE)

import a09      # noqa: E402
import d88      # noqa: E402
import records  # noqa: E402

SECTOR = 256


def say(msg):
    print(msg)


def assemble(path):
    try:
        return a09.assemble(path)
    except a09.AsmError as e:
        print("アセンブルエラー (%s):" % os.path.basename(path))
        print(str(e))
        raise SystemExit(1)


def write_db(path, data, comment):
    with open(path, 'w', encoding='utf-8', newline='\r\n') as f:
        f.write('; build.py が生成しています。直接編集しないこと。%s\n' % comment)
        for i in range(0, len(data), 16):
            f.write('        DB      ' + ','.join('0x%02X' % b for b in data[i:i + 16]) + '\n')


def main(argv=None):
    ap = argparse.ArgumentParser()
    ap.add_argument('-o', '--out', default=os.path.join(ROOT, 'SHIBA7.D77'))
    ap.add_argument('--keep-records', nargs='?', const='', metavar='D77')
    args = ap.parse_args(argv)

    kept = None
    keep_from = None
    if args.keep_records is not None:
        keep_from = args.keep_records or args.out
        if os.path.exists(keep_from):
            try:
                kept = records.read_disk(d88.Disk.load(keep_from))
            except (records.RecordError, ValueError) as e:
                raise SystemExit("記録を引き継げません (%s): %s" % (keep_from, e))

    # --- サブ CPU の描画プログラム ---
    simg, _, ssyms = assemble(os.path.join(SRC, 'sub.asm'))
    s0, s1 = 0xC000, ssyms['SUBEND']
    sub = bytes(simg[s0:s1])
    sub += bytes((-len(sub)) % 64)
    write_db(os.path.join(SRC, 'gen_sub.asm'), sub, ' (サブ CPU の描画プログラム, C000h-)')
    say("サブ: C000h - %04Xh  %d バイト (待ち行列 %04Xh-)" % (s1, s1 - s0, ssyms['RING']))

    # --- 本体 ---
    with open(os.path.join(SRC, 'gen_size.asm'), 'w', encoding='utf-8') as f:
        f.write("; build.py が生成しています。\nBODY_SECTORS    EQU 1\n")
    img, _, syms = assemble(os.path.join(SRC, 'main.asm'))
    org, end = syms['BODY_ORG'], syms['BODY_END']
    body = bytes(img[org:end])
    nsec = (len(body) + SECTOR - 1) // SECTOR
    say("本体: %04Xh - %04Xh  %d バイト (%d セクタ)" % (org, end, len(body), nsec))
    if end > 0xFB00:
        raise SystemExit("本体が起動セクタの置き場 (FB00h-) にかかります")

    # --- 起動セクタ ---
    with open(os.path.join(SRC, 'gen_size.asm'), 'w', encoding='utf-8') as f:
        f.write("; build.py が生成しています。直接編集しないこと。\n")
        f.write("BODY_SECTORS    EQU %d\n" % nsec)
    bimg, _, bsyms = assemble(os.path.join(SRC, 'boot.asm'))
    boot = bytes(bimg[0:SECTOR])
    say("起動セクタ: %d / 256 バイト" % bsyms['BOOTEND'])
    boot = records.stamp_boot(boot)

    # --- D77 ---
    disk = d88.blank_2d('SHIBA7')
    disk.put(0, 1, boot)
    disk.write_linear(0, 2, body + bytes((-len(body)) % SECTOR))
    if 'HS_MAGIC2' in syms:
        defaults = records.defaults_from_image(img, syms) if 'HSDEFAULT' in syms else []
        rec = kept or records.Records(scores=list(defaults))
        disk.put(records.HS_TRACK, records.HS_SECTOR, records.write(rec, defaults))
    disk.save(args.out)
    say("書き出しました: %s (%d バイト)" % (args.out, os.path.getsize(args.out)))
    return 0


if __name__ == '__main__':
    sys.exit(main())
