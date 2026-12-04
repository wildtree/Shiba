#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
art.py - ドット絵・フォント・模様の原画 (文字で描いてある)

スプライトの記号:
    '.' 透明
    'K' 輪郭 (色 1)
    'B' 体の色 (呼び出し側が指定する色)
    'W' 白 (色 7)
    'Y' 黄 (色 6)

スプライトは 16x8 ドット。48 バイト = 16 組 x (マスク, 体, 白) に変換する。
並びは 行0の左8ドット, 行0の右8ドット, 行1の左, ... 行7の右。

画面は 640x200 なので 1 ドットは縦長 (およそ 2:1)。
16x8 のマスはブラウン管の上ではほぼ正方形に見える。
"""

# =====================================================================
# 色番号 (defs.asm と合わせること)
# =====================================================================
C_GRASS, C_DARK, C_RED, C_ORANGE, C_BLUE, C_GRASS2, C_YELLOW, C_WHITE = range(8)

PALETTE = [
    (2, 5, 1),      # 0 草
    (1, 1, 2),      # 1 輪郭・アスファルト
    (7, 1, 1),      # 2 赤
    (7, 4, 0),      # 3 橙 (柴犬)
    (2, 5, 7),      # 4 青
    (1, 3, 1),      # 5 濃い草
    (7, 7, 2),      # 6 黄
    (7, 7, 7),      # 7 白
]

# X1 はデジタル 8 色 (bit0 青 / bit1 赤 / bit2 緑) しかないので、色番号ごとに
# いちばん近い色を割り当てる。どの色番号も別の色になるようにしてある
# (なわばりの模様やほかの犬と見分けがつくように)。
X1_K, X1_B, X1_R, X1_M, X1_G, X1_C, X1_Y, X1_W = range(8)
X1PAL = [
    X1_G,   # 0 草
    X1_K,   # 1 輪郭・アスファルト
    X1_M,   # 2 赤 -> マゼンタ (赤は柴犬に使う)
    X1_R,   # 3 橙 (柴犬) -> 赤
    X1_C,   # 4 青 (水色) -> シアン
    X1_B,   # 5 濃い草 -> 青
    X1_Y,   # 6 黄
    X1_W,   # 7 白
]
# 雨のあいだ: 地面を暗く青く (色 0 と 5 だけ変える)
X1PAL_RAIN = list(X1PAL)
X1PAL_RAIN[0] = X1_B
X1PAL_RAIN[5] = X1_K
# タイトル: 草を暗くした背景 (色 0 = 暗い草, 色 5 = 少し明るい緑)
X1PAL_TITLE = list(X1PAL)
X1PAL_TITLE[0] = X1_K
X1PAL_TITLE[5] = X1_G

# =====================================================================
# 犬 (16x8)
# =====================================================================
# 横向きは右を向いた絵。左向きは左右反転して使う。
# 耳 (行 0-1) だけ犬種で差し替え、体 (行 2-7) は共通。

DOG_BODY = {
    ('side', 0): [
        '.KBBKKKKKKKBWKK.',
        '.KBBBBBBBBBBWWWK',
        '..KBBBBBBBWWBKK.',
        '..KBBKKKBBKBBK..',
        '..KK..K..KK.K...',
        '..K...KK..K.KK..',
    ],
    ('side', 1): [
        '.KBBKKKKKKKBWKK.',
        '.KBBBBBBBBBBWWWK',
        '..KBBBBBBBWWBKK.',
        '..KBBKKKBBKBBK..',
        '.KK...KK.K.KK...',
        'KK.....K..KK.K..',
    ],
    ('front', 0): [
        '..KKBBBBBBBBKK..',
        '..KBWKBBBBKWBK..',
        '..KBBBWWWWBBBK..',
        '...KBWKKKKWBK...',
        '...KBBBBBBBBK...',
        '...KK.K..K.KK...',
    ],
    ('front', 1): [
        '..KKBBBBBBBBKK..',
        '..KBWKBBBBKWBK..',
        '..KBBBWWWWBBBK..',
        '...KBWKKKKWBK...',
        '...KBBBBBBBBK...',
        '..KK..K..K..KK..',
    ],
    ('back', 0): [
        '..KKBBBBBBBBKK..',
        '..KBBBBBBBBBBK..',
        '..KBBKWWWWKBBK..',
        '...KBKWBBWKBK...',
        '...KBBKWWKBBK...',
        '...KK.K..K.KK...',
    ],
    ('back', 1): [
        '..KKBBBBBBBBKK..',
        '..KBBBBBBBBBBK..',
        '..KBBKWWWWKBBK..',
        '...KBKWBBWKBK...',
        '...KBBKWWKBBK...',
        '..KK..K..K..KK..',
    ],
}

# おしっこのポーズ: 後ろ足を上げる。横向きは尻を手前に、しずくを飛ばす
DOG_PEE = {
    'side': [
        '.KBBKKKKKKKBWKK.',
        '.KBBBBBBBBBBWWWK',
        '..KBBBBBBBWWBKK.',
        '..KBBKKKBBKBBK..',
        'KKKK..K..KK.K..W',
        '.K....KK..K.KK.W',
    ],
    'front': [
        '..KKBBBBBBBBKK..',
        '..KBWKBBBBKWBK..',
        '..KBBBWWWWBBBK..',
        '...KBWKKKKWBK...',
        '.KKKBBBBBBBBK...',
        '.K..KK.K..K.KK..',
    ],
    'back': [
        '..KKBBBBBBBBKK..',
        '..KBBBBBBBBBBK..',
        '..KBBKWWWWKBBK..',
        '...KBKWBBWKBK...',
        '.KKKBBKWWKBBK..W',
        '.K..KK.K..K.KK.W',
    ],
}

# 耳 (行 0-1)。'pointy' 立ち耳 / 'big' 大きい耳 / 'floppy' たれ耳
DOG_EARS = {
    ('pointy', 'side'): [
        '...........KKK..',
        '..KK.......KWWK.',
    ],
    ('big', 'side'): [
        '..........KK.KK.',
        '..KK......KWWWK.',
    ],
    ('floppy', 'side'): [
        '................',
        '..KK.....KKKKKK.',
    ],
    ('pointy', 'front'): [
        '....K......K....',
        '...KKK....KKK...',
    ],
    ('big', 'front'): [
        '...KK......KK...',
        '..KKKK....KKKK..',
    ],
    ('floppy', 'front'): [
        '................',
        '..KKKKKKKKKKKK..',
    ],
    ('pointy', 'back'): [
        '....K......K....',
        '...KKK....KKK...',
    ],
    ('big', 'back'): [
        '...KK......KK...',
        '..KKKK....KKKK..',
    ],
    ('floppy', 'back'): [
        '................',
        '..KKKKKKKKKKKK..',
    ],
}

VIEWS = ('side', 'front', 'back')
EARS = ('pointy', 'big', 'floppy')


def dog_sprite(ear, view, frame):
    rows = list(DOG_EARS[(ear, view)]) + list(DOG_BODY[(view, frame)])
    assert len(rows) == 8, (ear, view, frame, len(rows))
    return rows


def dog_pee(ear, view):
    rows = list(DOG_EARS[(ear, view)]) + list(DOG_PEE[view])
    assert len(rows) == 8
    return rows


def mirror(rows):
    return [r[::-1] for r in rows]


# =====================================================================
# 電柱・印・アイテム・その他 (16x8)
# =====================================================================

SPRITES = {}

# 電柱: 腕木つきの木の電柱。2:1 のドットなので縦に細長く見える
SPRITES['pole'] = [
    '.....KWWK.......',
    '..KKKKWWKKKK....',
    '..KWWKWWKWWK....',
    '.....KWWK.......',
    '.....KWWK.......',
    '.....KWWK.......',
    '.....KWWK.......',
    '....KKWWKK......',
]

# おしっこ済みの印 (持ち主の色)。電柱の根元に広がる
SPRITES['peemark'] = [
    '................',
    '................',
    '................',
    '................',
    '...KBBBBBBK.....',
    '..KBBBBBBBBK....',
    '...KBBBBBBK.....',
    '................',
]

# なわばりに取り込まれた電柱の色帯
SPRITES['poleband'] = [
    '................',
    '................',
    '................',
    '...KKKKKKKK.....',
    '...KBBBBBBK.....',
    '...KBBBBBBK.....',
    '...KKKKKKKK.....',
    '................',
]

# 柴犬が印をつけた電柱を囲む枠
SPRITES['selframe'] = [
    'WWW..........WWW',
    'W..............W',
    '................',
    '................',
    '................',
    '................',
    'W..............W',
    'WWW..........WWW',
]

SPRITES['blank'] = ['................'] * 8

SPRITES['bone'] = [
    '................',
    '..KK........KK..',
    '.KWWK......KWWK.',
    '.KWWWKKKKKKWWWK.',
    '.KWWWKKKKKKWWWK.',
    '.KWWK......KWWK.',
    '..KK........KK..',
    '................',
]

SPRITES['scroll'] = [
    '................',
    '.KK..........KK.',
    '.KWKKKKKKKKKKWK.',
    '.KWKBBBKKBBBKWK.',
    '.KWKBBKKKKBBKWK.',
    '.KWKKKKKKKKKKWK.',
    '.KK..........KK.',
    '................',
]

# 眠っている犬の上に出す zZ と、起きている犬の光る目。
# 夜のボーナス面でしか使わない。暗がり (テキスト面) の中でも見えるよう、
# このマスはマスクを抜いてあるので、まわりを輪郭の暗い色 (= マスクと同じ色)
# で塗りつぶした不透明な絵にしてある。
SPRITES['zzz'] = [
    'KKWWWWKKKKWWKKKK',
    'KKKKKWKKKKWKKKKK',
    'KKKKWKKKKWKKKKKK',
    'KKWWWWKKKWWKKKKK',
    'KKKKKKKKKKKKKKKK',
    'KKKKKKKKKKKKKKKK',
    'KKKKKKKKKKKKKKKK',
    'KKKKKKKKKKKKKKKK',
]

SPRITES['awake'] = [
    'KKKYYKKKKKKYYKKK',
    'KKKKKKKKKKKKKKKK',
    'KKKKKKKKKKKKKKKK',
    'KKKKKKKKKKKKKKKK',
    'KKKKKKKKKKKKKKKK',
    'KKKKKKKKKKKKKKKK',
    'KKKKKKKKKKKKKKKK',
    'KKKKKKKKKKKKKKKK',
]

# 残機表示の小さい顔。元の版の正面の頭 (16x10) から 8 行を取ったもの。
# 赤柴・白柴は 体の色 + 白い口元 (裏白)。
LIFE_SRC = [
    '.OEEO......OEEO.',
    '.OEPEOOOOOOEPEO.',
    'OFFYYFFZZFFYYFFO',
    'OFFHKFFZZFFHKFFO',
    'OFCKKCCCCCCKKCFO',
    'OCCCCCCNNCCCCCCO',
    '.OCCCCCMMCCCCCO.',
    '..OOCCCCCCCCOO..',
]
_LIFE_MAP = {'.': '.', 'O': 'K', 'E': 'B', 'P': 'W', 'F': 'B', 'Y': 'B', 'Z': 'B',
             'H': 'W', 'K': 'K', 'C': 'W', 'N': 'K', 'M': 'K'}
SPRITES['life'] = [''.join(_LIFE_MAP[c] for c in r) for r in LIFE_SRC]
# 黒柴: 体も輪郭も HUD の紺と同じ色になって消えてしまうので、
# 輪郭を「体の色」(水色で描く) にして、体は黒、まゆは黄にする
_LIFEK_MAP = {'.': '.', 'O': 'B', 'E': 'K', 'P': 'W', 'F': 'K', 'Y': 'Y', 'Z': 'K',
              'H': 'W', 'K': 'K', 'C': 'W', 'N': 'K', 'M': 'K'}
SPRITES['lifek'] = [''.join(_LIFEK_MAP[c] for c in r) for r in LIFE_SRC]

# 雨のしずく
SPRITES['rain'] = [
    '..W....W....W...',
    '.W....W....W....',
    '................',
    '....W....W....W.',
    '...W....W....W..',
    '................',
    '.W....W....W....',
    'W....W....W.....',
]

# =====================================================================
# 車 (32x8 を 16x8 の 2 枚に分ける)。右向きの絵を左右反転して左向きにする
# =====================================================================

# 車は上から見た図。原作と同じく左向きに描いて、右向きは左右反転で作る。
# K = 輪郭/影 (アスファルトと同じ暗い色) / B = ボディ / w = 窓 (暗いガラス)
# H = ヘッドライト (白) / R = テールランプ (赤) / '.' = アスファルト
CAR32 = [
    '.......' + 'K' * 18 + '.......',
    '....' + 'KKK' + 'B' * 18 + 'KKK' + '....',
    '..' + 'KKK' + 'BBB' + 'wwww' + 'BB' + 'wwww' + 'B' * 10 + 'KK' + '..',
    '.' + 'K' + 'HH' + 'BBBB' + 'wwww' + 'BB' + 'wwww' + 'B' * 10 + 'RR' + 'K' + '.',
    '.' + 'K' + 'HH' + 'B' * 24 + 'RR' + 'K' + '.',
    '..' + 'KK' + 'B' * 24 + 'KK' + '..',
    '....' + 'KKKK' + 'HH' + 'K' * 11 + 'HH' + 'KKKKK' + '....',
    '.......' + 'KK' + '.' * 11 + 'KK' + '.' * 10,
]
for _r in CAR32:
    assert len(_r) == 32, (len(_r), _r)

# 車体の色 (data.asm の CARCOLS と同じ順番)
CARBODY = [2, 4, 6, 7]          # 赤 / 青 / 黄 / 白

# ボス犬 (セントバーナード) は 32x16 を 16x8 の 4 枚に分ける
BOSS32 = [
    '..............KKKK..KKKK........',
    '.....KKK.....KKWWKKKKWWKK.......',
    '....KBBBKKKKKKBBBBBBBBBBKK......',
    '...KBBBBBBBBBBBWBBBBWBBBBK......',
    '...KBBBBBBBBBBBBBBBBBBBBKK......',
    '..KBBBBBBBBBBBBBBKKKKKKK........',
    '..KBBBBBBBBBBBBBBK..............',
    '..KBBBBBBBBBBBBBBK..............',
    '..KBBWWWWBBBBWWBBK..............',
    '..KBBWWWWBBBBBBBBK..............',
    '..KBBBBBBBBBBBBBBK..............',
    '...KKBBKKKKKKBBKK...............',
    '....KBBK....KBBK................',
    '....KBBK....KBBK................',
    '...KKKKKK..KKKKKK...............',
    '................................',
]

# タイトル用の大きい柴犬 (48x24)。元の版は正面の絵 (頭 10 行 + 胴 6 行、
# SpriteData.cs の FrontHeadPointy + FrontBodyStand) を 3 倍にして描いている。
# 640x200 では横 3 倍・縦 1.5 倍にすると同じ形になる。
#   O 輪郭  E 耳  P 耳の内側  F 頭  Y まゆ  Z 額  K 目  H 目の光  C ほほ・口元
#   N 鼻  M 舌  B 胴  R 胸  D 胴のぶち  L 足先
BIG_SRC = [
    '..OO........OO..',
    '.OEEO......OEEO.',
    '.OEPEOOOOOOEPEO.',
    '.OEFFFFZZFFFFEO.',
    'OFFYYFFZZFFYYFFO',
    'OFFHKFFZZFFHKFFO',
    'OFCKKCCCCCCKKCFO',
    'OCCCCCCNNCCCCCCO',
    '.OCCCCCMMCCCCCO.',
    '..OOCCCCCCCCOO..',
    '...OBRRRRRRBO...',
    '...OBBRRRRBBO...',
    '...OBDRRRRBBO...',
    '...OBLOBBOLBO...',
    '...OLLO..OLLO...',
    '...OOO....OOO...',
]
BIG_ROWREP = [2, 1, 2, 1, 2, 2, 1, 2, 1, 1, 2, 1, 2, 1, 2, 1]     # 合計 24 行
assert sum(BIG_ROWREP) == 24


def big_layer(mapping):
    rows = []
    for r, n in zip(BIG_SRC, BIG_ROWREP):
        line = ''.join(mapping.get(c, '.') * 3 for c in r)
        rows += [line] * n
    return rows


# 下地 (3 匹共通): 体の色 + 白 (ほほ・胸・足先) + 黒 (輪郭・目・鼻・口)
BIGSHIBA = big_layer({'O': 'K', 'E': 'B', 'P': 'W', 'F': 'B', 'Y': 'B', 'Z': 'B',
                      'K': 'K', 'H': 'W', 'C': 'W', 'N': 'K', 'M': 'K',
                      'B': 'B', 'R': 'W', 'D': 'B', 'L': 'W'})
# 重ねる色: 舌 (赤) / 黒柴のまゆと足先 (橙)
BIG_TONGUE = big_layer({'M': 'B'})
BIG_TAN = big_layer({'Y': 'B', 'L': 'B'})


def big_pieces(rows):
    """48x24 を 16x8 の 9 枚に。何も描かない枚は None。"""
    out = []
    for ry in range(3):
        for rx in range(3):
            piece = [rows[ry * 8 + k][rx * 16:(rx + 1) * 16] for k in range(8)]
            out.append(piece if any(c != '.' for r in piece for c in r) else None)
    return out


# =====================================================================
# 道路のマス (16x8)。'A' アスファルト / 'W' 白線 / '.' 草のまま
# =====================================================================
ROAD = {
    # 上の車線 (左へ行く): 上端が路肩、下端に破線
    'up_a': [
        'AWAWAWAWAWAWAWAW',
        'WWWWWWWWWWWWWWWW',
        'AAAAAAAAAAAAAAAA',
        'AAAAAAAAAAAAAAAA',
        'AAAAAAAAAAAAAAAA',
        'AAAAAAAAAAAAAAAA',
        'AAAAAAAAAAAAAAAA',
        'AAAAWWWWWWWWAAAA',
    ],
    'up_b': [
        'AWAWAWAWAWAWAWAW',
        'WWWWWWWWWWWWWWWW',
        'AAAAAAAAAAAAAAAA',
        'AAAAAAAAAAAAAAAA',
        'AAAAAAAAAAAAAAAA',
        'AAAAAAAAAAAAAAAA',
        'AAAAAAAAAAAAAAAA',
        'AAAAAAAAAAAAAAAA',
    ],
    # 下の車線 (右へ行く): 下端が路肩
    'dn_a': [
        'AAAAAAAAAAAAAAAA',
        'AAAAAAAAAAAAAAAA',
        'AAAAAAAAAAAAAAAA',
        'AAAAAAAAAAAAAAAA',
        'AAAAAAAAAAAAAAAA',
        'AAAAAAAAAAAAAAAA',
        'WWWWWWWWWWWWWWWW',
        'AWAWAWAWAWAWAWAW',
    ],
}
ROAD['dn_b'] = ROAD['dn_a']

# =====================================================================
# 地面 (草) の模様。色 5 (濃い草) の点をまばらに置く
# =====================================================================
# (偶数行のマスク, 奇数行のマスク) を 4 種類
GRASS_MASKS = [
    (0b00010000, 0b00000000),
    (0b00000010, 0b01000000),
    (0b00000000, 0b00001000),
    (0b00100000, 0b00000001),
]

# =====================================================================
# なわばりの塗り (単色 or 市松)
# =====================================================================
TERR_STYLES = [
    (C_ORANGE, C_ORANGE),   # 0 柴犬:     橙
    (C_YELLOW, C_YELLOW),   # 1 コーギー: 黄
    (C_RED, C_WHITE),       # 2 チワワ:   赤+白 = ピンク
    (C_BLUE, C_RED),        # 3 シェルティー: 青+赤 = 紫
    (C_BLUE, C_BLUE),       # 4 ハスキー: 青
    (C_RED, C_DARK),        # 5 パグ:     赤+黒 = 暗い赤茶
    (C_WHITE, C_DARK),      # 6 ダルメシアン: 白+黒 = 灰
    (C_RED, C_RED),         # 7 プードル: 赤
    (C_BLUE, C_WHITE),      # 8 ビーグル: 青+白 = 水色
    (C_RED, C_BLUE),        # 9 ボス:     赤+青
    (C_GRASS, C_GRASS),     # 10 草 (消去用)
]

# =====================================================================
# フォント (8x8)
# =====================================================================

FONT = {}


def _f(ch, *rows):
    assert len(rows) == 8, (ch, len(rows))
    for r in rows:
        assert len(r) == 8, (ch, r)
    FONT[ch] = list(rows)


_f(' ', '........', '........', '........', '........',
        '........', '........', '........', '........')
_f('!', '...##...', '...##...', '...##...', '...##...',
        '...##...', '........', '...##...', '........')
_f('"', '..##.##.', '..##.##.', '........', '........',
        '........', '........', '........', '........')
_f("'", '...##...', '...##...', '...#....', '........',
        '........', '........', '........', '........')
_f('(', '....##..', '...##...', '..##....', '..##....',
        '..##....', '...##...', '....##..', '........')
_f(')', '..##....', '...##...', '....##..', '....##..',
        '....##..', '...##...', '..##....', '........')
_f('*', '........', '..#..#..', '...##...', '.######.',
        '...##...', '..#..#..', '........', '........')
_f('+', '........', '...##...', '...##...', '.######.',
        '...##...', '...##...', '........', '........')
_f(',', '........', '........', '........', '........',
        '........', '...##...', '...##...', '..##....')
_f('-', '........', '........', '........', '.######.',
        '........', '........', '........', '........')
_f('.', '........', '........', '........', '........',
        '........', '...##...', '...##...', '........')
_f('/', '......##', '.....##.', '....##..', '...##...',
        '..##....', '.##.....', '##......', '........')
_f('0', '..####..', '.##..##.', '.##.###.', '.######.',
        '.###.##.', '.##..##.', '..####..', '........')
_f('1', '...##...', '..###...', '...##...', '...##...',
        '...##...', '...##...', '..####..', '........')
_f('2', '..####..', '.##..##.', '.....##.', '....##..',
        '..##....', '.##.....', '.######.', '........')
_f('3', '.#####..', '.....##.', '....##..', '...###..',
        '.....##.', '.##..##.', '..####..', '........')
_f('4', '....###.', '...####.', '..##.##.', '.##..##.',
        '.######.', '.....##.', '.....##.', '........')
_f('5', '.######.', '.##.....', '.#####..', '.....##.',
        '.....##.', '.##..##.', '..####..', '........')
_f('6', '...###..', '..##....', '.##.....', '.#####..',
        '.##..##.', '.##..##.', '..####..', '........')
_f('7', '.######.', '.##..##.', '.....##.', '....##..',
        '...##...', '...##...', '...##...', '........')
_f('8', '..####..', '.##..##.', '.##..##.', '..####..',
        '.##..##.', '.##..##.', '..####..', '........')
_f('9', '..####..', '.##..##.', '.##..##.', '..#####.',
        '.....##.', '....##..', '..###...', '........')
_f(':', '........', '...##...', '...##...', '........',
        '...##...', '...##...', '........', '........')
_f(';', '........', '...##...', '...##...', '........',
        '...##...', '...##...', '..##....', '........')
_f('<', '.....##.', '....##..', '...##...', '..##....',
        '...##...', '....##..', '.....##.', '........')
_f('=', '........', '........', '.######.', '........',
        '.######.', '........', '........', '........')
_f('>', '.##.....', '..##....', '...##...', '....##..',
        '...##...', '..##....', '.##.....', '........')
_f('?', '..####..', '.##..##.', '.....##.', '....##..',
        '...##...', '........', '...##...', '........')
_f('@', '..####..', '.##..##.', '.##.###.', '.##.###.',
        '.##.##..', '.##.....', '..####..', '........')
_f('A', '...##...', '..####..', '.##..##.', '.##..##.',
        '.######.', '.##..##.', '.##..##.', '........')
_f('B', '.#####..', '.##..##.', '.##..##.', '.#####..',
        '.##..##.', '.##..##.', '.#####..', '........')
_f('C', '..####..', '.##..##.', '.##.....', '.##.....',
        '.##.....', '.##..##.', '..####..', '........')
_f('D', '.#####..', '.##..##.', '.##..##.', '.##..##.',
        '.##..##.', '.##..##.', '.#####..', '........')
_f('E', '.######.', '.##.....', '.##.....', '.#####..',
        '.##.....', '.##.....', '.######.', '........')
_f('F', '.######.', '.##.....', '.##.....', '.#####..',
        '.##.....', '.##.....', '.##.....', '........')
_f('G', '..####..', '.##..##.', '.##.....', '.##.###.',
        '.##..##.', '.##..##.', '..####..', '........')
_f('H', '.##..##.', '.##..##.', '.##..##.', '.######.',
        '.##..##.', '.##..##.', '.##..##.', '........')
_f('I', '..####..', '...##...', '...##...', '...##...',
        '...##...', '...##...', '..####..', '........')
_f('J', '...####.', '.....##.', '.....##.', '.....##.',
        '.....##.', '.##..##.', '..####..', '........')
_f('K', '.##..##.', '.##..##.', '.##.##..', '.####...',
        '.##.##..', '.##..##.', '.##..##.', '........')
_f('L', '.##.....', '.##.....', '.##.....', '.##.....',
        '.##.....', '.##.....', '.######.', '........')
_f('M', '.##..##.', '.######.', '.######.', '.##..##.',
        '.##..##.', '.##..##.', '.##..##.', '........')
_f('N', '.##..##.', '.###.##.', '.######.', '.######.',
        '.##.###.', '.##..##.', '.##..##.', '........')
_f('O', '..####..', '.##..##.', '.##..##.', '.##..##.',
        '.##..##.', '.##..##.', '..####..', '........')
_f('P', '.#####..', '.##..##.', '.##..##.', '.#####..',
        '.##.....', '.##.....', '.##.....', '........')
_f('Q', '..####..', '.##..##.', '.##..##.', '.##..##.',
        '.##.###.', '.##..##.', '..#####.', '........')
_f('R', '.#####..', '.##..##.', '.##..##.', '.#####..',
        '.##.##..', '.##..##.', '.##..##.', '........')
_f('S', '..####..', '.##..##.', '.##.....', '..####..',
        '.....##.', '.##..##.', '..####..', '........')
_f('T', '.######.', '...##...', '...##...', '...##...',
        '...##...', '...##...', '...##...', '........')
_f('U', '.##..##.', '.##..##.', '.##..##.', '.##..##.',
        '.##..##.', '.##..##.', '..####..', '........')
_f('V', '.##..##.', '.##..##.', '.##..##.', '.##..##.',
        '.##..##.', '..####..', '...##...', '........')
_f('W', '.##..##.', '.##..##.', '.##..##.', '.##..##.',
        '.######.', '.######.', '.##..##.', '........')
_f('X', '.##..##.', '.##..##.', '..####..', '...##...',
        '..####..', '.##..##.', '.##..##.', '........')
_f('Y', '.##..##.', '.##..##.', '.##..##.', '..####..',
        '...##...', '...##...', '...##...', '........')
_f('Z', '.######.', '.....##.', '....##..', '...##...',
        '..##....', '.##.....', '.######.', '........')
_f('[', '..####..', '..##....', '..##....', '..##....',
        '..##....', '..##....', '..####..', '........')
_f(']', '..####..', '....##..', '....##..', '....##..',
        '....##..', '....##..', '..####..', '........')
_f('^', '...##...', '..####..', '.##..##.', '........',
        '........', '........', '........', '........')
_f('_', '........', '........', '........', '........',
        '........', '........', '........', '########')
_f('#', '..##.##.', '..##.##.', '.######.', '..##.##.',
        '.######.', '..##.##.', '..##.##.', '........')
_f('$', '...##...', '..#####.', '.##.....', '..####..',
        '.....##.', '.#####..', '...##...', '........')
_f('%', '.##...##', '.##..##.', '....##..', '...##...',
        '..##....', '.##..##.', '##...##.', '........')
_f('&', '..###...', '.##.##..', '..###...', '.###.##.',
        '.##.###.', '.##..##.', '..####.#', '........')


# ---- 小文字 (大文字と同じ 2 ドット幅の線。g j p q y は 8 行目まで下がる) ----
_f('\\', '.##.....', '..##....', '...##...', '....##..',
         '.....##.', '......##', '........', '........')
_f('`', '..##....', '...##...', '........', '........',
        '........', '........', '........', '........')
_f('a', '........', '........', '..####..', '.....##.',
        '..#####.', '.##..##.', '..#####.', '........')
_f('b', '.##.....', '.##.....', '.#####..', '.##..##.',
        '.##..##.', '.##..##.', '.#####..', '........')
_f('c', '........', '........', '..####..', '.##.....',
        '.##.....', '.##.....', '..####..', '........')
_f('d', '.....##.', '.....##.', '..#####.', '.##..##.',
        '.##..##.', '.##..##.', '..#####.', '........')
_f('e', '........', '........', '..####..', '.##..##.',
        '.######.', '.##.....', '..####..', '........')
_f('f', '...###..', '..##....', '.#####..', '..##....',
        '..##....', '..##....', '..##....', '........')
_f('g', '........', '........', '..#####.', '.##..##.',
        '.##..##.', '..#####.', '.....##.', '..####..')
_f('h', '.##.....', '.##.....', '.#####..', '.##..##.',
        '.##..##.', '.##..##.', '.##..##.', '........')
_f('i', '...##...', '........', '..###...', '...##...',
        '...##...', '...##...', '..####..', '........')
_f('j', '.....##.', '........', '....###.', '.....##.',
        '.....##.', '.....##.', '.##..##.', '..####..')
_f('k', '.##.....', '.##.....', '.##..##.', '.##.##..',
        '.####...', '.##.##..', '.##..##.', '........')
_f('l', '..###...', '...##...', '...##...', '...##...',
        '...##...', '...##...', '..####..', '........')
_f('m', '........', '........', '.##..##.', '.######.',
        '.######.', '.##..##.', '.##..##.', '........')
_f('n', '........', '........', '.#####..', '.##..##.',
        '.##..##.', '.##..##.', '.##..##.', '........')
_f('o', '........', '........', '..####..', '.##..##.',
        '.##..##.', '.##..##.', '..####..', '........')
_f('p', '........', '........', '.#####..', '.##..##.',
        '.##..##.', '.#####..', '.##.....', '.##.....')
_f('q', '........', '........', '..#####.', '.##..##.',
        '.##..##.', '..#####.', '.....##.', '.....##.')
_f('r', '........', '........', '.##.##..', '.###.##.',
        '.##.....', '.##.....', '.##.....', '........')
_f('s', '........', '........', '..#####.', '.##.....',
        '..####..', '.....##.', '.#####..', '........')
_f('t', '..##....', '..##....', '.#####..', '..##....',
        '..##....', '..##....', '...###..', '........')
_f('u', '........', '........', '.##..##.', '.##..##.',
        '.##..##.', '.##..##.', '..#####.', '........')
_f('v', '........', '........', '.##..##.', '.##..##.',
        '.##..##.', '..####..', '...##...', '........')
_f('w', '........', '........', '.##..##.', '.##..##.',
        '.######.', '.######.', '.##..##.', '........')
_f('x', '........', '........', '.##..##.', '..####..',
        '...##...', '..####..', '.##..##.', '........')
_f('y', '........', '........', '.##..##.', '.##..##.',
        '.##..##.', '..#####.', '.....##.', '..####..')
_f('z', '........', '........', '.######.', '....##..',
        '...##...', '..##....', '.######.', '........')
_f('{', '....###.', '...##...', '...##...', '.###....',
        '...##...', '...##...', '....###.', '........')
_f('|', '...##...', '...##...', '...##...', '...##...',
        '...##...', '...##...', '...##...', '........')
_f('}', '.###....', '...##...', '...##...', '....###.',
        '...##...', '...##...', '.###....', '........')
_f('~', '........', '........', '..###.##', '.##.###.',
        '........', '........', '........', '........')
# 0x7F は (C) マーク。元の版がドットで描いているのと同じ形
_f('\x7f', '..####..', '.#....#.', '#..##..#', '#.#....#',
           '#.#....#', '#..##..#', '.#....#.', '..####..')

FONT_FIRST = 32
FONT_COUNT = 96             # 32..127 (127 = (C) マーク)


# =====================================================================
# 変換
# =====================================================================

# =====================================================================
# タイトル画面
# =====================================================================

# 肉球 (元の版の Paw 16x16 の奇数行を取って 16x8 に)
PAW16 = [
    '................',
    '....WW....WW....',
    '...WWWW..WWWW...',
    '...WWWW..WWWW...',
    '....WW....WW....',
    '.WW..........WW.',
    'WWWW...WW...WWWW',
    'WWWW.WWWWWW.WWWW',
    '.WW.WWWWWWWW.WW.',
    '...WWWWWWWWWW...',
    '..WWWWWWWWWWWW..',
    '..WWWWWWWWWWWW..',
    '...WWWW..WWWW...',
    '....WW....WW....',
    '................',
    '................',
]
# 色は DRAWSPR の「体の色」で付けるので B にしておく
PAW = [PAW16[r].replace('W', 'B') for r in range(1, 16, 2)] + ['................']
PAW = PAW[:8]

# 大きなタイトル文字。元の版は 8x8 フォントを 5 倍 (40x40) にしている。
# 640x200 では横 5 倍・縦 2.5 倍 (3,2,3,2...) にすると同じ見た目になる。
LOGO_TEXT = 'SHIBA JINTORI'
LOGO_SX = 5
LOGO_ROWS = [3, 2, 3, 2, 3, 2, 3]         # 7 行 (8 行目は大文字では空) = 18 行
LOGO_SHX, LOGO_SHY = 3, 2                 # 影のずれ (元の版は +3,+3 ドット)
LOGO_LEFT = (640 - len(LOGO_TEXT) * 8 * LOGO_SX) // 2      # 文字の左端 (ドット)
LOGO_X = LOGO_LEFT // 8                   # 絵の左端 (バイト)
LOGO_W = (LOGO_LEFT % 8 + len(LOGO_TEXT) * 8 * LOGO_SX + LOGO_SHX + 7) // 8
LOGO_H = sum(LOGO_ROWS) + LOGO_SHY


def logo_layer(dx, dy):
    """1 ビットの絵 (LOGO_W バイト x LOGO_H 行)。dx, dy だけずらして描く。"""
    W = LOGO_W * 8
    canvas = [[0] * W for _ in range(LOGO_H)]
    ox = LOGO_LEFT % 8 + dx
    for k, ch in enumerate(LOGO_TEXT):
        glyph = FONT[ch]
        y = dy
        for gy, h in enumerate(LOGO_ROWS):
            for gx in range(8):
                if glyph[gy][gx] != '.':
                    for yy in range(y, y + h):
                        for xx in range(LOGO_SX):
                            canvas[yy][ox + (k * 8 + gx) * LOGO_SX + xx] = 1
            y += h
    out = bytearray()
    for row in canvas:
        for b in range(LOGO_W):
            v = 0
            for i in range(8):
                if row[b * 8 + i]:
                    v |= 0x80 >> i
            out.append(v)
    return bytes(out)


def bits(row, chars):
    hi = lo = 0
    for i, c in enumerate(row[:8]):
        if c in chars:
            hi |= 0x80 >> i
    for i, c in enumerate(row[8:16]):
        if c in chars:
            lo |= 0x80 >> i
    return hi, lo


def sprite_bytes(rows):
    """16x8 の絵を 48 バイトにする (FM-7 版)。

    1 バイト列 (8 ドット) あたり 3 バイト:
        +0 マスク        (絵があるところ)
        +1 プレーン0下地 (輪郭 | 白)
        +2 プレーン1,2下地 (白 | 黄)
    体のビットは マスク and not (+1 or +2) で求まる (輪郭・白・黄・体は重ならない)
    ので持たない。描くときにサブ CPU が作る。
    """
    out = bytearray()
    for r in rows:
        assert len(r) == 16, (len(r), r)
        mh, ml = bits(r, 'KBWY')
        bh, bl = bits(r, 'B')
        wh, wl = bits(r, 'W')
        yh, yl = bits(r, 'Y')
        kh = mh & ~(bh | wh | yh) & 0xFF    # 輪郭 = マスク - 体 - 白 - 黄
        kl = ml & ~(bl | wl | yl) & 0xFF
        assert mh & ~((kh | wh) | (wh | yh)) & 0xFF == bh
        assert ml & ~((kl | wl) | (wl | yl)) & 0xFF == bl
        out += bytes((mh, kh | wh, wh | yh))   # 黄 (6) = プレーン 1,2 だけ
        out += bytes((ml, kl | wl, wl | yl))
    assert len(out) == 48
    return bytes(out)


def opaque_bytes(rows, pal):
    """透明なしの絵。プレーンごとに (行 x バイト列) を並べる。

    マスクも合成もいらないので、描くときは LDI で流し込むだけになる。
    """
    w = len(rows[0]) // 8
    out = bytearray()
    for plane in range(3):
        for r in rows:
            assert len(r) == w * 8, (len(r), r)
            for c in range(w):
                v = 0
                for i, ch in enumerate(r[c * 8:(c + 1) * 8]):
                    if (pal[ch] >> plane) & 1:
                        v |= 0x80 >> i
                out.append(v)
    return bytes(out)


ROADPAL = {'A': 1, 'W': 7, '.': 0}


def road_bytes(rows):
    """道路のマス: 透明なしなので不透明形式で持つ。"""
    return opaque_bytes(rows, ROADPAL)


def style_bytes(a, b):
    """色 a と b の市松 (a == b なら単色) を 6 バイトにする。"""
    even, odd = [], []
    for p in range(3):
        ba = (a >> p) & 1
        bb = (b >> p) & 1
        even.append((0xAA if ba else 0) | (0x55 if bb else 0))
        odd.append((0x55 if ba else 0) | (0xAA if bb else 0))
    return bytes(even) + bytes(odd)


def terr_style_bytes():
    out = bytearray()
    for (a, b) in TERR_STYLES:
        out += style_bytes(a, b)
    return bytes(out)


def grass_style_bytes():
    """草: 色 0 のところに色 5 (= プレーン 0 と 2) の点を置く。"""
    out = bytearray()
    for (em, om) in GRASS_MASKS:
        out += bytes((em, 0, em))       # 偶数行 p0,p1,p2
        out += bytes((om, 0, om))       # 奇数行
    return bytes(out)


def rowaddr_bytes():
    """マス行 y (0..24) の左上の VRAM アドレス (X1 の青のプレーン)。"""
    out = bytearray()
    for y in range(25):
        a = 0x4000 + y * 80
        out += bytes((a & 0xFF, (a >> 8) & 0xFF))
    return bytes(out)


def rowofs_bytes():
    """ドット行 y (0..207) の左端の VRAM アドレス (X1 の青のプレーン)。
    (y & 7) * 800h + (y >> 3) * 80。スプライトが下にはみ出すぶんも少し持つ。"""
    out = bytearray()
    for y in range(208):
        a = 0x4000 + (y & 7) * 0x800 + (y >> 3) * 80
        out += bytes((a & 0xFF, (a >> 8) & 0xFF))
    return bytes(out)


def palette_bytes(pal=None):
    """X1 のパレット 3 バイト (1000h 青, 1100h 赤, 1200h 緑)。bit n = 色 n。"""
    pal = X1PAL if pal is None else pal
    out = bytearray(3)
    for n, c in enumerate(pal):
        for k in range(3):
            if (c >> k) & 1:
                out[k] |= 1 << n
    return bytes(out)


def font_bytes():
    out = bytearray()
    for i in range(FONT_COUNT):
        ch = chr(FONT_FIRST + i)
        rows = FONT.get(ch, ['........'] * 8)
        for r in rows:
            v = 0
            for j, c in enumerate(r):
                if c != '.':
                    v |= 0x80 >> j
            out.append(v)
    return bytes(out)


def split32(rows32):
    return [r[:16] for r in rows32], [r[16:] for r in rows32]


def collect():
    items = []

    # 犬: 耳 3 種 x 向き 4 (下/左/右/上) x コマ 2
    for ear in EARS:
        for frame in (0, 1):
            side = dog_sprite(ear, 'side', frame)
            items.append(('SPR_DOG_%s_D%d' % (ear.upper(), frame),
                          sprite_bytes(dog_sprite(ear, 'front', frame))))
            items.append(('SPR_DOG_%s_L%d' % (ear.upper(), frame),
                          sprite_bytes(mirror(side))))
            items.append(('SPR_DOG_%s_R%d' % (ear.upper(), frame),
                          sprite_bytes(side)))
            items.append(('SPR_DOG_%s_U%d' % (ear.upper(), frame),
                          sprite_bytes(dog_sprite(ear, 'back', frame))))
        # おしっこのポーズ
        pside = dog_pee(ear, 'side')
        items.append(('SPR_PEE_%s_D' % ear.upper(),
                      sprite_bytes(dog_pee(ear, 'front'))))
        items.append(('SPR_PEE_%s_L' % ear.upper(), sprite_bytes(mirror(pside))))
        items.append(('SPR_PEE_%s_R' % ear.upper(), sprite_bytes(pside)))
        items.append(('SPR_PEE_%s_U' % ear.upper(),
                      sprite_bytes(dog_pee(ear, 'back'))))

    items.append(('SPR_PAW', sprite_bytes(PAW)))
    items.append(('LOGO_SH', logo_layer(LOGO_SHX, LOGO_SHY)))
    items.append(('LOGO_FG', logo_layer(0, 0)))

    for name in ('pole', 'peemark', 'poleband', 'selframe', 'blank',
                 'bone', 'scroll', 'zzz', 'awake', 'rain', 'life', 'lifek'):
        items.append(('SPR_' + name.upper(), sprite_bytes(SPRITES[name])))

    # 車: 色ごとに不透明な 32x8 を 2 向きぶん作る
    for i, body in enumerate(CARBODY):
        pal = {'.': 1, 'K': 1, 'B': body, 'w': 1, 'H': 7, 'R': 2}
        items.append(('OPQ_CAR_L%d' % i, opaque_bytes(CAR32, pal)))
        items.append(('OPQ_CAR_R%d' % i, opaque_bytes(mirror(CAR32), pal)))

    # 大きい柴犬を 16x8 の 9 枚に分ける (重ねる色は描くところがある枚だけ)
    for tag, rows in (('BIG', BIGSHIBA), ('BIGM', BIG_TONGUE), ('BIGT', BIG_TAN)):
        for k, piece in enumerate(big_pieces(rows)):
            if piece is not None:
                items.append(('SPR_%s_%d%d' % (tag, k // 3, k % 3), sprite_bytes(piece)))

    tl, tr = split32(BOSS32[:8])
    bl, br = split32(BOSS32[8:])
    items.append(('SPR_BOSS_TL', sprite_bytes(tl)))
    items.append(('SPR_BOSS_TR', sprite_bytes(tr)))
    items.append(('SPR_BOSS_BL', sprite_bytes(bl)))
    items.append(('SPR_BOSS_BR', sprite_bytes(br)))

    for name in ('up_a', 'up_b', 'dn_a', 'dn_b'):
        items.append(('SPR_ROAD_' + name.upper(), road_bytes(ROAD[name])))

    items.append(('TERRSTYLE', terr_style_bytes()))
    items.append(('GRASSSTYLE', grass_style_bytes()))
    items.append(('PALDATA', palette_bytes()))
    items.append(('PALRAINDATA', palette_bytes(X1PAL_RAIN)))
    items.append(('PALTITLEDATA', palette_bytes(X1PAL_TITLE)))
    items.append(('FONTDATA', font_bytes()))
    return items


def emit_asm():
    lines = ['; このファイルは tools/art.py から生成されています。直接編集しないこと。',
             '']
    lines.append('FONT_COUNT      EQU %d' % FONT_COUNT)
    lines.append('LOGO_X          EQU %d' % LOGO_X)
    lines.append('LOGO_W          EQU %d' % LOGO_W)
    lines.append('LOGO_H          EQU %d' % LOGO_H)
    lines.append('')
    for label, data in collect():
        lines.append('%s:' % label)
        for i in range(0, len(data), 12):
            chunk = data[i:i + 12]
            lines.append('        DB      ' + ','.join('0x%02X' % b for b in chunk))
        lines.append('')
    # 大きい柴犬の 9 枚の表 (0 = 描かない)
    for tag, rows in (('BIG', BIGSHIBA), ('BIGM', BIG_TONGUE), ('BIGT', BIG_TAN)):
        lines.append('SPR%s:' % tag)
        ps = big_pieces(rows)
        for ry in range(3):
            lines.append('        DW      ' + ', '.join(
                ('SPR_%s_%d%d' % (tag, ry, rx)) if ps[ry * 3 + rx] is not None else '0'
                for rx in range(3)))
        lines.append('')
    return '\n'.join(lines) + '\n'


def emit_icons_asm():
    """実績アイコン (tools/icons.py)。FM-7 では置き場所の都合で別のファイルにする"""
    import icons
    lines = ['; このファイルは tools/art.py から生成されています。直接編集しないこと。', '']
    lines += icons.emit_lines()
    return '\n'.join(lines) + '\n'


if __name__ == '__main__':
    import sys
    out = emit_asm()
    if len(sys.argv) > 1:
        with open(sys.argv[1], 'w', encoding='utf-8') as f:
            f.write(out)
        if len(sys.argv) > 2:
            with open(sys.argv[2], 'w', encoding='utf-8') as f:
                f.write(emit_icons_asm())
        total = sum(len(d) for _, d in collect())
        print("書き出しました: %s (%d バイト分のデータ)" % (sys.argv[1], total))
    else:
        sys.stdout.write(out)
