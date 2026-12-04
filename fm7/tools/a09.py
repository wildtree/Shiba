#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
a09.py - 自作 MC6809 アセンブラ (柴犬陣取り FM-7 版)

z80asm.py の土台 (式・ラベル・ローカルラベル・INCLUDE・ASSERT) をそのまま使い、
命令の部分だけを 6809 にしたもの。外部依存なし。

書式
----
    [ラベル[:]]  [ニーモニック [オペランド]]   ; コメント   (* で始まる行もコメント)

  アドレッシング
    #式            イミディエイト
    <式            ダイレクト (DP は SETDP で宣言した値。上位バイトが合っていること)
    >式            エクステンデッド
    式             そのアドレスの上位バイトが SETDP の値で、1 パス目に値が決まって
                   いればダイレクト、そうでなければエクステンデッド
    ,R  式,R  A,R  B,R  D,R  ,R+  ,R++  ,-R  ,--R  式,PCR   (R = X Y U S)
    [ ... ]        間接 ([式] はエクステンデッド間接)
  分岐
    BRA など       8 ビット相対。届かなければ自動で LBRA などに置き換える
    LBRA など      16 ビット相対

疑似命令
--------
    ORG / EQU / DB FCB / DW FDB (ビッグエンディアン) / DWL (リトルエンディアン) /
    DS RMB / FCC "文字列"
    ALIGN / ASSERT / END / INCLUDE / SETDP 値
"""

import os
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import z80asm                       # noqa: E402
from z80asm import AsmError, split_args, decode_string   # noqa: E402

# ----------------------------------------------------------------- 命令表

INHERENT = {
    'NOP': [0x12], 'SYNC': [0x13], 'DAA': [0x19], 'SEX': [0x1D], 'ABX': [0x3A],
    'RTS': [0x39], 'RTI': [0x3B], 'MUL': [0x3D], 'SWI': [0x3F],
    'SWI2': [0x10, 0x3F], 'SWI3': [0x11, 0x3F],
}

# 単項 (メモリ: ダイレクト 0x, インデックス 6x, エクステンデッド 7x / A: 4x / B: 5x)
UNARY = {'NEG': 0x0, 'COM': 0x3, 'LSR': 0x4, 'ROR': 0x6, 'ASR': 0x7, 'ASL': 0x8,
         'LSL': 0x8, 'ROL': 0x9, 'DEC': 0xA, 'INC': 0xC, 'TST': 0xD, 'JMP': 0xE,
         'CLR': 0xF}

# (前置, 基準, 16ビットのイミディエイトか, イミディエイトを許すか)
#   基準 + 0x00 イミディエイト / +0x10 ダイレクト / +0x20 インデックス / +0x30 エクステンデッド
ACC = {}
for i, n in enumerate(['SUBA', 'CMPA', 'SBCA', 'SUBD', 'ANDA', 'BITA', 'LDA', 'STA',
                       'EORA', 'ADCA', 'ORA', 'ADDA', 'CMPX', 'JSR', 'LDX', 'STX']):
    ACC[n] = ([], 0x80 + i, n in ('SUBD', 'CMPX', 'LDX'), n not in ('STA', 'JSR', 'STX'))
for i, n in enumerate(['SUBB', 'CMPB', 'SBCB', 'ADDD', 'ANDB', 'BITB', 'LDB', 'STB',
                       'EORB', 'ADCB', 'ORB', 'ADDB', 'LDD', 'STD', 'LDU', 'STU']):
    ACC[n] = ([], 0xC0 + i, n in ('ADDD', 'LDD', 'LDU'), n not in ('STB', 'STD', 'STU'))
ACC['CMPD'] = ([0x10], 0x83, True, True)
ACC['CMPY'] = ([0x10], 0x8C, True, True)
ACC['LDY'] = ([0x10], 0x8E, True, True)
ACC['STY'] = ([0x10], 0x8F, True, False)
ACC['LDS'] = ([0x10], 0xCE, True, True)
ACC['STS'] = ([0x10], 0xCF, True, False)
ACC['CMPU'] = ([0x11], 0x83, True, True)
ACC['CMPS'] = ([0x11], 0x8C, True, True)

BRANCH = {'BRA': 0x20, 'BRN': 0x21, 'BHI': 0x22, 'BLS': 0x23, 'BHS': 0x24, 'BCC': 0x24,
          'BLO': 0x25, 'BCS': 0x25, 'BNE': 0x26, 'BEQ': 0x27, 'BVC': 0x28, 'BVS': 0x29,
          'BPL': 0x2A, 'BMI': 0x2B, 'BGE': 0x2C, 'BLT': 0x2D, 'BGT': 0x2E, 'BLE': 0x2F,
          'BSR': 0x8D}

LEA = {'LEAX': 0x30, 'LEAY': 0x31, 'LEAS': 0x32, 'LEAU': 0x33}
STACKOP = {'PSHS': 0x34, 'PULS': 0x35, 'PSHU': 0x36, 'PULU': 0x37}
REGCODE = {'D': 0, 'X': 1, 'Y': 2, 'U': 3, 'S': 4, 'PC': 5, 'A': 8, 'B': 9,
           'CC': 10, 'CCR': 10, 'DP': 11}
IDXREG = {'X': 0, 'Y': 1, 'U': 2, 'S': 3}

PSEUDO = {'ORG', 'EQU', 'DB', 'FCB', 'BYTE', 'DW', 'DWL', 'FDB', 'WORD', 'DS', 'RMB',
          'FCC', 'ALIGN', 'ASSERT', 'END', 'INCLUDE', 'SETDP', 'PHASE', 'DEPHASE'}


def mnemonics():
    names = set(INHERENT) | set(UNARY) | set(ACC) | set(BRANCH) | set(LEA) | set(STACKOP)
    names |= {'L' + b for b in BRANCH if b != 'BSR'} | {'LBSR'}
    names |= {n + s for n in UNARY if n != 'JMP' for s in 'AB'}
    names |= {'TFR', 'EXG', 'ORCC', 'ANDCC', 'CWAI'}
    names |= PSEUDO
    return names


MNEMONICS = mnemonics()


class Asm09(z80asm.Assembler):
    def __init__(self, include_dirs=None):
        super().__init__(include_dirs)
        self.dp = None              # SETDP の値 (None = ダイレクトを自動では使わない)
        self.decide = {}            # 行ごとに 1 パス目で決めた大きさ
        self.undef = False

    @classmethod
    def known_mnemonics(cls):
        return MNEMONICS

    # 1 パス目に未定義のラベルを使ったかを覚える
    def resolve(self, name):
        key = self.expand_label(name)
        if key not in self.symbols and name not in self.symbols:
            self.undef = True
        return super().resolve(name)

    def ev_known(self, expr):
        """(値, 1 パス目で決まっていたか)"""
        self.undef = False
        v = self.ev(expr)
        return v, not self.undef

    def pick(self, key, choose):
        """1 パス目に choose() で決めた値を、2 パス目もそのまま使う。"""
        k = (self.cur_key, key)
        if self.pass_no == 1:
            self.decide[k] = choose()
        return self.decide.get(k) if k in self.decide else choose()

    # PHASE x ... DEPHASE: x 番地で動くコードを、いまの場所に置く (起動後に写すもの)
    def run(self, lines):
        self.ofs = 0
        return super().run(lines)

    def emit(self, *bytes_):
        if not getattr(self, 'ofs', 0):
            return super().emit(*bytes_)
        self.pc += self.ofs
        try:
            super().emit(*bytes_)
        finally:
            self.pc -= self.ofs

    def w16(self, v):
        v &= 0xFFFF
        self.emit(v >> 8, v & 0xFF)

    # ------------------------------------------------------------- 疑似命令

    def do_line(self, raw):
        if raw.lstrip().startswith('*'):
            return
        return super().do_line(raw)

    def pseudo(self, mnem, args, rest):
        if mnem == 'FCB':
            mnem = 'DB'
        if mnem == 'RMB':
            mnem = 'DS'
        if mnem in ('DW', 'FDB', 'WORD'):
            for a in args:
                self.w16(self.ev(a))
            return True
        if mnem == 'DWL':               # リトルエンディアン (Z80 から翻訳したデータ)
            for a in args:
                v = self.ev(a) & 0xFFFF
                self.emit(v & 0xFF, v >> 8)
            return True
        if mnem == 'FCC':
            for a in args:
                if a.startswith('"') and a.endswith('"'):
                    for ch in decode_string(a):
                        self.emit(ch)
                else:
                    self.emit(self.db8(self.ev(a), 'FCC'))
            return True
        if mnem == 'PHASE':
            v = self.ev(args[0])
            phys = self.pc + self.ofs
            self.ofs = phys - v
            self.pc = v
            return True
        if mnem == 'DEPHASE':
            self.pc += self.ofs
            self.ofs = 0
            return True
        if mnem == 'SETDP':
            self.dp = self.ev(args[0]) & 0xFF if args else None
            return True
        return super().pseudo(mnem, args, rest)

    # ------------------------------------------------------------- 命令

    def encode(self, mnem, args, rest):
        if self.pseudo(mnem, args, rest):
            return
        op = rest.strip()
        if mnem in INHERENT:
            if op:
                raise AsmError("%s にオペランドはいりません" % mnem)
            self.emit(*INHERENT[mnem])
            return
        if mnem in BRANCH:
            return self.branch(mnem, op)
        if mnem.startswith('L') and mnem[1:] in BRANCH:
            return self.lbranch(mnem[1:], op)
        if len(mnem) == 4 and mnem[:3] in UNARY and mnem[3] in 'AB' or \
                (len(mnem) == 4 and mnem[:3] + mnem[3] in () ):
            pass
        for n, code in UNARY.items():
            if n != 'JMP' and mnem in (n + 'A', n + 'B'):
                if op:
                    raise AsmError("%s にオペランドはいりません" % mnem)
                self.emit((0x40 if mnem.endswith('A') else 0x50) | code)
                return
        if mnem in UNARY:
            return self.memop([], UNARY[mnem], op, unary=True)
        if mnem in ACC:
            pre, base, wide, imm_ok = ACC[mnem]
            if op.startswith('#'):
                if not imm_ok:
                    raise AsmError("%s にイミディエイトは使えません" % mnem)
                if mnem == 'JSR':
                    raise AsmError("JSR にイミディエイトは使えません")
                v = self.ev(op[1:])
                self.emit(*pre, base)
                if wide:
                    self.w16(v)
                else:
                    self.emit(self.db8(v, mnem))
                return
            return self.memop(pre, base, op, unary=False)
        if mnem in LEA:
            return self.indexed([], LEA[mnem], op, need=True)
        if mnem in STACKOP:
            return self.stackop(mnem, op)
        if mnem in ('TFR', 'EXG'):
            regs = [r.strip().upper() for r in op.split(',')]
            if len(regs) != 2 or regs[0] not in REGCODE or regs[1] not in REGCODE:
                raise AsmError("%s のレジスタが不正です: %s" % (mnem, op))
            a, b = REGCODE[regs[0]], REGCODE[regs[1]]
            if (a >= 8) != (b >= 8):
                raise AsmError("%s: 8 ビットと 16 ビットのレジスタは混ぜられません" % mnem)
            self.emit(0x1F if mnem == 'TFR' else 0x1E, (a << 4) | b)
            return
        if mnem in ('ORCC', 'ANDCC', 'CWAI'):
            if not op.startswith('#'):
                raise AsmError("%s はイミディエイトだけです" % mnem)
            self.emit({'ORCC': 0x1A, 'ANDCC': 0x1C, 'CWAI': 0x3C}[mnem],
                      self.db8(self.ev(op[1:]), mnem))
            return
        raise AsmError("未知の命令: " + mnem)

    # --- 分岐 --------------------------------------------------------------

    def branch(self, mnem, op):
        target = self.ev(op)
        if self.cur_key in self.promote:
            return self.lbranch(mnem, op)
        self.emit(BRANCH[mnem])
        d = target - (self.pc + 1)
        if self.pass_no == 2 and not (-128 <= d <= 127):
            if self.cur_key not in self.promote:
                self.promote.add(self.cur_key)
                self.promote_new = True
            d = 0
        self.emit(d & 0xFF)

    def lbranch(self, mnem, op):
        target = self.ev(op)
        if mnem == 'BRA':
            self.emit(0x16)
        elif mnem == 'BSR':
            self.emit(0x17)
        else:
            self.emit(0x10, BRANCH[mnem])
        self.w16(target - (self.pc + 2))

    # --- スタック ----------------------------------------------------------

    def stackop(self, mnem, op):
        bits = {'CC': 0x01, 'CCR': 0x01, 'A': 0x02, 'B': 0x04, 'D': 0x06, 'DP': 0x08,
                'X': 0x10, 'Y': 0x20, 'PC': 0x80}
        other = 'U' if mnem.endswith('S') else 'S'
        v = 0
        for r in [r.strip().upper() for r in op.split(',') if r.strip()]:
            if r in bits:
                v |= bits[r]
            elif r == other:
                v |= 0x40
            else:
                raise AsmError("%s に %s は積めません" % (mnem, r))
        self.emit(STACKOP[mnem], v)

    # --- アドレッシング ----------------------------------------------------

    def memop(self, pre, base, op, unary):
        """ダイレクト / インデックス / エクステンデッド。"""
        if not op:
            raise AsmError("オペランドがありません")
        dir_code = (base & 0x0F) | (0x00 if unary else (base & 0xF0) + 0x10)
        idx_code = (base & 0x0F) | (0x60 if unary else (base & 0xF0) + 0x20)
        ext_code = (base & 0x0F) | (0x70 if unary else (base & 0xF0) + 0x30)
        if ',' in op or op.startswith('['):
            return self.indexed(pre, idx_code, op)
        if op.startswith('<'):
            v = self.ev(op[1:])
            self.emit(*pre, dir_code)
            self.emit(v & 0xFF)
            return
        if op.startswith('>'):
            v = self.ev(op[1:])
            self.emit(*pre, ext_code)
            self.w16(v)
            return
        v, known = self.ev_known(op)

        def choose():
            return self.dp is not None and known and (v >> 8) & 0xFF == self.dp
        if self.pick('dir', choose):
            self.emit(*pre, dir_code)
            self.emit(v & 0xFF)
        else:
            self.emit(*pre, ext_code)
            self.w16(v)

    def indexed(self, pre, code, op, need=False):
        s = op.strip()
        ind = 0
        if s.startswith('['):
            if not s.endswith(']'):
                raise AsmError("] がありません: " + op)
            s = s[1:-1].strip()
            ind = 0x10
            if ',' not in s:
                v = self.ev(s)
                self.emit(*pre, code, 0x9F)
                self.w16(v)
                return
        if ',' not in s:
            raise AsmError("インデックスの書き方が不正です: " + op)
        off, reg = s.rsplit(',', 1)
        off = off.strip()
        reg = reg.strip().upper()
        # 自動インクリメント / デクリメント
        m = re.match(r'^(-{0,2})([XYUS])(\+{0,2})$', reg)
        if m and (m.group(1) or m.group(3)):
            if off:
                raise AsmError("自動増減とオフセットは一緒に使えません: " + op)
            r = IDXREG[m.group(2)] << 5
            mode = {('', '+'): 0x00, ('', '++'): 0x01, ('-', ''): 0x02,
                    ('--', ''): 0x03}.get((m.group(1), m.group(3)))
            if mode is None or (ind and mode in (0x00, 0x02)):
                raise AsmError("この自動増減は使えません: " + op)
            self.emit(*pre, code, 0x80 | r | ind | mode)
            return
        if reg in ('PCR', 'PC'):
            v, known = self.ev_known(off or '0')

            def choose():
                if not known:
                    return 16
                d = v - (self.pc + len(pre) + 3)
                return 8 if -128 <= d <= 127 else 16
            size = self.pick('pcr', choose)
            self.emit(*pre, code)
            if size == 8:
                self.emit(0x8C | ind)
                self.emit((v - (self.pc + 1)) & 0xFF)
            else:
                self.emit(0x8D | ind)
                self.w16(v - (self.pc + 2))
            return
        if reg not in IDXREG:
            raise AsmError("インデックスのレジスタが不正です: " + op)
        r = IDXREG[reg] << 5
        u = off.upper()
        if u in ('A', 'B', 'D'):
            self.emit(*pre, code, 0x80 | r | ind | {'A': 0x06, 'B': 0x05, 'D': 0x0B}[u])
            return
        if off == '':
            self.emit(*pre, code, 0x84 | r | ind)
            return
        force = None
        if off.startswith('<'):
            force, off = 8, off[1:]
        elif off.startswith('>'):
            force, off = 16, off[1:]
        v, known = self.ev_known(off)

        def choose():
            if force:
                return force
            if not known:
                return 16
            if v == 0:
                return 0
            if -16 <= v <= 15 and not ind:
                return 5
            if -128 <= v <= 127:
                return 8
            return 16
        size = self.pick('idx', choose)
        if size == 0:
            self.emit(*pre, code, 0x84 | r | ind)
        elif size == 5:
            self.emit(*pre, code, r | (v & 0x1F))
        elif size == 8:
            if self.pass_no == 2 and not (-128 <= v <= 127):
                raise AsmError("8 ビットのオフセットに入りません: " + op)
            self.emit(*pre, code, 0x88 | r | ind, v & 0xFF)
        else:
            self.emit(*pre, code, 0x89 | r | ind)
            self.w16(v)


def assemble(path, include_dirs=None):
    a = Asm09(include_dirs)
    return a.assemble_file(path)


def main(argv):
    if len(argv) < 2:
        print("usage: a09.py src.asm [out.bin start end]")
        return 2
    try:
        img, written, syms = assemble(argv[1])
    except AsmError as e:
        print(e)
        return 1
    if len(argv) >= 5:
        s, e = int(argv[3], 0), int(argv[4], 0)
        with open(argv[2], 'wb') as f:
            f.write(bytes(img[s:e]))
    used = [i for i in range(0x10000) if written[i]]
    if used:
        print("出力: %04X-%04X (%d バイト)" % (used[0], used[-1], len(used)))
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv))
