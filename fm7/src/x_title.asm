; z2m.py が title.asm から作りました。直接編集しないこと。
; =====================================================================
; title.asm - タイトル画面 (元の版の App.DrawTitle に寄せたもの)
; =====================================================================
; 元の版 (640x400) の並びを 640x200 に縦半分で写している:
;   ハイスコア / 肉球の飾り / 大きな "SHIBA JINTORI" (影つき) / 副題
;   柴犬えらび (選ぶと黄色い枠で跳ねる) / 点滅する開始の案内
;   遊び方 / 行進する犬たち / 下の帯に著作権表示
; 背景は草を暗くしたもの (PALTITLE が色 0 と 5 を暗い緑にする)。
; =====================================================================

T_HI_Y          EQU 2
T_LOGO_Y        EQU 16
T_TAG_Y         EQU 42
T_SEL_Y         EQU 55
PICK_TOP        EQU 66              ; 枠の上の行
PICK_BOT        EQU 110             ; 枠の下の行
PICK_CY0        EQU 8               ; 枠をふくむマス行 (64..111)
PICK_CY1        EQU 14
PICK_CYDOG      EQU 12              ; 犬だけのマス行 (64..95)
PICK_DOGY       EQU 71
PICK_NAMEY      EQU 100
T_PRESS_Y       EQU 117
T_PRESS_X       EQU 10
T_PRESS_W       EQU 61              ; 横 2 倍 30 文字 + 影
T_PRESS_H       EQU 9
T_PRESS_CX0     EQU 5               ; そのマスの範囲 (点滅で消すとき)
T_PRESS_CX1     EQU 36
T_PRESS_CY0     EQU 14
T_PRESS_CY1     EQU 16
T_I1_Y          EQU 132
T_I2_Y          EQU 141
T_I3_Y          EQU 150
T_I4_Y          EQU 159
T_PARADE_Y      EQU 168
T_PARADE_CY     EQU 21
T_BAR_Y         EQU 184
T_COPY_Y        EQU 188
TSNAP           EQU ARR_DIRTYQ      ; 点滅用の保存場所 (タイトルでは空いている)

; ---------------------------------------------------------------------
; TITLESCREEN - タイトル画面。しばらく放置するとデモに進む
; ---------------------------------------------------------------------
TITLESCREEN:
        BSR     CLS
        BSR     PALTITLE
        BSR     TITLEDRAW
        LDA     #BGM_TITLE
        BSR     BGMSTART
        LDU     #0
        STU     <ZH
        LDB     <ZL
        STB     IDLETIMER
        LDB     <ZH
        STB     IDLETIMER+1
        ; 描いているあいだに離したキーを読み直す
        BSR     READKEYS
.loop:
        BSR     WAITVSYNC
        LDB     FRAMECNT
        STB     <ZL
        LDB     FRAMECNT+1
        STB     <ZH
        LDU     <ZH
        LEAU    1,U
        STU     <ZH
        LDB     <ZL
        STB     FRAMECNT
        LDB     <ZH
        STB     FRAMECNT+1
        BSR     READKEYS
        ; --- 左右で柴犬の色を選ぶ ---
        BSR     KEYLEFT
        BEQ     .nl
        LDA     SHIBACOLOR
        TSTA
        BEQ     .nl
        DECA
        BSR     TPICKMOVE
.nl:
        BSR     KEYRIGHT
        BEQ     .nr
        LDA     SHIBACOLOR
        CMPA    #SHIBACOUNT-1
        BHS     .nr
        INCA
        BSR     TPICKMOVE
.nr:
        ; --- 上: ハイスコア / 下: 実績 ---
        BSR     KEYUP
        BEQ     .nup
        LDA     #SFX_SELECT
        BSR     SFXPLAY
        LDA     #0xFF
        STA     NEWRANK
        LDU     #30*TICKHZ
        STU     <ZH
        LDB     <ZL
        STB     HSVIEW
        LDB     <ZH
        STB     HSVIEW+1
        BSR     HSSCREEN
        BRA     TITLESCREEN
.nup:
        BSR     KEYDOWN
        BEQ     .ndn
        LDA     #SFX_SELECT
        BSR     SFXPLAY
        BSR     ACHSCREEN
        BRA     TITLESCREEN
.ndn:
        ; --- 動くもの。重い処理が同じティックに重ならないようにずらしてある ---
        LDA     FRAMECNT
        ANDA    #3
        ; 4 ティックごとに行進
        BNE     .zz1
        BSR     PARADE
.zz1
        LDA     FRAMECNT
        ANDA    #7
        CMPA    #2
        ; 8 ティックごとに跳ねる
        BNE     .zz2
        BSR     TBOUNCESTEP
.zz2
        LDA     FRAMECNT
        ANDA    #15
        CMPA    #5
        ; 16 ティックごとに点滅
        BNE     .zz3
        BSR     TBLINKSTEP
.zz3
        ; --- 開始 ---
        BSR     ANYKEY
        BEQ     .nostart
        LDA     #SFX_START
        BSR     SFXPLAY
        ; NZ で返す
        ORA     #1
        RTS
.nostart:
        LDD     IDLETIMER
        EXG     A,B
        TFR     D,U
        LEAU    1,U
        TFR     U,D
        EXG     A,B
        STD     IDLETIMER
        LDD     #450
        STD     <ZD
        PSHS    U
        CLRA
        PSHS    A
        TFR     U,D
        SUBD    <ZD
        TFR     D,U
        PULS    A
        PULS    U
        BLO     .loop
        ; しばらく放っておくと、ハイスコア表 (8 秒) -> デモ (元の版と同じ)
        LDA     #0xFF
        STA     NEWRANK
        LDU     #8*TICKHZ
        STU     <ZH
        LDB     <ZL
        STB     HSVIEW
        LDB     <ZH
        STB     HSVIEW+1
        BSR     HSSCREEN
        ; キーで抜けたらタイトルへ
        BNE     TITLESCREEN
        BSR     DEMOPLAY
        BRA     TITLESCREEN

; ---------------------------------------------------------------------
; TITLEDRAW - タイトルの止まっている部分を全部描く
; ---------------------------------------------------------------------
TITLEDRAW:
        LDA     #1
        STA     PK_FULL
        CLRA
        STA     TBOUNCE
        STA     TBLINK
        STA     TPSTEP
        ; 背景の草
        LDB     #0
        STB     <ZB
        LDB     #0
        STB     <ZC
        LDB     #40
        STB     <ZD
        LDB     #25
        STB     <ZE
        BSR     TPAINT
        ; 肉球の飾り (元の版は白を薄く重ねている -> 少し明るい緑)
        LDU     #PAWPOS
        LDB     #8
        STB     <ZB
.paw:
        LDD     <ZB
        PSHS    D
        LDB     ,U
        STB     <ZE
        LEAU    1,U
        LDB     ,U
        STB     <ZD
        LEAU    1,U
        PSHS    U
        LDX     #SPR_PAW
        LDA     #C_GRASS2
        BSR     DRAWSPR
        PULS    U
        PULS    D
        STD     <ZB
        DEC     <ZB
        BNE     .paw
        ; 大きな題字: 影 -> 字
        LDA     #C_DARK
        STA     TXTCOL
        LDU     #LOGO_SH
        LDB     #T_LOGO_Y
        STB     <ZD
        LDB     #LOGO_X
        STB     <ZE
        LDB     #LOGO_W
        STB     <ZB
        LDB     #LOGO_H
        STB     <ZC
        BSR     BLIT1
        LDA     #C_ORANGE
        STA     TXTCOL
        LDU     #LOGO_FG
        LDB     #T_LOGO_Y
        STB     <ZD
        LDB     #LOGO_X
        STB     <ZE
        LDB     #LOGO_W
        STB     <ZB
        LDB     #LOGO_H
        STB     <ZC
        BSR     BLIT1
        ; ここからの文字は 1 ドットの影つき (元の版の Gfx.Text と同じ)
        LDA     #2
        STA     TXTFLG
        LDA     #C_DARK
        STA     TXSHCOL
        BSR     THISCORE
        LDA     #C_WHITE
        LDU     #S_T_TAG
        LDB     #T_TAG_Y
        STB     <ZC
        BSR     TXTCOLC
        LDA     #C_YELLOW
        LDU     #S_T_SEL
        LDB     #T_SEL_Y
        STB     <ZC
        BSR     TXTCOLC
        ; 柴犬えらび
        CLRA
        BSR     DRAWPICK
        LDA     #1
        BSR     DRAWPICK
        LDA     #2
        BSR     DRAWPICK
        ; 開始の案内 (横 2 倍)。点滅のために描いた絵を取っておく
        LDA     #3
        STA     TXTFLG
        LDA     #C_WHITE
        STA     TXTCOL
        LDU     #S_T_PRESS
        LDB     #T_PRESS_X
        STB     <ZB
        LDB     #T_PRESS_Y
        STB     <ZC
        BSR     TXT
        ; 遊び方
        LDA     #2
        STA     TXTFLG
        LDA     #C_WHITE
        LDU     #S_T_I1
        LDB     #T_I1_Y
        STB     <ZC
        BSR     TXTCOLC
        LDA     #C_WHITE
        LDU     #S_T_I2
        LDB     #T_I2_Y
        STB     <ZC
        BSR     TXTCOLC
        LDA     #C_WHITE
        LDU     #S_T_I3
        LDB     #T_I3_Y
        STB     <ZC
        BSR     TXTCOLC
        LDA     #C_YELLOW
        LDU     #S_T_I4
        LDB     #T_I4_Y
        STB     <ZC
        BSR     TXTCOLC
        ; 行進
        BSR     PARADE
        ; 下の帯と著作権表示 (元の版は半透明の黒い帯)
        LDB     #T_BAR_Y
        STB     <ZD
        LDB     #0
        STB     <ZE
        LDB     #80
        STB     <ZB
        LDB     #200-T_BAR_Y
        STB     <ZC
        LDA     #C_DARK
        BSR     FILLRECT
        CLRA
        STA     TXTFLG
        LDA     #C_GRASS2
        LDU     #S_T_COPY
        LDB     #T_COPY_Y
        STB     <ZC
        BSR     TXTCOLC
        LDA     #C_GRASS2
        STA     TXTCOL
        LDU     #S_T_VER
        ; 右端にそろえる ("FM-7 v1.0.7" は 11 文字)
        LDB     #80-1-11
        STB     <ZB
        LDB     #T_COPY_Y
        STB     <ZC
        BRA     TXT

; 肉球の位置 (バイト列, 行)。元の版の 40 + i*78, 22 + (i&1)*26 を写したもの
PAWPOS:
        DB      5,12, 15,25, 24,12, 34,25, 44,12, 54,25, 64,12, 73,25

; ---------------------------------------------------------------------
; THISCORE - 上に "HI-SCORE 0001234" を出す
; ---------------------------------------------------------------------
THISCORE:
        LDU     #S_T_HI
        LDB     #((STRBUF)>>8)&0xFF
        STB     <ZD
        LDB     #(STRBUF)&0xFF
        STB     <ZE
        LDB     #((9)>>8)&0xFF
        STB     <ZB
        LDB     #(9)&0xFF
        STB     <ZC
        JSR     ZLDIR
        LDU     #HISCORE
        LDB     #((STRBUF+9)>>8)&0xFF
        STB     <ZD
        LDB     #(STRBUF+9)&0xFF
        STB     <ZE
        LDB     #7
        STB     <ZB
        BSR     NUMSTR24
        LDU     #STRBUF+9
        LDB     #7
        STB     <ZB
.z:
        LDA     ,U
        CMPA    #' '
        BNE     .nz
        LDB     #'0'
        STB     ,U
.nz:
        LEAU    1,U
        DEC     <ZB
        BNE     .z
        LDA     #C_WHITE
        LDU     #STRBUF
        LDB     #T_HI_Y
        STB     <ZC
        BRA     TXTCOLC

; ---------------------------------------------------------------------
; 柴犬えらび
; ---------------------------------------------------------------------
PICKX:
        ; 元の版の CX + (i-1)*96 - 24
        DB      25, 37, 49
PICKNAME:
        DWL     S_T_RED, S_T_BLACK, S_T_WHITE

; TPICKMOVE - 選んでいる柴犬を A に変える
TPICKMOVE:
        STA     <ZB
        LDA     SHIBACOLOR
        STA     <ZC
        LDA     <ZB
        STA     SHIBACOLOR
        LDD     <ZB
        PSHS    D
        LDA     #SFX_SELECT
        BSR     SFXPLAY
        PULS    D
        STD     <ZB
        LDD     <ZB
        PSHS    D
        LDA     <ZC
        ; 前の (枠を外す)
        BSR     DRAWPICK
        PULS    D
        STD     <ZB
        LDA     <ZB
        ; 新しいの (枠をつける)
        BRA     DRAWPICK

; TBOUNCESTEP - 選んでいる柴犬を跳ねさせる (名前のマスは触らない)
TBOUNCESTEP:
        LDA     TBOUNCE
        EORA    #1
        STA     TBOUNCE
        CLRA
        STA     PK_FULL
        LDA     SHIBACOLOR
        BSR     DRAWPICK
        LDA     #1
        STA     PK_FULL
        RTS

; DRAWPICK - A 番目の柴犬 (枠・犬・名前) を描きなおす
DRAWPICK:
        STA     PK_I
        STA     <ZE
        LDB     #0
        STB     <ZD
        LDU     #PICKX
        LDD     <ZD
        LEAU    D,U
        LDA     ,U
        STA     PK_X
        ; 枠の範囲 (バイト x-1 .. x+6) のマスを草で塗りなおす
        DECA
        LSRA
        STA     <ZB
        LDA     PK_X
        ADDA    #6
        LSRA
        INCA
        STA     <ZD
        LDB     #PICK_CY0
        STB     <ZC
        LDB     #PICK_CY1
        STB     <ZE
        LDA     PK_FULL
        TSTA
        BNE     .full
        ; 跳ねるだけ: 犬のマスだけ
        LDB     #PICK_CYDOG
        STB     <ZE
.full:
        BSR     TPAINT
        ; 選んでいれば黄色い枠
        LDA     PK_I
        LDU     #SHIBACOLOR
        CMPA    ,U
        BNE     .nofr
        LDA     #C_YELLOW
        STA     TXTCOL
        LDA     PK_X
        DECA
        STA     <ZE
        LDB     #PICK_TOP
        STB     <ZD
        LDB     #8
        STB     <ZB
        LDB     #PICK_BOT-PICK_TOP+1
        STB     <ZC
        BSR     FRAME
.nofr:
        ; 犬 (選んでいるものは跳ねる)
        LDA     PK_I
        BSR     BREEDPTR
        LEAU    1,U
        LEAU    1,U
        LDA     ,U
        STA     BIG_COL
        LDB     #PICK_DOGY
        STB     <ZD
        LDA     PK_I
        LDU     #SHIBACOLOR
        CMPA    ,U
        BNE     .nob
        LDA     TBOUNCE
        TSTA
        BEQ     .nob
        LDB     #PICK_DOGY-2
        STB     <ZD
.nob:
        LDA     PK_X
        STA     <ZE
        LDA     BIG_COL
        BSR     DRAWBIG
        LDA     PK_FULL
        TSTA
        BNE     .zz4
        RTS
.zz4
        ; 名前 (選んでいれば白、ほかは灰緑)
        LDA     PK_I
        ASLA
        STA     <ZE
        LDB     #0
        STB     <ZD
        LDU     #PICKNAME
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
        BSR     STRLEN
        LSR     <ZB
        LDA     PK_X
        ADDA    #3
        SUBA    <ZB
        STA     <ZB
        PSHS    U
        LDA     PK_I
        LDU     #SHIBACOLOR
        CMPA    ,U
        PSHS    CC
        LDA     #C_WHITE
        PULS    CC
        BEQ     .ncol
        LDA     #C_GRASS2
.ncol:
        STA     TXTCOL
        LDA     #2
        STA     TXTFLG
        PULS    U
        LDB     #PICK_NAMEY
        STB     <ZC
        BRA     TXT

; ---------------------------------------------------------------------
; DRAWBIG - 大きな柴犬 (48x24、16x8 を 3x3) を描く
;   入力: D = 上の行, E = 左のバイト列, A = 体の色
; ---------------------------------------------------------------------
DRAWBIG:
        STA     BIG_COL
        LDA     <ZD
        STA     BIG_Y
        LDA     <ZE
        STA     BIG_X
        ; 体の色 + 白 + 輪郭
        LDU     #SPRBIG
        LDA     BIG_COL
        BSR     BIG9
        ; 舌
        LDU     #SPRBIGM
        LDA     #C_RED
        BSR     BIG9
        LDA     BIG_COL
        CMPA    #C_DARK
        BEQ     .zz5
        RTS
.zz5
        ; 黒柴のまゆと足先 (元の版は茶色)
        LDU     #SPRBIGT
        LDA     #C_ORANGE
        ; そのまま BIG9 へ

; BIG9 - 9 枚の表 HL を色 A で描く (0 の枚は飛ばす)
BIG9:
        STA     BIG_PC
        LDB     #0
        STB     <ZC
.r:
        LDB     #0
        STB     <ZB
.c:
        LDD     <ZB
        PSHS    D
        PSHS    U
        LDB     ,U
        STB     <ZE
        LEAU    1,U
        LDB     ,U
        STB     <ZD
        LDA     <ZD
        ORA     <ZE
        BEQ     .skip
        LDD     <ZD
        PSHS    D
        PULS    X
        LDA     <ZC
        ASLA
        ASLA
        ASLA
        STA     <ZD
        LDA     BIG_Y
        ADDA    <ZD
        STA     <ZD
        LDA     <ZB
        ASLA
        STA     <ZE
        LDA     BIG_X
        ADDA    <ZE
        STA     <ZE
        LDA     BIG_PC
        BSR     DRAWSPR
.skip:
        PULS    U
        LEAU    1,U
        LEAU    1,U
        PULS    D
        STD     <ZB
        INC     <ZB
        LDA     <ZB
        CMPA    #3
        BLO     .c
        INC     <ZC
        LDA     <ZC
        CMPA    #3
        BLO     .r
        RTS

; ---------------------------------------------------------------------
; TBLINKSTEP - 開始の案内を点滅させる
;   消すときは草で塗りなおし、出すときは取っておいた絵を戻す (どちらも 1 フレーム未満)
; ---------------------------------------------------------------------
TBLINKSTEP:
        LDA     TBLINK
        EORA    #1
        ANDCC   #0xFE
        PSHS    CC
        STA     TBLINK
        PULS    CC
        BEQ     .show
        LDB     #T_PRESS_CX0
        STB     <ZB
        LDB     #T_PRESS_CY0
        STB     <ZC
        LDB     #T_PRESS_CX1
        STB     <ZD
        LDB     #T_PRESS_CY1
        STB     <ZE
        BRA     TPAINT
.show:
        ; FM-7: サブ CPU に取っておく場所がないので、字を描きなおす
        PSHS    CC
        LDA     TXTFLG
        PULS    CC
        PSHS    CC,A
        LDA     #3
        STA     TXTFLG
        LDA     #C_WHITE
        STA     TXTCOL
        LDU     #S_T_PRESS
        LDB     #T_PRESS_X
        STB     <ZB
        LDB     #T_PRESS_Y
        STB     <ZC
        BSR     TXT
        PULS    CC,A
        STA     TXTFLG
        RTS

; ---------------------------------------------------------------------
; PARADE - 行進する犬たちを 1 歩すすめる (元の版と同じく選んだ柴犬が先頭)
; ---------------------------------------------------------------------
PARADE:
        LDU     #TPSTEP
        INC     ,U
        LDB     #0
        STB     <ZB
        LDB     #T_PARADE_CY
        STB     <ZC
        LDB     #40
        STB     <ZD
        LDB     #T_PARADE_CY+1
        STB     <ZE
        BSR     TPAINT
        CLRA
.lp:
        STA     PR_I
        ; うしろにずらす量 = i*4 (+5 は先頭と 2 匹目のあいだ)
        STA     <ZB
        ASLA
        ASLA
        STA     <ZC
        LDA     <ZB
        TSTA
        BEQ     .g
        LDA     #5
.g:
        ADDA    <ZC
        STA     <ZC
        LDA     TPSTEP
        SUBA    <ZC
        ANDA    #127
        ; -8 .. 119
        SUBA    #8
        ; まだ左の外
        BMI     .next
        CMPA    #79
        ; もう右の外
        BHS     .next
        STA     PR_X
        ; 犬種: 0 = 選んだ柴犬, 1..8 = 敵の犬種 3..10
        LDA     PR_I
        TSTA
        PSHS    CC
        LDA     SHIBACOLOR
        PULS    CC
        BEQ     .b
        LDA     PR_I
        ADDA    #2
.b:
        BSR     BREEDPTR
        LEAU    1,U
        LEAU    1,U
        LDA     ,U
        STA     PR_COL
        LEAU    1,U
        ; 耳
        LDA     ,U
        ASLA
        ASLA
        ASLA
        ASLA
        ; 耳 * 16
        STA     <ZC
        ; 歩くコマ = (歩数 + i) & 1
        LDA     TPSTEP
        STA     <ZB
        LDA     PR_I
        ADDA    <ZB
        ANDA    #1
        BEQ     .f0
        LDA     #8
.f0:
        ADDA    <ZC
        ; 右向き
        ADDA    #4
        STA     <ZE
        LDB     #0
        STB     <ZD
        LDU     #SPRDOG
        LDD     <ZD
        LEAU    D,U
        LDB     ,U
        STB     <ZE
        LEAU    1,U
        LDB     ,U
        STB     <ZD
        LDD     <ZD
        PSHS    D
        PULS    X
        LDB     #T_PARADE_Y
        STB     <ZD
        LDA     PR_X
        STA     <ZE
        LDA     PR_COL
        BSR     DRAWSPR
.next:
        LDA     PR_I
        INCA
        CMPA    #9
        BLO     .lp
        RTS

; =====================================================================
; 描画の道具 (タイトル用)
; =====================================================================

; ---------------------------------------------------------------------
; TPAINT - マスの範囲を草の模様で塗る
;   入力: B = x0, C = y0, D = x1, E = y1  (マス単位、x1 / y1 は含まない)
; ---------------------------------------------------------------------
TPAINT:
        LDA     <ZB
        STA     TP_X0
        LDA     <ZD
        STA     TP_X1
        LDA     <ZE
        STA     TP_Y1
.y:
        LDA     TP_X0
        STA     <ZB
.x:
        LDD     <ZB
        PSHS    D
        LDA     <ZC
        ANDA    #1
        ASLA
        STA     <ZE
        LDA     <ZB
        ANDA    #1
        ; 0..3
        ADDA    <ZE
        STA     <ZE
        ASLA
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
        PSHS    U
        BSR     VADDR_CELL
        PULS    B
        STB     <ZD
        PULS    B
        STB     <ZE
        BSR     FILLCELL
        ; 帰線を数えておく (WAITVSYNC が取りこぼさないように)
        BSR     VBPOLL
        PULS    D
        STD     <ZB
        INC     <ZB
        LDA     <ZB
        LDU     #TP_X1
        CMPA    ,U
        BLO     .x
        INC     <ZC
        LDA     <ZC
        LDU     #TP_Y1
        CMPA    ,U
        BLO     .y
        RTS

; (描画の道具 OPSET / TXTCHAR / BLIT1 / FILLRECT / FRAME / SNAPSAVE は FM-7 では gfx.asm)

; ---------------------------------------------------------------------
; TXTCOLC - 色 A で文字列 HL を行 C の真ん中に描く
; TXTC    - 文字列 HL を行 C の真ん中に描く (色は TXTCOL)
; TXT     - 文字列 HL を (バイト列 B, 行 C) から描く
;   背景はそのまま残す。TXTFLG: bit0 = 横 2 倍, bit1 = 影 (TXSHCOL)
; ---------------------------------------------------------------------
TXTCOLC:
        STA     TXTCOL
TXTC:
        BSR     STRLEN
        LDA     TXTFLG
        ANDA    #1
        BEQ     .w
        ASL     <ZB
.w:
        LDA     #80
        SUBA    <ZB
        LSRA
        STA     <ZB
TXT:
        LDA     ,U
        TSTA
        BNE     .zz6
        RTS
.zz6
        CMPA    #' '
        ; 空白は背景のままなので描かない
        BEQ     .sp
        PSHS    U
        LDB     <ZC
        PSHS    B
        LDB     <ZB
        PSHS    B
        BSR     TXTCHAR
        BSR     VBPOLL
        PULS    D
        STD     <ZB
        PULS    U
.sp:
        LEAU    1,U
        INC     <ZB
        LDA     TXTFLG
        ANDA    #1
        BEQ     TXT
        INC     <ZB
        BRA     TXT

; STRLEN - 文字列 HL の長さを B に (HL はそのまま)
STRLEN:
        PSHS    U
        LDB     #0
        STB     <ZB
.lp:
        LDA     ,U
        TSTA
        BEQ     .d
        LEAU    1,U
        INC     <ZB
        BRA     .lp
.d:
        PULS    U
        RTS

; DBLNIB - 4 ビット A を横 2 倍の 8 ビットに (A 以外は壊さない)
DBLNIB:
        PSHS    U
        LDU     #DBLTBL
        STU     <ZH
        ADDA    <ZL
        STU     <ZH
        STA     <ZL
        LDU     <ZH
        BHS     .nc
        STU     <ZH
        INC     <ZH
        LDU     <ZH
.nc:
        LDA     ,U
        PULS    U
        RTS

DBLTBL:
        DB      0x00,0x03,0x0C,0x0F,0x30,0x33,0x3C,0x3F
        DB      0xC0,0xC3,0xCC,0xCF,0xF0,0xF3,0xFC,0xFF

; ---------------------------------------------------------------------
; 文字列
; ---------------------------------------------------------------------
S_T_HI:
        ; 9 文字 (0 終わりなし)
        DB      "HI-SCORE "
S_T_TAG:
        DB      "- DEFEND YOUR TERRITORY! -",0
S_T_SEL:
        DB      "< SELECT YOUR SHIBA >",0
S_T_PRESS:
        DB      "PRESS SPACE OR RETURN TO START",0
S_T_I1:
        DB      "PEE ON 3 POLES TO CLAIM THE TRIANGLE AS YOUR TERRITORY.",0
S_T_I2:
        DB      "DON",0x27,"T GET SURROUNDED BY OTHER DOGS. WATCH OUT FOR CARS!",0
S_T_I3:
        DB      "ARROWS/2468/WASD:MOVE  SPACE/Z:PEE  P:PAUSE  M:MUSIC",0
S_T_I4:
        DB      "UP: HIGH SCORES     DOWN: ACHIEVEMENTS",0
S_T_COPY:
        DB      "Copyright ",0x7F," 2026 wildtree with Claude AI",0
S_T_VER:
        ; 版番号は PC版・Android版とそろえる (変えたら上の桁位置も)
        DB      "FM-7 v1.0.7",0
S_T_RED:
        DB      "RED",0
S_T_BLACK:
        DB      "BLACK",0
S_T_WHITE:
        DB      "WHITE",0
