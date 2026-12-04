#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
z2m.py - PC-8801 版 (Z80) のゲームのコードを 6809 のアセンブラに置き換える

    python tools/z2m.py ../pc8801/src/world.asm src/x_world.asm

ルールや敵の思考など、機種によらない部分を FM-7 に持ってくるためのもの。
意味をそのまま写すことを優先し、速さは要るところを手で書き直す。

レジスタの割り当て
  A      -> A
  B C D E -> ダイレクトページ ZB ZC ZD ZE (BC, DE はビッグエンディアンの並びなので
             LDD <ZB が BC になる)
  HL     -> U (H, L が要るときは STU <ZH で ZH / ZL に書き出して使う)
  IX IY  -> X Y
  SP     -> S
  6809 の B はこちらの作業用。16 ビットの計算で D を使うときは A を退避する。
メモリの中の 16 ビットの値は Z80 と同じリトルエンディアンのまま (DW -> DWL)。
データの並びとアドレスを PC-8801 版と同じに保つため。

フラグ
  6809 はロード / ストアでも N Z V が変わる (C は変わらない)。Z80 で「フラグを
  変えない」命令を置き換えた結果がフラグを変えるときは、そのあとでフラグが
  使われる (あとの命令がフラグを読む前に書き直さない) ときだけ PSHS CC / PULS CC
  で包む。RET と無条件のジャンプは「使われる」とみなす (戻り値のことがある)。
  AND / OR / XOR は Z80 では C が 0 になるので ANDCC #FEh を足す。

扱えない命令 (IN / OUT / 割り込みなど) はエラーにする。そこは手で書く。
"""

import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from z80asm import strip_comment, split_args   # noqa: E402

R8 = {'B': 'ZB', 'C': 'ZC', 'D': 'ZD', 'E': 'ZE'}
CC6809 = {'Z': 'BEQ', 'NZ': 'BNE', 'C': 'BLO', 'NC': 'BHS', 'M': 'BMI', 'P': 'BPL',
          'PE': 'BVS', 'PO': 'BVC'}
CCNOT = {'Z': 'NZ', 'NZ': 'Z', 'C': 'NC', 'NC': 'C', 'M': 'P', 'P': 'M', 'PE': 'PO', 'PO': 'PE'}

# フラグを読む命令
READS = {'ADC', 'SBC', 'RLA', 'RRA', 'RL', 'RR', 'CCF', 'DAA'}
# フラグを書く (すべて決めなおす) 命令
WRITES = {'ADD', 'SUB', 'AND', 'OR', 'XOR', 'CP', 'INC', 'DEC', 'NEG', 'RLCA', 'RRCA',
          'RLC', 'RRC', 'SLA', 'SRA', 'SRL', 'BIT', 'SCF', 'CPL', 'CPIR'}


class TransError(Exception):
    pass


def is_label_line(line):
    return line[:1] not in (' ', '\t', '')


class Line:
    def __init__(self, raw, lineno):
        self.raw = raw.rstrip('\r\n')
        self.no = lineno
        self.label = None
        self.mnem = ''
        self.args = []
        self.rest = ''
        self.comment = ''
        code = strip_comment(self.raw)
        if ';' in self.raw:
            i = self.raw.find(';')
            if strip_comment(self.raw[:i + 1]).strip() == strip_comment(self.raw).strip():
                self.comment = self.raw[i:]
        s = code
        m = re.match(r'^([A-Za-z_.][A-Za-z_.0-9]*)(:)?', s)
        if m and (m.group(2) or not s[:1].isspace()):
            word = m.group(1)
            after = s[m.end():].lstrip()
            if m.group(2) or not s[:1].isspace():
                self.label = word + (':' if m.group(2) else '')
                s = after
        s = s.strip()
        parts = s.split(None, 1)
        if parts:
            self.mnem = parts[0].upper()
            self.rest = parts[1].strip() if len(parts) > 1 else ''
            self.args = split_args(self.rest)
        # "NAME EQU x" はラベルの行
        if self.mnem == '' and self.label is None:
            pass


CONDFLAGS = {'Z': 'Z', 'NZ': 'Z', 'C': 'C', 'NC': 'C', 'M': 'Z', 'P': 'Z', 'PE': 'Z', 'PO': 'Z'}
# Z / C はフラグ、A はアキュムレータ (あとで使われないなら 6809 の D を自由に使える)
ALL = frozenset(('Z', 'C', 'A'))
FLAGS = frozenset(('Z', 'C'))

A_RMW = {'NEG', 'CPL', 'RLCA', 'RRCA', 'RLA', 'RRA', 'DAA', 'CPIR'}


def a_effect(ln):
    """命令が A を読むか / (読まずに) 書くか"""
    m = ln.mnem
    a = [x.upper().strip() for x in ln.args]
    if not m:
        return False, False
    if m == 'LD' and len(a) == 2:
        if a[0] == 'A' and a[1] != 'A':
            return False, True
        return a[1] == 'A', False
    if m in ('ADD', 'ADC', 'SUB', 'SBC', 'AND', 'OR', 'XOR', 'CP'):
        if a and a[0] in ('HL', 'IX', 'IY'):
            return False, False
        if m in ('XOR', 'SUB') and a[-1] == 'A':
            return False, True
        return True, False
    if m in A_RMW:
        return True, False
    if m in ('INC', 'DEC', 'RLC', 'RRC', 'RL', 'RR', 'SLA', 'SRA', 'SRL'):
        return a[0] == 'A', False
    if m in ('BIT', 'SET', 'RES'):
        return a[-1] == 'A', False
    if m == 'PUSH':
        return a[0] == 'AF', False
    if m == 'POP':
        return False, a[0] == 'AF'
    if m == 'CALL':
        return True, False                  # 引数かもしれない
    if m in ('JR', 'JP', 'DJNZ', 'RET', 'LDIR', 'LDDR', 'NOP', 'SCF', 'CCF', 'EX'):
        return False, False
    if m in ('DB', 'DEFB', 'BYTE', 'DS', 'DEFS', 'DW', 'DEFW', 'WORD', 'EQU', 'ASSERT', 'ALIGN'):
        return False, False
    return 'A' in a, False


def effect(ln):
    r, w, kind, tgt = flag_effect(ln)
    ra, wa = a_effect(ln)
    if ra:
        r = r | {'A'}
    elif wa:
        w = w | {'A'}
    return r, w, kind, tgt


def flag_effect(ln):
    """命令がフラグをどう扱うか: (読む集合, 書く集合, 種類, 飛び先)
    フラグは Z (Z / S / P/V をまとめたもの) と C の 2 つで考える。
    「書く」は 6809 に置き換えたあとの実際の動き。"""
    m = ln.mnem
    a = [x.upper().strip() for x in ln.args]
    if not m:
        return set(), set(), 'normal', None
    if m in ('JR', 'JP'):
        if len(a) == 2:
            return {CONDFLAGS[a[0]]}, set(), 'cjmp', ln.args[1].strip()
        if a[0] in ('(HL)', '(IX)', '(IY)'):
            return set(), set(), 'ijmp', None
        return set(), set(), 'jmp', ln.args[0].strip()
    if m == 'DJNZ':
        return set(), {'Z'}, 'cjmp', ln.args[0].strip()
    if m == 'CALL':
        if len(a) == 2:
            return {CONDFLAGS[a[0]]}, set(), 'ccall', ln.args[1].strip()
        return set(), set(), 'call', ln.args[0].strip()
    if m == 'RET':
        if a:
            return {CONDFLAGS[a[0]]}, set(), 'cret', None
        return set(), set(), 'ret', None
    if m in ('ADC', 'SBC'):
        if a and a[0] == 'HL':
            return {'C'}, set(FLAGS), 'normal', None
        return {'C'}, set(FLAGS), 'normal', None
    if m in ('RLA', 'RRA'):
        return {'C'}, set(FLAGS), 'normal', None
    if m in ('RL', 'RR'):
        return {'C'}, set(FLAGS), 'normal', None
    if m == 'CCF':
        return {'C'}, {'C'}, 'normal', None
    if m == 'PUSH' and a == ['AF']:
        return set(ALL), set(), 'normal', None
    if m == 'POP' and a == ['AF']:
        return set(), set(ALL), 'normal', None
    if m == 'ADD' and a and a[0] in ('HL', 'IX', 'IY'):
        return set(), {'C'}, 'normal', None         # Z80 では Z などは変わらない
    if m in ('INC', 'DEC'):
        if a and a[0] in ('BC', 'DE', 'HL', 'IX', 'IY', 'SP'):
            return set(), set(), 'normal', None
        return set(), {'Z'}, 'normal', None         # C は変わらない
    if m in ('ADD', 'SUB', 'AND', 'OR', 'XOR', 'CP', 'NEG', 'RLCA', 'RRCA', 'RLC', 'RRC',
             'SLA', 'SRA', 'SRL', 'CPL'):
        return set(), set(FLAGS), 'normal', None
    if m == 'BIT':
        return set(), {'Z'}, 'normal', None
    if m == 'SCF':
        return set(), {'C'}, 'normal', None
    if m == 'CPIR':
        return set(), set(FLAGS), 'normal', None
    return set(), set(), 'normal', None


class Program:
    """全部のファイルをまとめて、フラグがあとで使われるかを調べる。"""

    def __init__(self, files, extern=()):
        self.files = files                  # [(名前, [Line])]
        self.glabels = {}                   # グローバルラベル -> (f, i)
        self.llabels = {}                   # (f, グローバル, ローカル) -> i
        self.owner = {}                     # (f, i) -> その行の属するグローバルラベル
        self.retflags = {}                  # ルーチン -> RET の時点で使われるフラグ
        self.taken = set()                  # アドレスが表などに書かれているラベル
        for f, (name, lines) in enumerate(files):
            g = ''
            for i, ln in enumerate(lines):
                if ln.label:
                    lab = ln.label.rstrip(':')
                    if lab.startswith('.'):
                        self.llabels[(f, g, lab)] = i
                    elif ln.mnem != 'EQU':
                        g = lab
                        self.glabels[lab] = (f, i)
                self.owner[(f, i)] = g
                if ln.mnem in ('DW', 'DEFW', 'WORD') or (ln.mnem == 'LD' and len(ln.args) == 2):
                    for t in re.findall(r'[A-Za-z_][A-Za-z_0-9]*', ln.rest):
                        self.taken.add(t)
        # 手で書いた部分から呼ばれるルーチンは、返すときに何が使われるかわからない
        self.taken |= set(extern)
        self.solve()

    def find(self, f, i, target):
        if target.startswith('.'):
            g = self.owner[(f, i)]
            j = self.llabels.get((f, g, target))
            return (f, j) if j is not None else None
        return self.glabels.get(target)

    def scan(self, f, i, pending, seen=None):
        """(f, i) の行のあとで、pending のうち先に読まれるフラグの集合"""
        if seen is None:
            seen = set()
        live = set()
        lines = self.files[f][1]
        j = i + 1
        while pending and j < len(lines):
            key = (f, j, frozenset(pending))
            if key in seen:
                return live
            seen.add(key)
            ln = lines[j]
            r, w, kind, tgt = effect(ln)
            live |= pending & r
            if kind in ('ret', 'cret'):
                g = self.owner[(f, j)]
                live |= pending & self.retflags.get(g, set())
                if kind == 'ret':
                    return live
            elif kind in ('jmp', 'cjmp'):
                pos = self.find(f, j, tgt)
                if pos is None:
                    # 手で書いたルーチンへ: フラグは受け取らない (A は引数かもしれない)
                    live |= pending & {'A'}
                    if kind == 'jmp':
                        return live
                else:
                    live |= self.scan(pos[0], pos[1] - 1, set(pending) - w if kind == 'cjmp' else set(pending), seen)
                    if kind == 'jmp':
                        return live
            elif kind == 'ijmp':
                return live | pending
            elif kind == 'call':
                return live
            pending = pending - w
            j += 1
        return live

    def solve(self):
        for lab in self.taken:
            if lab in self.glabels:
                self.retflags[lab] = set(ALL)
        changed = True
        while changed:
            changed = False
            for f, (name, lines) in enumerate(self.files):
                for i, ln in enumerate(lines):
                    r, w, kind, tgt = effect(ln)
                    if kind in ('call', 'ccall') and tgt in self.glabels:
                        use = self.scan(f, i, set(ALL))
                        old = self.retflags.get(tgt, set())
                        if not use <= old:
                            self.retflags[tgt] = old | use
                            changed = True
                    if kind == 'jmp' and tgt in self.glabels:
                        # 末尾でのジャンプ: 飛び先の RET は自分の呼び出し元に返る
                        mine = self.retflags.get(self.owner[(f, i)], set())
                        old = self.retflags.get(tgt, set())
                        if not mine <= old:
                            self.retflags[tgt] = old | mine
                            changed = True

    def live_after(self, f, i):
        return self.scan(f, i, set(ALL))


class Translator:
    def __init__(self):
        self.out = []
        self.n = 0
        self.prev = None

    def uniq(self):
        self.n += 1
        return '.zz%d' % self.n

    def emit(self, *lines):
        for s in lines:
            self.out.append('        ' + s if not s.startswith('.') and not s.endswith(':') else s)

    # ------------------------------------------------------------- 入出力の形

    def src(self, a):
        """8 ビットの読み出し元 -> (前置きのコード, オペランド, Aか)"""
        u = a.upper().strip()
        if u == 'A':
            return [], None, True
        if u in R8:
            return [], '<' + R8[u], False
        if u == 'H':
            return ['STU     <ZH'], '<ZH', False
        if u == 'L':
            return ['STU     <ZH'], '<ZL', False
        if u == '(HL)':
            return [], ',U', False
        m = re.match(r'^\(\s*(IX|IY)\s*(.*)\)$', a.strip(), re.I)
        if m:
            reg = 'X' if m.group(1).upper() == 'IX' else 'Y'
            d = m.group(2).strip() or '0'
            if d.startswith('+'):
                d = d[1:]
            return [], '%s,%s' % (d, reg), False
        if u in ('(BC)', '(DE)'):
            return [], '[%s]' % ('ZB' if u == '(BC)' else 'ZD'), False
        if u.startswith('(') and u.endswith(')'):
            return [], a.strip()[1:-1].strip(), False
        return [], '#' + a.strip(), False

    def is_mem(self, a):
        u = a.upper().strip()
        return u.startswith('(') or u in R8

    # ------------------------------------------------------------- 本体

    def translate(self, lines, prog=None, fidx=0):
        self.lines = lines
        self.prog = prog
        self.fidx = fidx
        for i, ln in enumerate(lines):
            self.i = i
            try:
                self.one(ln)
            except TransError as e:
                raise TransError("%d 行: %s\n    %s" % (ln.no, e, ln.raw))
            if ln.mnem:
                self.prev = ln
        return self.out

    def live(self):
        return self.prog.live_after(self.fidx, self.i)

    def flags_live(self):
        """Z (6809 のロード・ストアで変わるほう) があとで使われるか"""
        return 'Z' in self.live()

    def carry_live(self):
        return 'C' in self.live()

    def a_live(self):
        return 'A' in self.live()

    def keep_a(self, code):
        """D を使うコード。A があとで使われるなら退避する"""
        if self.a_live():
            return ['PSHS    A'] + code + ['PULS    A']
        return code

    def wrap(self, code, clobbers=True):
        """Z80 ではフラグを変えない命令。6809 で変わるなら必要に応じて CC を守る"""
        if clobbers and self.flags_live():
            self.emit('PSHS    CC')
            self.emit(*code)
            self.emit('PULS    CC')
        else:
            self.emit(*code)

    def one(self, ln):
        if not ln.mnem:
            if ln.label or ln.comment or not ln.raw.strip():
                self.out.append(ln.raw if not ln.label else ln.label + ('  ' + ln.comment if ln.comment else ''))
            return
        m = ln.mnem
        a = ln.args
        lab = ln.label
        if lab:
            if m == 'EQU':
                self.out.append(ln.raw)
                return
            self.out.append(lab)
        if ln.comment:
            self.out.append('        ' + ln.comment)
        if m in ('DB', 'DEFB', 'BYTE', 'DS', 'DEFS', 'ASSERT', 'ALIGN'):
            self.emit('%-7s %s' % (m, ln.rest))
            return
        if m in ('DW', 'DEFW', 'WORD'):
            self.emit('DWL     %s' % ln.rest)
            return
        if m in ('INCLUDE', 'ORG', 'END'):
            raise TransError("%s は手で書く" % m)
        fn = getattr(self, 'i_' + m.lower(), None)
        if fn is None:
            raise TransError("知らない命令: " + m)
        fn(a)

    # ------------------------------------------------------------- 転送

    def i_ld(self, a):
        if len(a) != 2:
            raise TransError("LD の形")
        d, s = a[0].strip(), a[1].strip()
        du, su = d.upper(), s.upper()
        # --- 16 ビット ---
        if du in ('BC', 'DE', 'HL', 'IX', 'IY', 'SP'):
            return self.ld16(du, s, su)
        if su in ('BC', 'DE', 'HL', 'IX', 'IY') and du.startswith('('):
            return self.st16(d[1:-1].strip(), su)
        # --- 8 ビット ---
        pre, op, isa = self.src(s)
        if du == 'A':
            if isa:
                return
            if su == 'H':
                return self.emit('TFR     U,D')
            if su == 'L':
                return self.emit('TFR     U,D', 'TFR     B,A')
            self.wrap(pre + ['LDA     ' + op])
            return
        if su in ('H', 'L') and du in R8 and not self.a_live():
            return self.wrap(['TFR     U,D', 'ST%s     <%s' % ('A' if su == 'H' else 'B', R8[du])])
        # 書き込み先
        if isa:
            load = []
            val = 'A'
        else:
            load = pre + ['LDB     ' + op]
            val = 'B'
        st = 'ST' + val
        if du in R8:
            return self.wrap(load + ['%s     <%s' % (st, R8[du])])
        if du in ('H', 'L'):
            code = ['STU     <ZH'] + load + ['%s     <Z%s' % (st, du), 'LDU     <ZH']
            return self.wrap(code)
        _, dop, _ = self.src(d)
        return self.wrap(load + ['%s     %s' % (st, dop)])

    def ld16(self, du, s, su):
        if su.startswith('(') and su.endswith(')'):
            nn = s[1:-1].strip()
            # メモリから (リトルエンディアン)
            if not self.a_live():
                last = {'BC': 'STD     <ZB', 'DE': 'STD     <ZD', 'HL': 'TFR     D,U',
                        'IX': 'TFR     D,X', 'IY': 'TFR     D,Y'}.get(du)
                if last:
                    return self.wrap(['LDD     %s' % nn, 'EXG     A,B', last])
            if du in ('BC', 'DE'):
                hi, lo = ('ZB', 'ZC') if du == 'BC' else ('ZD', 'ZE')
                return self.wrap(['LDB     %s' % nn, 'STB     <%s' % lo,
                                  'LDB     %s+1' % nn, 'STB     <%s' % hi])
            if du == 'HL':
                return self.wrap(['LDB     %s' % nn, 'STB     <ZL',
                                  'LDB     %s+1' % nn, 'STB     <ZH', 'LDU     <ZH'])
            if du in ('IX', 'IY'):
                r = 'X' if du == 'IX' else 'Y'
                return self.wrap(['LDB     %s' % nn, 'STB     <ZT+1',
                                  'LDB     %s+1' % nn, 'STB     <ZT', 'LD%s     <ZT' % r])
            raise TransError("LD SP,(nn)")
        if su in ('BC', 'DE', 'HL', 'IX', 'IY'):
            # レジスタどうし
            if du == 'SP' and su == 'HL':
                return self.emit('TFR     U,S')
            if du == 'SP':
                return self.emit('TFR     %s,S' % su[1])
            raise TransError("LD rr,rr")
        # イミディエイト
        if du == 'HL':
            return self.wrap(['LDU     #%s' % s])
        if du == 'IX':
            return self.wrap(['LDX     #%s' % s])
        if du == 'IY':
            return self.wrap(['LDY     #%s' % s])
        if du == 'SP':
            return self.wrap(['LDS     #%s' % s])
        hi, lo = ('ZB', 'ZC') if du == 'BC' else ('ZD', 'ZE')
        if not self.a_live():
            return self.wrap(['LDD     #%s' % s, 'STD     <%s' % hi])
        return self.wrap(['LDB     #((%s)>>8)&0xFF' % s, 'STB     <%s' % hi,
                          'LDB     #(%s)&0xFF' % s, 'STB     <%s' % lo])

    def st16(self, nn, su):
        if not self.a_live():
            first = {'BC': 'LDD     <ZB', 'DE': 'LDD     <ZD', 'HL': 'TFR     U,D',
                     'IX': 'TFR     X,D', 'IY': 'TFR     Y,D'}[su]
            return self.wrap([first, 'EXG     A,B', 'STD     %s' % nn])
        if su == 'HL':
            return self.wrap(['STU     <ZH', 'LDB     <ZL', 'STB     %s' % nn,
                              'LDB     <ZH', 'STB     %s+1' % nn])
        if su in ('BC', 'DE'):
            hi, lo = ('ZB', 'ZC') if su == 'BC' else ('ZD', 'ZE')
            return self.wrap(['LDB     <%s' % lo, 'STB     %s' % nn,
                              'LDB     <%s' % hi, 'STB     %s+1' % nn])
        r = 'X' if su == 'IX' else 'Y'
        return self.wrap(['ST%s     <ZT' % r, 'LDB     <ZT+1', 'STB     %s' % nn,
                          'LDB     <ZT', 'STB     %s+1' % nn])

    # ------------------------------------------------------------- 8 ビットの演算

    def alu(self, op6809, a, clear_c=False):
        s = a[-1]
        if len(a) == 2 and a[0].upper() != 'A':
            raise TransError("ALU の形")
        pre, op, isa = self.src(s)
        if isa:
            if op6809 == 'EORA':
                self.emit('CLRA')
                return
            if op6809 in ('ANDA', 'ORA'):
                self.emit('TSTA')
                if self.carry_live():
                    self.emit('ANDCC   #0xFE')
                return
            if op6809 == 'SUBA':
                self.emit('CLRA')
                return
            if op6809 == 'CMPA':
                self.emit('CMPA    #0')    # 常に Z / C なし … Z80 の CP A は Z=1
                self.emit('ORCC    #0x04')
                self.emit('ANDCC   #0xFE')
                return
            if op6809 == 'ADDA':
                return self.emit('ASLA')
            if op6809 == 'ADCA':
                return self.emit('ROLA')
            self.emit('PSHS    A', '%s    ,S+' % op6809)
            return
        for p in pre:
            self.emit(p)
        self.emit('%-7s %s' % (op6809, op))
        if clear_c and self.carry_live():
            self.emit('ANDCC   #0xFE')

    def i_add(self, a):
        if a[0].upper() in ('HL', 'IX', 'IY'):
            return self.add16(a)
        self.alu('ADDA', a)

    def i_adc(self, a):
        if a[0].upper() == 'HL':
            raise TransError("ADC HL")
        self.alu('ADCA', a)

    def i_sub(self, a):
        self.alu('SUBA', a)

    def i_sbc(self, a):
        if a[0].upper() == 'HL':
            return self.sbc16(a)
        self.alu('SBCA', a)

    def i_and(self, a):
        self.alu('ANDA', a, True)

    def i_or(self, a):
        self.alu('ORA', a, True)

    def i_xor(self, a):
        self.alu('EORA', a, True)

    def i_cp(self, a):
        self.alu('CMPA', a)

    def incdec(self, a, inc):
        t = a[0].strip()
        u = t.upper()
        if u in ('BC', 'DE', 'HL', 'IX', 'IY', 'SP'):
            return self.incdec16(u, inc)
        op = 'INC' if inc else 'DEC'
        if u == 'A':
            return self.emit(op + 'A')
        if u in R8:
            return self.emit('%s     <%s' % (op, R8[u]))
        if u in ('H', 'L'):
            self.emit('STU     <ZH', '%s     <Z%s' % (op, u))
            return self.wrap(['LDU     <ZH'])
        _, dop, _ = self.src(t)
        self.emit('%s     %s' % (op, dop))

    def i_inc(self, a):
        self.incdec(a, True)

    def i_dec(self, a):
        self.incdec(a, False)

    def incdec16(self, u, inc):
        d = 1 if inc else -1
        if u == 'HL':
            return self.emit('LEAU    %d,U' % d)
        if u == 'SP':
            return self.emit('LEAS    %d,S' % d)
        if u in ('IX', 'IY'):
            return self.wrap(['LEA%s    %d,%s' % (u[1], d, u[1])])
        hi, lo = ('ZB', 'ZC') if u == 'BC' else ('ZD', 'ZE')
        z = self.uniq()
        if inc:
            code = ['INC     <%s' % lo, 'BNE     %s' % z, 'INC     <%s' % hi, z]
        else:
            code = ['TST     <%s' % lo, 'BNE     %s' % z, 'DEC     <%s' % hi, z,
                    'DEC     <%s' % lo]
        self.wrap(code)

    def i_neg(self, a):
        self.emit('NEGA')

    def i_cpl(self, a):
        self.emit('EORA    #0xFF')

    def i_scf(self, a):
        self.emit('ORCC    #0x01')

    def i_ccf(self, a):
        self.emit('PSHS    B', 'TFR     CC,B', 'EORB    #0x01', 'TFR     B,CC', 'PULS    B')

    # ------------------------------------------------------------- 16 ビット

    def pair(self, u):
        return {'BC': '<ZB', 'DE': '<ZD'}.get(u)

    def add16(self, a):
        d, s = a[0].upper(), a[1].upper()
        reg = {'HL': 'U', 'IX': 'X', 'IY': 'Y'}[d]
        if not self.carry_live():
            # C が要らなければ LEA で足す (LEAU はフラグを変えない)
            if s == d:
                code = ['TFR     %s,D' % reg, 'LEA%s    D,%s' % (reg, reg)]
            elif s in ('BC', 'DE'):
                code = ['LDD     %s' % self.pair(s), 'LEA%s    D,%s' % (reg, reg)]
            elif s == 'HL':
                code = ['TFR     U,D', 'LEA%s    D,%s' % (reg, reg)]
            else:
                raise TransError("ADD の形")
            return self.wrap(self.keep_a(code))
        # C が要るときは ADDD (Z も変わる。PUSH AF などで両方生きて見えるだけのことが多い)
        if s == d:
            code = ['TFR     %s,D' % reg, 'ASLB', 'ROLA', 'TFR     D,%s' % reg]
        elif s in ('BC', 'DE'):
            code = ['TFR     %s,D' % reg, 'ADDD    %s' % self.pair(s), 'TFR     D,%s' % reg]
        elif s == 'HL':
            code = ['STU     <ZT', 'TFR     %s,D' % reg, 'ADDD    <ZT', 'TFR     D,%s' % reg]
        elif s == 'SP':
            raise TransError("ADD rr,SP")
        else:
            raise TransError("ADD の形")
        self.emit(*self.keep_a(code))

    def sbc16(self, a):
        s = a[1].upper()
        p = self.prev
        clear = p is not None and p.mnem in ('OR', 'AND', 'XOR') and \
            [x.upper() for x in p.args] in (['A'],)
        if not clear:
            raise TransError("SBC HL の前にキャリーを消していない")
        if s not in ('BC', 'DE'):
            raise TransError("SBC HL,%s" % s)
        # XOR A は A を 0 にするので、ここでは A を保てばよい
        self.emit(*self.keep_a(['TFR     U,D', 'SUBD    %s' % self.pair(s), 'TFR     D,U']))

    # ------------------------------------------------------------- 回転・シフト・ビット

    def i_rlca(self, a):
        # ASLA のあと bit0 に回す。ADCA #0 だと C が 0 に戻ってしまう (ORA は C を変えない)
        z = self.uniq()
        self.emit('ASLA', 'BCC     %s' % z, 'ORA     #1', z)

    def i_rrca(self, a):
        z = self.uniq()
        self.emit('LSRA', 'BCC     %s' % z, 'ORA     #0x80', z)

    def i_rla(self, a):
        self.emit('ROLA')

    def i_rra(self, a):
        self.emit('RORA')

    def shift(self, a, op):
        t = a[0].strip()
        u = t.upper()
        if u == 'A':
            return self.emit(op + 'A')
        if u in ('H', 'L'):
            self.emit('STU     <ZH', '%-7s <Z%s' % (op, u))
            return self.wrap(['LDU     <ZH'])
        _, dop, _ = self.src(t)
        self.emit('%-7s %s' % (op, dop))

    def i_rl(self, a):
        self.shift(a, 'ROL')

    def i_rr(self, a):
        self.shift(a, 'ROR')

    def i_sla(self, a):
        self.shift(a, 'ASL')

    def i_sra(self, a):
        self.shift(a, 'ASR')

    def i_srl(self, a):
        self.shift(a, 'LSR')

    def i_rlc(self, a):
        t = a[0].strip()
        if t.upper() == 'A':
            return self.i_rlca(a)
        if t.upper() in ('H', 'L'):
            raise TransError("RLC H/L")
        _, dop, _ = self.src(t)
        z = self.uniq()
        self.emit('ASL     %s' % dop, 'BCC     %s' % z, 'INC     %s' % dop, z)

    def i_rrc(self, a):
        t = a[0].strip()
        if t.upper() == 'A':
            return self.i_rrca(a)
        _, dop, _ = self.src(t)
        z = self.uniq()
        self.emit('LSR     %s' % dop, 'BCC     %s' % z, 'LDB     %s' % dop,
                  'ORB     #0x80', 'STB     %s' % dop, z)

    def bitop(self, a, kind):
        n = a[0].strip()
        t = a[1].strip()
        u = t.upper()
        mask = '(1<<(%s))' % n
        if kind == 'BIT':
            if u == 'A':
                return self.emit('BITA    #%s' % mask)
            pre, op, _ = self.src(t)
            self.emit(*pre)
            return self.emit('LDB     %s' % op, 'BITB    #%s' % mask)
        if u == 'A':
            code = ['ORA     #%s' % mask] if kind == 'SET' else ['ANDA    #~%s&0xFF' % mask]
            return self.wrap(code)
        if u in ('H', 'L'):
            code = ['STU     <ZH', 'LDB     <Z%s' % u,
                    ('ORB     #%s' % mask) if kind == 'SET' else ('ANDB    #~%s&0xFF' % mask),
                    'STB     <Z%s' % u, 'LDU     <ZH']
            return self.wrap(code)
        _, op, _ = self.src(t)
        code = ['LDB     %s' % op,
                ('ORB     #%s' % mask) if kind == 'SET' else ('ANDB    #~%s&0xFF' % mask),
                'STB     %s' % op]
        self.wrap(code)

    def i_bit(self, a):
        self.bitop(a, 'BIT')

    def i_set(self, a):
        self.bitop(a, 'SET')

    def i_res(self, a):
        self.bitop(a, 'RES')

    # ------------------------------------------------------------- 分岐

    def target(self, t):
        return t.strip()

    def i_jr(self, a):
        if len(a) == 1:
            return self.emit('BRA     %s' % self.target(a[0]))
        self.emit('%-7s %s' % (CC6809[a[0].upper()], self.target(a[1])))

    def i_jp(self, a):
        if len(a) == 1:
            u = a[0].upper()
            if u == '(HL)':
                return self.emit('JMP     ,U')
            if u == '(IX)':
                return self.emit('JMP     ,X')
            if u == '(IY)':
                return self.emit('JMP     ,Y')
            return self.emit('BRA     %s' % a[0].strip())
        self.emit('%-7s %s' % (CC6809[a[0].upper()], a[1].strip()))

    def i_djnz(self, a):
        self.emit('DEC     <ZB', 'BNE     %s' % a[0].strip())

    def i_call(self, a):
        if len(a) == 1:
            return self.emit('BSR     %s' % a[0].strip())
        z = self.uniq()
        self.emit('%-7s %s' % (CC6809[CCNOT[a[0].upper()]], z), 'BSR     %s' % a[1].strip(), z)

    def i_ret(self, a):
        if not a:
            return self.emit('RTS')
        z = self.uniq()
        self.emit('%-7s %s' % (CC6809[CCNOT[a[0].upper()]], z), 'RTS', z)

    # ------------------------------------------------------------- スタック・交換

    def i_push(self, a):
        u = a[0].upper()
        if u == 'HL':
            return self.emit('PSHS    U')
        if u == 'IX':
            return self.emit('PSHS    X')
        if u == 'IY':
            return self.emit('PSHS    Y')
        if u == 'AF':
            return self.emit('PSHS    CC,A')
        hi, lo = ('ZB', 'ZC') if u == 'BC' else ('ZD', 'ZE')
        # 積んだ形は [S] = 上位, [S+1] = 下位 (PSHS D と同じ並び)
        if self.flags_live():
            # PSHS CC で包むとスタックがずれるので、場所を空けてから CC を積んで書く
            if not self.a_live():
                body = ['LDD     <%s' % hi, 'STD     1,S']
            else:
                body = ['LDB     <%s' % hi, 'STB     1,S', 'LDB     <%s' % lo, 'STB     2,S']
            return self.emit('LEAS    -2,S', 'PSHS    CC', *body, 'PULS    CC')
        if not self.a_live():
            return self.emit('LDD     <%s' % hi, 'PSHS    D')
        self.emit('LDB     <%s' % lo, 'PSHS    B', 'LDB     <%s' % hi, 'PSHS    B')

    def i_pop(self, a):
        u = a[0].upper()
        if u == 'HL':
            return self.emit('PULS    U')
        if u == 'IX':
            return self.emit('PULS    X')
        if u == 'IY':
            return self.emit('PULS    Y')
        if u == 'AF':
            return self.emit('PULS    CC,A')
        hi, lo = ('ZB', 'ZC') if u == 'BC' else ('ZD', 'ZE')
        if self.flags_live():
            if not self.a_live():
                body = ['LDD     1,S', 'STD     <%s' % hi]
            else:
                body = ['LDB     1,S', 'STB     <%s' % hi, 'LDB     2,S', 'STB     <%s' % lo]
            return self.emit('PSHS    CC', *body, 'PULS    CC', 'LEAS    2,S')
        if not self.a_live():
            return self.emit('PULS    D', 'STD     <%s' % hi)
        self.emit('PULS    B', 'STB     <%s' % hi, 'PULS    B', 'STB     <%s' % lo)

    def i_ex(self, a):
        x, y = a[0].upper(), a[1].upper()
        if (x, y) in (('DE', 'HL'), ('HL', 'DE')):
            return self.wrap(self.keep_a(['LDD     <ZD', 'STU     <ZD', 'TFR     D,U']))
        if x == '(SP)' and y == 'HL':
            off = (1 if self.a_live() else 0) + (1 if self.flags_live() else 0)
            return self.wrap(self.keep_a(['LDD     %d,S' % off, 'STU     %d,S' % off,
                                          'TFR     D,U']))
        raise TransError("EX %s,%s" % (x, y))

    def i_ldir(self, a):
        self.wrap(['JSR     ZLDIR'])

    def i_lddr(self, a):
        self.wrap(['JSR     ZLDDR'])

    def i_cpir(self, a):
        self.emit('JSR     ZCPIR')

    def i_nop(self, a):
        self.emit('NOP')


def load(src):
    with open(src, encoding='utf-8') as f:
        raw = f.read().splitlines()
    return [Line(r, i + 1) for i, r in enumerate(raw)]


def translate_all(srcs, outdir, prefix='x_'):
    files = [(src, load(src)) for src in srcs]
    # 出力フォルダの手書きのファイルに出てくる名前 (そこから呼ばれるルーチン)
    extern = set()
    for name in os.listdir(outdir):
        if name.endswith('.asm') and not name.startswith(prefix) and not name.startswith('gen_'):
            with open(os.path.join(outdir, name), encoding='utf-8') as fi:
                for l in fi:
                    extern |= set(re.findall(r'[A-Za-z_][A-Za-z_0-9]*', strip_comment(l)))
    prog = Program(files, extern)
    total = 0
    for f, (src, lines) in enumerate(files):
        t = Translator()
        try:
            out = t.translate(lines, prog, f)
        except TransError as e:
            raise TransError("%s: %s" % (os.path.basename(src), e))
        dst = os.path.join(outdir, prefix + os.path.basename(src))
        with open(dst, 'w', encoding='utf-8', newline='\r\n') as fo:
            fo.write('; z2m.py が %s から作りました。直接編集しないこと。\n' % os.path.basename(src))
            fo.write('\n'.join(out) + '\n')
        total += len(out)
    return total


def main(argv):
    if len(argv) < 3:
        print("usage: z2m.py 出力フォルダ 入力.asm ...")
        return 2
    try:
        n = translate_all(argv[2:], argv[1])
    except TransError as e:
        print(e)
        return 1
    print("%d ファイル -> %s (%d 行)" % (len(argv) - 2, argv[1], n))
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv))
