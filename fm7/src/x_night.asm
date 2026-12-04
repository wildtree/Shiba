; z2m.py が night.asm から作りました。直接編集しないこと。
; =====================================================================
; night.asm - 夜のボーナス面の暗がり (テキスト面でマスクする)
; =====================================================================
; ここは本体のうしろから C000h に写して動かす (GAME_ENTRY が写す)。
;
; X1 のテキスト面は 80 桁 x 25 行で、1 文字 = 8x8 ドット。フィールドの
; 1 マス (16x8) は 2 文字。文字はいつも空白 (20h) にしておき、属性だけ変える:
;   属性 00h      : 何も出ない (グラフィックが見える)
;   属性 09h      : 反転 + 青 = 空白が青で塗りつぶされる (暗がり)
; 空白を反転させるので、CG ROM のフォントの中身によらない。
; X1 のテキストは黒を出せない (色 0 は透けて見える) ので暗がりは青。
; 計算の上の暗さは PC-8801 版と同じ 3 段階で、
;   00h = 何もない / A5h = 半分暗い / FFh = 暗がり
; 値の大小がそのまま暗さの順なので、明かりは「小さい方を残す」だけで重ねられる。
; 半分暗いマスは、左右の 2 文字のどちらかだけを塗り、行ごとに入れ替える
; (8x8 ドットの市松模様)。
;
; 明るいところ (元の版の DrawNight と同じ考え方):
;   柴犬のまわり、柴犬が印をつけた電柱のまわり、柴犬のなわばり。
; 眠っている犬の zZ と起きている犬の目 (render.asm が NIGHTPOS に位置を残す)
; のマスは抜いておき、暗がりの中でも見えるようにする。
; =====================================================================

TC_HALF         EQU 0xA5
TC_DARK         EQU 0xFF
NM_ATTR         EQU 0x09        ; 反転 / 青

; TEXTINIT / NIGHTOFF / NMOUT は FM-7 では gfx.asm (サブ CPU に描かせる)

; ---------------------------------------------------------------------
; NIGHTSTART - ステージの始まり。夜なら暗がりを全部計算して出す
; ---------------------------------------------------------------------
NIGHTSTART:
        BSR     NIGHTOFF
        LDA     BONUSMODE
        TSTA
        BNE     .zz1
        RTS
.zz1
        LDU     #NM_IND
        LDD     #NM_IND+1
        STD     <ZD
        LDD     #NCELL-1
        STD     <ZB
        LDB     #0
        STB     ,U
        JSR     ZLDIR
        LDU     #NIGHTPOS
        LDB     #NDOG
        STB     <ZB
.np:
        LDB     #0xFF
        STB     ,U
        LEAU    1,U
        LEAU    1,U
        DEC     <ZB
        BNE     .np
        CLRA
        STA     NM_OLDN
        STA     NM_BAND
        INCA
        STA     NM_GEN
        LDX     #DOGS
        LDA     D_X,X
        STA     NM_LPX
        LDA     D_Y,X
        STA     NM_LPY
        BSR     NMLIGHTS
        ; 0 行目から 24 行目まで
        LDD     #FH-1
        STD     <ZD
        BRA     NMROWS

; ---------------------------------------------------------------------
; NIGHTTICK - 1 ティックごと (犬を描いたあと)
;   柴犬のマスが変わったらそのまわりの行、それとは別に毎回 3 行ずつ
;   (9 ティックで 1 周) 計算しなおす。電柱やなわばりの変化は後者で拾う。
; ---------------------------------------------------------------------
NIGHTTICK:
        LDA     BONUSMODE
        TSTA
        BNE     .zz2
        RTS
.zz2
        BSR     NMLIGHTS
        LDX     #DOGS
        LDA     NM_LPX
        CMPA    D_X,X
        BNE     .moved
        LDA     NM_LPY
        CMPA    D_Y,X
        BEQ     .band
.moved:
        LDA     NM_LPY
        ; C = 前の行
        STA     <ZC
        LDA     D_X,X
        STA     NM_LPX
        LDA     D_Y,X
        STA     NM_LPY
        ; B = 今の行
        STA     <ZB
        CMPA    <ZC
        BHS     .ge
        LDB     <ZB
        STB     <ZD
        LDB     <ZC
        STB     <ZE
        BRA     .mm
.ge:
        LDB     <ZC
        STB     <ZD
        LDB     <ZB
        STB     <ZE
.mm:
        ; 上の行 - 3 .. 下の行 + 3
        LDA     <ZD
        SUBA    #3
        BHS     .lo
        CLRA
.lo:
        STA     <ZD
        LDA     <ZE
        ADDA    #3
        CMPA    #FH
        BLO     .hi
        LDA     #FH-1
.hi:
        STA     <ZE
        BSR     NMROWS
.band:
        LDA     NM_BAND
        STA     <ZD
        ADDA    #2
        CMPA    #FH
        BLO     .b1
        LDA     #FH-1
.b1:
        STA     <ZE
        INCA
        CMPA    #FH
        BLO     .b2
        CLRA
.b2:
        STA     NM_BAND
        BSR     NMROWS
        BRA     NMMARKS

; ---------------------------------------------------------------------
; NMROWS - D 行目から E 行目までを計算する
; ---------------------------------------------------------------------
NMROWS:
        LDD     <ZD
        PSHS    D
        LDA     <ZD
        BSR     NMROW
        ; 1 行 5000 サイクルほど。帰線を逃さない
        BSR     VBPOLL
        PULS    D
        STD     <ZD
        LDA     <ZD
        INC     <ZD
        CMPA    <ZE
        BLO     NMROWS
        RTS

; ---------------------------------------------------------------------
; NMLIGHTS - 明かりの一覧 NM_LT を作る
;   1 件 4 バイト (x, y, 明かりの形 2 バイト)。x = FFh で終わり。
;   柴犬が持っている電柱と、柴犬。
; ---------------------------------------------------------------------
NMLIGHTS:
        LDX     #POLES
        LDU     #NM_LT
        LDA     NPOLES
        TSTA
        BEQ     .pl
        STA     <ZB
.lp:
        LDA     PL_OWNER,X
        TSTA
        BNE     .no
        LDA     PL_X,X
        STA     ,U
        LEAU    1,U
        LDA     PL_Y,X
        STA     ,U
        LEAU    1,U
        LDD     #ST_POLE
        STD     <ZD
        LDA     PL_LOCKED,X
        TSTA
        BEQ     .st
        LDD     #ST_LOCK
        STD     <ZD
.st:
        LDB     <ZE
        STB     ,U
        LEAU    1,U
        LDB     <ZD
        STB     ,U
        LEAU    1,U
.no:
        LDD     #PL_SIZE
        STD     <ZD
        LDD     <ZD
        LEAX    D,X
        DEC     <ZB
        BNE     .lp
.pl:
        LDX     #DOGS
        LDA     D_X,X
        STA     ,U
        LEAU    1,U
        LDA     D_Y,X
        STA     ,U
        LEAU    1,U
        LDB     #ST_PLAYER & 0xFF
        STB     ,U
        LEAU    1,U
        LDB     #ST_PLAYER >> 8
        STB     ,U
        LEAU    1,U
        LDB     #0xFF
        STB     ,U
        RTS

; 明かりの形: 縦の距離 |dy| = 0..3 ごとに (市松の半幅, 明るい半幅)。FFh = なし
;   元の版の半径 (柴犬 64 / 電柱 36 / 印を固めた電柱 44 ドット) から、
;   暗さ 0.25 以下を明るい、0.75 以下を市松にしたもの。
ST_PLAYER:
        DB      3,2, 3,2, 3,1, 2,0xFF
ST_POLE:
        DB      2,1, 1,1, 0,0xFF, 0xFF,0xFF
ST_LOCK:
        DB      2,1, 2,1, 1,0xFF, 0xFF,0xFF

; ---------------------------------------------------------------------
; NMROW - A 行目の暗さを計算して NM_MASK とテキスト面に書く
; ---------------------------------------------------------------------
NMROW:
        STA     NM_Y
        STU     <ZH
        STA     <ZL
        LDU     <ZH
        STU     <ZH
        LDB     #0
        STB     <ZH
        LDU     <ZH
        TFR     U,D
        LEAU    D,U
        TFR     U,D
        LEAU    D,U
        TFR     U,D
        LEAU    D,U
        TFR     U,D
        LEAU    D,U
        TFR     U,D
        LEAU    D,U
        ; 配列の行の先頭 (y * 32)
        TFR     U,D
        EXG     A,B
        STD     NM_RO
        ; --- なわばり: 柴犬のマスは明るい、ほかは暗い ---
        LDD     #NM_MASK
        STD     <ZD
        LDD     <ZD
        LEAU    D,U
        LDD     <ZD
        STU     <ZD
        TFR     D,U
        LDD     NM_RO
        EXG     A,B
        TFR     D,U
        LDD     #ARR_TERR
        STD     <ZB
        LDD     <ZB
        LEAU    D,U
        LDB     #FW
        STB     <ZB
.base:
        LDA     ,U
        ; 柴犬 (0) だけ桁あふれする
        SUBA    #1
        PSHS    A
        SBCA    ,S+
        ; 柴犬 00h / ほか FFh
        EORA    #0xFF
        STA     [ZD]
        LEAU    1,U
        INC     <ZE
        BNE     .zz3
        INC     <ZD
.zz3
        DEC     <ZB
        BNE     .base
        ; --- 明かり ---
        LDX     #NM_LT
.lt:
        LDA     0,X
        CMPA    #0xFF
        BEQ     .out
        LDA     NM_Y
        SUBA    1,X
        BHS     .pos
        NEGA
.pos:
        CMPA    #4
        BHS     .next
        ASLA
        ADDA    2,X
        STU     <ZH
        STA     <ZL
        LDU     <ZH
        LDA     3,X
        ADCA    #0
        STU     <ZH
        STA     <ZH
        LDU     <ZH
        LDA     ,U
        LDB     #TC_HALF
        STB     <ZC
        BSR     NMSPAN
        LEAU    1,U
        LDA     ,U
        LDB     #0
        STB     <ZC
        BSR     NMSPAN
.next:
        LDD     #4
        STD     <ZD
        LDD     <ZD
        LEAX    D,X
        BRA     .lt
        ; --- テキスト面へ (印のマスは抜く) ---
.out:
        LDA     NM_Y
        STU     <ZH
        STA     <ZL
        LDU     <ZH
        STU     <ZH
        LDB     #0
        STB     <ZH
        LDU     <ZH
        ; HL = テキストの行
        BSR     NMTROW
        PSHS    CC
        LDD     <ZD
        STU     <ZD
        TFR     D,U
        PULS    CC
        PSHS    CC
        LDD     NM_RO
        EXG     A,B
        TFR     D,U
        PULS    CC
        PSHS    CC
        LDD     #NM_MASK
        STD     <ZB
        PULS    CC
        TFR     U,D
        ADDD    <ZB
        TFR     D,U
        PSHS    CC
        LDA     #FW
        PULS    CC
.o:
        PSHS    CC,A
        TFR     U,D
        EORA    #NM_PGX
        STU     <ZH
        STA     <ZH
        LDU     <ZH
        ; 印
        LDB     ,U
        STB     <ZC
        EORA    #NM_PGX
        STU     <ZH
        STA     <ZH
        LDU     <ZH
        CLRA
        CMPA    <ZC
        BNE     .put
        LDA     ,U
.put:
        BSR     NMOUT
        INC     <ZE
        BNE     .zz4
        INC     <ZD
.zz4
        INC     <ZE
        BNE     .zz5
        INC     <ZD
.zz5
        LEAU    1,U
        PULS    CC,A
        DECA
        BNE     .o
        RTS

; ---------------------------------------------------------------------
; NMSPAN - 今の行の (IX+0) - A .. (IX+0) + A 桁を C 以下の暗さにする
;   A = FFh なら何もしない。HL / IX はそのまま。
; ---------------------------------------------------------------------
NMSPAN:
        CMPA    #0xFF
        BNE     .zz6
        RTS
.zz6
        PSHS    U
        STA     <ZB
        LDA     0,X
        SUBA    <ZB
        BHS     .x0
        CLRA
.x0:
        ; 左端
        STA     <ZE
        LDA     0,X
        ADDA    <ZB
        CMPA    #FW
        BLO     .x1
        LDA     #FW-1
.x1:
        SUBA    <ZE
        INCA
        ; 桁数
        STA     <ZB
        LDD     NM_RO
        EXG     A,B
        TFR     D,U
        LDB     #0
        STB     <ZD
        LDD     <ZD
        LEAU    D,U
        LDD     #NM_MASK
        STD     <ZD
        LDD     <ZD
        LEAU    D,U
.lp:
        LDA     ,U
        CMPA    <ZC
        BLO     .keep
        LDB     <ZC
        STB     ,U
.keep:
        LEAU    1,U
        DEC     <ZB
        BNE     .lp
        PULS    U
        RTS

; ---------------------------------------------------------------------
; NMTROW - HL = 行 (0..24) -> HL = テキスト面の属性の行の先頭 (2000h + y * 80)。
;   NM_PAR に行の偶奇を残す。BC を壊す
; NMTADDR - HL = マスの番号 (y * 32 + x) -> DE = テキスト面の属性のアドレス
;   HL はそのまま。A / BC を壊す
; ---------------------------------------------------------------------
NMTROW:
        TFR     U,D
        TFR     B,A
        ANDA    #1
        PSHS    CC
        STA     NM_PAR
        PULS    CC
        ; FM-7: 行 * 256 (+ 2 * 桁)。NMOUT が行と桁に戻す
        PSHS    CC
        STU     <ZH
        STU     <ZH
        LDB     <ZL
        STB     <ZH
        LDU     <ZH
        PULS    CC
        PSHS    CC
        STU     <ZH
        LDB     #0
        STB     <ZL
        LDU     <ZH
        PULS    CC
        RTS

NMTADDR:
        PSHS    U
        TFR     U,D
        TFR     B,A
        ANDA    #CSTRIDE-1
        ASLA
        ; x * 2
        PSHS    CC,A
        PSHS    A
        TFR     U,D
        LEAU    D,U
        PULS    A
        PSHS    A
        TFR     U,D
        LEAU    D,U
        PULS    A
        PSHS    A
        TFR     U,D
        LEAU    D,U
        PULS    A
        STU     <ZH
        STU     <ZH
        LDB     <ZH
        STB     <ZL
        LDU     <ZH
        ; y
        STU     <ZH
        LDB     #0
        STB     <ZH
        LDU     <ZH
        BSR     NMTROW
        PULS    CC,A
        STA     <ZE
        LDB     #0
        STB     <ZD
        LDD     <ZD
        LEAU    D,U
        LDD     <ZD
        STU     <ZD
        TFR     D,U
        PULS    U
        RTS

; ---------------------------------------------------------------------
; NMMARKS - zZ と目の印のマスを抜く / 印がいなくなったマスを戻す
;   NIGHTPOS には render.asm が犬ごとに印を描いた位置 (ドット行, バイト列)
;   を残している。読んだら FFh にしておく。
; ---------------------------------------------------------------------
NMMARKS:
        LDA     NM_GEN
        INCA
        BNE     .g
        INCA
.g:
        STA     NM_GEN
        CLRA
        STA     NM_NEWN
        LDU     #NM_NEW
        TFR     U,D
        EXG     A,B
        STD     NM_NEWP
        LDU     #NIGHTPOS
        LDB     #NDOG
        STB     <ZB
.dog:
        LDA     ,U
        CMPA    #0xFF
        BEQ     .nodog
        LDB     #0xFF
        STB     ,U
        LDB     <ZC
        PSHS    B
        LDB     <ZB
        PSHS    B
        PSHS    U
        ; ドット行
        STA     <ZD
        LEAU    1,U
        ; バイト列
        LDB     ,U
        STB     <ZE
        ; 行: y/8 .. (y+7)/8   桁: x/2 .. (x+1)/2
        LDA     <ZD
        LSRA
        BCC     .zz7
        ORA     #0x80
.zz7
        LSRA
        BCC     .zz8
        ORA     #0x80
.zz8
        LSRA
        BCC     .zz9
        ORA     #0x80
.zz9
        ANDA    #0x1F
        STA     NM_R0
        LDA     <ZD
        ADDA    #7
        LSRA
        BCC     .zz10
        ORA     #0x80
.zz10
        LSRA
        BCC     .zz11
        ORA     #0x80
.zz11
        LSRA
        BCC     .zz12
        ORA     #0x80
.zz12
        ANDA    #0x1F
        CMPA    #FH
        BLO     .r1
        LDA     #FH-1
.r1:
        STA     NM_R1
        LDA     <ZE
        LSRA
        STA     NM_C0
        LDA     <ZE
        INCA
        LSRA
        CMPA    #FW
        BLO     .c1
        LDA     #FW-1
.c1:
        STA     NM_C1
        LDA     NM_R0
.rl:
        STA     NM_RC
        LDA     NM_C0
.cl:
        STA     NM_CC
        STU     <ZH
        STA     <ZL
        LDU     <ZH
        LDA     NM_RC
        STU     <ZH
        LDB     #0
        STB     <ZH
        LDU     <ZH
        ; HL = 行 * 32 + 桁
        PSHS    U
        STU     <ZH
        STA     <ZL
        LDU     <ZH
        PSHS    A
        TFR     U,D
        LEAU    D,U
        PULS    A
        PSHS    A
        TFR     U,D
        LEAU    D,U
        PULS    A
        PSHS    A
        TFR     U,D
        LEAU    D,U
        PULS    A
        PSHS    A
        TFR     U,D
        LEAU    D,U
        PULS    A
        PSHS    A
        TFR     U,D
        LEAU    D,U
        PULS    A
        PULS    B
        STB     <ZD
        PULS    B
        STB     <ZE
        LDB     #0
        STB     <ZD
        PSHS    A
        LDD     <ZD
        LEAU    D,U
        PULS    A
        BSR     NMMARK
        LDA     NM_C1
        STA     <ZC
        LDA     NM_CC
        CMPA    <ZC
        INCA
        BLO     .cl
        LDA     NM_R1
        STA     <ZC
        LDA     NM_RC
        CMPA    <ZC
        INCA
        BLO     .rl
        PULS    U
        PULS    D
        STD     <ZB
.nodog:
        LEAU    1,U
        LEAU    1,U
        DEC     <ZB
        BNE     .dog
        ; --- 前の印のうち、今回の印でないマスを戻す ---
        LDA     NM_OLDN
        TSTA
        BEQ     .swap
        STA     <ZB
        LDU     #NM_OLD
.old:
        LDB     ,U
        STB     <ZE
        LEAU    1,U
        LDB     ,U
        STB     <ZD
        LEAU    1,U
        PSHS    U
        LDD     <ZB
        PSHS    D
        ; HL = マスの番号
        LDD     <ZD
        STU     <ZD
        TFR     D,U
        LDD     #NM_IND
        STD     <ZD
        LDD     <ZD
        LEAU    D,U
        LDA     NM_GEN
        CMPA    ,U
        BEQ     .still
        PSHS    CC
        LDB     #0
        STB     ,U
        PULS    CC
        PSHS    CC
        LDD     #NM_MASK-NM_IND
        STD     <ZD
        PULS    CC
        PSHS    CC
        LDD     <ZD
        LEAU    D,U
        PULS    CC
        ; そのマスの暗さ
        PSHS    CC
        LDA     ,U
        PULS    CC
        PSHS    CC
        LDB     #((-NM_MASK)>>8)&0xFF
        STB     <ZD
        LDB     #(-NM_MASK)&0xFF
        STB     <ZE
        PULS    CC
        PSHS    A
        TFR     U,D
        ADDD    <ZD
        TFR     D,U
        PULS    A
        PSHS    CC,A
        BSR     NMTADDR
        PULS    CC,A
        BSR     NMOUT
.still:
        PULS    D
        STD     <ZB
        PULS    U
        DEC     <ZB
        BNE     .old
.swap:
        LDA     NM_NEWN
        STA     NM_OLDN
        LDU     #NM_NEW
        LDD     #NM_OLD
        STD     <ZD
        LDD     #NDOG*4*2
        STD     <ZB
        JSR     ZLDIR
        RTS

; ---------------------------------------------------------------------
; NMLITNOW - D = ドット行, E = バイト列 の印 (16x8) のマスの暗がりをいま抜く
;   FM-7: 暗がりはサブ CPU が VRAM に塗るので、NMMARKS (フレームの最後) を
;   待つと、動いている犬の印は毎回まだ暗いマスに描かれて見えない。描く前に
;   抜いて (NMOUT 0 -> 描き直しの印がつき、DRAWSPR_C が描く直前に描き直す)、
;   NM_IND にも印をつけて、このあとの NMROW が暗くし直さないようにする。
;   NMMARKS は同じマスをあらためて印にする。DE / IX はそのまま
; ---------------------------------------------------------------------
NMLITNOW:
        LDD     <ZD
        PSHS    D
        LDA     <ZD
        LSRA
        BCC     .zz13
        ORA     #0x80
.zz13
        LSRA
        BCC     .zz14
        ORA     #0x80
.zz14
        LSRA
        BCC     .zz15
        ORA     #0x80
.zz15
        ANDA    #0x1F
        STA     NM_R0
        LDA     <ZD
        ADDA    #7
        LSRA
        BCC     .zz16
        ORA     #0x80
.zz16
        LSRA
        BCC     .zz17
        ORA     #0x80
.zz17
        LSRA
        BCC     .zz18
        ORA     #0x80
.zz18
        ANDA    #0x1F
        CMPA    #FH
        BLO     .r1
        LDA     #FH-1
.r1:
        STA     NM_R1
        LDA     <ZE
        LSRA
        STA     NM_C0
        LDA     <ZE
        INCA
        LSRA
        CMPA    #FW
        BLO     .c1
        LDA     #FW-1
.c1:
        STA     NM_C1
        LDA     NM_R0
.rl:
        STA     NM_RC
        LDA     NM_C0
.cl:
        STA     NM_CC
        LDA     NM_RC
        STU     <ZH
        STA     <ZL
        LDU     <ZH
        STU     <ZH
        LDB     #0
        STB     <ZH
        LDU     <ZH
        TFR     U,D
        LEAU    D,U
        TFR     U,D
        LEAU    D,U
        TFR     U,D
        LEAU    D,U
        TFR     U,D
        LEAU    D,U
        TFR     U,D
        LEAU    D,U
        LDA     NM_CC
        STA     <ZE
        LDB     #0
        STB     <ZD
        ; HL = 行 * 32 + 桁
        LDD     <ZD
        LEAU    D,U
        PSHS    U
        LDD     #NM_IND
        STD     <ZD
        LDD     <ZD
        LEAU    D,U
        LDA     NM_GEN
        STA     ,U
        PULS    U
        BSR     NMTADDR
        CLRA
        BSR     NMOUT
        LDA     NM_C1
        STA     <ZC
        LDA     NM_CC
        CMPA    <ZC
        INCA
        BLO     .cl
        LDA     NM_R1
        STA     <ZC
        LDA     NM_RC
        CMPA    <ZC
        INCA
        BLO     .rl
        PULS    D
        STD     <ZD
        RTS

; NMMARK - HL = マスの番号 を印のマスにする (テキストを抜いて一覧に足す)
NMMARK:
        PSHS    U
        LDD     #NM_IND
        STD     <ZD
        LDD     <ZD
        LEAU    D,U
        LDA     NM_GEN
        STA     ,U
        PULS    U
        BSR     NMTADDR
        CLRA
        BSR     NMOUT
        LDD     <ZD
        STU     <ZD
        TFR     D,U
        LDD     NM_NEWP
        EXG     A,B
        TFR     D,U
        LDB     <ZE
        STB     ,U
        LEAU    1,U
        LDB     <ZD
        STB     ,U
        LEAU    1,U
        TFR     U,D
        EXG     A,B
        STD     NM_NEWP
        LDU     #NM_NEWN
        INC     ,U
        RTS

; ---------------------------------------------------------------------
; 変数 (ここもメイン RAM の裏側)
; ---------------------------------------------------------------------
NM_Y:
        DB      0
NM_PAR:
        DB      0
NM_RO:
        DWL     0
NM_LPX:
        DB      0
NM_LPY:
        DB      0
NM_BAND:
        DB      0
NM_GEN:
        DB      0
NM_R0:
        DB      0
NM_R1:
        DB      0
NM_C0:
        DB      0
NM_C1:
        DB      0
NM_RC:
        DB      0
NM_CC:
        DB      0
NM_NEWN:
        DB      0
NM_NEWP:
        DWL     0
NM_OLDN:
        DB      0
NM_NEW:
        DS      NDOG*4*2
NM_OLD:
        DS      NDOG*4*2
NM_LT:
        DS      (NPOLE+2)*4
