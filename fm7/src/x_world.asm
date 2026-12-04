; z2m.py が world.asm から作りました。直接編集しないこと。
; =====================================================================
; world.asm - 乱数・算術・マスの判定・三角形の判定
; =====================================================================

; ---------------------------------------------------------------------
; 乱数 (16bit の xorshift 風。1 回の呼び出しで 1 バイト取れる)
; ---------------------------------------------------------------------
RANDB:
        PSHS    U
        LDD     <ZD
        PSHS    D
        LDD     RNGSEED
        EXG     A,B
        TFR     D,U
        TFR     U,D
        RORA
        TFR     U,D
        TFR     B,A
        RORA
        STU     <ZH
        EORA    <ZH
        ANDCC   #0xFE
        STU     <ZH
        STA     <ZH
        LDU     <ZH
        TFR     U,D
        TFR     B,A
        RORA
        TFR     U,D
        RORA
        STU     <ZH
        EORA    <ZL
        STU     <ZH
        STA     <ZL
        LDU     <ZH
        STU     <ZH
        EORA    <ZH
        STU     <ZH
        STA     <ZH
        LDU     <ZH
        TFR     U,D
        EXG     A,B
        STD     RNGSEED
        TFR     U,D
        TFR     B,A
        PULS    B
        STB     <ZD
        PULS    B
        STB     <ZE
        PULS    U
        RTS

; RANDMOD - 0..A-1 の乱数 -> A
RANDMOD:
        ; 引き算をくり返すと法が小さいとき 80 回以上まわってしまうので、
        ; 8 回の「寄せて引く」割り算で余りを出す。
        TSTA
        BNE     .zz1
        RTS
.zz1
        LDB     <ZC
        PSHS    B
        LDB     <ZB
        PSHS    B
        LDB     <ZE
        PSHS    B
        LDB     <ZD
        PSHS    B
        ; C = 法
        STA     <ZC
        ; A = 乱数 0..255
        BSR     RANDB
        STA     <ZE
        LDA     <ZC
        CMPA    #0x81
        BLO     .div
        ; 法が 129 以上なら引き算 1 回で足りる
        LDA     <ZE
        CMPA    <ZC
        BLO     .fin
        SUBA    <ZC
        BRA     .fin
.div:
        LDA     <ZE
        LDB     #8
        STB     <ZB
        ; D = 余り
        LDB     #0
        STB     <ZD
.lp:
        ; 上の桁を carry へ
        ASLA
        STA     <ZE
        LDA     <ZD
        ; 余り = 余り*2 + carry
        ROLA
        CMPA    <ZC
        BLO     .nosub
        SUBA    <ZC
.nosub:
        STA     <ZD
        LDA     <ZE
        DEC     <ZB
        BNE     .lp
        LDA     <ZD
.fin:
        PULS    B
        STB     <ZD
        PULS    B
        STB     <ZE
        PULS    B
        STB     <ZB
        PULS    B
        STB     <ZC
        RTS

; ---------------------------------------------------------------------
; MULS88 - 符号付き 8bit x 8bit -> 16bit
;   入力: B, C / 出力: HL / 壊す: A, BC, DE
; ---------------------------------------------------------------------
MULS88:
        CLRA
        STA     MUL_SGN
        LDA     <ZB
        TSTA
        BPL     .bpos
        NEGA
        STA     <ZB
        LDA     #1
        STA     MUL_SGN
.bpos:
        LDA     <ZC
        TSTA
        BPL     .cpos
        NEGA
        STA     <ZC
        LDA     MUL_SGN
        EORA    #1
        STA     MUL_SGN
.cpos:
        LDU     #0
        LDB     #0
        STB     <ZD
        LDB     <ZC
        STB     <ZE
        LDA     <ZB
        TSTA
        BEQ     .zero
        LDB     #8
        STB     <ZB
.lp:
        PSHS    A
        TFR     U,D
        LEAU    D,U
        PULS    A
        ASLA
        BCC     .zz2
        ORA     #1
.zz2
        BHS     .skip
        PSHS    A
        LDD     <ZD
        LEAU    D,U
        PULS    A
.skip:
        DEC     <ZB
        BNE     .lp
.zero:
        LDA     MUL_SGN
        TSTA
        BNE     .zz3
        RTS
.zz3
        CLRA
        STU     <ZH
        SUBA    <ZL
        STU     <ZH
        STA     <ZL
        LDU     <ZH
        PSHS    A
        SBCA    ,S+
        STU     <ZH
        SUBA    <ZH
        STU     <ZH
        STA     <ZH
        LDU     <ZH
        RTS

; ---------------------------------------------------------------------
; MULU88 - 符号なし 8bit x 8bit -> 16bit
;   入力: B, C / 出力: HL / 壊す: A, BC, DE
; ---------------------------------------------------------------------
MULU88:
        LDU     #0
        LDB     #0
        STB     <ZD
        LDB     <ZC
        STB     <ZE
        LDA     <ZB
        TSTA
        BNE     .zz4
        RTS
.zz4
        LDB     #8
        STB     <ZB
.lp:
        PSHS    A
        TFR     U,D
        LEAU    D,U
        PULS    A
        ASLA
        BCC     .zz5
        ORA     #1
.zz5
        BHS     .skip
        PSHS    A
        LDD     <ZD
        LEAU    D,U
        PULS    A
.skip:
        DEC     <ZB
        BNE     .lp
        RTS

; ---------------------------------------------------------------------
; SEXT - A を符号付きで 16bit に伸ばす -> HL
; ---------------------------------------------------------------------
SEXT:
        STU     <ZH
        STA     <ZL
        LDU     <ZH
        ASLA
        PSHS    A
        SBCA    ,S+
        STU     <ZH
        STA     <ZH
        LDU     <ZH
        RTS

; ---------------------------------------------------------------------
; ABS16 - HL の絶対値
; ---------------------------------------------------------------------
ABS16:
        STU     <ZH
        LDB     <ZH
        BITB    #(1<<(7))
        BNE     .zz6
        RTS
.zz6
        CLRA
        STU     <ZH
        SUBA    <ZL
        STU     <ZH
        STA     <ZL
        LDU     <ZH
        PSHS    A
        SBCA    ,S+
        STU     <ZH
        SUBA    <ZH
        STU     <ZH
        STA     <ZH
        LDU     <ZH
        RTS

; ---------------------------------------------------------------------
; MANHATTAN - |x1-x2| + |y1-y2| -> A
;   入力: B,C = 1 点目  D,E = 2 点目
; ---------------------------------------------------------------------
MANHATTAN:
        LDA     <ZB
        SUBA    <ZD
        BPL     .p1
        NEGA
.p1:
        STA     MAN_T
        LDA     <ZC
        SUBA    <ZE
        BPL     .p2
        NEGA
.p2:
        PSHS    U
        LDU     #MAN_T
        ADDA    ,U
        PULS    U
        RTS

; ---------------------------------------------------------------------
; CELLFREE - マス (x,y) が空いているか (範囲内 / 電柱なし / 道路でない /
;            なわばりでない)
;   入力: B = x, C = y / 出力: A != 0 なら空いている
; ---------------------------------------------------------------------
CELLFREE:
        LDA     <ZB
        CMPA    #FW
        BHS     .no
        LDA     <ZC
        CMPA    #FH
        BHS     .no
        LDU     #LANEOF
        LDB     #0
        STB     <ZD
        LDB     <ZC
        STB     <ZE
        LDD     <ZD
        LEAU    D,U
        LDA     ,U
        TSTA
        BNE     .no
        LDB     #((ARR_POLEAT)>>8)&0xFF
        STB     <ZD
        LDB     #(ARR_POLEAT)&0xFF
        STB     <ZE
        BSR     CELLPTR
        LDA     ,U
        INCA
        BNE     .no
        LDB     #((ARR_TERR)>>8)&0xFF
        STB     <ZD
        LDB     #(ARR_TERR)&0xFF
        STB     <ZE
        BSR     CELLPTR
        LDA     ,U
        INCA
        BNE     .no
        LDA     #1
        RTS
.no:
        CLRA
        RTS

; ---------------------------------------------------------------------
; CANENTER - 犬が (x,y) に入れるか
;   入力: IY = 犬, B = x, C = y / 出力: A != 0 なら入れる
; ---------------------------------------------------------------------
CANENTER:
        LDA     <ZB
        CMPA    #FW
        BHS     .no
        LDA     <ZC
        CMPA    #FH
        BHS     .no
        LDB     #((ARR_POLEAT)>>8)&0xFF
        STB     <ZD
        LDB     #(ARR_POLEAT)&0xFF
        STB     <ZE
        BSR     CELLPTR
        LDA     ,U
        INCA
        ; 電柱には入れない
        BNE     .no
        LDB     #((ARR_TERR)>>8)&0xFF
        STB     <ZD
        LDB     #(ARR_TERR)&0xFF
        STB     <ZE
        BSR     CELLPTR
        LDA     ,U
        INCA
        ; なわばりでない
        BEQ     .yes
        DECA
        STA     <ZE
        LDA     D_TERRID,Y
        CMPA    <ZE
        ; 自分のなわばり
        BEQ     .yes
        LDA     D_FLAGS,Y
        ANDA    #DF_BOSS
        ; ボスは踏み越える
        BNE     .yes
        LDA     D_PASST,Y
        ORA     D_PASST+1,Y
        ; 巻物の効果中
        BNE     .yes
.no:
        CLRA
        RTS
.yes:
        LDA     #1
        RTS

; ---------------------------------------------------------------------
; TRYMOVE - 犬を方向 A へ 1 歩動かす
;   入力: IY = 犬, A = 方向 / 出力: A != 0 なら動けた
; ---------------------------------------------------------------------
TRYMOVE:
        STA     D_DIR,Y
        STA     <ZE
        LDB     #0
        STB     <ZD
        LDU     #DIRDX
        LDD     <ZD
        LEAU    D,U
        LDA     ,U
        ADDA    D_X,Y
        STA     <ZB
        LDU     #DIRDY
        LDD     <ZD
        LEAU    D,U
        LDA     ,U
        ADDA    D_Y,Y
        STA     <ZC
        LDB     <ZC
        PSHS    B
        LDB     <ZB
        PSHS    B
        BSR     CANENTER
        PULS    B
        STB     <ZB
        PULS    B
        STB     <ZC
        TSTA
        BNE     .ok
        CLRA
        RTS
.ok:
        LDA     D_X,Y
        STA     D_FROMX,Y
        LDA     D_Y,Y
        STA     D_FROMY,Y
        LDB     <ZB
        STB     D_X,Y
        LDB     <ZC
        STB     D_Y,Y
        LDA     D_FLAGS,Y
        ORA     #DF_MOVING
        EORA    #DF_STEPFLIP
        STA     D_FLAGS,Y
        LDB     #0
        STB     D_MOVET,Y
        LDA     #1
        RTS

; ---------------------------------------------------------------------
; STARTPEE - 電柱 A におしっこを始める
; ---------------------------------------------------------------------
STARTPEE:
        STA     D_PEEPOLE,Y
        LDU     #PEEFRAMES
        LDA     D_FLAGS,Y
        ANDA    #DF_BOSS
        BEQ     .normal
        LDU     #BOSSPEEFRAMES
.normal:
        LDA     D_BONET,Y
        ORA     D_BONET+1,Y
        BEQ     .full
        STU     <ZH
        LSR     <ZH
        LDU     <ZH
        STU     <ZH
        ROR     <ZL
        LDU     <ZH
.full:
        STU     <ZH
        LDB     <ZL
        STB     D_PEET,Y
        STU     <ZH
        LDB     <ZH
        STB     D_PEET+1,Y
        STU     <ZH
        LDB     <ZL
        STB     D_PEETOTAL,Y
        STU     <ZH
        LDB     <ZH
        STB     D_PEETOTAL+1,Y
        ; 柴犬なら最初のしずくをすぐ鳴らす (元の版は _dripT = 0)
        LDA     D_FLAGS,Y
        ANDA    #DF_PLAYER
        BNE     .zz7
        RTS
.zz7
        CLRA
        STA     DRIPT
        RTS

; =====================================================================
; chain (おしっこ済みでまだなわばりになっていない電柱) の操作
; =====================================================================

; CHAINGET - A 番目 (0..2) の電柱 -> A
CHAINGET:
        TSTA
        BNE     .g1
        LDA     D_CHAIN,Y
        RTS
.g1:
        DECA
        BNE     .g2
        LDA     D_CHAIN+1,Y
        RTS
.g2:
        LDA     D_CHAIN+2,Y
        RTS

; CHAINSET - A 番目 (0..2) に E を入れる
CHAINSET:
        TSTA
        BNE     .s1
        LDB     <ZE
        STB     D_CHAIN,Y
        RTS
.s1:
        DECA
        BNE     .s2
        LDB     <ZE
        STB     D_CHAIN+1,Y
        RTS
.s2:
        LDB     <ZE
        STB     D_CHAIN+2,Y
        RTS

; CHAINHAS - 電柱 A が chain にあるか / 出力: A != 0 なら「ある」
CHAINHAS:
        STA     <ZC
        LDB     #0
        STB     <ZB
.lp:
        LDA     <ZB
        CMPA    D_CHAINN,Y
        BHS     .no
        LDA     <ZB
        BSR     CHAINGET
        CMPA    <ZC
        BEQ     .yes
        INC     <ZB
        BRA     .lp
.no:
        CLRA
        RTS
.yes:
        LDA     #1
        RTS

; CHAINREM - 電柱 C を chain から取り除く
CHAINREM:
        ; 読み位置
        LDB     #0
        STB     <ZB
        ; 書き位置
        LDB     #0
        STB     <ZD
.lp:
        LDA     <ZB
        CMPA    D_CHAINN,Y
        BHS     .fin
        LDA     <ZB
        BSR     CHAINGET
        CMPA    <ZC
        BEQ     .skip
        STA     <ZE
        LDA     <ZD
        BSR     CHAINSET
        INC     <ZD
.skip:
        INC     <ZB
        BRA     .lp
.fin:
        LDA     <ZD
        STA     D_CHAINN,Y
        RTS

; CHAINADD - chain の末尾に電柱 A を足す (同じものは入れ直す)
CHAINADD:
        STA     <ZC
        BSR     CHAINREM
        LDA     D_CHAINN,Y
        CMPA    #3
        BLO     .ok
        ; いっぱいなら先頭を捨てる
        LDA     D_CHAIN+1,Y
        STA     D_CHAIN,Y
        LDA     D_CHAIN+2,Y
        STA     D_CHAIN+1,Y
        LDA     #2
        STA     D_CHAINN,Y
.ok:
        LDB     <ZC
        STB     <ZE
        LDA     D_CHAINN,Y
        BSR     CHAINSET
        LDA     D_CHAINN,Y
        INCA
        STA     D_CHAINN,Y
        RTS

; CHAINDROP - chain を空にして、自分が付けた未ロックの印を消す
CHAINDROP:
        LDA     D_CHAINN,Y
        TSTA
        BEQ     .done
        LDB     #0
        STB     <ZC
.lp:
        LDA     <ZC
        CMPA    D_CHAINN,Y
        BHS     .done
        LDD     <ZB
        PSHS    D
        LDA     <ZC
        BSR     CHAINGET
        BSR     POLEPTR
        PSHS    U
        PULS    X
        LDA     PL_LOCKED,X
        TSTA
        BNE     .keep
        LDA     PL_OWNER,X
        CMPA    D_TERRID,Y
        BNE     .keep
        LDB     #0xFF
        STB     PL_OWNER,X
        LDB     PL_X,X
        STB     <ZB
        LDB     PL_Y,X
        STB     <ZC
        BSR     MARKDIRTY
.keep:
        PULS    D
        STD     <ZB
        INC     <ZC
        BRA     .lp
.done:
        LDB     #0
        STB     D_CHAINN,Y
        RTS

; =====================================================================
; 三角形の判定 (元の C# 版の Evaluate)
; =====================================================================
; 入力: TRI_AX..TRI_CY, EVAL_ID, EVAL_STEAL,
;       EVAL_COLLECT (0 = AI の下見。箱が大きいと概算 / 1 = 本番。マスを集める /
;                     2 = 正確に数えるだけ)
; 出力: EV_N = 新しく取れるマス数 (0 なら作れない)
;       ARR_INTRI: bit0 = 三角形の内側, bit2 = 辺または頂点の上, bit3 = 今回取るマス
;                  bit4..6 = 辺 0..2 の外側か辺の上 (EVALCROSS が使う)
;       EVAL_COLLECT = 1 なら ARR_FILLQ に取れるマスの添字を積む
; =====================================================================

EVALUATE:
        ; 面積の 2 倍 = (Bx-Ax)*(Cy-Ay) - (By-Ay)*(Cx-Ax)
        BSR     TRIAREA
        TFR     U,D
        STU     <ZH
        ORA     <ZL
        BNE     .notline
        LDU     #0
        TFR     U,D
        EXG     A,B
        STD     EV_N
        RTS
.notline:
        STU     <ZH
        LDB     <ZH
        BITB    #(1<<(7))
        BEQ     .pos
        ; 負なら B と C を入れ替えて正にする
        LDA     TRI_BX
        STA     <ZB
        LDA     TRI_CX
        STA     TRI_BX
        LDA     <ZB
        STA     TRI_CX
        LDA     TRI_BY
        STA     <ZB
        LDA     TRI_CY
        STA     TRI_BY
        LDA     <ZB
        STA     TRI_CY
        BSR     TRIAREA
.pos:
        STU     <ZH
        LDB     <ZL
        STB     EV_AREA
        LDB     <ZH
        STB     EV_AREA+1
        BSR     TRIBOX
        ; --- AI の下見 (EVAL_COLLECT = 0) で箱が大きいときは概算で済ませる ---
        ; 本番 (なわばりを取るとき) は必ず正確に数える。
        LDA     EVAL_COLLECT
        TSTA
        BNE     .exact
        LDA     EV_X1
        STA     <ZB
        LDA     EV_X0
        NEGA
        ADDA    <ZB
        ; 横のマス数
        INCA
        STA     <ZB
        LDA     EV_Y1
        STA     <ZC
        LDA     EV_Y0
        NEGA
        ADDA    <ZC
        ; 縦のマス数
        INCA
        STA     <ZC
        ; HL = 箱のマス数
        BSR     MULU88
        LDD     #EVALQUICK
        STD     <ZD
        CLRA
        TFR     U,D
        SUBD    <ZD
        TFR     D,U
        ; 小さいので正確に
        BLO     .exact
        ; 大きい三角形は「面積の半分くらい取れる」とみなす
        LDD     EV_AREA
        EXG     A,B
        TFR     D,U
        STU     <ZH
        LSR     <ZH
        LDU     <ZH
        STU     <ZH
        ROR     <ZL
        LDU     <ZH
        TFR     U,D
        EXG     A,B
        STD     EV_N
        CLRA
        STA     EVAL_OTHER
        RTS
.exact:
        ; 3 つの辺について外積の符号を調べる。3 回目で数える
        CLRA
        BSR     EVALPASS
        LDA     #1
        BSR     EVALPASS
        LDA     #2
        BSR     EVALPASS
        ; 作れそうなら、細い三角形がほかのなわばりをすり抜けていないかも見る
        LDD     EV_N
        EXG     A,B
        TFR     D,U
        TFR     U,D
        STU     <ZH
        ORA     <ZL
        BNE     .zz8
        RTS
.zz8
        LDA     EVAL_STEAL
        TSTA
        ; ボス犬はなわばりごと奪うので見ない
        BEQ     .zz9
        RTS
.zz9
        BRA     EVALCROSS

; ---------------------------------------------------------------------
; TRIAREA - TRI_* から辺のベクトルと面積の 2 倍 (HL) を求める
; ---------------------------------------------------------------------
TRIAREA:
        LDA     TRI_BX
        LDU     #TRI_AX
        SUBA    ,U
        STA     EV_UX
        LDA     TRI_BY
        LDU     #TRI_AY
        SUBA    ,U
        STA     EV_UY
        LDA     TRI_CX
        LDU     #TRI_BX
        SUBA    ,U
        STA     EV_VX
        LDA     TRI_CY
        LDU     #TRI_BY
        SUBA    ,U
        STA     EV_VY
        LDA     TRI_AX
        LDU     #TRI_CX
        SUBA    ,U
        STA     EV_WX
        LDA     TRI_AY
        LDU     #TRI_CY
        SUBA    ,U
        STA     EV_WY
        LDA     TRI_CY
        LDU     #TRI_AY
        SUBA    ,U
        STA     <ZC
        LDA     EV_UX
        STA     <ZB
        BSR     MULS88
        TFR     U,D
        EXG     A,B
        STD     EV_T1
        LDA     TRI_CX
        LDU     #TRI_AX
        SUBA    ,U
        STA     <ZC
        LDA     EV_UY
        STA     <ZB
        BSR     MULS88
        LDD     EV_T1
        EXG     A,B
        STD     <ZD
        LDD     <ZD
        STU     <ZD
        TFR     D,U
        CLRA
        PSHS    A
        TFR     U,D
        SUBD    <ZD
        TFR     D,U
        PULS    A
        RTS

; ---------------------------------------------------------------------
; TRIBOX - 3 点のバウンディングボックス -> EV_X0/X1/Y0/Y1
; ---------------------------------------------------------------------
TRIBOX:
        LDA     TRI_AX
        STA     <ZB
        STA     <ZC
        LDA     TRI_BX
        CMPA    <ZB
        BHS     .b1
        STA     <ZB
.b1:
        LDA     TRI_BX
        CMPA    <ZC
        BLO     .b2
        STA     <ZC
.b2:
        LDA     TRI_CX
        CMPA    <ZB
        BHS     .b3
        STA     <ZB
.b3:
        LDA     TRI_CX
        CMPA    <ZC
        BLO     .b4
        STA     <ZC
.b4:
        LDA     <ZB
        STA     EV_X0
        LDA     <ZC
        STA     EV_X1
        LDA     TRI_AY
        STA     <ZB
        STA     <ZC
        LDA     TRI_BY
        CMPA    <ZB
        BHS     .c1
        STA     <ZB
.c1:
        LDA     TRI_BY
        CMPA    <ZC
        BLO     .c2
        STA     <ZC
.c2:
        LDA     TRI_CY
        CMPA    <ZB
        BHS     .c3
        STA     <ZB
.c3:
        LDA     TRI_CY
        CMPA    <ZC
        BLO     .c4
        STA     <ZC
.c4:
        LDA     <ZB
        STA     EV_Y0
        LDA     <ZC
        STA     EV_Y1
        RTS

; ---------------------------------------------------------------------
; EVALPASS - 辺 A (0,1,2) の外積の符号をボックス内のマスに記録する
;   0 回目は書き込み、1 回目は OR、2 回目は符号を合わせて数える。
;   外積は x,y の 1 次式なので、足し算だけで隣のマスへ進める。
;   ARR_INTRI: bit0 = 負があった / bit2 = 0 があった / bit3 = 今回取るマス
; ---------------------------------------------------------------------
EVALPASS:
        STA     EV_PASS
        TSTA
        BNE     .e1
        LDA     EV_UX
        STA     EV_SY
        LDA     EV_UY
        NEGA
        STA     EV_SX
        LDA     TRI_AX
        STA     EV_PX
        LDA     TRI_AY
        STA     EV_PY
        BRA     .go
.e1:
        DECA
        BNE     .e2
        LDA     EV_VX
        STA     EV_SY
        LDA     EV_VY
        NEGA
        STA     EV_SX
        LDA     TRI_BX
        STA     EV_PX
        LDA     TRI_BY
        STA     EV_PY
        BRA     .go
.e2:
        LDA     EV_WX
        STA     EV_SY
        LDA     EV_WY
        NEGA
        STA     EV_SX
        LDA     TRI_CX
        STA     EV_PX
        LDA     TRI_CY
        STA     EV_PY
.go:
        ; 行頭の値 = sy*(y0-py) + sx*(x0-px)
        LDA     EV_Y0
        LDU     #EV_PY
        SUBA    ,U
        STA     <ZC
        LDA     EV_SY
        STA     <ZB
        BSR     MULS88
        TFR     U,D
        EXG     A,B
        STD     EV_ROW
        LDA     EV_X0
        LDU     #EV_PX
        SUBA    ,U
        STA     <ZC
        LDA     EV_SX
        STA     <ZB
        BSR     MULS88
        LDD     EV_ROW
        EXG     A,B
        STD     <ZD
        LDD     <ZD
        LEAU    D,U
        TFR     U,D
        EXG     A,B
        STD     EV_ROW
        LDA     EV_SX
        BSR     SEXT
        TFR     U,D
        EXG     A,B
        STD     EV_SX16
        LDA     EV_SY
        BSR     SEXT
        TFR     U,D
        EXG     A,B
        STD     EV_SY16
        LDA     EV_PASS
        CMPA    #2
        BNE     .nz0
        LDU     #0
        TFR     U,D
        EXG     A,B
        STD     EV_N
        CLRA
        STA     EVAL_OTHER
.nz0:
        LDA     EV_X1
        STA     <ZB
        LDA     EV_X0
        NEGA
        ADDA    <ZB
        INCA
        STA     EV_W
        LDA     EV_Y0
        STA     EV_CY
.rowlp:
        BSR     VBPOLL
        LDA     EV_X0
        STA     <ZB
        LDA     EV_CY
        STA     <ZC
        LDB     #((ARR_INTRI)>>8)&0xFF
        STB     <ZD
        LDB     #(ARR_INTRI)&0xFF
        STB     <ZE
        BSR     CELLPTR
        PSHS    U
        PULS    X
        LDD     EV_ROW
        EXG     A,B
        TFR     D,U
        LDD     EV_SX16
        EXG     A,B
        STD     <ZD
        LDA     EV_X0
        STA     EV_CX
        LDA     EV_W
        STA     <ZB
        LDA     EV_PASS
        TSTA
        BEQ     .p0
        DECA
        BEQ     .p1
        BRA     .p2

        ; --- 0 回目: 書き込み ---
.p0:
        STU     <ZH
        LDB     <ZH
        BITB    #(1<<(7))
        BNE     .p0neg
        TFR     U,D
        STU     <ZH
        ORA     <ZL
        BEQ     .p0zero
        LDB     #0
        STB     0,X
        BRA     .p0adv
.p0neg:
        ; 負 + 辺 0 の外側
        LDB     #0x11
        STB     0,X
        BRA     .p0adv
.p0zero:
        ; 0 + 辺 0 の上
        LDB     #0x14
        STB     0,X
.p0adv:
        LDD     <ZD
        LEAU    D,U
        LEAX    1,X
        DEC     <ZB
        BNE     .p0
        BRA     .rownext

        ; --- 1 回目: OR ---
.p1:
        STU     <ZH
        LDB     <ZH
        BITB    #(1<<(7))
        BNE     .p1neg
        TFR     U,D
        STU     <ZH
        ORA     <ZL
        BEQ     .p1zero
        BRA     .p1adv
.p1neg:
        LDA     0,X
        ; 負 + 辺 1 の外側
        ORA     #0x21
        STA     0,X
        BRA     .p1adv
.p1zero:
        LDA     0,X
        ; 0 + 辺 1 の上
        ORA     #0x24
        STA     0,X
.p1adv:
        LDD     <ZD
        LEAU    D,U
        LEAX    1,X
        DEC     <ZB
        BNE     .p1
        BRA     .rownext

        ; --- 2 回目: 符号を合わせて数える ---
.p2:
        ; 辺 0,1 のビットを残し、辺 2 (いまの辺) が外側か辺の上なら bit6
        LDA     0,X
        ANDA    #0x30
        STU     <ZH
        LDB     <ZH
        BITB    #(1<<(7))
        BNE     .p2le
        STA     <ZC
        TFR     U,D
        STU     <ZH
        ORA     <ZL
        PSHS    CC
        LDA     <ZC
        PULS    CC
        BNE     .p2gt
.p2le:
        ORA     #0x40
.p2gt:
        STA     EV_EB
        STU     <ZH
        LDB     <ZH
        BITB    #(1<<(7))
        BNE     .p2out
        LDA     0,X
        ANDA    #1
        ; どれかが負 = 外側
        BNE     .p2out
        TFR     U,D
        STU     <ZH
        ORA     <ZL
        PSHS    CC
        LDB     #0
        STB     <ZC
        PULS    CC
        BNE     .p2nz
        LDB     #4
        STB     <ZC
.p2nz:
        LDA     0,X
        ORA     <ZC
        ANDA    #4
        ; C != 0 なら辺や頂点の上
        STA     <ZC
        PSHS    U
        LDD     <ZD
        PSHS    D
        LDD     <ZB
        PSHS    D
        LDA     EV_CX
        STA     <ZB
        LDA     EV_CY
        STA     <ZC
        LDB     #((ARR_TERR)>>8)&0xFF
        STB     <ZD
        LDB     #(ARR_TERR)&0xFF
        STB     <ZE
        BSR     CELLPTR
        LDA     ,U
        PULS    B
        STB     <ZB
        PULS    B
        STB     <ZC
        INCA
        BEQ     .p2take
        DECA
        LDU     #EVAL_ID
        CMPA    ,U
        BEQ     .p2skip
        LDA     EVAL_STEAL
        TSTA
        BNE     .p2take
        LDA     <ZC
        TSTA
        BNE     .p2skip
        LDA     #1
        STA     EVAL_OTHER
.p2skip:
        LDA     EV_EB
        ORA     #1
        STA     0,X
        PULS    D
        STD     <ZD
        PULS    U
        BRA     .p2adv
.p2take:
        LDD     EV_N
        EXG     A,B
        TFR     D,U
        LEAU    1,U
        TFR     U,D
        EXG     A,B
        STD     EV_N
        LDA     EV_EB
        ORA     #9
        STA     0,X
        LDA     EVAL_COLLECT
        ; 1 = 集める / 2 = 数えるだけ
        DECA
        BNE     .p2done
        ; 添字 = EV_CY*32 + EV_CX  (B は x のループ回数なので触らない)
        LDA     EV_CY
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
        LDA     EV_CX
        STA     <ZE
        LDB     #0
        STB     <ZD
        LDD     <ZD
        LEAU    D,U
        LDD     FILLTAIL
        EXG     A,B
        STD     <ZD
        LDD     <ZD
        STU     <ZD
        TFR     D,U
        LDB     <ZE
        STB     ,U
        LEAU    1,U
        LDB     <ZD
        STB     ,U
        LEAU    1,U
        TFR     U,D
        EXG     A,B
        STD     FILLTAIL
.p2done:
        PULS    D
        STD     <ZD
        PULS    U
        BRA     .p2adv
.p2out:
        LDA     EV_EB
        STA     0,X
.p2adv:
        LDA     EV_CX
        INCA
        STA     EV_CX
        LDD     <ZD
        LEAU    D,U
        LEAX    1,X
        DEC     <ZB
        BNE     .p2

.rownext:
        LDD     EV_ROW
        EXG     A,B
        TFR     D,U
        LDD     EV_SY16
        EXG     A,B
        STD     <ZD
        LDD     <ZD
        LEAU    D,U
        TFR     U,D
        EXG     A,B
        STD     EV_ROW
        LDA     EV_CY
        INCA
        STA     EV_CY
        LDU     #EV_Y1
        CMPA    ,U
        BLO     .rowlp
        BEQ     .rowlp
        LDA     EV_PASS
        CMPA    #2
        BEQ     .zz10
        RTS
.zz10
        LDA     EVAL_OTHER
        TSTA
        BNE     .zz11
        RTS
.zz11
        LDU     #0
        TFR     U,D
        EXG     A,B
        STD     EV_N
        RTS

; ---------------------------------------------------------------------
; EVALCROSS - 細い三角形が、ほかの犬のなわばりのマスのあいだを
;   すり抜けていないか (C# 版の CrossesOther)。
;   マスの中心だけで見ると、高さが 1 マスもない三角形はなわばりを素通り
;   できてしまう。そこで、同じ犬のなわばりで隣り合う 2 マス (横・縦・斜め)
;   の中心を結ぶ線分が、三角形の内側 (辺は含まない) を通っていたら
;   作れない三角形にする。辺や頂点で接しているだけ (共有) なら引っかからない。
;   線分と三角形が分かれているかは分離軸で調べる:
;     - 三角形の辺: 2 マスとも同じ辺の外側か辺の上 (ARR_INTRI の bit4..6)
;     - 線分の向き: 3 つの頂点がすべて線分の片側 (線上を含む)
;   EVALPASS の 3 回のあとに呼ぶ。
;   出力: 横切っていたら EV_N = 0, EVAL_OTHER = 1
; ---------------------------------------------------------------------
EVALCROSS:
        ; 斜めの線分に使う、頂点の y-x+32 と x+y の最小・最大
        LDA     TRI_AY
        LDU     #TRI_AX
        SUBA    ,U
        ADDA    #32
        STA     <ZB
        STA     <ZC
        LDA     TRI_BY
        LDU     #TRI_BX
        SUBA    ,U
        ADDA    #32
        BSR     MINMAXBC
        LDA     TRI_CY
        LDU     #TRI_CX
        SUBA    ,U
        ADDA    #32
        BSR     MINMAXBC
        LDA     <ZB
        STA     EC_DMIN
        LDA     <ZC
        STA     EC_DMAX
        LDA     TRI_AY
        LDU     #TRI_AX
        ADDA    ,U
        STA     <ZB
        STA     <ZC
        LDA     TRI_BY
        LDU     #TRI_BX
        ADDA    ,U
        BSR     MINMAXBC
        LDA     TRI_CY
        LDU     #TRI_CX
        ADDA    ,U
        BSR     MINMAXBC
        LDA     <ZB
        STA     EC_SMIN
        LDA     <ZC
        STA     EC_SMAX

        LDA     EV_Y0
        STA     EV_CY
.rowlp:
        BSR     VBPOLL
        LDA     EV_X0
        STA     EV_CX
        STA     <ZB
        LDA     EV_CY
        STA     <ZC
        BSR     CELLIDX
        TFR     U,D
        EXG     A,B
        STD     EC_IDX
.scan:
        ; 空きマスは短いループで読み飛ばす (ほとんどのマスはここで終わる)
        LDD     EC_IDX
        EXG     A,B
        TFR     D,U
        LDD     #ARR_TERR
        STD     <ZD
        LDD     <ZD
        LEAU    D,U
        LDA     EV_X1
        STA     <ZC
        LDA     EV_CX
        STA     <ZB
.skip:
        LDA     ,U
        CMPA    #0xFF
        BNE     .found
        LDA     <ZB
        CMPA    <ZC
        ; 行の右端まで空きマス
        BEQ     .rowend
        INC     <ZB
        LEAU    1,U
        BRA     .skip
.found:
        STA     EC_T
        LDA     <ZB
        STA     EV_CX
        LDB     #((ARR_TERR)>>8)&0xFF
        STB     <ZD
        LDB     #(ARR_TERR)&0xFF
        STB     <ZE
        TSTA
        ANDCC   #0xFE
        TFR     U,D
        SUBD    <ZD
        TFR     D,U
        TFR     U,D
        EXG     A,B
        STD     EC_IDX
        LDA     EC_T
        LDU     #EVAL_ID
        CMPA    ,U
        ; 自分のなわばり
        BEQ     .cellnext

        ; --- 右 (+1,0): 線分の向きで分かれるのは y が箱の上端か下端のとき
        LDA     EV_CX
        LDU     #EV_X1
        CMPA    ,U
        ; 右は箱の外
        BHS     .down
        LDA     EV_CY
        LDU     #EV_Y0
        CMPA    ,U
        BEQ     .down
        LDU     #EV_Y1
        CMPA    ,U
        BEQ     .down
        LDB     #((1)>>8)&0xFF
        STB     <ZD
        LDB     #(1)&0xFF
        STB     <ZE
        BSR     ECPAIR
        BNE     .hit
.down:
        ; --- 下 (0,+1): 分かれるのは x が箱の左端か右端のとき
        LDA     EV_CY
        LDU     #EV_Y1
        CMPA    ,U
        ; 下の 3 方向はどれも箱の外
        BHS     .cellnext
        LDA     EV_CX
        LDU     #EV_X0
        CMPA    ,U
        BEQ     .dr
        LDU     #EV_X1
        CMPA    ,U
        BEQ     .dr
        LDB     #((32)>>8)&0xFF
        STB     <ZD
        LDB     #(32)&0xFF
        STB     <ZE
        BSR     ECPAIR
        BNE     .hit
.dr:
        ; --- 右下 (+1,+1): 分かれるのは y-x が頂点の y-x の範囲の端か外のとき
        LDA     EV_CX
        LDU     #EV_X1
        CMPA    ,U
        ; 右下は箱の外
        BHS     .dl
        STA     <ZB
        LDA     EV_CY
        SUBA    <ZB
        ADDA    #32
        LDU     #EC_DMIN
        CMPA    ,U
        BLO     .dl
        BEQ     .dl
        LDU     #EC_DMAX
        CMPA    ,U
        BHS     .dl
        LDB     #((33)>>8)&0xFF
        STB     <ZD
        LDB     #(33)&0xFF
        STB     <ZE
        BSR     ECPAIR
        BNE     .hit
.dl:
        ; --- 左下 (-1,+1): 分かれるのは x+y が頂点の x+y の範囲の端か外のとき
        LDA     EV_CX
        LDU     #EV_X0
        CMPA    ,U
        ; 左下は箱の外
        BEQ     .cellnext
        STA     <ZB
        LDA     EV_CY
        ADDA    <ZB
        LDU     #EC_SMIN
        CMPA    ,U
        BLO     .cellnext
        BEQ     .cellnext
        LDU     #EC_SMAX
        CMPA    ,U
        BHS     .cellnext
        LDB     #((31)>>8)&0xFF
        STB     <ZD
        LDB     #(31)&0xFF
        STB     <ZE
        BSR     ECPAIR
        BNE     .hit
.cellnext:
        LDA     EV_CX
        LDU     #EV_X1
        CMPA    ,U
        ; 行の右端
        BHS     .rowend
        INCA
        STA     EV_CX
        LDD     EC_IDX
        EXG     A,B
        TFR     D,U
        LEAU    1,U
        TFR     U,D
        EXG     A,B
        STD     EC_IDX
        BRA     .scan
.rowend:
        LDA     EV_CY
        INCA
        STA     EV_CY
        LDU     #EV_Y1
        CMPA    ,U
        BLO     .rowlp
        BEQ     .rowlp
        RTS
.hit:
        LDU     #0
        TFR     U,D
        EXG     A,B
        STD     EV_N
        LDA     #1
        STA     EVAL_OTHER
        RTS

; ---------------------------------------------------------------------
; ECPAIR - マス EC_IDX と EC_IDX+DE が同じ犬のなわばりで、
;   どの辺についても「2 マスとも外側か辺の上」になっていないか
;   出力: NZ なら線分が三角形の内側を通る / 壊す: A, DE, HL
; ---------------------------------------------------------------------
ECPAIR:
        LDD     EC_IDX
        EXG     A,B
        TFR     D,U
        LDD     <ZD
        LEAU    D,U
        PSHS    U
        LDD     #ARR_TERR
        STD     <ZD
        LDD     <ZD
        LEAU    D,U
        LDA     EC_T
        CMPA    ,U
        PULS    U
        ; 同じ犬のなわばりではない
        BNE     .no
        LDD     #ARR_INTRI
        STD     <ZD
        LDD     <ZD
        LEAU    D,U
        LDA     ,U
        LDB     EC_IDX
        STB     <ZL
        LDB     EC_IDX+1
        STB     <ZH
        LDU     <ZH
        PSHS    A
        LDD     <ZD
        LEAU    D,U
        PULS    A
        ANDA    ,U
        ANDA    #0x70
        ; どこかの辺で 2 つとも外側か辺の上
        BNE     .no
        ORA     #1
        RTS
.no:
        CLRA
        RTS

; ---------------------------------------------------------------------
; MINMAXBC - A で B (最小) と C (最大) を更新する (符号なし)
; ---------------------------------------------------------------------
MINMAXBC:
        CMPA    <ZB
        BHS     .nomin
        STA     <ZB
.nomin:
        CMPA    <ZC
        BHS     .zz12
        RTS
.zz12
        BNE     .zz13
        RTS
.zz13
        STA     <ZC
        RTS

; ---------------------------------------------------------------------
; INTRI - 点 (B,C) が直前の EVALUATE の三角形の内側か
;   出力: A != 0 なら内側
; ---------------------------------------------------------------------
INTRI:
        LDA     <ZB
        CMPA    #FW
        BHS     .no
        LDA     <ZC
        CMPA    #FH
        BHS     .no
        LDB     #((ARR_INTRI)>>8)&0xFF
        STB     <ZD
        LDB     #(ARR_INTRI)&0xFF
        STB     <ZE
        BSR     CELLPTR
        LDA     ,U
        ANDA    #1
        RTS
.no:
        CLRA
        RTS
