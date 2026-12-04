; z2m.py が render.asm から作りました。直接編集しないこと。
; =====================================================================
; render.asm - フィールドと HUD の描画
; =====================================================================
; 背景は「汚れたマス」だけ描き直す。汚れたマスは待ち行列で持つので、
; 毎フレーム 800 マスを走査しなくてよい。
; スプライト (犬・車・アイテム) は毎フレーム重ねて描き、
; 次のフレームでその下のマスを汚れた扱いにして消す。
; =====================================================================

; CELLIDX は FM-7 では src/fast7.asm (手書き。よく呼ばれるので)

; ---------------------------------------------------------------------
; IDXTOXY - 添字 DE から x,y を求める
;   入力: DE = 添字 / 出力: B = x, C = y / 壊す: A
; ---------------------------------------------------------------------
IDXTOXY:
        LDA     <ZE
        ANDA    #31
        STA     <ZB
        LDA     <ZE
        LSRA
        BCC     .zz1
        ORA     #0x80
.zz1
        LSRA
        BCC     .zz2
        ORA     #0x80
.zz2
        LSRA
        BCC     .zz3
        ORA     #0x80
.zz3
        LSRA
        BCC     .zz4
        ORA     #0x80
.zz4
        LSRA
        BCC     .zz5
        ORA     #0x80
.zz5
        ANDA    #0x07
        STA     <ZC
        LDA     <ZD
        ASLA
        ASLA
        ASLA
        ORA     <ZC
        STA     <ZC
        RTS

; CELLPTR は FM-7 では src/fast7.asm (手書き。よく呼ばれるので)

; =====================================================================
; 描き直す場所の管理
; =====================================================================

; ---------------------------------------------------------------------
; MARKDIRTY - マス (x,y) を描き直す対象にする
;   入力: B = x, C = y   (壊す: A, DE, HL)
; ---------------------------------------------------------------------
MARKDIRTY:
        LDA     <ZB
        CMPA    #FW
        BLO     .zz6
        RTS
.zz6
        LDA     <ZC
        CMPA    #FH
        BLO     .zz7
        RTS
.zz7
        LDB     <ZC
        PSHS    B
        LDB     <ZB
        PSHS    B
        ; HL = 添字
        BSR     CELLIDX
        TFR     U,D
        STA     <ZD
        ; DE = 添字
        TFR     U,D
        STB     <ZE
        LDD     #ARR_DIRTY
        STD     <ZB
        LDD     <ZB
        LEAU    D,U
        LDA     ,U
        TSTA
        ANDCC   #0xFE
        BEQ     .new
        ; 2 (このフレームで先に描いた) も 1 に。待ち行列にはもういる
        PSHS    CC
        LDB     #1
        STB     ,U
        PULS    CC
        BRA     .already
.new:
        PSHS    CC
        LDB     #1
        STB     ,U
        PULS    CC
        ; 待ち行列に積む
        PSHS    CC
        LDB     DIRTYTAIL
        STB     <ZL
        LDB     DIRTYTAIL+1
        STB     <ZH
        LDU     <ZH
        PULS    CC
        PSHS    CC
        LDB     <ZE
        STB     ,U
        PULS    CC
        LEAU    1,U
        PSHS    CC
        LDB     <ZD
        STB     ,U
        PULS    CC
        LEAU    1,U
        PSHS    CC
        STU     <ZH
        LDB     <ZL
        STB     DIRTYTAIL
        LDB     <ZH
        STB     DIRTYTAIL+1
        PULS    CC
.already:
        PSHS    CC
        LDB     1,S
        STB     <ZB
        LDB     2,S
        STB     <ZC
        PULS    CC
        LEAS    2,S
        RTS

; MARKDIRTYI - 添字 DE のマスを描き直す対象にする
MARKDIRTYI:
        LDU     #ARR_DIRTY
        LDD     <ZD
        LEAU    D,U
        LDA     ,U
        TSTA
        BEQ     .new
        ; 2 も 1 に (待ち行列にはもういる)
        LDB     #1
        STB     ,U
        RTS
.new:
        LDB     #1
        STB     ,U
        LDB     DIRTYTAIL
        STB     <ZL
        LDB     DIRTYTAIL+1
        STB     <ZH
        LDU     <ZH
        LDB     <ZE
        STB     ,U
        LEAU    1,U
        LDB     <ZD
        STB     ,U
        LEAU    1,U
        STU     <ZH
        LDB     <ZL
        STB     DIRTYTAIL
        LDB     <ZH
        STB     DIRTYTAIL+1
        RTS

; ---------------------------------------------------------------------
; DIRTYRESET - 待ち行列を空にする
; ---------------------------------------------------------------------
DIRTYRESET:
        LDU     #ARR_DIRTYQ
        TFR     U,D
        EXG     A,B
        STD     DIRTYTAIL
        LDU     #ARR_DIRTY
        LDD     #NCELL
        STD     <ZB
        CLRA
        BSR     MEMFILL
        CLRA
        STA     DIRTYALLF
        RTS

; ---------------------------------------------------------------------
; DIRTYALL - 画面全部を描き直す
; ---------------------------------------------------------------------
DIRTYALL:
        LDA     #1
        STA     DIRTYALLF
        RTS

; ---------------------------------------------------------------------
; FLUSHDIRTY - 汚れたマスを描き直す
;   FM-7: 描くのはサブ CPU で、コマンドを順に片づけるので、マスを描き直して
;   からその上の車や犬を描くまでの間があくと、その間スプライトが消えて見える
;   (ちらつく)。そこで車と犬の下のマスは描く直前に FLUSHCELL で描き直し
;   (ARR_DIRTY を 2 にする)、ここは残り (スプライトのかからないマス) を
;   スプライトのあとで描く。2 のマスは飛ばす。
; ---------------------------------------------------------------------
FLUSHDIRTY:
        LDA     DIRTYALLF
        TSTA
        BNE     .all
        ; --- 待ち行列の分だけ ---
        ; 大きななわばりを取った瞬間に 700 マス描き直すと 10 フレーム以上
        ; 固まるので、1 ティックに FLUSHBUDGET マスまでにして残りは次に回す。
        LDA     #FLUSHBUDGET
        STA     FLUSHLEFT
        LDU     #ARR_DIRTYQ
.lp:
        LDD     DIRTYTAIL
        EXG     A,B
        STD     <ZD
        TFR     U,D
        TFR     B,A
        CMPA    <ZE
        BNE     .go
        TFR     U,D
        CMPA    <ZD
        BEQ     .done
.go:
        LDA     FLUSHLEFT
        TSTA
        BEQ     .partial
        DECA
        STA     FLUSHLEFT
        LDB     ,U
        STB     <ZE
        LEAU    1,U
        LDB     ,U
        STB     <ZD
        LEAU    1,U
        PSHS    U
        LDD     <ZD
        PSHS    D
        LDU     #ARR_DIRTY
        LDD     <ZD
        LEAU    D,U
        LDA     ,U
        LDB     #0
        STB     ,U
        PULS    B
        STB     <ZD
        PULS    B
        STB     <ZE
        DECA
        ; 2 = スプライトを描く前にもう描いた
        BNE     .skip
        BSR     IDXTOXY
        LDA     <ZB
        CMPA    #FW
        BHS     .skip
        BSR     DRAWCELL
        BSR     VBPOLL
.skip:
        PULS    U
        BRA     .lp
.done:
        LDU     #ARR_DIRTYQ
        STU     <ZH
        LDB     <ZL
        STB     DIRTYTAIL
        LDB     <ZH
        STB     DIRTYTAIL+1
        RTS
.partial:
        ; HL から先がまだ残っている。待ち行列の先頭に詰め直す。
        LDD     DIRTYTAIL
        EXG     A,B
        STD     <ZD
        ; HL = 終わり, DE = 残りの先頭
        LDD     <ZD
        STU     <ZD
        TFR     D,U
        CLRA
        PSHS    A
        TFR     U,D
        SUBD    <ZD
        TFR     D,U
        PULS    A
        STU     <ZH
        LDB     <ZH
        STB     <ZB
        ; BC = 残りのバイト数
        STU     <ZH
        LDB     <ZL
        STB     <ZC
        ; HL = 残りの先頭
        PSHS    A
        LDD     <ZD
        STU     <ZD
        TFR     D,U
        PULS    A
        LDB     #((ARR_DIRTYQ)>>8)&0xFF
        STB     <ZD
        LDB     #(ARR_DIRTYQ)&0xFF
        STB     <ZE
        JSR     ZLDIR
        LDB     <ZE
        STB     DIRTYTAIL
        LDB     <ZD
        STB     DIRTYTAIL+1
        RTS
.all:
        CLRA
        STA     DIRTYALLF
        LDB     #0
        STB     <ZC
.ay:
        LDB     #0
        STB     <ZB
.ax:
        LDB     <ZC
        PSHS    B
        LDB     <ZB
        PSHS    B
        BSR     DRAWCELL
        BSR     VBPOLL
        PULS    D
        STD     <ZB
        INC     <ZB
        LDA     <ZB
        CMPA    #FW
        BLO     .ax
        INC     <ZC
        LDA     <ZC
        CMPA    #FH
        BLO     .ay
        BRA     DIRTYRESET

; =====================================================================
; マスの描画
; =====================================================================

; ---------------------------------------------------------------------
; DRAWCELL - マス 1 個の背景を描く
;   道路 / なわばり (縁取りつき) / 草 のどれか + 電柱 + アイテム
;   入力: B = x, C = y
;   壊す: すべて
; ---------------------------------------------------------------------
DRAWCELL:
        LDA     <ZB
        STA     RND_CX
        LDA     <ZC
        STA     RND_CY
        ; --- 道路か? ---
        LDU     #LANEOF
        LDB     #0
        STB     <ZD
        LDB     <ZC
        STB     <ZE
        LDD     <ZD
        LEAU    D,U
        LDA     ,U
        TSTA
        BNE     .road
        ; --- なわばりか? ---
        LDB     #((ARR_TERR)>>8)&0xFF
        STB     <ZD
        LDB     #(ARR_TERR)&0xFF
        STB     <ZE
        BSR     CELLPTR
        LDA     ,U
        CMPA    #0xFF
        BEQ     .grass
        BSR     .terr
        BRA     .overlay
.terr:
        ; なわばり: 持ち主の模様で塗って、隣と違うところに縁をつける
        STA     TERROWNER
        ; DE = 模様
        BSR     DOGSTYLE
        LDB     <ZE
        PSHS    B
        LDB     <ZD
        PSHS    B
        ; HL = VRAM アドレス
        BSR     CELLVA
        PULS    B
        STB     <ZD
        PULS    B
        STB     <ZE
        BSR     FILLCELL
        ; A = 縁のビット
        BSR     TERREDGE
        PSHS    CC,A
        BSR     CELLVA
        PULS    CC,A
        ; 縁がなければ何もせずに戻る
        BRA     EDGECELL
.grass:
        ; 草: マスの位置で 4 種類の模様を使い分ける
        LDA     RND_CY
        ANDA    #1
        ASLA
        STA     <ZE
        LDA     RND_CX
        ANDA    #1
        ; 0..3
        ADDA    <ZE
        STA     <ZE
        ; *2
        ASLA
        ; *3
        ADDA    <ZE
        ; *6
        ASLA
        STA     <ZE
        LDB     #0
        STB     <ZD
        LDU     #GRASSSTYLE
        PSHS    A
        LDD     <ZD
        LEAU    D,U
        PULS    A
        PSHS    A
        LDD     <ZD
        STU     <ZD
        TFR     D,U
        PULS    A
        LDB     <ZE
        PSHS    B
        LDB     <ZD
        PSHS    B
        BSR     CELLVA
        PULS    B
        STB     <ZD
        PULS    B
        STB     <ZE
        BSR     FILLCELL
        BRA     .overlay

.road:
        ; A = 1 (上の車線) / 2 (下の車線)
        DECA
        ; 車線*2
        ASLA
        STA     <ZE
        LDA     RND_CX
        ANDA    #1
        ADDA    <ZE
        ; ワード添字
        ASLA
        STA     <ZE
        LDB     #0
        STB     <ZD
        LDU     #SPRROAD
        LDD     <ZD
        LEAU    D,U
        LDA     ,U
        LEAU    1,U
        STU     <ZH
        LDB     ,U
        STB     <ZH
        LDU     <ZH
        STU     <ZH
        STA     <ZL
        LDU     <ZH
        ; 道路の絵
        PSHS    U
        ; 道路の上のなわばりは、なわばりの模様に白線だけを重ねる
        LDA     RND_CX
        STA     <ZB
        LDA     RND_CY
        STA     <ZC
        LDB     #((ARR_TERR)>>8)&0xFF
        STB     <ZD
        LDB     #(ARR_TERR)&0xFF
        STB     <ZE
        BSR     CELLPTR
        LDA     ,U
        CMPA    #0xFF
        BNE     .roadterr
        ; HL = VRAM
        BSR     CELLVA
        ; DE = VRAM
        PSHS    A
        LDD     <ZD
        STU     <ZD
        TFR     D,U
        PULS    A
        ; HL = 道路の絵
        PULS    U
        ; 道路のマスには電柱もアイテムも置かれない
        BRA     BLITOPQ2
.roadterr:
        BSR     .terr
        BSR     CELLVA
        PSHS    A
        LDD     <ZD
        STU     <ZD
        TFR     D,U
        PULS    A
        PULS    U
        LDB     #((16)>>8)&0xFF
        STB     <ZB
        LDB     #(16)&0xFF
        STB     <ZC
        ; プレーン 1 = 白線のところだけ 1
        PSHS    A
        LDD     <ZB
        LEAU    D,U
        PULS    A
        BRA     ROADWHITE

.overlay:
        ; --- 電柱 ---
        LDA     RND_CX
        STA     <ZB
        LDA     RND_CY
        STA     <ZC
        LDB     #((ARR_POLEAT)>>8)&0xFF
        STB     <ZD
        LDB     #(ARR_POLEAT)&0xFF
        STB     <ZE
        BSR     CELLPTR
        LDA     ,U
        CMPA    #0xFF
        BEQ     .noitem0
        BSR     DRAWPOLE
.noitem0:
        ; --- アイテム ---
        LDY     #ITEMS
        LDB     #NITEM
        STB     <ZB
.itemlp:
        LDA     IT_ACTIVE,Y
        TSTA
        BEQ     .itemnext
        LDA     RND_CX
        CMPA    IT_X,Y
        BNE     .itemnext
        LDA     RND_CY
        CMPA    IT_Y,Y
        BNE     .itemnext
        ; 消える前 (残り 2 秒) は点滅させる
        LDA     IT_T+1,Y
        TSTA
        BNE     .show
        LDA     IT_T,Y
        CMPA    #2*TICKHZ
        BHS     .show
        LDA     FRAMECNT
        ANDA    #0x04
        BNE     .itemnext
.show:
        LDD     <ZB
        PSHS    D
        LDA     IT_KIND,Y
        ASLA
        STA     <ZE
        LDB     #0
        STB     <ZD
        LDU     #SPRITEM
        LDD     <ZD
        LEAU    D,U
        LDA     ,U
        LEAU    1,U
        STU     <ZH
        LDB     ,U
        STB     <ZH
        LDU     <ZH
        STU     <ZH
        STA     <ZL
        LDU     <ZH
        PSHS    U
        PULS    X
        BSR     CELLPX
        LDA     #C_WHITE
        BSR     DRAWSPR
        PULS    B
        STB     <ZB
        PULS    B
        STB     <ZC
.itemnext:
        LDB     #((IT_SIZE)>>8)&0xFF
        STB     <ZD
        LDB     #(IT_SIZE)&0xFF
        STB     <ZE
        PSHS    A
        LDD     <ZD
        LEAY    D,Y
        PULS    A
        DEC     <ZB
        BNE     .itemlp
        RTS

; ---------------------------------------------------------------------
; CELLVA - RND_CX/RND_CY のマスの VRAM アドレス -> HL
; ---------------------------------------------------------------------
CELLVA:
        LDA     RND_CX
        STA     <ZB
        LDA     RND_CY
        STA     <ZC
        BRA     VADDR_CELL

; ---------------------------------------------------------------------
; CELLPX - RND_CX/RND_CY のマスのドット位置 -> D = 行, E = バイト列
; ---------------------------------------------------------------------
CELLPX:
        LDA     RND_CY
        ASLA
        ASLA
        ASLA
        STA     <ZD
        LDA     RND_CX
        ASLA
        STA     <ZE
        RTS

; ---------------------------------------------------------------------
; TERREDGE - 隣のマスと持ち主が違うところを調べる
;   入力: RND_CX/RND_CY, TERROWNER
;   出力: A = bit0 上 / bit1 下 / bit2 左 / bit3 右
; ---------------------------------------------------------------------
TERREDGE:
        CLRA
        STA     GFX_TMP
        ; 上
        LDA     RND_CY
        TSTA
        BEQ     .topedge
        DECA
        STA     <ZC
        LDA     RND_CX
        STA     <ZB
        BSR     .same
        BEQ     .noup
.topedge:
        LDA     GFX_TMP
        ORA     #1
        STA     GFX_TMP
.noup:
        ; 下
        LDA     RND_CY
        INCA
        CMPA    #FH
        BHS     .botedge
        STA     <ZC
        LDA     RND_CX
        STA     <ZB
        BSR     .same
        BEQ     .nodown
.botedge:
        LDA     GFX_TMP
        ORA     #2
        STA     GFX_TMP
.nodown:
        ; 左
        LDA     RND_CX
        TSTA
        BEQ     .leftedge
        DECA
        STA     <ZB
        LDA     RND_CY
        STA     <ZC
        BSR     .same
        BEQ     .noleft
.leftedge:
        LDA     GFX_TMP
        ORA     #4
        STA     GFX_TMP
.noleft:
        ; 右
        LDA     RND_CX
        INCA
        CMPA    #FW
        BHS     .rightedge
        STA     <ZB
        LDA     RND_CY
        STA     <ZC
        BSR     .same
        BEQ     .noright
.rightedge:
        LDA     GFX_TMP
        ORA     #8
        ANDCC   #0xFE
        PSHS    CC
        STA     GFX_TMP
        PULS    CC
.noright:
        PSHS    CC
        LDA     GFX_TMP
        PULS    CC
        RTS
.same:
        ; (B,C) の持ち主が TERROWNER と同じなら Z
        LDB     <ZC
        PSHS    B
        LDB     <ZB
        PSHS    B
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
        LDU     #TERROWNER
        CMPA    ,U
        RTS

; ---------------------------------------------------------------------
; DOGSTYLE - 犬 ID からなわばりの模様を求める
;   入力: A = 犬 ID / 出力: DE = 模様のアドレス
; ---------------------------------------------------------------------
DOGSTYLE:
        BSR     DOGBREED
        BSR     BREEDPTR
        ; B_STYLE
        LDA     ,U
        STU     <ZH
        STA     <ZL
        LDU     <ZH
        STU     <ZH
        LDB     #0
        STB     <ZH
        LDU     <ZH
        PSHS    A
        TFR     U,D
        LEAU    D,U
        PULS    A
        STU     <ZH
        LDB     <ZH
        STB     <ZD
        STU     <ZH
        LDB     <ZL
        STB     <ZE
        PSHS    A
        TFR     U,D
        LEAU    D,U
        PULS    A
        ; *6
        PSHS    A
        LDD     <ZD
        LEAU    D,U
        PULS    A
        LDB     #((TERRSTYLE)>>8)&0xFF
        STB     <ZD
        LDB     #(TERRSTYLE)&0xFF
        STB     <ZE
        PSHS    A
        LDD     <ZD
        LEAU    D,U
        PULS    A
        STU     <ZH
        LDB     <ZH
        STB     <ZD
        STU     <ZH
        LDB     <ZL
        STB     <ZE
        RTS

; ---------------------------------------------------------------------
; DOGBREED - 犬 ID から犬種
; ---------------------------------------------------------------------
DOGBREED:
        LDB     <ZE
        PSHS    B
        LDB     <ZD
        PSHS    B
        BSR     DOGADDR
        LDD     #D_BREED
        STD     <ZD
        LDD     <ZD
        LEAU    D,U
        LDA     ,U
        PULS    B
        STB     <ZD
        PULS    B
        STB     <ZE
        RTS

; DOGADDR は FM-7 では src/fast7.asm (手書き。よく呼ばれるので)

; BREEDPTR は FM-7 では src/fast7.asm (手書き。よく呼ばれるので)

; ---------------------------------------------------------------------
; TEMPERPTR - 性格テーブルのアドレス   HL = TEMPERTBL + breed*11
; ---------------------------------------------------------------------
TEMPERPTR:
        STU     <ZH
        STA     <ZL
        LDU     <ZH
        STU     <ZH
        LDB     #0
        STB     <ZH
        LDU     <ZH
        LDB     <ZE
        PSHS    B
        LDB     <ZD
        PSHS    B
        STU     <ZH
        LDB     <ZH
        STB     <ZD
        STU     <ZH
        LDB     <ZL
        STB     <ZE
        PSHS    A
        TFR     U,D
        LEAU    D,U
        PULS    A
        PSHS    A
        TFR     U,D
        LEAU    D,U
        PULS    A
        ; *8
        PSHS    A
        TFR     U,D
        LEAU    D,U
        PULS    A
        PSHS    A
        LDD     <ZD
        LEAU    D,U
        PULS    A
        PSHS    A
        LDD     <ZD
        LEAU    D,U
        PULS    A
        ; *11
        PSHS    A
        LDD     <ZD
        LEAU    D,U
        PULS    A
        LDB     #((TEMPERTBL)>>8)&0xFF
        STB     <ZD
        LDB     #(TEMPERTBL)&0xFF
        STB     <ZE
        PSHS    A
        LDD     <ZD
        LEAU    D,U
        PULS    A
        PULS    B
        STB     <ZD
        PULS    B
        STB     <ZE
        RTS

; ---------------------------------------------------------------------
; DRAWPOLE - 電柱とその印を描く
;   入力: A = 電柱番号, RND_CX / RND_CY = マス
; ---------------------------------------------------------------------
DRAWPOLE:
        STA     TMPB0
        BSR     POLEPTR
        PSHS    U
        PULS    X
        ; 印 (おしっこ済み) は電柱の下に敷く
        LDA     PL_OWNER,X
        CMPA    #0xFF
        BEQ     .nomark
        STA     TMPB1
        LDX     #SPR_PEEMARK
        BSR     CELLPX
        LDA     TMPB1
        LDB     <ZE
        PSHS    B
        LDB     <ZD
        PSHS    B
        BSR     DOGTCOL
        PULS    B
        STB     <ZD
        PULS    B
        STB     <ZE
        BSR     DRAWSPR
.nomark:
        ; 電柱そのもの
        LDX     #SPR_POLE
        BSR     CELLPX
        LDA     #C_WHITE
        BSR     DRAWSPR
        ; なわばりに取り込まれた電柱は色帯をつける
        LDA     TMPB0
        BSR     POLEPTR
        PSHS    U
        PULS    X
        LDA     PL_LOCKED,X
        TSTA
        BEQ     .nolock
        LDA     PL_OWNER,X
        CMPA    #0xFF
        BEQ     .nolock
        STA     TMPB1
        LDX     #SPR_POLEBAND
        BSR     CELLPX
        LDA     TMPB1
        LDB     <ZE
        PSHS    B
        LDB     <ZD
        PSHS    B
        BSR     DOGTCOL
        PULS    B
        STB     <ZD
        PULS    B
        STB     <ZE
        BSR     DRAWSPR
.nolock:
        ; 柴犬が印をつけた電柱は点滅する枠で知らせる
        LDA     FRAMECNT
        ANDA    #0x08
        BNE     .zz8
        RTS
.zz8
        PSHS    Y
        CLRA
        BSR     DOGADDR
        PSHS    U
        PULS    Y
        LDA     TMPB0
        BSR     CHAINHAS
        PULS    Y
        TSTA
        BNE     .zz9
        RTS
.zz9
        LDX     #SPR_SELFRAME
        BSR     CELLPX
        LDA     #C_WHITE
        BRA     DRAWSPR

; ---------------------------------------------------------------------
; DOGTCOL / DOGBODYCOL - 犬 ID から色
; ---------------------------------------------------------------------
DOGTCOL:
        BSR     DOGBREED
        BSR     BREEDPTR
        LEAU    1,U
        ; B_TCOL
        LDA     ,U
        RTS

DOGBODYCOL:
        BSR     DOGBREED
        BSR     BREEDPTR
        LEAU    1,U
        LEAU    1,U
        ; B_BODY
        LDA     ,U
        RTS

; ---------------------------------------------------------------------
; POLEPTR - 電柱番号からアドレス   HL = POLES + n*4
; ---------------------------------------------------------------------
POLEPTR:
        STU     <ZH
        STA     <ZL
        LDU     <ZH
        STU     <ZH
        LDB     #0
        STB     <ZH
        LDU     <ZH
        PSHS    A
        TFR     U,D
        LEAU    D,U
        PULS    A
        PSHS    A
        TFR     U,D
        LEAU    D,U
        PULS    A
        LDB     <ZE
        PSHS    B
        LDB     <ZD
        PSHS    B
        LDB     #((POLES)>>8)&0xFF
        STB     <ZD
        LDB     #(POLES)&0xFF
        STB     <ZE
        PSHS    A
        LDD     <ZD
        LEAU    D,U
        PULS    A
        PULS    B
        STB     <ZD
        PULS    B
        STB     <ZE
        RTS

; =====================================================================
; スプライト
; =====================================================================

; ---------------------------------------------------------------------
; SPRCLEAR - 前のフレームでスプライトを描いたマスを汚れた扱いにする
; ---------------------------------------------------------------------
SPRCLEAR:
        LDA     SPRCOUNT
        TSTA
        BNE     .zz10
        RTS
.zz10
        STA     <ZB
        LDU     #ARR_SPRCELL
.lp:
        LDB     <ZC
        PSHS    B
        LDB     <ZB
        PSHS    B
        LDB     ,U
        STB     <ZE
        LEAU    1,U
        LDB     ,U
        STB     <ZD
        LEAU    1,U
        PSHS    U
        BSR     MARKDIRTYI
        PULS    U
        PULS    B
        STB     <ZB
        PULS    B
        STB     <ZC
        DEC     <ZB
        BNE     .lp
        CLRA
        STA     SPRCOUNT
        RTS

; ---------------------------------------------------------------------
; FLUSHCELL - マス (B = x, C = y) が汚れていれば、いま描き直す (ARR_DIRTY = 2)
;   車や犬を描く直前に、その下のマスだけ先に描き直すためのもの (FLUSHDIRTY)。
;   レジスタと、描いている途中の作業用の変数は壊さない
; ---------------------------------------------------------------------
FLUSHCELL:
        PSHS    CC,A
        LDD     <ZB
        PSHS    D
        LDD     <ZD
        PSHS    D
        PSHS    U
        LDA     <ZB
        CMPA    #FW
        BHS     .ret
        LDA     <ZC
        CMPA    #FH
        BHS     .ret
        LDB     <ZC
        PSHS    B
        LDB     <ZB
        PSHS    B
        ; HL = 添字
        BSR     CELLIDX
        LDD     #ARR_DIRTY
        STD     <ZD
        TFR     U,D
        ADDD    <ZD
        TFR     D,U
        PULS    D
        STD     <ZB
        LDA     ,U
        DECA
        ; 汚れていない / もう描いた
        BNE     .ret
        PSHS    CC
        LDB     #2
        STB     ,U
        PULS    CC
        PSHS    X
        PSHS    Y
        PSHS    CC
        LDA     GFX_COL
        PULS    CC
        PSHS    CC,A
        ; TMPB0 / TMPB1
        LDB     TMPB0
        STB     <ZL
        LDB     TMPB0+1
        STB     <ZH
        LDU     <ZH
        PSHS    U
        ; TMPB2 / TMPB3
        LDB     TMPB2
        STB     <ZL
        LDB     TMPB2+1
        STB     <ZH
        LDU     <ZH
        PSHS    U
        ; SPC_D / SPC_E
        LDB     SPC_D
        STB     <ZL
        LDB     SPC_D+1
        STB     <ZH
        LDU     <ZH
        PSHS    U
        BSR     DRAWCELL
        PULS    U
        TFR     U,D
        EXG     A,B
        STD     SPC_D
        PULS    U
        TFR     U,D
        EXG     A,B
        STD     TMPB2
        PULS    U
        TFR     U,D
        EXG     A,B
        STD     TMPB0
        PULS    CC,A
        STA     GFX_COL
        PULS    Y
        PULS    X
.ret:
        PULS    U
        PULS    D
        STD     <ZD
        PULS    D
        STD     <ZB
        PULS    CC,A
        RTS

; FLUSHSKIP - マス (B = x, C = y) が汚れていれば、描かずに描いたことにする
;   (ARR_DIRTY = 2)。車の絵がすっかり覆うマス用。レジスタは壊さない
FLUSHSKIP:
        PSHS    CC,A
        LDD     <ZB
        PSHS    D
        LDD     <ZD
        PSHS    D
        PSHS    U
        LDA     <ZB
        CMPA    #FW
        BHS     .ret
        LDA     <ZC
        CMPA    #FH
        BHS     .ret
        ; HL = 添字
        BSR     CELLIDX
        LDD     #ARR_DIRTY
        STD     <ZD
        LDD     <ZD
        LEAU    D,U
        LDA     ,U
        DECA
        BNE     .ret
        LDB     #2
        STB     ,U
.ret:
        PULS    U
        PULS    D
        STD     <ZD
        PULS    D
        STD     <ZB
        PULS    CC,A
        RTS

; ---------------------------------------------------------------------
; SPRPUSH - マス (x,y) を「スプライトを描いた」一覧に加える
;   (FM-7: 汚れていればいま描き直す)
; ---------------------------------------------------------------------
SPRPUSH:
        LDA     <ZB
        CMPA    #FW
        BLO     .zz11
        RTS
.zz11
        LDA     <ZC
        CMPA    #FH
        BLO     .zz12
        RTS
.zz12
        BSR     FLUSHCELL
        LDA     SPRCOUNT
        CMPA    #250
        BLO     .zz13
        RTS
.zz13
        LDB     <ZC
        PSHS    B
        LDB     <ZB
        PSHS    B
        ; HL = 添字
        BSR     CELLIDX
        LDA     SPRCOUNT
        STA     <ZE
        LDB     #0
        STB     <ZD
        ; HL = 個数, DE = 添字
        LDD     <ZD
        STU     <ZD
        TFR     D,U
        TFR     U,D
        LEAU    D,U
        LDD     #ARR_SPRCELL
        STD     <ZB
        LDD     <ZB
        LEAU    D,U
        LDB     <ZE
        STB     ,U
        LEAU    1,U
        LDB     <ZD
        STB     ,U
        LDA     SPRCOUNT
        INCA
        STA     SPRCOUNT
        PULS    D
        STD     <ZB
        RTS

; ---------------------------------------------------------------------
; SPRCOVER - バイト列 E / ドット行 D から 16x8 が覆うマスを一覧に加える
; ---------------------------------------------------------------------
SPRCOVER:
        LDA     <ZD
        STA     SPC_D
        LDA     <ZE
        STA     SPC_E
        LSRA
        ; 左のマス x
        STA     <ZB
        LDA     SPC_D
        LSRA
        LSRA
        LSRA
        ; 上のマス y
        STA     <ZC
        LDB     <ZC
        PSHS    B
        LDB     <ZB
        PSHS    B
        BSR     SPRPUSH
        PULS    D
        STD     <ZB
        ; 右のマスはバイト列が奇数のときだけ
        LDA     SPC_E
        ANDA    #1
        BEQ     .nox
        INC     <ZB
        LDB     <ZC
        PSHS    B
        LDB     <ZB
        PSHS    B
        BSR     SPRPUSH
        PULS    D
        STD     <ZB
        DEC     <ZB
.nox:
        ; 下のマスはマス行の途中にいるときだけ
        LDA     SPC_D
        ANDA    #7
        BEQ     .fin
        INC     <ZC
        LDB     <ZC
        PSHS    B
        LDB     <ZB
        PSHS    B
        BSR     SPRPUSH
        PULS    D
        STD     <ZB
        LDA     SPC_E
        ANDA    #1
        BEQ     .fin
        INC     <ZB
        BSR     SPRPUSH
.fin:
        LDA     SPC_D
        STA     <ZD
        LDA     SPC_E
        STA     <ZE
        RTS

; ---------------------------------------------------------------------
; DRAWSPR_C - 覆うマスを記録してからスプライトを描く
; ---------------------------------------------------------------------
DRAWSPR_C:
        STA     GFX_COL
        PSHS    X
        BSR     SPRCOVER
        PULS    X
        LDA     GFX_COL
        BRA     DRAWSPR

; ---------------------------------------------------------------------
; DRAWDOGS - 生きている犬をすべて描く
; ---------------------------------------------------------------------
DRAWDOGS:
        LDA     NDOGS
        STA     <ZB
        CLRA
.lp:
        LEAS    -2,S
        PSHS    CC
        LDB     <ZB
        STB     1,S
        LDB     <ZC
        STB     2,S
        PULS    CC
        PSHS    CC,A
        BSR     DRAWONEDOG
        BSR     VBPOLL
        PULS    CC,A
        INCA
        PULS    B
        STB     <ZB
        PULS    B
        STB     <ZC
        DEC     <ZB
        BNE     .lp
        RTS

; ---------------------------------------------------------------------
; DRAWONEDOG - 犬 1 匹を描く
;   入力: A = 犬 ID
; ---------------------------------------------------------------------
DRAWONEDOG:
        STA     TMPB2
        BSR     DOGADDR
        PSHS    U
        PULS    Y
        LDA     D_FLAGS,Y
        ANDA    #DF_ALIVE
        BNE     .zz14
        RTS
.zz14
        ; 無敵中は点滅させる
        LDA     D_INVULN,Y
        TSTA
        BEQ     .visible
        LDA     FRAMECNT
        ANDA    #0x02
        BEQ     .zz15
        RTS
.zz15
.visible:
        ; --- 描く位置 ---
        LDA     D_X,Y
        ASLA
        STA     <ZE
        LDA     D_Y,Y
        ASLA
        ASLA
        ASLA
        STA     <ZD
        LDA     D_FLAGS,Y
        ANDA    #DF_MOVING
        BEQ     .nohalf
        LDA     D_MOVET,Y
        ASLA
        CMPA    D_STEPTIME,Y
        BHS     .nohalf
        ; 移動の前半は移動元から半分だけ進んだ位置
        LDA     D_FROMX,Y
        ASLA
        STA     <ZE
        LDA     D_X,Y
        SUBA    D_FROMX,Y
        ADDA    <ZE
        STA     <ZE
        LDA     D_FROMY,Y
        ASLA
        ASLA
        ASLA
        STA     <ZD
        LDA     D_Y,Y
        SUBA    D_FROMY,Y
        ASLA
        ASLA
        ADDA    <ZD
        STA     <ZD
.nohalf:
        LDA     <ZD
        STA     TMPB0
        LDA     <ZE
        STA     TMPB1
        ; --- ボスは 2 倍の大きさ ---
        LDA     D_FLAGS,Y
        ANDA    #DF_BOSS
        BNE     DRAWBOSS
        ; --- スプライトを選ぶ ---
        LDA     TMPB2
        BSR     DOGBREED
        BSR     BREEDPTR
        LEAU    1,U
        LEAU    1,U
        LEAU    1,U
        ; B_EAR (0..2)
        LDA     ,U
        ASLA
        ASLA
        ASLA
        ; 耳*16
        ASLA
        STA     <ZC
        ; おしっこ中は専用の絵
        LDA     D_PEET,Y
        ORA     D_PEET+1,Y
        BEQ     .walk
        ; 耳*16 -> 耳*8
        LSR     <ZC
        LDA     D_DIR,Y
        ASLA
        ADDA    <ZC
        STA     <ZE
        LDB     #0
        STB     <ZD
        LDU     #SPRPEE
        LDD     <ZD
        LEAU    D,U
        BRA     .gotspr
.walk:
        LDA     D_FLAGS,Y
        ANDA    #DF_STEPFLIP
        BEQ     .f0
        LDA     #8
        ADDA    <ZC
        STA     <ZC
.f0:
        LDA     D_DIR,Y
        ASLA
        ADDA    <ZC
        STA     <ZE
        LDB     #0
        STB     <ZD
        LDU     #SPRDOG
        LDD     <ZD
        LEAU    D,U
.gotspr:
        LDA     ,U
        LEAU    1,U
        STU     <ZH
        LDB     ,U
        STB     <ZH
        LDU     <ZH
        STU     <ZH
        STA     <ZL
        LDU     <ZH
        PSHS    U
        PULS    X
        LDA     TMPB2
        BSR     DOGBODYCOL
        STA     <ZC
        ; 巻物の効果中は点滅で半透明っぽく見せる
        LDA     D_PASST,Y
        ORA     D_PASST+1,Y
        BEQ     .solid
        LDA     FRAMECNT
        ANDA    #0x01
        BEQ     .solid
        LDB     #C_WHITE
        STB     <ZC
.solid:
        LDA     TMPB0
        STA     <ZD
        LDA     TMPB1
        STA     <ZE
        LDA     <ZC
        BSR     DRAWSPR_C
        ; --- ボーナス面: 眠っている / 起きている印 ---
        LDA     BONUSMODE
        TSTA
        BNE     .zz16
        RTS
.zz16
        LDA     D_FLAGS,Y
        ANDA    #DF_PLAYER
        BEQ     .zz17
        RTS
.zz17
        LDA     D_FLAGS,Y
        ANDA    #DF_ASLEEP
        PSHS    CC
        LDX     #SPR_AWAKE
        PULS    CC
        BEQ     .aw
        LDX     #SPR_ZZZ
.aw:
        LDA     TMPB0
        SUBA    #8
        BHS     .tagy
        ; 一番上の行では犬の下に出す
        ADDA    #16
.tagy:
        STA     <ZD
        LDA     TMPB1
        STA     <ZE
        ; 印の位置を night.asm に知らせる (暗がりのマスを抜く)
        LDA     TMPB2
        ASLA
        STU     <ZH
        STA     <ZL
        LDU     <ZH
        STU     <ZH
        LDB     #NIGHTPOS >> 8
        STB     <ZH
        LDU     <ZH
        LDB     <ZD
        STB     ,U
        STU     <ZH
        INC     <ZL
        LDU     <ZH
        LDB     <ZE
        STB     ,U
        ; FM-7: 印のマスの暗がりを描く前に抜く
        BSR     NMLITNOW
        LDA     #C_WHITE
        BRA     DRAWSPR_C

; ---------------------------------------------------------------------
; DRAWBOSS - ボス犬 (32x16) を描く
; ---------------------------------------------------------------------
DRAWBOSS:
        LDA     TMPB2
        BSR     DOGBODYCOL
        STA     TMPB3
        LDX     #SPR_BOSS_TL
        LDA     TMPB0
        STA     <ZD
        LDA     TMPB1
        STA     <ZE
        LDA     TMPB3
        BSR     DRAWSPR_C
        LDA     TMPB1
        ADDA    #2
        CMPA    #HUD_X
        BHS     .skip1
        STA     <ZE
        LDA     TMPB0
        STA     <ZD
        LDX     #SPR_BOSS_TR
        LDA     TMPB3
        BSR     DRAWSPR_C
.skip1:
        LDA     TMPB0
        ADDA    #8
        CMPA    #193
        BLO     .zz18
        RTS
.zz18
        STA     <ZD
        LDX     #SPR_BOSS_BL
        LDA     TMPB1
        STA     <ZE
        LDA     TMPB3
        BSR     DRAWSPR_C
        LDA     TMPB1
        ADDA    #2
        CMPA    #HUD_X
        BLO     .zz19
        RTS
.zz19
        STA     <ZE
        LDA     TMPB0
        ADDA    #8
        STA     <ZD
        LDX     #SPR_BOSS_BR
        LDA     TMPB3
        BRA     DRAWSPR_C

; ---------------------------------------------------------------------
; DRAWCARS - 走っている車を描く
; ---------------------------------------------------------------------
; ---------------------------------------------------------------------
; CARSMARK - 車が動いた/消えたマスだけを汚す (FLUSHDIRTY の前に呼ぶ)
;   車は不透明で自分のマスを塗りつぶすので、止まっているあいだは
;   下の道路を描き直す必要がない。動いた瞬間だけ前の場所を汚す。
;   CARPBX/CARPROW に「いま描くべき場所」を残すので DRAWCARS はそれを使う。
; ---------------------------------------------------------------------
CARSMARK:
        LDY     #CARS
        LDX     #CARPBX
        LDB     #NCAR
        STB     <ZB
.lp:
        LDD     <ZB
        PSHS    D
        ; --- いまのバイト列 (0xFF = 画面の外) ---
        LDA     #0xFF
        STA     CARNBX
        LDA     CR_ACTIVE,Y
        TSTA
        BEQ     .got
        STU     <ZH
        LDB     CR_XLO,Y
        STB     <ZL
        LDU     <ZH
        STU     <ZH
        LDB     CR_XHI,Y
        STB     <ZH
        LDU     <ZH
        STU     <ZH
        LDB     <ZH
        BITB    #(1<<(7))
        ; まだ画面の左の外
        BNE     .got
        STU     <ZH
        LSR     <ZH
        LDU     <ZH
        STU     <ZH
        ROR     <ZL
        LDU     <ZH
        STU     <ZH
        LSR     <ZH
        LDU     <ZH
        STU     <ZH
        ROR     <ZL
        LDU     <ZH
        STU     <ZH
        LSR     <ZH
        LDU     <ZH
        ; x/8
        STU     <ZH
        ROR     <ZL
        LDU     <ZH
        TFR     U,D
        TSTA
        BNE     .got
        TFR     U,D
        TFR     B,A
        CMPA    #HUD_X
        BHS     .got
        STA     CARNBX
.got:
        ; --- 前に描いた場所と比べる ---
        LDA     CARNBX
        CMPA    0,X
        BNE     .moved
        LDA     CR_ROW,Y
        CMPA    NCAR,X
        ; 動いていない: 何もしない
        BEQ     .store
.moved:
        LDA     0,X
        CMPA    #0xFF
        ; 前は描いていない
        BEQ     .store
        ; 前の 4 バイト列が重なっていたマスを汚す
        LSRA
        ; 左のマス x
        STA     <ZB
        LDA     0,X
        ADDA    #3
        ; 右のマス x
        LSRA
        SUBA    <ZB
        INCA
        STA     CARN
        LDB     NCAR,X
        STB     <ZC
.mklp:
        LDB     <ZC
        PSHS    B
        LDB     <ZB
        PSHS    B
        BSR     MARKDIRTY
        PULS    D
        STD     <ZB
        INC     <ZB
        LDA     CARN
        DECA
        PSHS    CC
        STA     CARN
        PULS    CC
        BNE     .mklp
.store:
        LDA     CARNBX
        STA     0,X
        LDA     CR_ROW,Y
        STA     NCAR,X
        LEAX    1,X
        LDB     #((CR_SIZE)>>8)&0xFF
        STB     <ZD
        LDB     #(CR_SIZE)&0xFF
        STB     <ZE
        PSHS    A
        LDD     <ZD
        LEAY    D,Y
        PULS    A
        PULS    B
        STB     <ZB
        PULS    B
        STB     <ZC
        DEC     <ZB
        BNE     .lp
        RTS

; ---------------------------------------------------------------------
; CARSINIT - 「前に描いた場所」をなしにする (ステージの最初に呼ぶ)
; ---------------------------------------------------------------------
CARSINIT:
        LDU     #CARPBX
        LDD     #NCAR*2
        STD     <ZB
        LDA     #0xFF
        BRA     MEMFILL

; ---------------------------------------------------------------------
; DRAWCARS - 車を 32x8 の不透明スプライトで描く
;   CARSMARK が決めた位置 (CARPBX/CARPROW) に描くだけ。
; ---------------------------------------------------------------------
DRAWCARS:
        LDY     #CARS
        LDX     #CARPBX
        LDB     #NCAR
        STB     <ZB
.lp:
        LDD     <ZB
        PSHS    D
        LDA     0,X
        CMPA    #0xFF
        BEQ     .off
        STA     CARBX
        ; --- HUD にはみ出さない幅 (1..4) ---
        STA     <ZC
        LDA     #HUD_X
        SUBA    <ZC
        CMPA    #4
        BLO     .clip
        LDA     #4
.clip:
        STA     CARW
        ; --- 車の下の汚れたマスを先に描き直す (FLUSHDIRTY) ---
        LDB     NCAR,X
        STB     <ZC
        LDA     CARBX
        STA     <ZE
        LSRA
        ; 左のマス
        STA     <ZB
        LDA     CARW
        ADDA    <ZE
        DECA
        LSRA
        ; 右のマス
        STA     <ZE
.fc:
        ; 車ですっかり隠れるマス (2B >= CARBX かつ 2B + 2 <= CARBX + CARW) は
        ; 描き直さずに済ませる (車の絵は透明なしで全部を塗る)
        LDA     CARBX
        STA     <ZD
        LDA     <ZB
        ASLA
        CMPA    <ZD
        BLO     .part
        ADDA    #2
        STA     <ZD
        LDA     CARW
        LDU     #CARBX
        ADDA    ,U
        CMPA    <ZD
        BLO     .part
        BSR     FLUSHSKIP
        BRA     .fnext
.part:
        BSR     FLUSHCELL
.fnext:
        LDA     <ZB
        CMPA    <ZE
        BHS     .fcd
        INC     <ZB
        BRA     .fc
.fcd:
        ; --- 絵を選ぶ: 色*2 + 向き ---
        LDA     CR_COLOR,Y
        ANDA    #3
        ASLA
        ADDA    CR_SIGN,Y
        ASLA
        STA     <ZE
        LDB     #0
        STB     <ZD
        LDU     #SPRCAR
        LDD     <ZD
        LEAU    D,U
        LDA     ,U
        LEAU    1,U
        STU     <ZH
        LDB     ,U
        STB     <ZH
        LDU     <ZH
        STU     <ZH
        STA     <ZL
        LDU     <ZH
        PSHS    U
        ; --- VRAM アドレス ---
        LDA     NCAR,X
        ASLA
        ASLA
        ASLA
        STA     <ZD
        LDA     CARBX
        STA     <ZE
        BSR     VADDR_PX
        ; DE = VRAM
        LDD     <ZD
        STU     <ZD
        TFR     D,U
        ; HL = 絵
        PULS    U
        LDA     CARW
        CMPA    #4
        BNE     .wclip
        BSR     BLITOPQ4
        BRA     .off
.wclip:
        BSR     BLITOPQW
.off:
        PULS    B
        STB     <ZB
        PULS    B
        STB     <ZC
        LEAX    1,X
        LDB     #((CR_SIZE)>>8)&0xFF
        STB     <ZD
        LDB     #(CR_SIZE)&0xFF
        STB     <ZE
        PSHS    A
        LDD     <ZD
        LEAY    D,Y
        PULS    A
        DEC     <ZB
        BNE     .lp
        RTS

; =====================================================================
; HUD
; =====================================================================

; ---------------------------------------------------------------------
; HUD の並び (元の版の DrawPanel を 640x400 -> 640x200 に)。
;   元の版の文字は 400 ドットの画面で 8 ドット = こちらの 4 行ぶんなので、
;   8 行の文字が重ならないよう行の間だけ少し詰めてある。並びと横の位置は同じ。
; ---------------------------------------------------------------------
HX              EQU HUD_X+1     ; 左端 (元の版の X = FieldW + 8)
HXV             EQU HUD_X+12    ; SCORE / HI の値 (X + 88)
HY_LOGO         EQU 2
HY_STAGE        EQU 14
HY_SCORE        EQU 25
HY_HI           EQU 34
HY_LIVES        EQU 45
HY_TIME         EQU 56
HY_AREA         EQU 67
HY_BAR          EQU 77              ; 5 行
HY_LIST         EQU 87              ; 犬ごとの面積 (9 行おき)
HY_FPS          EQU 192
BAR_W           EQU 144             ; ドット (18 バイト)

; ---------------------------------------------------------------------
; HUDFPS - 1 秒あたりのティック数を HUD のいちばん下に出す (T キーで切り替え)
;   30 と出れば設計どおりの速さ。小さいほど重い。
; ---------------------------------------------------------------------
HUDFPS:
        LDA     FPSVAL
        STU     <ZH
        STA     <ZL
        LDU     <ZH
        STU     <ZH
        LDB     #0
        STB     <ZH
        LDU     <ZH
        LDB     #((STRBUF)>>8)&0xFF
        STB     <ZD
        LDB     #(STRBUF)&0xFF
        STB     <ZE
        LDB     #2
        STB     <ZB
        BSR     NUMSTR
        LDA     #C_YELLOW
        STA     GFX_COL
        LDU     #S_TPS
        LDB     #HX
        STB     <ZB
        LDB     #HY_FPS
        STB     <ZC
        BSR     DRAWSTR
        LDA     #C_YELLOW
        STA     GFX_COL
        LDU     #STRBUF
        LDB     #HX+4
        STB     <ZB
        LDB     #HY_FPS
        STB     <ZC
        BRA     DRAWSTR

HUDFPSCLR:
        LDA     #C_WHITE
        STA     GFX_COL
        LDU     #S_TPSCLR
        LDB     #HX
        STB     <ZB
        LDB     #HY_FPS
        STB     <ZC
        BRA     DRAWSTR

; ---------------------------------------------------------------------
; HUDALL - HUD を全部描く
; ---------------------------------------------------------------------
HUDALL:
        LDA     #C_DARK
        ; これ以降 HUD の文字は暗い背景で描く
        STA     HUDBG
        ; 右側を暗い色 (色 1 = 青のプレーンだけ) で塗る (元の版の PanelBg)
        LDB     #0
        STB     <ZD
        LDB     #HUD_X
        STB     <ZE
        BSR     VADDR_PX
        LDB     #200
        STB     <ZD
        LDB     #80-HUD_X
        STB     <ZE
        LDA     #C_DARK
        LDB     #0xFF
        STB     <ZC
        BSR     VPAINT
        ; 左に 1 ドットの仕切り線 (色 4 = 緑のプレーンだけ)
        LDB     #0
        STB     <ZD
        LDB     #HUD_X
        STB     <ZE
        BSR     VADDR_PX
        LDB     #200
        STB     <ZD
        LDB     #1
        STB     <ZE
        LDA     #4
        LDB     #0x80
        STB     <ZC
        BSR     VPAINT

        ; 肉球と "SHIBA JINTORI" (元の版と同じ橙)
        LDX     #SPR_PAW
        LDA     #C_ORANGE
        LDB     #HY_LOGO
        STB     <ZD
        LDB     #HX
        STB     <ZE
        BSR     DRAWSPR
        LDA     #C_ORANGE
        STA     GFX_COL
        LDU     #S_LOGO
        ; X + 20
        LDB     #HX+2
        STB     <ZB
        LDB     #HY_LOGO
        STB     <ZC
        BSR     DRAWSTR
        ; 見出し (元の版の 0x9AA4C8 = 水色)
        LDU     #HUDLABELS
.lab:
        LDA     ,U
        TSTA
        BEQ     .labd
        STA     <ZC
        LEAU    1,U
        LDB     ,U
        STB     <ZE
        LEAU    1,U
        LDB     ,U
        STB     <ZD
        LEAU    1,U
        PSHS    U
        LDD     <ZD
        STU     <ZD
        TFR     D,U
        LDA     #C_BLUE
        STA     GFX_COL
        LDB     #HX
        STB     <ZB
        BSR     DRAWSTR
        PULS    U
        BRA     .lab
.labd:
        LDA     #0xFF
        ; 残機も描かせる
        STA     LIVESSHOWN
        LDA     #1
        STA     AREADIRTY
        STA     LISTDIRTY
        BRA     HUDVALUES

HUDLABELS:
        DB      HY_SCORE
        DWL     S_SCORE
        DB      HY_HI
        DWL     S_HI
        DB      HY_LIVES
        DWL     S_LIVES
        DB      HY_TIME
        DWL     S_TIME
        DB      HY_AREA
        DWL     S_AREA
        DB      0

; ---------------------------------------------------------------------
; HUDVALUES - 数字の部分を描き直す
;   犬ごとの一覧と面積の帯は、変わったとき (LISTDIRTY / AREADIRTY) だけ
; ---------------------------------------------------------------------
HUDVALUES:
        ; --- STAGE 01 / BONUS STAGE ---
        LDA     BONUSMODE
        TSTA
        BEQ     .stage
        LDA     #C_YELLOW
        STA     GFX_COL
        LDU     #S_BONUSST
        BRA     .stput
.stage:
        LDA     STAGE
        STU     <ZH
        STA     <ZL
        LDU     <ZH
        STU     <ZH
        LDB     #0
        STB     <ZH
        LDU     <ZH
        LDB     #((STRBUF+6)>>8)&0xFF
        STB     <ZD
        LDB     #(STRBUF+6)&0xFF
        STB     <ZE
        LDB     #2
        STB     <ZB
        BSR     NUMSTR
        LDU     #STRBUF+6
        BSR     ZEROPAD
        LDU     #S_STAGE6
        LDD     #STRBUF
        STD     <ZD
        LDD     #6
        STD     <ZB
        JSR     ZLDIR
        LDA     #C_WHITE
        STA     GFX_COL
        LDU     #STRBUF
.stput:
        LDB     #HX
        STB     <ZB
        LDB     #HY_STAGE
        STB     <ZC
        BSR     DRAWSTR
        ; --- SCORE / HI (7 桁、0 で埋める) ---
        LDU     #SCORE
        LDB     #HY_SCORE
        STB     <ZC
        BSR     .num7
        ; 1 位と今の点の大きいほう (元の版と同じ)
        BSR     HIDISPPTR
        LDB     #HY_HI
        STB     <ZC
        BSR     .num7
        ; --- TIME (3 桁。残り 20 秒からは赤) ---
        LDA     SECLEFT
        STU     <ZH
        STA     <ZL
        LDU     <ZH
        STU     <ZH
        LDB     #0
        STB     <ZH
        LDU     <ZH
        LDB     #((STRBUF)>>8)&0xFF
        STB     <ZD
        LDB     #(STRBUF)&0xFF
        STB     <ZE
        LDB     #3
        STB     <ZB
        BSR     NUMSTR
        LDA     SECLEFT
        CMPA    #21
        LDA     #C_WHITE
        BHS     .tcol
        LDA     #C_RED
.tcol:
        STA     GFX_COL
        LDU     #STRBUF
        ; X + 120
        LDB     #HUD_X+16
        STB     <ZB
        LDB     #HY_TIME
        STB     <ZC
        BSR     DRAWSTR
        ; --- AREA nn%/75% (全体のなわばり率) ---
        LDB     CLAIMED
        STB     <ZL
        LDB     CLAIMED+1
        STB     <ZH
        LDU     <ZH
        ; *100/750 = *2/15
        PSHS    A
        TFR     U,D
        LEAU    D,U
        PULS    A
        LDB     #15
        STB     <ZC
        BSR     DIVHLC
        LDB     #((STRBUF)>>8)&0xFF
        STB     <ZD
        LDB     #(STRBUF)&0xFF
        STB     <ZE
        LDB     #3
        STB     <ZB
        BSR     NUMSTR
        LDU     #S_PCT75
        LDD     #STRBUF+3
        STD     <ZD
        LDD     #6
        STD     <ZB
        JSR     ZLDIR
        LDA     #C_WHITE
        STA     GFX_COL
        LDU     #STRBUF
        ; X + 80
        LDB     #HUD_X+11
        STB     <ZB
        LDB     #HY_AREA
        STB     <ZC
        BSR     DRAWSTR
        ; --- LIVES ---
        BSR     HUDLIVES
        ; --- 帯と一覧 ---
        LDA     LISTDIRTY
        TSTA
        BEQ     .nolist
        CLRA
        STA     LISTDIRTY
        BSR     HUDLIST
.nolist:
        LDA     AREADIRTY
        TSTA
        BNE     .zz20
        RTS
.zz20
        CLRA
        STA     AREADIRTY
        BSR     HUDBAR
        BRA     HUDAREAS

; .num7 - 3 バイトの値 HL を 7 桁 (0 埋め) で、HXV 列・行 C に白で
.num7:
        LDB     <ZC
        PSHS    B
        LDB     <ZB
        PSHS    B
        LDB     #((STRBUF)>>8)&0xFF
        STB     <ZD
        LDB     #(STRBUF)&0xFF
        STB     <ZE
        LDB     #7
        STB     <ZB
        BSR     NUMSTR24
        LDU     #STRBUF
        BSR     ZEROPAD
        PULS    D
        STD     <ZB
        LDA     #C_WHITE
        STA     GFX_COL
        LDU     #STRBUF
        LDB     #HXV
        STB     <ZB
        BRA     DRAWSTR

; ZEROPAD - 文字列 HL の頭の空白を 0 に
ZEROPAD:
        LDA     ,U
        CMPA    #' '
        BEQ     .zz21
        RTS
.zz21
        LDB     #'0'
        STB     ,U
        LEAU    1,U
        BRA     ZEROPAD

; DIVHLC - HL = HL / C (A = 余り)。C は 128 未満
DIVHLC:
        CLRA
        LDB     #16
        STB     <ZB
.l:
        PSHS    A
        TFR     U,D
        ASLB
        ROLA
        TFR     D,U
        PULS    A
        ROLA
        CMPA    <ZC
        BLO     .n
        SUBA    <ZC
        STU     <ZH
        INC     <ZL
        LDU     <ZH
.n:
        DEC     <ZB
        BNE     .l
        RTS

; ---------------------------------------------------------------------
; HUDLIVES - 残機 (元の版と同じく 5 匹までは顔を並べ、6 以上は「顔 x 数」)
; ---------------------------------------------------------------------
LIVES_X         EQU HUD_X+7             ; X + 48

HUDLIVES:
        LDA     LIVES
        LDU     #LIVESSHOWN
        CMPA    ,U
        ; 変わっていなければ描かない
        BNE     .zz22
        RTS
.zz22
        STA     ,U
        CMPA    #6
        BLO     .few
        ; 6 以上: 顔 + "x 7"
        LDB     #LIVES_X
        STB     <ZE
        LDB     #HY_LIVES
        STB     <ZD
        BSR     HUDBLANK16
        LDB     #LIVES_X
        STB     <ZE
        LDB     #HY_LIVES
        STB     <ZD
        BSR     LIFEFACE
        LDA     LIVES
        ADDA    #'0'
        STA     S_XN+2
        LDA     #C_WHITE
        STA     GFX_COL
        LDU     #S_XN
        LDB     #LIVES_X+2
        STB     <ZB
        LDB     #HY_LIVES
        STB     <ZC
        BRA     DRAWSTR
.few:
        LDB     #0
        STB     <ZB
.lp:
        LDA     <ZB
        CMPA    #5
        BLO     .zz23
        RTS
.zz23
        LDB     <ZC
        PSHS    B
        LDB     <ZB
        PSHS    B
        ASLA
        ADDA    #LIVES_X
        STA     <ZE
        LDB     #HY_LIVES
        STB     <ZD
        LDB     <ZE
        PSHS    B
        LDB     <ZD
        PSHS    B
        BSR     HUDBLANK16
        PULS    D
        STD     <ZD
        PULS    D
        STD     <ZB
        LDD     <ZB
        PSHS    D
        LDA     LIVES
        CMPA    <ZB
        BEQ     .skip
        BLO     .skip
        BSR     LIFEFACE
.skip:
        PULS    D
        STD     <ZB
        INC     <ZB
        BRA     .lp
; HUDBLANK16 - 16x8 を HUD の地の色で塗る (D = 行, E = バイト列)
HUDBLANK16:
        BSR     VADDR_PX
        PSHS    A
        LDD     <ZD
        STU     <ZD
        TFR     D,U
        PULS    A
        LDU     #OPQ_HUDBG
        BRA     BLITOPQ2

; LIFEFACE - 柴犬の顔を (D, E) に (黒柴は紺に溶けるので水色の輪郭の絵)
LIFEFACE:
        LDA     SHIBACOLOR
        CMPA    #1
        BNE     .col
        LDX     #SPR_LIFEK
        LDA     #C_BLUE
        BRA     DRAWSPR
.col:
        LDX     #SPR_LIFE
        BSR     BREEDPTR
        LEAU    1,U
        LEAU    1,U
        LDA     ,U
        BRA     DRAWSPR

; ---------------------------------------------------------------------
; HUDBAR - 全体のなわばりの帯 (犬ごとの色を並べる。75% に白い目印)
;   色ごとのプレーンを TMPBUF (18 バイト x 3) に作ってから流しこむ。
;   まだ誰のものでもないところは濃い草の色。
; ---------------------------------------------------------------------
HUDBAR:
        ; 地 = 色 5 (プレーン 0 と 2)
        LDU     #TMPBUF
        LDB     #18
        STB     <ZB
.f0:
        LDB     #0xFF
        STB     ,U
        LEAU    1,U
        DEC     <ZB
        BNE     .f0
        LDB     #18
        STB     <ZB
.f1:
        LDB     #0
        STB     ,U
        LEAU    1,U
        DEC     <ZB
        BNE     .f1
        LDB     #18
        STB     <ZB
.f2:
        LDB     #0xFF
        STB     ,U
        LEAU    1,U
        DEC     <ZB
        BNE     .f2
        CLRA
        STA     BAR_X0
        STA     BAR_I
        LDU     #0
        TFR     U,D
        EXG     A,B
        STD     BAR_CUM
.dog:
        LDA     BAR_I
        LDU     #NDOGS
        CMPA    ,U
        BHS     .blit
        BSR     DOGADDR
        LDB     #((D_AREA)>>8)&0xFF
        STB     <ZD
        LDB     #(D_AREA)&0xFF
        STB     <ZE
        PSHS    A
        LDD     <ZD
        LEAU    D,U
        PULS    A
        LDB     ,U
        STB     <ZE
        LEAU    1,U
        LDB     ,U
        STB     <ZD
        LDB     BAR_CUM
        STB     <ZL
        LDB     BAR_CUM+1
        STB     <ZH
        LDU     <ZH
        PSHS    A
        LDD     <ZD
        LEAU    D,U
        PULS    A
        STU     <ZH
        LDB     <ZL
        STB     BAR_CUM
        LDB     <ZH
        STB     BAR_CUM+1
        ; 右端 = 累計 * 144 / 750 = 累計 * 24 / 125
        STU     <ZH
        LDB     <ZH
        STB     <ZD
        STU     <ZH
        LDB     <ZL
        STB     <ZE
        PSHS    A
        TFR     U,D
        LEAU    D,U
        PULS    A
        ; *3
        PSHS    A
        LDD     <ZD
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
        ; *24
        PSHS    A
        TFR     U,D
        LEAU    D,U
        PULS    A
        LDB     #125
        STB     <ZC
        BSR     DIVHLC
        TFR     U,D
        TFR     B,A
        STA     BAR_X1
        LDA     BAR_I
        BSR     DOGTCOL
        STA     BAR_COL
        BSR     BARFILL
        LDA     BAR_X1
        STA     BAR_X0
        LDU     #BAR_I
        INC     ,U
        BRA     .dog
.blit:
        ; 5 行に流しこむ (TMPBUF の 18 バイト x 3 プレーン。FM-7 はサブ CPU が描く)
        LDB     #HY_BAR
        STB     <ZD
        LDB     #HX
        STB     <ZE
        BSR     BLITBAR
        ; 75% の白い目印 (ドット 108 = バイト HX+13 の bit3)。帯の上下に 1 行はみ出す
        LDB     #HY_BAR-1
        STB     <ZD
        LDB     #HX+13
        STB     <ZE
        BSR     VADDR_PX
        LDB     #7
        STB     <ZD
        LDB     #1
        STB     <ZE
        LDA     #C_WHITE
        LDB     #0x08
        STB     <ZC
        BRA     VPAINT

; BARFILL - TMPBUF の帯の BAR_X0 .. BAR_X1-1 ドットを色 BAR_COL に
BARFILL:
        LDA     BAR_X0
        STA     <ZC
.lp:
        LDA     BAR_X1
        CMPA    <ZC
        BNE     .zz24
        RTS
.zz24
        BHS     .zz25
        RTS
.zz25
        ; マスク B, バイト位置 HL
        LDA     <ZC
        ANDA    #7
        PSHS    CC
        LDB     #0x80
        STB     <ZB
        PULS    CC
        BEQ     .m
.s:
        LSR     <ZB
        DECA
        BNE     .s
.m:
        LDA     <ZC
        LSRA
        BCC     .zz26
        ORA     #0x80
.zz26
        LSRA
        BCC     .zz27
        ORA     #0x80
.zz27
        LSRA
        BCC     .zz28
        ORA     #0x80
.zz28
        ANDA    #0x1F
        STA     <ZE
        LDB     #0
        STB     <ZD
        LDU     #TMPBUF
        TFR     U,D
        ADDD    <ZD
        TFR     D,U
        LDA     BAR_COL
        STA     <ZD
        LDB     #3
        STB     <ZE
.p:
        ROR     <ZD
        LDA     ,U
        BHS     .clr
        ORA     <ZB
        BRA     .put
.clr:
        LDB     <ZC
        PSHS    B
        LDB     <ZB
        PSHS    B
        STA     <ZC
        LDA     <ZB
        EORA    #0xFF
        ANDA    <ZC
        PULS    B
        STB     <ZB
        PULS    B
        STB     <ZC
.put:
        STA     ,U
        LDD     <ZD
        PSHS    D
        LDD     #18
        STD     <ZD
        TFR     U,D
        ADDD    <ZD
        TFR     D,U
        PULS    D
        STD     <ZD
        DEC     <ZE
        BNE     .p
        INC     <ZC
        BRA     .lp

; ---------------------------------------------------------------------
; HUDLIST - 犬ごとの行 (色の印・顔・名前)。退場した犬は "OUT"
; HUDAREAS - その右の面積 (3 桁、なわばりの色)
; ---------------------------------------------------------------------
HUDLIST:
        CLRA
.lp:
        LDU     #NDOGS
        CMPA    ,U
        BLO     .zz29
        RTS
.zz29
        STA     BAR_I
        ; D = 行
        BSR     LISTROW
        STA     BAR_Y
        ; 左の色の印 (元の版の 3 ドットの帯): バイト HUD_X の bit3..1
        LDA     BAR_I
        BSR     DOGTCOL
        STA     BAR_COL
        LDA     BAR_Y
        STA     <ZD
        LDB     #HUD_X
        STB     <ZE
        BSR     VADDR_PX
        LDB     #8
        STB     <ZD
        LDB     #1
        STB     <ZE
        LDA     BAR_COL
        LDB     #0x0E
        STB     <ZC
        BSR     VPAINT
        ; 顔: 地を塗ってから
        LDA     BAR_Y
        STA     <ZD
        LDB     #HX
        STB     <ZE
        BSR     HUDBLANK16
        LDA     BAR_I
        BSR     DOGADDR
        PSHS    U
        PULS    X
        LDA     D_FLAGS,X
        STA     BAR_FL
        LDA     BAR_Y
        STA     <ZD
        LDB     #HX
        STB     <ZE
        LDA     BAR_FL
        ANDA    #DF_PLAYER
        BEQ     .enemy
        BSR     LIFEFACE
        BRA     .name
.enemy:
        LDD     <ZD
        PSHS    D
        LDA     BAR_I
        BSR     DOGBREED
        BSR     BREEDPTR
        LEAU    1,U
        LEAU    1,U
        ; 体の色
        LDB     ,U
        STB     <ZC
        LEAU    1,U
        ; 耳
        LDA     ,U
        ASLA
        ASLA
        ASLA
        ASLA
        ; 耳 * 32 (SPRDOG の正面の絵)
        ASLA
        STA     <ZE
        LDB     #0
        STB     <ZD
        LDU     #SPRDOG
        LDD     <ZD
        LEAU    D,U
        LDA     ,U
        LEAU    1,U
        STU     <ZH
        LDB     ,U
        STB     <ZH
        LDU     <ZH
        STU     <ZH
        STA     <ZL
        LDU     <ZH
        PSHS    U
        PULS    X
        LDA     BAR_FL
        ANDA    #DF_ALIVE
        PSHS    CC
        LDA     <ZC
        PULS    CC
        BNE     .alive
        ; 退場した犬はくすんだ色
        LDA     #C_GRASS2
.alive:
        PULS    B
        STB     <ZD
        PULS    B
        STB     <ZE
        BSR     DRAWSPR
.name:
        ; 名前 (10 文字に空白で埋める)。自分は黄、退場は "OUT"
        LDU     #STRBUF
        LDB     #10
        STB     <ZB
.bl:
        LDB     #' '
        STB     ,U
        LEAU    1,U
        DEC     <ZB
        BNE     .bl
        LDB     #0
        STB     ,U
        LDA     BAR_FL
        ANDA    #DF_ALIVE
        PSHS    CC
        LDU     #S_OUT3
        PULS    CC
        PSHS    CC
        LDB     #C_GRASS2
        STB     <ZC
        PULS    CC
        BEQ     .cp
        LDA     BAR_I
        BSR     DOGBREED
        BSR     BREEDPTR
        LDD     #4
        STD     <ZD
        LDD     <ZD
        LEAU    D,U
        LDA     ,U
        LEAU    1,U
        STU     <ZH
        LDB     ,U
        STB     <ZH
        LDU     <ZH
        STU     <ZH
        STA     <ZL
        LDU     <ZH
        LDB     #C_WHITE
        STB     <ZC
        LDA     BAR_FL
        ANDA    #DF_PLAYER
        BEQ     .cp
        LDB     #C_YELLOW
        STB     <ZC
.cp:
        LDA     <ZC
        STA     GFX_COL
        LDD     #STRBUF
        STD     <ZD
.cl:
        LDA     ,U
        TSTA
        BEQ     .cd
        STA     [ZD]
        LEAU    1,U
        INC     <ZE
        BNE     .zz30
        INC     <ZD
.zz30
        BRA     .cl
.cd:
        LDU     #STRBUF
        ; X + 22
        LDB     #HUD_X+4
        STB     <ZB
        LDA     BAR_Y
        STA     <ZC
        BSR     DRAWSTR
        LDA     BAR_I
        INCA
        BRA     .lp

HUDAREAS:
        CLRA
.lp:
        LDU     #NDOGS
        CMPA    ,U
        BLO     .zz31
        RTS
.zz31
        STA     BAR_I
        BSR     DOGADDR
        LDB     #((D_AREA)>>8)&0xFF
        STB     <ZD
        LDB     #(D_AREA)&0xFF
        STB     <ZE
        PSHS    A
        LDD     <ZD
        LEAU    D,U
        PULS    A
        LDB     ,U
        STB     <ZE
        LEAU    1,U
        LDB     ,U
        STB     <ZD
        PSHS    A
        LDD     <ZD
        STU     <ZD
        TFR     D,U
        PULS    A
        LDB     #((STRBUF)>>8)&0xFF
        STB     <ZD
        LDB     #(STRBUF)&0xFF
        STB     <ZE
        LDB     #3
        STB     <ZB
        BSR     NUMSTR
        LDA     BAR_I
        BSR     DOGTCOL
        STA     GFX_COL
        LDA     BAR_I
        BSR     LISTROW
        STA     <ZC
        LDU     #STRBUF
        ; X + 120
        LDB     #HUD_X+16
        STB     <ZB
        BSR     DRAWSTR
        LDA     BAR_I
        INCA
        BRA     .lp

; LISTROW - 犬 A の行 -> A
LISTROW:
        STA     <ZB
        ASLA
        ASLA
        ASLA
        ; *9
        ADDA    <ZB
        ADDA    #HY_LIST
        RTS

S_LOGO:
        DB      "SHIBA JINTORI",0
S_STAGE6:
        DB      "STAGE "
S_BONUSST:
        DB      "BONUS STAGE",0
S_PCT75:
        DB      "%/75%",0
S_OUT3:
        DB      "OUT",0
S_XN:
        ; うしろの空白で 2 匹目以降の顔を消す
        DB      "x 6       ",0

; ---------------------------------------------------------------------
; HUDMSG - HUD の下にメッセージを出す (HL = 文字列, A = 色)
; ---------------------------------------------------------------------
HUDMSG:
        STA     TMPB3
        PSHS    U
        LDA     #C_WHITE
        STA     GFX_COL
        LDU     #S_BLANK20
        ; HUD_X には仕切り線があるので 1 つ右から
        LDB     #HUD_X+1
        STB     <ZB
        LDB     #184
        STB     <ZC
        BSR     DRAWSTR
        PULS    U
        LDA     TMPB3
        STA     GFX_COL
        LDB     #HUD_X+1
        STB     <ZB
        LDB     #184
        STB     <ZC
        BRA     DRAWSTR

S_BLANK20:
        ; 19 文字 (HUD_X+1 から右端まで)
        DB      "                   ",0

; ---------------------------------------------------------------------
; NUMSTR24 - 24bit の値 (HL が指す 3 バイト) を 10 進にする
; ---------------------------------------------------------------------
NUMSTR24:
        LDA     ,U
        STA     TMPW0
        LEAU    1,U
        LDA     ,U
        STA     TMPW0+1
        LEAU    1,U
        LDA     ,U
        STA     TMPW1
        LDD     <ZD
        PSHS    D
        LDB     <ZB
        STB     <ZC
        LDA     <ZE
        ADDA    <ZC
        STA     <ZE
        BHS     .n1
        INC     <ZD
.n1:
        CLRA
        STA     [ZD]
.loop:
        TST     <ZE
        BNE     .zz32
        DEC     <ZD
.zz32
        DEC     <ZE
        BSR     DIV10_24
        ADDA    #'0'
        STA     [ZD]
        DEC     <ZC
        BEQ     .done
        LDA     TMPW0
        TSTA
        BNE     .loop
        LDA     TMPW0+1
        TSTA
        BNE     .loop
        LDA     TMPW1
        TSTA
        BNE     .loop
.pad:
        TST     <ZE
        BNE     .zz33
        DEC     <ZD
.zz33
        DEC     <ZE
        LDA     #' '
        STA     [ZD]
        DEC     <ZC
        BNE     .pad
.done:
        PULS    B
        STB     <ZD
        PULS    B
        STB     <ZE
        RTS

; ---------------------------------------------------------------------
; DIV10_24 - TMPW0..TMPW1 (24bit) を 10 で割る。余りを A に返す
; ---------------------------------------------------------------------
DIV10_24:
        ; 呼び出し側は C を桁数に使っている
        LDD     <ZB
        PSHS    D
        LDB     #24
        STB     <ZB
        LDB     #0
        STB     <ZC
.lp:
        LDU     #TMPW0
        ASL     ,U
        LEAU    1,U
        ROL     ,U
        LEAU    1,U
        ROL     ,U
        LDA     <ZC
        ROLA
        STA     <ZC
        SUBA    #10
        BLO     .skip
        STA     <ZC
        LDU     #TMPW0
        INC     ,U
.skip:
        DEC     <ZB
        BNE     .lp
        LDA     <ZC
        PULS    B
        STB     <ZB
        PULS    B
        STB     <ZC
        RTS
