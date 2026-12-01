#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
gfxgen.py - X1 版の描画の内側のループ (展開したもの) を src/gen_spr.asm に書き出す

    python tools/gfxgen.py          (build.py が毎回呼ぶ)

X1 のグラフィック VRAM は I/O 空間にあるので、1 バイトごとに BC にアドレスを
入れて IN A,(C) / OUT (C),A する。ループの数え方や分岐を省くため、16x8 の
スプライトの 16 バイトぶんをここで展開しておく。

スプライト (SPRB0 / SPRN0 / SPRB1 / SPRN1):
  入力: IX = 絵 (64 バイト: 1 バイト列あたり マスク / プレーン0下地 / プレーン1,2下地 / 体)
        IY = SPRROWS (8 行ぶんの VRAM アドレス。青のプレーンの値)
        H  = プレーンの足し分 (00h 青 / 40h 赤 / 80h 緑)
  B の付くほうは体の色も OR する (色のそのプレーンのビットが 1 のとき)。
  壊す: AF, BC, L
"""

import os

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, '..', 'src', 'gen_spr.asm')


def sprite_routine(name, base, body):
    out = [name + ':']
    for r in range(8):
        out += [
            '        LD      C,(IY+%d)' % (2 * r),
            '        LD      A,(IY+%d)' % (2 * r + 1),
            '        ADD     A,H',
            '        LD      B,A',
        ]
        for half in range(2):
            k = 2 * r + half
            o = 4 * k
            skip = '.s%d' % k
            out += [
                '        LD      A,(IX+%d)' % o,
                '        OR      A',
                '        JR      Z,%s' % skip,
                '        CPL',
                '        LD      L,A',
                '        IN      A,(C)',
                '        AND     L',
                '        OR      (IX+%d)' % (o + base),
            ]
            if body:
                out.append('        OR      (IX+%d)' % (o + 3))
            out += [
                '        OUT     (C),A',
                skip + ':',
            ]
            if half == 0:
                out.append('        INC     BC')
    out.append('        RET')
    return out


def main():
    lines = [
        '; build.py (tools/gfxgen.py) が生成しています。直接編集しないこと。',
        '; 16x8 スプライトの 1 プレーンぶん (展開済み)。説明は tools/gfxgen.py',
        '',
    ]
    lines += sprite_routine('SPRB0', 1, True) + ['']
    lines += sprite_routine('SPRN0', 1, False) + ['']
    lines += sprite_routine('SPRB1', 2, True) + ['']
    lines += sprite_routine('SPRN1', 2, False) + ['']
    with open(OUT, 'w', encoding='utf-8', newline='\r\n') as f:
        f.write('\n'.join(lines) + '\n')


if __name__ == '__main__':
    main()
