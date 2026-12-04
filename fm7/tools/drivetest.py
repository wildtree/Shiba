#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
drivetest.py - ドライブ 2 の記録ディスク (zsrc/diskport.asm / src/disk7.asm) を確かめる

    python tools/drivetest.py

emu (emu-mcp) にディスクを入れて起動し、タイトルに来たところでゲームが読んだ
記録を見る。そのあとゲームを始めて点を書き込み、ゲームオーバー -> 名前入力 ->
保存 と進めて、どちらのディスクに書いたかを見る。
  ・ドライブ 2 が空              -> ドライブ 1 を読み書き
  ・柴犬陣取りの記録があるディスク -> ドライブ 2 を読み書き (ドライブ 1 はそのまま)
  ・ほかのディスク (記録なし)     -> ドライブ 1 を読み書き (ドライブ 2 はそのまま)
"""

import os
import shutil
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
sys.path.insert(0, HERE)

import a09      # noqa: E402
import d88      # noqa: E402
import records  # noqa: E402
from emumcp import Emu  # noqa: E402

FAILS = []
T, S = records.HS_TRACK, records.HS_SECTOR
IMAGE = os.path.join(ROOT, 'SHIBA7.D77')


def check(ok, msg):
    print("  %s %s" % ('OK ' if ok else 'NG ', msg))
    if not ok:
        FAILS.append(msg)


def table(tag):
    """見分けのつく記録セクタ (1 位の名前が tag)。"""
    rec = records.Records(scores=[records.Score(90000 - 1000 * i, tag if i == 0 else 'Q%02d' % i, 3)
                                  for i in range(10)], ach={1, 7})
    return records.write(rec, [])


def first_name(sec):
    return records.parse(sec).scores[0].name


def tap(e, k, ms=150):
    e.key(k, action='down')
    e.run(ms)
    e.key(k, action='up')
    e.run(250)


def play(tmp, d1, d2, syms):
    """起動して読んだ記録の 1 位の名前を返し、点を取って名前 ZZZ で保存させる。"""
    media = {'fdd0': d1}
    if d2:
        media['fdd1'] = d2
    with Emu() as e:
        e.start('machines/fm7.toml', media=media)
        e.run(9000)
        hs = bytes(e.read(syms['HISCORES'], 8))
        read_name = hs[3:6].decode('ascii', 'replace')
        tap(e, 'Space')
        e.run(4000)
        e.write(syms['SCORE'], bytes([0x50, 0xC3, 0x01]))        # 115000 点
        e.write(syms['GAMEOVER'], bytes([1]))
        e.run(3000)
        tap(e, 'Space')
        e.run(2000)
        for k in ('KeyZ', 'KeyZ', 'KeyZ'):
            tap(e, k)
        tap(e, 'Enter')
        e.run(4000)
        out1 = os.path.join(tmp, 'out1.d77')
        e.tool('media', action='save', slot='fdd0', path=out1)
        out2 = None
        if d2:
            out2 = os.path.join(tmp, 'out2.d77')
            e.tool('media', action='save', slot='fdd1', path=out2)
    s1 = d88.Disk.load(out1).get(T, S)
    s2 = d88.Disk.load(out2).get(T, S) if out2 else None
    return read_name, s1, s2


def main():
    _, _, syms = a09.assemble(os.path.join(ROOT, 'src', 'main.asm'))
    tmp = tempfile.mkdtemp(prefix='shiba7_')
    try:
        def disk1(tag):
            p = os.path.join(tmp, 'd1.d77')
            shutil.copy(IMAGE, p)
            dk = d88.Disk.load(p)
            dk.put(T, S, table(tag))
            dk.save(p)
            return p

        def disk2(sec):
            p = os.path.join(tmp, 'd2.d77')
            dk = d88.blank_2d('DATA')
            if sec is not None:
                dk.put(T, S, sec)
            dk.save(p)
            return p

        print("ドライブ 2 が空")
        name, s1, _ = play(tmp, disk1('ONE'), None, syms)
        check(name == 'ONE', "ドライブ 1 の記録を読んだ (%s)" % name)
        check(first_name(s1) == 'ZZZ', "ドライブ 1 に書いた")

        print("ドライブ 2 に柴犬陣取りの記録")
        name, s1, s2 = play(tmp, disk1('ONE'), disk2(table('TWO')), syms)
        check(name == 'TWO', "ドライブ 2 の記録を読んだ (%s)" % name)
        check(first_name(s2) == 'ZZZ', "ドライブ 2 に書いた")
        check(first_name(s1) == 'ONE', "ドライブ 1 はそのまま")

        print("ドライブ 2 にほかのディスク")
        name, s1, s2 = play(tmp, disk1('ONE'), disk2(None), syms)
        check(name == 'ONE', "ドライブ 1 の記録を読んだ (%s)" % name)
        check(first_name(s1) == 'ZZZ', "ドライブ 1 に書いた")
        check(not any(s2), "ドライブ 2 はそのまま")
    finally:
        shutil.rmtree(tmp, ignore_errors=True)
    print("失敗 %d 件" % len(FAILS) if FAILS else "すべて OK")
    return 1 if FAILS else 0


if __name__ == '__main__':
    sys.exit(main())
