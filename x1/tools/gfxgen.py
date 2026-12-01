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
OUT2 = os.path.join(HERE, '..', 'src', 'gen_sprc.asm')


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


def opaque_routine(name, width):
    """不透明な絵の 1 プレーンぶん (8 行 x width バイト) を流し込む。
    入力: HL = 絵, D = 左上の VRAM の上位 (プレーン込み), E = 下位。
    マスの行にそろっているので、1 行下は上位に 8 を足すだけ。
    1 行の中では桁あふれがありうるので INC BC で進める。HL は次へ進めて返す。"""
    out = [name + ':']
    for r in range(8):
        out += ['        LD      B,D', '        LD      C,E']
        for k in range(width):
            out += ['        LD      A,(HL)', '        OUT     (C),A', '        INC     HL']
            if k < width - 1:
                out.append('        INC     BC')
        if r < 7:
            out += ['        LD      A,D', '        ADD     A,8', '        LD      D,A']
    out.append('        RET')
    return out


def sprite_color_routine(color):
    """色 color のスプライトを 3 プレーンまとめて描く (SPRC0..SPRC7)。
    入力: IX = 絵, IY = SPRROWS。1 バイト列ごとにマスクを 1 回だけ読み、
    行ごとに D / E / H に青 / 赤 / 緑の上位バイトを用意して B を入れ替える。
    左右のバイトは INC C で進むので、行の左が xxFFh のときは使えない
    (DRAWSPR が確かめて、そのときはプレーンごとのルーチンを使う)。
    壊す: AF, BC, DE, HL"""
    out = ['SPRC%d:' % color]
    for r in range(8):
        out += [
            '        LD      C,(IY+%d)' % (2 * r),
            '        LD      A,(IY+%d)' % (2 * r + 1),
            '        LD      D,A',
            '        ADD     A,0x40',
            '        LD      E,A',
            '        ADD     A,0x40',
            '        LD      H,A',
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
            ]
            for plane, reg in ((0, 'D'), (1, 'E'), (2, 'H')):
                base = 1 if plane == 0 else 2
                out += [
                    '        LD      B,%s' % reg,
                    '        IN      A,(C)',
                    '        AND     L',
                    '        OR      (IX+%d)' % (o + base),
                ]
                if (color >> plane) & 1:
                    out.append('        OR      (IX+%d)' % (o + 3))
                out.append('        OUT     (C),A')
            out.append(skip + ':')
            if half == 0:
                out.append('        INC     C')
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
    lines += ['; 不透明な絵の 1 プレーンぶん (車 = 4 バイト幅、道路のマス = 2 バイト幅)']
    lines += opaque_routine('OPQPL2', 2) + ['']
    lines += opaque_routine('OPQPL4', 4) + ['']
    with open(OUT, 'w', encoding='utf-8', newline='\r\n') as f:
        f.write('\n'.join(lines) + '\n')
    # 色ごとのスプライト (E000h- に置く)
    lines = [
        '; build.py (tools/gfxgen.py) が生成しています。直接編集しないこと。',
        '; 16x8 スプライトを 3 プレーンまとめて描く、体の色ごとのルーチン。説明は tools/gfxgen.py',
        '',
        'SPRCTBL:        DW      ' + ', '.join('SPRC%d' % c for c in range(8)),
        '',
    ]
    for c in range(8):
        lines += sprite_color_routine(c) + ['']
    with open(OUT2, 'w', encoding='utf-8', newline='\r\n') as f:
        f.write('\n'.join(lines) + '\n')


if __name__ == '__main__':
    main()
