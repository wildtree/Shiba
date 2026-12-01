#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
build.py - 柴犬陣取り X1 版をアセンブルして起動可能な .D88 を作る

    python tools/build.py [-o SHIBAX1.D88] [--keep-records [D88]] [--run N]

手順
  1. tools/art.py でドット絵とフォントのデータ (src/gen_art.asm) を作る
  2. tools/gfxgen.py で展開した描画ルーチン (src/gen_spr.asm) を作る
  3. src/game.asm をアセンブルして本体のバイナリを得る
  4. 2D の D88 を組み立てる
       トラック0 セクタ1      : IPL が読む起動レコード (先頭 32 バイト)
       トラック0 セクタ2 以降 : 本体 (起動レコードの「開始セクタ 1」から)
       トラック78 セクタ1     : ハイスコアと実績 (tools/records.py)

X1 の IPL は起動レコードのとおりに本体を全部読み込み、ROM を外してから
実行アドレスへ飛ぶ。起動レコード:
  +00h 01h (起動できる) / +01h 名前 13 文字 / +0Eh "Sys" / +11h パスワード
  +12h 大きさ / +14h 読み込み先 / +16h 実行アドレス / +18h 日付 6 バイト
  +1Eh 開始セクタ (0 から数える。トラックごとに 16 セクタ、面 0 -> 面 1)

--keep-records を付けると、今あるディスク (D88 を省くと -o のファイル) が
柴犬陣取りのディスクなら、そこからハイスコアと実績を引き継ぐ。
古い版の形の記録は今の版の形に変換して書く。
"""

import argparse
import math
import os
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
SRC = os.path.join(ROOT, 'src')
sys.path.insert(0, HERE)

import art      # noqa: E402
import d88      # noqa: E402
import gfxgen   # noqa: E402
import records  # noqa: E402
import z80asm   # noqa: E402

SECTOR = 256


def say(msg):
    print(msg)


def gen_art():
    out = os.path.join(SRC, 'gen_art.asm')
    with open(out, 'w', encoding='utf-8') as f:
        f.write(art.emit_asm())
    total = sum(len(d) for _, d in art.collect())
    say("ドット絵を生成: %s (%d バイト)" % (os.path.relpath(out, ROOT), total))


def assemble(path):
    try:
        return z80asm.assemble(path)
    except z80asm.AsmError as e:
        print("アセンブルエラー (%s):" % os.path.basename(path))
        print(str(e))
        raise SystemExit(1)


def read_kept(path):
    """引き継ぐ記録を読む。引き継ぐものがなければ None。"""
    if not os.path.exists(path):
        say("記録の引き継ぎ: %s がないので、まっさらな記録で作ります" % path)
        return None
    try:
        rec = records.read_disk(d88.Disk.load(path))
    except (records.RecordError, ValueError) as e:
        raise SystemExit("記録を引き継げません (%s): %s\n"
                         "上書きしてよければ --keep-records を外してください" % (path, e))
    if rec is None:
        say("記録の引き継ぎ: %s にはまだ記録がありません" % path)
    return rec


def check_record_format(syms):
    """src/disk.asm と tools/records.py で記録の形が食い違っていないか。"""
    want = {'HS_MAGIC2': records.CURRENT_MAGIC, 'HS_TRACK': records.HS_TRACK,
            'HS_SECTOR': records.HS_SECTOR, 'ACH_N': records.ACH_N}
    bad = ["%s = %02Xh (records.py は %02Xh)" % (k, syms[k], v)
           for k, v in want.items() if syms.get(k) != v]
    if bad:
        raise SystemExit("記録の形が tools/records.py と合いません: " + ", ".join(bad) +
                         "\n新しい形の読み書きを tools/records.py に足してください")


def main(argv=None):
    ap = argparse.ArgumentParser()
    ap.add_argument('-o', '--out', default=os.path.join(ROOT, 'SHIBAX1.D88'))
    ap.add_argument('--run', type=int, default=0,
                    help='作ったあとエミュレータで N フレーム動かす')
    ap.add_argument('--png', help='--run のあと画面を PNG に書き出す')
    ap.add_argument('--no-art', action='store_true')
    ap.add_argument('--keep-records', nargs='?', const='', metavar='D88',
                    help='今あるディスクのハイスコアと実績を引き継ぐ '
                         '(D88 を省くと -o のファイル)')
    args = ap.parse_args(argv)

    # 引き継ぐ記録は、ファイルを書き換える前に読んでおく
    kept = None
    keep_from = None
    if args.keep_records is not None:
        keep_from = args.keep_records or args.out
        kept = read_kept(keep_from)

    if not args.no_art:
        gen_art()
    gfxgen.main()

    # --- 本体 ---
    img, written, syms = assemble(os.path.join(SRC, 'game.asm'))
    org = syms['GAME_ENTRY']
    end = syms['GAME_END']
    # C000h- で動く部分は本体のすぐうしろに続けて置き、起動後に写す
    hs, he = syms['HIGH_START'], syms['HIGH_END']
    h2s, h2e = syms['HIGH2_START'], syms['HIGH2_END']
    body = bytes(img[org:end]) + bytes(img[hs:he]) + bytes(img[h2s:h2e])
    say("うしろの部分: %04Xh - %04Xh  %d バイト (読み込み先 %04Xh)" % (hs, he, he - hs, end))
    say("うしろの部分 2: %04Xh - %04Xh  %d バイト (読み込み先 %04Xh)"
        % (h2s, h2e, h2e - h2s, end + he - hs))
    nsec = (len(body) + SECTOR - 1) // SECTOR
    say("本体: %04Xh - %04Xh  %d バイト (%d セクタ)" % (org, end, len(body), nsec))
    if org + nsec * SECTOR > 0xFE00:
        raise SystemExit("本体が IPL のワーク (FE00h-) にかかります")
    say("変数: %04Xh - %04Xh / %04Xh - %04Xh" % (syms['VARS'], syms['VARS_END'],
                                                 syms['VARS2'], syms['VARS2_END']))

    # --- 起動レコード ---
    boot = bytearray(SECTOR)
    boot[0] = 0x01
    boot[0x01:0x0E] = b'Shiba Jintori'
    boot[0x0E:0x11] = b'Sys'
    boot[0x11] = 0x20
    boot[0x12:0x14] = len(body).to_bytes(2, 'little')
    boot[0x14:0x16] = org.to_bytes(2, 'little')
    boot[0x16:0x18] = org.to_bytes(2, 'little')
    boot[0x1E:0x20] = (1).to_bytes(2, 'little')
    try:
        boot = records.stamp_boot(bytes(boot))
    except records.RecordError as e:
        raise SystemExit(str(e))

    # --- 記録の形式が tools/records.py と合っているか ---
    check_record_format(syms)

    # --- D88 ---
    disk = d88.blank_2d('SHIBAX1')
    disk.put(0, 1, boot)
    pad = body + bytes((-len(body)) % SECTOR)
    disk.write_linear(0, 2, pad)
    # ハイスコアと実績のセクタ
    # 記録がなくても最初の表を今の形で書いておく。目印があるので、このディスクを
    # コピーすればそのままドライブ 2 の記録用ディスクとして使える (src/disk.asm)
    defaults = records.defaults_from_image(img, syms)
    if kept is None:
        kept = records.Records(scores=list(defaults))
        disk.put(records.HS_TRACK, records.HS_SECTOR, records.write(kept, defaults))
    else:
        disk.put(records.HS_TRACK, records.HS_SECTOR, records.write(kept, defaults))
        say("記録を引き継ぎました: %s%s" % (
            keep_from, '' if kept.magic == records.CURRENT_MAGIC
            else " (目印 %02Xh の形から変換)" % kept.magic))
        for line in records.describe(records.parse(disk.get(records.HS_TRACK, records.HS_SECTOR))):
            say("  " + line)
    disk.save(args.out)
    say("書き出しました: %s (%d バイト)" % (args.out, os.path.getsize(args.out)))

    if args.run:
        import x1emu
        say("--- エミュレータで %d フレーム動かします ---" % args.run)
        m = x1emu.X1(disk=d88.Disk.load(args.out))
        m.boot_ipl()
        m.run_frames(args.run)
        print("PC=%04X halted=%s" % (m.cpu.pc, m.cpu.halted))
        if m.io_unknown:
            print("未対応 I/O:", {("%s %04X" % k): v for k, v in m.io_unknown.items()})
        if args.png:
            m.save_png(args.png)
            say("画面: " + args.png)
    return 0


if __name__ == '__main__':
    sys.exit(main())
