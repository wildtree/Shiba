#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
drivetest.py - ドライブ 2 の記録ディスク (src/disk.asm) を確かめる

    python tools/drivetest.py

エミュレータにドライブ 2 のディスクを入れて起動し、タイトルに来たところで
ゲームが読んだ記録を見る。そのあと記録を 1 件書き換えて SAVEHISCORE を呼び、
どちらのディスクに書いたかを見る。
  ・ドライブ 2 が空              -> ドライブ 1 を読み書き
  ・柴犬陣取りの記録があるディスク -> ドライブ 2 を読み書き (ドライブ 1 はそのまま)
  ・ほかのディスク / 未フォーマット -> ドライブ 1 を読み書き (ドライブ 2 はそのまま)
  ・途中でドライブ 2 を抜いた      -> ドライブ 1 に書く
ディスクのないドライブを読むと実機ではサブ CPU が止まるので、それも見張る。
"""

import os
import shutil
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
sys.path.insert(0, HERE)

import build    # noqa: E402
import d88      # noqa: E402
import pc88emu  # noqa: E402
import records  # noqa: E402
import z80asm   # noqa: E402

FAILS = []
T, S = records.HS_TRACK, records.HS_SECTOR


def check(ok, msg):
    print("  %s %s" % ('OK ' if ok else 'NG ', msg))
    if not ok:
        FAILS.append(msg)


def table(tag):
    """見分けのつく記録セクタ (1 位の名前が tag)。"""
    rec = records.Records(scores=[records.Score(90000 - 1000 * i, tag if i == 0 else 'Q%02d' % i, 3)
                                  for i in range(10)], ach={1, 7})
    return records.write(rec, [])


def boot(disk1, disk2, sym):
    m = pc88emu.PC88(disk=disk1, disk2=disk2)
    m.cpu.reset()
    m.cpu.pc = 0
    ok = run_until(m, lambda: m.cpu.pc == sym['TITLESCREEN.loop'] and m.cpu.sp < 0xC000, 30000000)
    return m, ok


def run_until(m, cond, limit):
    for _ in range(limit):
        m.cpu.step()
        if cond():
            return True
        if m.fdd.hung:
            return False
    return False


def call_save(m, sym):
    """タイトルの途中から SAVEHISCORE を呼ぶ。戻ってきたら True。"""
    ret = m.cpu.pc
    sp = (m.cpu.sp - 2) & 0xFFFF
    m.ram[sp] = ret & 0xFF
    m.ram[sp + 1] = ret >> 8
    m.cpu.sp = sp
    m.cpu.pc = sym['SAVEHISCORE']
    return run_until(m, lambda: m.cpu.pc == ret and m.cpu.sp == sp + 2, 20000000)


def name1(m, sym):
    a = sym['HISCORES'] + 3
    return bytes(m.ram[a:a + 3]).decode('ascii', 'replace')


def set_name1(m, sym, name):
    a = sym['HISCORES'] + 3
    m.ram[a:a + 3] = name.encode()


def name_on(disk):
    sec = disk.get(T, S)
    return None if sec is None else bytes(sec[4:7]).decode('ascii', 'replace')


def main():
    _, _, sym = z80asm.assemble(os.path.join(ROOT, 'src', 'game.asm'))
    tmp = tempfile.mkdtemp(prefix='shiba_drv_')
    try:
        path = os.path.join(tmp, 'S.D88')
        saved = build.say
        build.say = lambda m: None
        try:
            build.main(['-o', path, '--no-art'])
        finally:
            build.say = saved

        def game_disk():
            d = d88.Disk.load(path)
            d.put(T, S, table('ONE'))
            return d

        print("■ ドライブ 2 が空")
        d1 = game_disk()
        m, ok = boot(d1, None, sym)
        check(ok and name1(m, sym) == 'ONE', "ドライブ 1 の記録を読んだ")
        set_name1(m, sym, 'NEW')
        check(call_save(m, sym) and name_on(d1) == 'NEW', "ドライブ 1 に書いた")

        print("■ ドライブ 2 に記録のあるディスク (ゲームのディスクのコピー)")
        d1 = game_disk()
        d2 = d88.Disk.load(path)
        d2.put(T, S, table('TWO'))
        m, ok = boot(d1, d2, sym)
        check(ok and name1(m, sym) == 'TWO', "ドライブ 2 の記録を読んだ")
        set_name1(m, sym, 'NEW')
        check(call_save(m, sym) and name_on(d2) == 'NEW', "ドライブ 2 に書いた")
        check(name_on(d1) == 'ONE', "ドライブ 1 はそのまま")

        print("■ ドライブ 2 に作りたてのゲームディスク (最初の表)")
        d1 = game_disk()
        d2 = d88.Disk.load(path)
        m, ok = boot(d1, d2, sym)
        check(ok and name1(m, sym) == 'SHB', "ドライブ 2 の最初の表を読んだ")

        print("■ ドライブ 2 に前の版 (目印 8Ah) のディスク")
        d1 = game_disk()
        d2 = d88.blank_2d('SHIBA88')
        b = bytearray(256)
        b[0] = records.MAGIC_V1
        b[1:4] = (95000).to_bytes(3, 'little')
        d2.put(T, S, bytes(b))
        m, ok = boot(d1, d2, sym)
        check(ok and name1(m, sym) == '---', "ドライブ 2 の 1 位の点を読んだ")

        print("■ ドライブ 2 にほかのディスク")
        d1 = game_disk()
        d2 = d88.blank_2d('OTHER')
        d2.put(T, S, b'\x55' * 256)
        m, ok = boot(d1, d2, sym)
        check(ok and name1(m, sym) == 'ONE', "ドライブ 1 の記録を読んだ")
        set_name1(m, sym, 'NEW')
        check(call_save(m, sym) and name_on(d1) == 'NEW', "ドライブ 1 に書いた")
        check(bytes(d2.get(T, S)) == b'\x55' * 256, "ドライブ 2 はそのまま")

        print("■ ドライブ 2 に未フォーマットのディスク")
        d1 = game_disk()
        d2 = d88.blank_2d('BLANK')
        d2.data.clear()
        m, ok = boot(d1, d2, sym)
        check(ok and name1(m, sym) == 'ONE', "ドライブ 1 の記録を読んだ")
        set_name1(m, sym, 'NEW')
        check(call_save(m, sym) and name_on(d1) == 'NEW', "ドライブ 1 に書いた")
        check(not d2.data, "ドライブ 2 はそのまま")

        print("■ 遊んでいる途中でドライブ 2 を抜いた")
        d1 = game_disk()
        d2 = d88.Disk.load(path)
        d2.put(T, S, table('TWO'))
        m, ok = boot(d1, d2, sym)
        check(ok and name1(m, sym) == 'TWO', "ドライブ 2 の記録を読んだ")
        m.fdd.disks[1] = None
        m.fdd.sensed[1] = False
        set_name1(m, sym, 'NEW')
        check(call_save(m, sym) and name_on(d1) == 'NEW', "止まらずにドライブ 1 に書いた")
        set_name1(m, sym, 'AGN')
        check(call_save(m, sym) and name_on(d1) == 'AGN', "そのあともドライブ 1 に書く")
    finally:
        shutil.rmtree(tmp, ignore_errors=True)

    print()
    print("結果: " + ("すべて期待どおり" if not FAILS else "%d 件 NG" % len(FAILS)))
    return 1 if FAILS else 0


if __name__ == '__main__':
    sys.exit(main())
