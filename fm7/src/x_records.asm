; z2m.py が records.asm から作りました。直接編集しないこと。
; =====================================================================
; records.asm - ハイスコア表と実績
; =====================================================================
; 元の版の HiScores.cs / Achievements.cs と同じ内容を、ディスクの
; 1 セクタ (disk.asm) に保存する。
;   ・ハイスコアは上位 10 件 (名前 3 文字・点・ステージ)
;   ・実績は 24 個。取ったかどうかを 1 ビットずつ (日時は持たない)
;   ・「3 色の柴犬でクリア」の途中経過も 1 バイト
; 実績を取るとすぐに HUD に通知を出し、ディスクへはステージの切れ目で書く
; (ゲーム中にディスクを回すと止まって見えるため)。
; =====================================================================

ACH_N           EQU 24
ACH_FIRST_TURF     EQU 0
ACH_BIG_TURF       EQU 1
ACH_HALF           EQU 2
ACH_CATCH_DOG      EQU 3
ACH_DOUBLE_CATCH   EQU 4
ACH_BOSS_DOWN      EQU 5
ACH_GOT_CAUGHT     EQU 6
ACH_CAR_HIT        EQU 7
ACH_OVERWRITE      EQU 8
ACH_WASHED         EQU 9
ACH_BONE           EQU 10
ACH_NINJA          EQU 11
ACH_GIVE_UP        EQU 12
ACH_ONE_UP         EQU 13
ACH_NO_MISS        EQU 14
ACH_SPEEDY         EQU 15
ACH_STAGE4         EQU 16
ACH_STAGE8         EQU 17
ACH_STAGE16        EQU 18
ACH_BONUS_CLEAR    EQU 19
ACH_BONUS_PERFECT  EQU 20
ACH_SCORE_100K     EQU 21
ACH_ALL_SHIBA      EQU 22
ACH_HIGH_SCORE     EQU 23

; ---------------------------------------------------------------------
; HSRESET - ハイスコア表を最初の状態に、実績を全部なしに
; ---------------------------------------------------------------------
HSRESET:
        LDU     #HSDEFAULT
        LDD     #HISCORES
        STD     <ZD
        LDD     #10*8
        STD     <ZB
        JSR     ZLDIR
        LDU     #ACHBITS
        LDD     #4
        STD     <ZB
        CLRA
        BSR     MEMFILL
        BRA     HSSETTOP

; HSSETTOP - HISCORE (HUD とタイトルに出す値) = 1 位の点
HSSETTOP:
        PSHS    CC
        LDD     HISCORES
        EXG     A,B
        TFR     D,U
        PULS    CC
        PSHS    CC
        TFR     U,D
        EXG     A,B
        STD     HISCORE
        PULS    CC
        PSHS    CC
        LDA     HISCORES+2
        PULS    CC
        PSHS    CC
        STA     HISCORE+2
        PULS    CC
        RTS

; 元の版と同じ最初の 10 件 (犬種の略称、10000 点から 1000 点ずつ)
HSDEFAULT:
        DB      0x10,0x27,0x00, "SHB", 1, 0
        DB      0x28,0x23,0x00, "KRO", 1, 0
        DB      0x40,0x1F,0x00, "SRO", 1, 0
        DB      0x58,0x1B,0x00, "CRG", 1, 0
        DB      0x70,0x17,0x00, "CHW", 1, 0
        DB      0x88,0x13,0x00, "SLT", 1, 0
        DB      0xA0,0x0F,0x00, "HSK", 1, 0
        DB      0xB8,0x0B,0x00, "PUG", 1, 0
        DB      0xD0,0x07,0x00, "DAL", 1, 0
        DB      0xE8,0x03,0x00, "BGL", 1, 0

; ---------------------------------------------------------------------
; CMP24 - 3 バイトの値 (HL) と (DE) を比べる
;   出力: CY = (HL) < (DE)。HL, DE は壊す
; ---------------------------------------------------------------------
CMP24:
        LEAU    1,U
        LEAU    1,U
        INC     <ZE
        BNE     .zz1
        INC     <ZD
.zz1
        INC     <ZE
        BNE     .zz2
        INC     <ZD
.zz2
        LDA     [ZD]
        CMPA    ,U
        BNE     .d
        LEAU    -1,U
        TST     <ZE
        BNE     .zz3
        DEC     <ZD
.zz3
        DEC     <ZE
        LDA     [ZD]
        CMPA    ,U
        BNE     .d
        LEAU    -1,U
        TST     <ZE
        BNE     .zz4
        DEC     <ZD
.zz4
        DEC     <ZE
        LDA     [ZD]
        CMPA    ,U
        BNE     .d
        ; 同じ: CY = 0
        TSTA
        ANDCC   #0xFE
        RTS
.d:
        ; (DE) > (HL) なら CY
        PSHS    B
        TFR     CC,B
        EORB    #0x01
        TFR     B,CC
        PULS    B
        RTS

; ---------------------------------------------------------------------
; HIDISPPTR - HUD に出す HI の値 (1 位と今の点の大きいほう) -> HL
; ---------------------------------------------------------------------
HIDISPPTR:
        LDU     #HISCORE
        LDB     #((SCORE)>>8)&0xFF
        STB     <ZD
        LDB     #(SCORE)&0xFF
        STB     <ZE
        BSR     CMP24
        LDU     #HISCORE
        BLO     .zz5
        RTS
.zz5
        LDU     #SCORE
        RTS

; ---------------------------------------------------------------------
; HSQUALIFY - いまの点 (SCORE) がハイスコア表に入るか。CY = 入る
;   HSNEW / HSSTAGE も用意する
; ---------------------------------------------------------------------
HSQUALIFY:
        LDU     #SCORE
        LDD     #HSNEW
        STD     <ZD
        LDD     #3
        STD     <ZB
        JSR     ZLDIR
        LDA     STAGE
        STA     HSSTAGE
        LDD     HSNEW
        EXG     A,B
        TFR     D,U
        LDA     HSNEW+2
        STU     <ZH
        ORA     <ZH
        STU     <ZH
        ORA     <ZL
        ANDCC   #0xFE
        ; 0 点は載せない (CY = 0)
        BNE     .zz6
        RTS
.zz6
        LDU     #HISCORES+9*8
        LDD     #HSNEW
        STD     <ZD
        BRA     CMP24

; ---------------------------------------------------------------------
; HSINSERT - HSNEW / HSNAME / HSSTAGE を表に入れる。A = 順位 (0..9)
;   同じ点なら前からいる人が上 (元の版と同じ)
; ---------------------------------------------------------------------
HSINSERT:
        LDB     #0
        STB     <ZB
        LDU     #HISCORES
.find:
        PSHS    U
        LDB     #((HSNEW)>>8)&0xFF
        STB     <ZD
        LDB     #(HSNEW)&0xFF
        STB     <ZE
        BSR     CMP24
        PULS    U
        BLO     .found
        LDD     #8
        STD     <ZD
        LDD     <ZD
        LEAU    D,U
        INC     <ZB
        LDA     <ZB
        CMPA    #10
        BLO     .find
        PSHS    CC
        LDA     #0xFF
        PULS    CC
        RTS
.found:
        LDD     <ZB
        PSHS    D
        PSHS    U
        LDA     #9
        SUBA    <ZB
        BEQ     .nomove
        ASLA
        ASLA
        ASLA
        STA     <ZC
        LDB     #0
        STB     <ZB
        LDU     #HISCORES+9*8-1
        LDD     #HISCORES+10*8-1
        STD     <ZD
        JSR     ZLDDR
.nomove:
        PULS    D
        STD     <ZD
        LDU     #HSNEW
        ; 点 3 + 名前 3 + ステージ 1
        LDD     #7
        STD     <ZB
        JSR     ZLDIR
        CLRA
        STA     [ZD]
        BSR     HSSETTOP
        PSHS    CC
        LDD     1,S
        STD     <ZB
        PULS    CC
        LEAS    2,S
        PSHS    CC
        LDA     <ZB
        PULS    CC
        RTS

; =====================================================================
; 実績
; =====================================================================

; ---------------------------------------------------------------------
; ACH - 実績を解除する。   CALL ACH / DB 番号
; ACHPL - IY の犬が柴犬のときだけ解除する。   CALL ACHPL / DB 番号
;   どちらもレジスタとフラグはすべて残す
; ---------------------------------------------------------------------
ACH:
        PSHS    CC
        PSHS    A
        LDD     2,S
        STU     2,S
        TFR     D,U
        PULS    A
        PULS    CC
        PSHS    CC,A
        LDA     ,U
        LEAU    1,U
        BSR     ACHUNLOCK
        PULS    CC,A
        PSHS    CC
        PSHS    A
        LDD     2,S
        STU     2,S
        TFR     D,U
        PULS    A
        PULS    CC
        RTS

ACHPL:
        PSHS    CC
        PSHS    A
        LDD     2,S
        STU     2,S
        TFR     D,U
        PULS    A
        PULS    CC
        PSHS    CC,A
        LDA     D_FLAGS,Y
        ANDA    #DF_PLAYER
        PSHS    CC
        LDA     ,U
        PULS    CC
        LEAU    1,U
        BEQ     .zz7
        BSR     ACHUNLOCK
.zz7
        PULS    CC,A
        PSHS    CC
        LDD     1,S
        STU     1,S
        TFR     D,U
        PULS    CC
        RTS

; ACHUNLOCK - 実績 A を解除する (デモでは何もしない)。BC, DE, HL は残す
ACHUNLOCK:
        PSHS    U
        LDB     <ZE
        PSHS    B
        LDB     <ZD
        PSHS    B
        LDB     <ZC
        PSHS    B
        LDB     <ZB
        PSHS    B
        STA     <ZC
        LDA     DEMOMODE
        TSTA
        BNE     .out
        LDA     <ZC
        LDU     #ACHBITS
        BSR     BITPTR
        LDA     ,U
        ANDA    <ZB
        ; もう持っている
        BNE     .out
        LDA     ,U
        ORA     <ZB
        STA     ,U
        LDA     #1
        STA     ACHDIRTY
        ; 通知の順番待ちにも入れる
        LDD     #ACHQ-ACHBITS
        STD     <ZD
        LDD     <ZD
        LEAU    D,U
        LDA     ,U
        ORA     <ZB
        STA     ,U
        LDA     #SFX_ACHIEVE
        BSR     SFXPLAY
.out:
        PULS    D
        STD     <ZB
        PULS    D
        STD     <ZD
        PULS    U
        RTS

; BITPTR - ビット列 HL の A 番目 -> HL = そのバイト, B = マスク (A, C を壊す)
BITPTR:
        STA     <ZC
        ANDA    #7
        PSHS    CC
        LDB     #1
        STB     <ZB
        PULS    CC
        BEQ     .m
.s:
        ASL     <ZB
        DECA
        BNE     .s
.m:
        LDA     <ZC
        LSRA
        BCC     .zz8
        ORA     #0x80
.zz8
        LSRA
        BCC     .zz9
        ORA     #0x80
.zz9
        LSRA
        BCC     .zz10
        ORA     #0x80
.zz10
        ANDA    #0x1F
        STU     <ZH
        ADDA    <ZL
        STU     <ZH
        STA     <ZL
        LDU     <ZH
        BLO     .zz11
        RTS
.zz11
        STU     <ZH
        INC     <ZH
        LDU     <ZH
        RTS

; ACHHAS - 実績 A を持っているか。NZ = 持っている
ACHHAS:
        PSHS    U
        LDB     <ZC
        PSHS    B
        LDB     <ZB
        PSHS    B
        LDU     #ACHBITS
        BSR     BITPTR
        LDA     ,U
        ANDA    <ZB
        ANDCC   #0xFE
        PSHS    CC
        LDD     1,S
        STD     <ZB
        PULS    CC
        LEAS    2,S
        PULS    U
        RTS

; ACHCOUNT - 解除した数 -> A
ACHCOUNT:
        LDB     #0
        STB     <ZC
        LDB     #ACH_N
        STB     <ZB
.lp:
        LDA     <ZB
        DECA
        LDB     <ZC
        PSHS    B
        LDB     <ZB
        PSHS    B
        BSR     ACHHAS
        PSHS    CC
        LDD     1,S
        STD     <ZB
        PULS    CC
        LEAS    2,S
        BEQ     .n
        INC     <ZC
.n:
        DEC     <ZB
        BNE     .lp
        LDA     <ZC
        RTS

; ACHSAVEIF - 変わっていればディスクに書く (ステージの切れ目で呼ぶ)
ACHSAVEIF:
        LDA     ACHDIRTY
        TSTA
        BNE     .zz12
        RTS
.zz12
        CLRA
        STA     ACHDIRTY
        BRA     SAVEHISCORE

; ---------------------------------------------------------------------
; STAGECLEARACH - ステージを終えたときの実績 (元の版の StageClearAchievements)
; ---------------------------------------------------------------------
STAGECLEARACH:
        LDA     BONUSMODE
        TSTA
        BEQ     .normal
        BSR     ACH
        DB      ACH_BONUS_CLEAR
        LDA     PERFECT
        TSTA
        BNE     .zz13
        RTS
.zz13
        BSR     ACH
        DB      ACH_BONUS_PERFECT
        RTS
.normal:
        LDA     STAGE
        CMPA    #4
        BNE     .s8
        BSR     ACH
        DB      ACH_STAGE4
.s8:
        CMPA    #8
        BNE     .s16
        BSR     ACH
        DB      ACH_STAGE8
.s16:
        CMPA    #16
        BNE     .miss
        BSR     ACH
        DB      ACH_STAGE16
.miss:
        LDA     MISSES
        TSTA
        BNE     .speed
        BSR     ACH
        DB      ACH_NO_MISS
.speed:
        LDA     SECLEFT
        CMPA    #STAGETIME-120
        BLO     .trio
        BSR     ACH
        DB      ACH_SPEEDY
.trio:
        ; 柴犬の 3 色それぞれでクリアしたか (途中経過は画面に出さない)
        LDA     DEMOMODE
        TSTA
        BEQ     .zz14
        RTS
.zz14
        LDA     SHIBACOLOR
        LDU     #ACHPROG
        BSR     BITPTR
        LDA     ,U
        ORA     <ZB
        CMPA    ,U
        BEQ     .had
        STA     ,U
        LDA     #1
        STA     ACHDIRTY
.had:
        LDA     ACHPROG
        ANDA    #7
        CMPA    #7
        BEQ     .zz15
        RTS
.zz15
        BSR     ACH
        DB      ACH_ALL_SHIBA
        RTS

; ---------------------------------------------------------------------
; ACHTOAST - 実績の通知を HUD に出す (ゲーム中に毎ティック呼ぶ)
;   アイコン + "UNLOCKED!" + 名前を 4 秒。たまっていれば順に出す
; ---------------------------------------------------------------------
TOAST_Y         EQU 168

ACHTOAST:
        LDA     ACHTT
        TSTA
        BEQ     .idle
        DECA
        PSHS    CC
        STA     ACHTT
        PULS    CC
        BEQ     .zz16
        RTS
.zz16
        BRA     TOASTCLR
.idle:
        LDU     #ACHQ
        LDA     ,U
        LEAU    1,U
        ORA     ,U
        LEAU    1,U
        ORA     ,U
        BNE     .zz17
        RTS
.zz17
        ; いちばん番号の小さいものを出す
        LDB     #0
        STB     <ZE
.f:
        LDA     <ZE
        LDU     #ACHQ
        BSR     BITPTR
        LDA     ,U
        ANDA    <ZB
        BNE     .got
        INC     <ZE
        BRA     .f
.got:
        LDA     ,U
        EORA    <ZB
        STA     ,U
        LDA     <ZE
        STA     ACHSHOW
        BSR     TOASTCLR
        LDA     ACHSHOW
        LDB     #TOAST_Y
        STB     <ZD
        LDB     #HUD_X+1
        STB     <ZE
        BSR     ICONDRAW
        LDA     #C_YELLOW
        STA     GFX_COL
        LDU     #S_UNLOCKED
        LDB     #HUD_X+6
        STB     <ZB
        LDB     #TOAST_Y
        STB     <ZC
        BSR     DRAWSTR
        LDA     #C_WHITE
        STA     GFX_COL
        LDA     ACHSHOW
        LDU     #ACHNAME
        BSR     PTRIDX
        LDB     #HUD_X+6
        STB     <ZB
        LDB     #TOAST_Y+8
        STB     <ZC
        BSR     DRAWSTR
        LDA     #4*TICKHZ
        STA     ACHTT
        RTS

TOASTCLR:
        LDB     #TOAST_Y
        STB     <ZD
        LDB     #HUD_X+1
        STB     <ZE
        LDB     #80-HUD_X-1
        STB     <ZB
        LDB     #16
        STB     <ZC
        LDA     #C_DARK
        BRA     FILLRECT

; PTRIDX - HL = 表 HL の A 番目のポインタ
PTRIDX:
        ASLA
        STU     <ZH
        ADDA    <ZL
        PSHS    CC
        STU     <ZH
        STA     <ZL
        LDU     <ZH
        PULS    CC
        BHS     .nc
        STU     <ZH
        INC     <ZH
        PSHS    CC
        LDU     <ZH
        PULS    CC
.nc:
        PSHS    CC
        LDA     ,U
        PULS    CC
        LEAU    1,U
        PSHS    CC
        STU     <ZH
        LDB     ,U
        STB     <ZH
        LDU     <ZH
        PULS    CC
        PSHS    CC
        STU     <ZH
        STA     <ZL
        LDU     <ZH
        PULS    CC
        RTS

; ---------------------------------------------------------------------
; ICONDRAW - 実績アイコン A (32x16) を (行 D, バイト列 E) に描く
;   色ごとの 1 ビットの絵を順に重ねる (tools/icons.py)
; ---------------------------------------------------------------------
ICONDRAW:
        LDB     <ZE
        STB     IC_POS
        LDB     <ZD
        STB     IC_POS+1
        LDU     #ICONTBL
        BSR     PTRIDX
.layer:
        LDA     ,U
        CMPA    #0xFF
        BNE     .zz18
        RTS
.zz18
        LEAU    1,U
        STA     <ZC
        ANDA    #7
        ANDCC   #0xFE
        STA     TXTCOL
        LDB     <ZC
        BITB    #(1<<(4))
        BNE     .native
        ; 16 ドット幅を横 2 倍にして TMPBUF へ
        PSHS    CC
        LDD     #TMPBUF
        STD     <ZD
        PULS    CC
        PSHS    CC
        LDB     #32
        STB     <ZB
        PULS    CC
.d:
        PSHS    CC
        LDA     ,U
        PULS    CC
        LEAU    1,U
        PSHS    CC,A
        LSRA
        BCC     .zz19
        ORA     #0x80
.zz19
        LSRA
        BCC     .zz20
        ORA     #0x80
.zz20
        LSRA
        BCC     .zz21
        ORA     #0x80
.zz21
        LSRA
        BCC     .zz22
        ORA     #0x80
.zz22
        ANDA    #0x0F
        BSR     DBLNIB
        STA     [ZD]
        INC     <ZE
        BNE     .zz23
        INC     <ZD
.zz23
        PULS    CC,A
        ANDA    #0x0F
        BSR     DBLNIB
        STA     [ZD]
        INC     <ZE
        BNE     .zz24
        INC     <ZD
.zz24
        DEC     <ZB
        BNE     .d
        PSHS    U
        LDU     #TMPBUF
        BRA     .blit
.native:
        LDB     #((64)>>8)&0xFF
        STB     <ZD
        LDB     #(64)&0xFF
        STB     <ZE
        PSHS    U
        PSHS    A
        LDD     <ZD
        LEAU    D,U
        PULS    A
        ; (SP) = 次の色, HL = この色の絵
        PSHS    A
        LDD     1,S
        STU     1,S
        TFR     D,U
        PULS    A
.blit:
        LDB     IC_POS
        STB     <ZE
        LDB     IC_POS+1
        STB     <ZD
        LDB     #4
        STB     <ZB
        LDB     #16
        STB     <ZC
        BSR     BLIT1
        PULS    U
        BRA     .layer

; =====================================================================
; メニュー画面の共通部品
; =====================================================================

; MENUBACK - 暗い草の背景 (タイトルと同じ)
MENUBACK:
        BSR     CLS
        BSR     PALTITLE
        LDB     #0
        STB     <ZB
        LDB     #0
        STB     <ZC
        LDB     #40
        STB     <ZD
        LDB     #25
        STB     <ZE
        BRA     TPAINT

; MBOX - 紺の箱 + 白い枠。D = 行, E = バイト列, B = 幅, C = 高さ
MBOX:
        LDD     <ZD
        PSHS    D
        LDD     <ZB
        PSHS    D
        LDA     #C_DARK
        BSR     FILLRECT
        PULS    D
        STD     <ZB
        PULS    D
        STD     <ZD
        LDA     #C_WHITE
        STA     TXTCOL
        BRA     FRAME

; MTEXT - 色 A で HL を (バイト列 B, 行 C) に。影なし
MTEXT:
        STA     TXTCOL
        CLRA
        STA     TXTFLG
        BRA     TXT

; MCENTER - 色 A で HL を行 C の真ん中に。E = TXTFLG (bit0 = 横 2 倍)
MCENTER:
        PSHS    CC,A
        LDA     <ZE
        STA     TXTFLG
        PULS    CC,A
        BRA     TXTCOLC

; MENUWAIT - 1 ティック待って入力と音を進める
MENUWAIT:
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
        BRA     READKEYS

; ANYPRESS - 何かのキーが新しく押されたか (NZ = 押された)
ANYPRESS:
        LDU     #KEYNOW
        LDD     #KEYPREV
        STD     <ZD
        LDB     #15
        STB     <ZB
.lp:
        LDA     [ZD]
        EORA    #0xFF
        ANDA    ,U
        BEQ     .zz25
        RTS
.zz25
        LEAU    1,U
        INC     <ZE
        BNE     .zz26
        INC     <ZD
.zz26
        DEC     <ZB
        BNE     .lp
        CLRA
        RTS

; ---------------------------------------------------------------------
; HSSCREEN - ハイスコア表 (元の版の DrawHiScores)
;   入力: NEWRANK (0xFF = なし), HSVIEW = 出しておくティック数
;   出力: NZ = キーで抜けた / Z = 時間切れ
; ---------------------------------------------------------------------
HS_ROW0         EQU 53
HS_X            EQU 27

HSSCREEN:
        BSR     MENUBACK
        LDB     #15
        STB     <ZD
        LDB     #17
        STB     <ZE
        LDB     #46
        STB     <ZB
        LDB     #166
        STB     <ZC
        BSR     MBOX
        LDA     #C_YELLOW
        LDU     #S_HS_TITLE
        LDB     #22
        STB     <ZC
        LDB     #1
        STB     <ZE
        BSR     MCENTER
        LDA     #C_BLUE
        LDU     #S_HS_HEAD
        LDB     #HS_X
        STB     <ZB
        LDB     #43
        STB     <ZC
        BSR     MTEXT
        CLRA
.rows:
        PSHS    CC,A
        BSR     HSROW
        PULS    CC,A
        INCA
        CMPA    #10
        BLO     .rows
        LDA     #C_BLUE
        LDU     #S_ANYKEY
        LDB     #169
        STB     <ZC
        LDB     #0
        STB     <ZE
        BSR     MCENTER
        BSR     READKEYS
.loop:
        BSR     MENUWAIT
        ; 新しく入った順位を点滅させる
        LDA     NEWRANK
        CMPA    #10
        BHS     .noblink
        LDA     FRAMECNT
        ANDA    #7
        BNE     .noblink
        LDA     NEWRANK
        BSR     HSROW
.noblink:
        BSR     ANYPRESS
        BEQ     .zz27
        RTS
.zz27
        LDD     HSVIEW
        EXG     A,B
        TFR     D,U
        LEAU    -1,U
        TFR     U,D
        EXG     A,B
        STD     HSVIEW
        TFR     U,D
        STU     <ZH
        ORA     <ZL
        BNE     .loop
        RTS

; HSROW - A 位の行を描く ("  1.   SHB     10000     1")
HSROW:
        STA     HS_I
        ; 色: 新しく入った行は黄と白の点滅 / 1 位は橙 / ほかは白
        LDB     #C_WHITE
        STB     <ZC
        TSTA
        BNE     .c1
        LDB     #C_ORANGE
        STB     <ZC
.c1:
        LDU     #NEWRANK
        CMPA    ,U
        BNE     .c2
        LDB     #C_YELLOW
        STB     <ZC
        LDA     FRAMECNT
        ANDA    #8
        BEQ     .c2
        LDB     #C_WHITE
        STB     <ZC
.c2:
        LDA     <ZC
        STA     HS_COL
        ; 行を消す
        LDA     HS_I
        STA     <ZB
        ASLA
        ASLA
        ASLA
        ADDA    <ZB
        ADDA    <ZB
        ; *11
        ADDA    <ZB
        ADDA    #HS_ROW0
        STA     HS_Y
        STA     <ZD
        LDB     #HS_X
        STB     <ZE
        LDB     #26
        STB     <ZB
        LDB     #8
        STB     <ZC
        LDA     #C_DARK
        BSR     FILLRECT
        ; 文字列を作る
        LDU     #STRBUF
        LDB     #26
        STB     <ZB
.sp:
        LDB     #' '
        STB     ,U
        LEAU    1,U
        DEC     <ZB
        BNE     .sp
        LDB     #0
        STB     ,U
        LDA     HS_I
        INCA
        STU     <ZH
        STA     <ZL
        LDU     <ZH
        STU     <ZH
        LDB     #0
        STB     <ZH
        LDU     <ZH
        LDB     #((TMPBUF)>>8)&0xFF
        STB     <ZD
        LDB     #(TMPBUF)&0xFF
        STB     <ZE
        LDB     #3
        STB     <ZB
        BSR     NUMSTR
        LDU     #TMPBUF
        LDD     #STRBUF
        STD     <ZD
        LDD     #3
        STD     <ZB
        JSR     ZLDIR
        LDA     #'.'
        STA     STRBUF+3
        ; 名前と点とステージ
        LDA     HS_I
        ASLA
        ASLA
        ASLA
        STU     <ZH
        STA     <ZL
        LDU     <ZH
        STU     <ZH
        LDB     #0
        STB     <ZH
        LDU     <ZH
        LDB     #((HISCORES)>>8)&0xFF
        STB     <ZD
        LDB     #(HISCORES)&0xFF
        STB     <ZE
        PSHS    A
        LDD     <ZD
        LEAU    D,U
        PULS    A
        STU     <ZH
        LDB     <ZL
        STB     HS_P
        LDB     <ZH
        STB     HS_P+1
        LEAU    1,U
        LEAU    1,U
        LEAU    1,U
        LDB     #((STRBUF+7)>>8)&0xFF
        STB     <ZD
        LDB     #(STRBUF+7)&0xFF
        STB     <ZE
        LDB     #((3)>>8)&0xFF
        STB     <ZB
        LDB     #(3)&0xFF
        STB     <ZC
        JSR     ZLDIR
        LDB     HS_P
        STB     <ZL
        LDB     HS_P+1
        STB     <ZH
        LDU     <ZH
        LDB     #((TMPBUF)>>8)&0xFF
        STB     <ZD
        LDB     #(TMPBUF)&0xFF
        STB     <ZE
        LDB     #7
        STB     <ZB
        BSR     NUMSTR24
        LDU     #TMPBUF
        LDB     #((STRBUF+13)>>8)&0xFF
        STB     <ZD
        LDB     #(STRBUF+13)&0xFF
        STB     <ZE
        LDB     #((7)>>8)&0xFF
        STB     <ZB
        LDB     #(7)&0xFF
        STB     <ZC
        JSR     ZLDIR
        LDB     HS_P
        STB     <ZL
        LDB     HS_P+1
        STB     <ZH
        LDU     <ZH
        LDB     #((6)>>8)&0xFF
        STB     <ZD
        LDB     #(6)&0xFF
        STB     <ZE
        PSHS    A
        LDD     <ZD
        LEAU    D,U
        PULS    A
        STU     <ZH
        LDB     ,U
        STB     <ZL
        LDU     <ZH
        STU     <ZH
        LDB     #0
        STB     <ZH
        LDU     <ZH
        LDB     #((TMPBUF)>>8)&0xFF
        STB     <ZD
        LDB     #(TMPBUF)&0xFF
        STB     <ZE
        LDB     #2
        STB     <ZB
        BSR     NUMSTR
        LDU     #TMPBUF
        LDD     #STRBUF+24
        STD     <ZD
        LDD     #2
        STD     <ZB
        JSR     ZLDIR
        LDA     HS_COL
        LDU     #STRBUF
        LDB     #HS_X
        STB     <ZB
        LDA     HS_Y
        STA     <ZC
        LDA     HS_COL
        BRA     MTEXT

; ---------------------------------------------------------------------
; NAMEENTRY - 名前 (イニシャル 3 文字) を入れて表に載せる (元の版の NameEntry)
;   HSQUALIFY のあとに呼ぶ。出力: NEWRANK
; ---------------------------------------------------------------------
NE_SLOTX        EQU 29          ; 1 文字目の箱 (バイト列)。8 バイトおき
NE_SLOTY        EQU 89
NE_SLOTH        EQU 28

NAMEENTRY:
        LDU     #HSNAME
        LDB     #'A'
        STB     ,U
        LEAU    1,U
        LDB     #'A'
        STB     ,U
        LEAU    1,U
        LDB     #'A'
        STB     ,U
        CLRA
        STA     NAMEPOS
        BSR     MENUBACK
        LDB     #40
        STB     <ZD
        LDB     #15
        STB     <ZE
        LDB     #50
        STB     <ZB
        LDB     #120
        STB     <ZC
        BSR     MBOX
        LDA     #C_YELLOW
        LDU     #S_NE_TITLE
        LDB     #47
        STB     <ZC
        LDB     #1
        STB     <ZE
        BSR     MCENTER
        ; "SCORE 0012345   STAGE  3"
        LDU     #S_NE_SCORE
        LDB     #((STRBUF)>>8)&0xFF
        STB     <ZD
        LDB     #(STRBUF)&0xFF
        STB     <ZE
        LDB     #((S_NE_SCORE_END-S_NE_SCORE)>>8)&0xFF
        STB     <ZB
        LDB     #(S_NE_SCORE_END-S_NE_SCORE)&0xFF
        STB     <ZC
        JSR     ZLDIR
        LDU     #HSNEW
        LDB     #((TMPBUF)>>8)&0xFF
        STB     <ZD
        LDB     #(TMPBUF)&0xFF
        STB     <ZE
        LDB     #7
        STB     <ZB
        BSR     NUMSTR24
        LDU     #TMPBUF
        LDD     #STRBUF+6
        STD     <ZD
        LDD     #7
        STD     <ZB
        JSR     ZLDIR
        LDA     HSSTAGE
        STU     <ZH
        STA     <ZL
        LDU     <ZH
        STU     <ZH
        LDB     #0
        STB     <ZH
        LDU     <ZH
        LDB     #((TMPBUF)>>8)&0xFF
        STB     <ZD
        LDB     #(TMPBUF)&0xFF
        STB     <ZE
        LDB     #2
        STB     <ZB
        BSR     NUMSTR
        LDU     #TMPBUF
        LDD     #STRBUF+22
        STD     <ZD
        LDD     #2
        STD     <ZB
        JSR     ZLDIR
        LDA     #C_WHITE
        LDU     #STRBUF
        LDB     #59
        STB     <ZC
        LDB     #0
        STB     <ZE
        BSR     MCENTER
        LDA     #C_BLUE
        LDU     #S_NE_ENTER
        LDB     #71
        STB     <ZC
        LDB     #0
        STB     <ZE
        BSR     MCENTER
        LDA     #C_BLUE
        LDU     #S_NE_HELP1
        LDB     #130
        STB     <ZC
        LDB     #0
        STB     <ZE
        BSR     MCENTER
        LDA     #C_BLUE
        LDU     #S_NE_HELP2
        LDB     #141
        STB     <ZC
        LDB     #0
        STB     <ZE
        BSR     MCENTER
        ; 選んだ柴犬 (元の版と同じく右に大きく)
        LDA     SHIBACOLOR
        BSR     BREEDPTR
        LEAU    1,U
        LEAU    1,U
        LDA     ,U
        LDB     #90
        STB     <ZD
        LDB     #54
        STB     <ZE
        BSR     DRAWBIG
        CLRA
        BSR     NESLOT
        LDA     #1
        BSR     NESLOT
        LDA     #2
        BSR     NESLOT
        BSR     READKEYS
.loop:
        BSR     MENUWAIT
        LDA     FRAMECNT
        ANDA    #7
        BNE     .keys
        ; 矢印の点滅
        BSR     NEARROWS
.keys:
        ; 上下: 文字を変える
        BSR     KEYUP
        BEQ     .nu
        LDB     #1
        STB     <ZC
        BRA     .change
.nu:
        BSR     KEYDOWN
        BEQ     .nd
        LDB     #NAMECHARS_N-1
        STB     <ZC
.change:
        ; HL = いまの文字の場所, A = 文字
        BSR     NECURCHAR
        PSHS    U
        LDU     #NAMECHARS
        LDB     #0
        STB     <ZB
.fi:
        CMPA    ,U
        BEQ     .fo
        LEAU    1,U
        INC     <ZB
        STA     <ZE
        LDA     <ZB
        CMPA    #NAMECHARS_N
        LDA     <ZE
        BLO     .fi
        LDB     #0
        STB     <ZB
.fo:
        LDA     <ZB
        ADDA    <ZC
.md:
        CMPA    #NAMECHARS_N
        BLO     .mk
        SUBA    #NAMECHARS_N
        BRA     .md
.mk:
        STA     <ZE
        LDB     #0
        STB     <ZD
        LDU     #NAMECHARS
        LDD     <ZD
        LEAU    D,U
        LDA     ,U
        PULS    U
        STA     ,U
        BSR     NESELECT
        LDA     NAMEPOS
        BSR     NESLOT
        BRA     .loop
.nd:
        ; 左右: 動く
        BSR     KEYLEFT
        BEQ     .nl
        LDA     NAMEPOS
        TSTA
        BEQ     .loop
        DECA
        BSR     NEMOVE
        BRA     .loop
.nl:
        BSR     KEYRIGHT
        BEQ     .nr
        LDA     NAMEPOS
        CMPA    #2
        BHS     .loop
        INCA
        BSR     NEMOVE
        BRA     .loop
.nr:
        ; 決定: RETURN / SPACE
        LDB     #K_RET_P
        STB     <ZB
        LDB     #K_RET_B
        STB     <ZC
        BSR     KEYHIT
        BNE     .ok
        LDB     #K_SPACE_P
        STB     <ZB
        LDB     #K_SPACE_B
        STB     <ZC
        BSR     KEYHIT
        BNE     .ok
        ; 文字を打った
        BSR     TYPEDKEY
        TSTA
        ANDCC   #0xFE
        BEQ     .loop
        PSHS    CC,A
        BSR     NECURCHAR
        PULS    CC,A
        STA     ,U
        BSR     NESELECT
        LDA     NAMEPOS
        BSR     NESLOT
        LDA     NAMEPOS
        CMPA    #2
        BHS     .loop
        INCA
        BSR     NEMOVE
        BRA     .loop
.ok:
        LDA     NAMEPOS
        CMPA    #2
        BHS     .done
        INCA
        BSR     NEMOVE
        BRA     .loop
.done:
        BSR     HSINSERT
        STA     NEWRANK
        BSR     ACH
        DB      ACH_HIGH_SCORE
        LDA     #SFX_NAMEOK
        BSR     SFXPLAY
        LDA     #1
        STA     ACHDIRTY
        RTS

NESELECT:
        LDA     #SFX_SELECT
        BRA     SFXPLAY

; NECURCHAR - HL = いま選んでいる文字の場所, A = その文字
NECURCHAR:
        LDA     NAMEPOS
        STA     <ZE
        LDB     #0
        STB     <ZD
        LDU     #HSNAME
        LDD     <ZD
        LEAU    D,U
        LDA     ,U
        RTS

; NEMOVE - 選んでいる箱を A に (前の箱は枠の色を戻す)
NEMOVE:
        PSHS    CC,A
        LDA     NAMEPOS
        STA     <ZB
        PULS    CC,A
        PSHS    CC
        STA     NAMEPOS
        PULS    CC
        PSHS    CC,A
        LDA     <ZB
        BSR     NESLOT
        PULS    CC,A
        BSR     NESLOT
        BRA     NESELECT

; NESLOT - A 番目の箱 (枠・文字・矢印) を描く
NESLOT:
        STA     NE_I
        ASLA
        ASLA
        ASLA
        ADDA    #NE_SLOTX
        STA     NE_X
        ; 箱と矢印のあたりを消す
        LDB     #NE_SLOTY-9
        STB     <ZD
        STA     <ZE
        LDB     #6
        STB     <ZB
        LDB     #NE_SLOTH+18
        STB     <ZC
        LDA     #C_DARK
        BSR     FILLRECT
        ; 枠 (選んでいれば黄色)
        LDA     NE_I
        LDU     #NAMEPOS
        CMPA    ,U
        PSHS    CC
        LDA     #C_BLUE
        PULS    CC
        BNE     .fc
        LDA     #C_YELLOW
.fc:
        STA     TXTCOL
        LDB     #NE_SLOTY
        STB     <ZD
        LDA     NE_X
        STA     <ZE
        LDB     #6
        STB     <ZB
        LDB     #NE_SLOTH
        STB     <ZC
        BSR     FRAME
        ; 大きな文字 (横 4 倍・縦 2 倍)
        LDA     NE_I
        STA     <ZE
        LDB     #0
        STB     <ZD
        LDU     #HSNAME
        LDD     <ZD
        LEAU    D,U
        LDA     ,U
        LDB     #NE_SLOTY+6
        STB     <ZD
        LDU     #NE_X
        LDB     ,U
        STB     <ZE
        INC     <ZE
        BSR     BIGCHAR
        LDA     NE_I
        LDU     #NAMEPOS
        CMPA    ,U
        BEQ     .zz28
        RTS
.zz28
        LDA     #1
        STA     NE_ARROW
        BRA     NEARROW1

; NEARROWS - 選んでいる箱の上下の矢印を点滅させる
NEARROWS:
        LDA     NE_ARROW
        EORA    #1
        STA     NE_ARROW
        LDA     NAMEPOS
        ASLA
        ASLA
        ASLA
        ADDA    #NE_SLOTX
        STA     NE_X
NEARROW1:
        LDA     NE_X
        STA     <ZE
        LDB     #NE_SLOTY-9
        STB     <ZD
        LDB     #6
        STB     <ZB
        LDB     #8
        STB     <ZC
        LDA     #C_DARK
        BSR     FILLRECT
        LDA     NE_X
        STA     <ZE
        LDB     #NE_SLOTY+NE_SLOTH+1
        STB     <ZD
        LDB     #6
        STB     <ZB
        LDB     #8
        STB     <ZC
        LDA     #C_DARK
        BSR     FILLRECT
        LDA     NE_ARROW
        TSTA
        BNE     .zz29
        RTS
.zz29
        LDA     #1
        STA     TXTFLG
        LDA     #C_YELLOW
        STA     TXTCOL
        LDU     #S_NE_UP
        LDA     NE_X
        ADDA    #2
        STA     <ZB
        LDB     #NE_SLOTY-9
        STB     <ZC
        BSR     TXT
        LDU     #S_NE_DN
        LDA     NE_X
        ADDA    #2
        STA     <ZB
        LDB     #NE_SLOTY+NE_SLOTH+1
        STB     <ZC
        BRA     TXT

; ---------------------------------------------------------------------
; BIGCHAR - 文字 A を横 4 倍・縦 2 倍 (32x16) の白で (行 D, バイト列 E) に
; ---------------------------------------------------------------------
BIGCHAR:
        LDB     <ZE
        PSHS    B
        LDB     <ZD
        PSHS    B
        ; HL = 8 行の点
        BSR     FONTADDR
        LDD     #TMPBUF
        STD     <ZD
        LDB     #8
        STB     <ZB
.row:
        LDD     <ZB
        PSHS    D
        LDA     ,U
        LEAU    1,U
        PSHS    U
        STA     <ZC
        ; 上の 4 ドット -> 16 ドット
        LSRA
        BCC     .zz30
        ORA     #0x80
.zz30
        LSRA
        BCC     .zz31
        ORA     #0x80
.zz31
        LSRA
        BCC     .zz32
        ORA     #0x80
.zz32
        LSRA
        BCC     .zz33
        ORA     #0x80
.zz33
        ANDA    #0x0F
        BSR     DBLNIB
        BSR     .x2
        ; 下の 4 ドット
        LDA     <ZC
        ANDA    #0x0F
        BSR     DBLNIB
        BSR     .x2
        ; 同じ行をもう 1 行
        STU     <ZH
        LDB     <ZD
        STB     <ZH
        LDU     <ZH
        STU     <ZH
        LDB     <ZE
        STB     <ZL
        LDU     <ZH
        LDD     #-4
        STD     <ZB
        LDD     <ZB
        LEAU    D,U
        LDD     #4
        STD     <ZB
        JSR     ZLDIR
        PULS    U
        PULS    D
        STD     <ZB
        DEC     <ZB
        BNE     .row
        PULS    D
        STD     <ZD
        LDA     #C_WHITE
        STA     TXTCOL
        LDU     #TMPBUF
        LDB     #4
        STB     <ZB
        LDB     #16
        STB     <ZC
        BRA     BLIT1
; .x2 - 8 ビット A をさらに横 2 倍して (DE) に 2 バイト
.x2:
        PSHS    CC,A
        LSRA
        BCC     .zz34
        ORA     #0x80
.zz34
        LSRA
        BCC     .zz35
        ORA     #0x80
.zz35
        LSRA
        BCC     .zz36
        ORA     #0x80
.zz36
        LSRA
        BCC     .zz37
        ORA     #0x80
.zz37
        ANDA    #0x0F
        BSR     DBLNIB
        STA     [ZD]
        INC     <ZE
        BNE     .zz38
        INC     <ZD
.zz38
        PULS    CC,A
        ANDA    #0x0F
        BSR     DBLNIB
        STA     [ZD]
        INC     <ZE
        BNE     .zz39
        INC     <ZD
.zz39
        RTS

; ---------------------------------------------------------------------
; TYPEDKEY - 英字・数字のキーが新しく押されたら A = その文字 (なければ 0)
; ---------------------------------------------------------------------
TYPEDKEY:
        ; ポート 2..7
        LDB     #2
        STB     <ZC
        LDU     #KEYCHARS
.p:
        PSHS    U
        LDU     #KEYNOW
        LDB     #0
        STB     <ZB
        LDD     <ZB
        LEAU    D,U
        LDA     ,U
        LDU     #KEYPREV
        PSHS    A
        LDD     <ZB
        LEAU    D,U
        PULS    A
        STA     <ZB
        LDA     ,U
        EORA    #0xFF
        ; 新しく押されたビット
        ANDA    <ZB
        ANDCC   #0xFE
        PULS    U
        BNE     .hit
        LDD     #8
        STD     <ZD
        LDD     <ZD
        LEAU    D,U
        INC     <ZC
        LDA     <ZC
        CMPA    #8
        BLO     .p
        CLRA
        RTS
.hit:
        RORA
        BLO     .ch
        LEAU    1,U
        BRA     .hit
.ch:
        LDA     ,U
        RTS

; キーマトリクスのポート 2..7 の文字 (使わないキーは 0)
KEYCHARS:
        DB      0,"ABCDEFG"
        DB      "HIJKLMNO"
        DB      "PQRSTUVW"
        DB      "XYZ",0,0,0,0,0
        DB      "01234567"
        DB      "89",0,0,0,".",0,0

NAMECHARS:
        DB      "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789.!? "
NAMECHARS_N     EQU 40

; ---------------------------------------------------------------------
; ACHSCREEN - 実績の一覧 (元の版の DrawAchievements)。8 列 x 3 行
; ---------------------------------------------------------------------
AC_X0           EQU 8           ; 台座の左 (バイト列)。8 バイトおき
AC_Y0           EQU 37          ; 台座の上 (行)。32 行おき
AC_DESCY        EQU 134

ACHSCREEN:
        BSR     MENUBACK
        LDB     #5
        STB     <ZD
        LDB     #5
        STB     <ZE
        LDB     #70
        STB     <ZB
        LDB     #190
        STB     <ZC
        BSR     MBOX
        LDA     #C_YELLOW
        LDU     #S_AC_TITLE
        LDB     #11
        STB     <ZC
        LDB     #1
        STB     <ZE
        BSR     MCENTER
        ; "nn / 24 UNLOCKED"
        BSR     ACHCOUNT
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
        LDU     #S_AC_COUNT
        LDD     #STRBUF+2
        STD     <ZD
        LDD     #S_AC_COUNT_END-S_AC_COUNT
        STD     <ZB
        JSR     ZLDIR
        LDA     #C_BLUE
        LDU     #STRBUF
        LDB     #24
        STB     <ZC
        LDB     #0
        STB     <ZE
        BSR     MCENTER
        ; 台座
        CLRA
.pl:
        PSHS    CC,A
        BSR     ACPLATE
        PULS    CC,A
        INCA
        CMPA    #ACH_N
        BLO     .pl
        ; 説明の箱
        LDA     #C_BLUE
        STA     TXTCOL
        LDB     #AC_DESCY
        STB     <ZD
        LDB     #8
        STB     <ZE
        LDB     #64
        STB     <ZB
        LDB     #42
        STB     <ZC
        BSR     FRAME
        LDA     #C_BLUE
        LDU     #S_AC_HELP
        LDB     #183
        STB     <ZC
        LDB     #0
        STB     <ZE
        BSR     MCENTER
        CLRA
        STA     ACHCUR
        BSR     ACDESC
        LDU     #60*TICKHZ
        STU     <ZH
        LDB     <ZL
        STB     HSVIEW
        LDB     <ZH
        STB     HSVIEW+1
        BSR     READKEYS
.loop:
        BSR     MENUWAIT
        ; 説明の描きなおし (1 ティックに 1 行。描いているあいだもキーを読めるように)
        LDA     AC_STEP
        TSTA
        BEQ     .zz40
        BSR     ACDESCSTEP
.zz40
        ; カーソルの点滅
        LDA     FRAMECNT
        ANDA    #7
        BNE     .keys
        LDA     FRAMECNT
        ANDA    #8
        PSHS    CC
        LDA     #C_WHITE
        PULS    CC
        BEQ     .bc
        LDA     #C_YELLOW
.bc:
        BSR     ACCURSOR
.keys:
        ; 抜ける: ESC / SPACE / RETURN
        LDB     #K_ESC_P
        STB     <ZB
        LDB     #K_ESC_B
        STB     <ZC
        BSR     KEYHIT
        BNE     .back
        BSR     ANYKEY
        BNE     .back
        ; 動かす
        BSR     KEYUP
        BEQ     .nu
        LDA     ACHCUR
        SUBA    #8
        BHS     .set
        ADDA    #ACH_N
        BRA     .set
.nu:
        BSR     KEYDOWN
        BEQ     .nd
        LDA     ACHCUR
        ADDA    #8
        CMPA    #ACH_N
        BLO     .set
        SUBA    #ACH_N
        BRA     .set
.nd:
        BSR     KEYLEFT
        BEQ     .nl
        LDA     ACHCUR
        STA     <ZB
        ANDA    #7
        ANDCC   #0xFE
        PSHS    CC
        LDA     <ZB
        PULS    CC
        BNE     .l1
        ADDA    #8
.l1:
        DECA
        BRA     .set
.nl:
        BSR     KEYRIGHT
        BEQ     .time
        LDA     ACHCUR
        STA     <ZB
        INCA
        ANDA    #7
        ANDCC   #0xFE
        PSHS    CC
        LDA     <ZB
        PULS    CC
        BNE     .r1
        SUBA    #8
.r1:
        INCA
.set:
        PSHS    CC,A
        LDA     #C_DARK
        ; 前の枠を消す
        BSR     ACCURSOR
        PULS    CC,A
        STA     ACHCUR
        LDA     #C_WHITE
        BSR     ACCURSOR
        LDA     #1
        ; 説明はつぎのティックから少しずつ描きなおす
        STA     AC_STEP
        BSR     NESELECT
        BRA     .loop
.time:
        LDD     HSVIEW
        EXG     A,B
        TFR     D,U
        LEAU    -1,U
        TFR     U,D
        EXG     A,B
        STD     HSVIEW
        TFR     U,D
        STU     <ZH
        ORA     <ZL
        BNE     .loop
.back:
        LDA     #SFX_SELECT
        BRA     SFXPLAY

; ACPLATE - A 番目の台座 (取っていればアイコン、まだなら ?)
ACPLATE:
        STA     AC_I
        ; D = 行, E = バイト列
        BSR     ACPOS
        LDD     <ZD
        PSHS    D
        LDA     AC_I
        BSR     ACHHAS
        PSHS    CC
        LDD     1,S
        STD     <ZD
        PULS    CC
        LEAS    2,S
        BEQ     .locked
        LDA     #C_YELLOW
        STA     TXTCOL
        LDB     <ZE
        PSHS    B
        LDB     <ZD
        PSHS    B
        LDB     #6
        STB     <ZB
        LDB     #20
        STB     <ZC
        BSR     FRAME
        PULS    D
        STD     <ZD
        LDA     <ZD
        ADDA    #2
        STA     <ZD
        INC     <ZE
        LDA     AC_I
        BRA     ICONDRAW
.locked:
        LDA     #C_BLUE
        STA     TXTCOL
        LDB     <ZE
        PSHS    B
        LDB     <ZD
        PSHS    B
        LDB     #6
        STB     <ZB
        LDB     #20
        STB     <ZC
        BSR     FRAME
        PULS    D
        STD     <ZD
        LDA     #1
        STA     TXTFLG
        LDA     #C_BLUE
        STA     TXTCOL
        LDU     #S_AC_Q
        LDA     <ZE
        ADDA    #2
        STA     <ZB
        LDA     <ZD
        ADDA    #6
        STA     <ZC
        BRA     TXT

; ACPOS - A 番目の台座の位置 -> D = 行, E = バイト列
ACPOS:
        STA     <ZB
        ANDA    #7
        ASLA
        ASLA
        ASLA
        ADDA    #AC_X0
        STA     <ZE
        LDA     <ZB
        LSRA
        BCC     .zz41
        ORA     #0x80
.zz41
        LSRA
        BCC     .zz42
        ORA     #0x80
.zz42
        LSRA
        BCC     .zz43
        ORA     #0x80
.zz43
        ANDA    #3
        LSRA
        BCC     .zz44
        ORA     #0x80
.zz44
        LSRA
        BCC     .zz45
        ORA     #0x80
.zz45
        ; *32
        LSRA
        BCC     .zz46
        ORA     #0x80
.zz46
        ADDA    #AC_Y0
        STA     <ZD
        RTS

; ACCURSOR - 選んでいる台座 (ACHCUR) のまわりに色 A の二重線
ACCURSOR:
        STA     TXTCOL
        LDA     ACHCUR
        BSR     ACPOS
        LDA     <ZD
        SUBA    #3
        STA     <ZD
        DEC     <ZE
        LDB     <ZE
        PSHS    B
        LDB     <ZD
        PSHS    B
        LDB     #8
        STB     <ZB
        LDB     #26
        STB     <ZC
        BSR     FRAME
        PULS    B
        STB     <ZD
        PULS    B
        STB     <ZE
        INC     <ZD
        LDB     #8
        STB     <ZB
        LDB     #24
        STB     <ZC
        BRA     FRAME

; ACDESC - 選んでいる実績の名前・条件を全部描く
ACDESC:
        LDA     #1
        STA     AC_STEP
.lp:
        BSR     ACDESCSTEP
        LDA     AC_STEP
        TSTA
        BNE     .lp
        RTS

;ACDESCSTEP - 説明を 1 行だけ描きなおす (AC_STEP: 1 名前 / 2 条件 / 3 状態 -> 0)
;   全部まとめて描くと 6 フレームほどかかり、そのあいだの短いキー操作を
;   取りこぼすので、ティックごとに 1 行ずつ「その行の帯を消して描く」。
ACDESCSTEP:
        LDA     AC_STEP
        STA     <ZB
        INCA
        CMPA    #4
        BLO     .st
        CLRA
.st:
        STA     AC_STEP
        DEC     <ZB
        BNE     .n2
        ; 1: 名前 (横 2 倍)
        LDB     #AC_DESCY+5
        STB     <ZD
        BSR     .band
        LDA     ACHCUR
        BSR     ACHHAS
        PSHS    CC
        LDU     #S_AC_Q6
        PULS    CC
        PSHS    CC
        LDA     #C_BLUE
        PULS    CC
        BEQ     .l2
        LDA     ACHCUR
        LDU     #ACHNAME
        BSR     PTRIDX
        PSHS    CC
        LDA     #C_WHITE
        PULS    CC
.l2:
        PSHS    CC
        LDB     #AC_DESCY+5
        STB     <ZC
        PULS    CC
        PSHS    CC
        LDB     #1
        STB     <ZE
        PULS    CC
        BRA     MCENTER
.n2:
        DEC     <ZB
        BNE     .n3
        ; 2: 条件
        LDB     #AC_DESCY+18
        STB     <ZD
        BSR     .band
        LDA     ACHCUR
        BSR     ACHHAS
        PSHS    CC
        LDU     #S_AC_Q18
        PULS    CC
        PSHS    CC
        LDA     #C_BLUE
        PULS    CC
        BEQ     .l3
        LDA     ACHCUR
        LDU     #ACHDESC
        BSR     PTRIDX
        PSHS    CC
        LDA     #C_WHITE
        PULS    CC
.l3:
        PSHS    CC
        LDB     #AC_DESCY+18
        STB     <ZC
        PULS    CC
        PSHS    CC
        LDB     #0
        STB     <ZE
        PULS    CC
        BRA     MCENTER
.n3:
        ; 3: 取ったかどうか
        LDB     #AC_DESCY+29
        STB     <ZD
        BSR     .band
        LDA     ACHCUR
        BSR     ACHHAS
        PSHS    CC
        LDU     #S_AC_LOCK
        PULS    CC
        PSHS    CC
        LDA     #C_BLUE
        PULS    CC
        BEQ     .l4
        PSHS    CC
        LDU     #S_AC_UNL
        PULS    CC
        PSHS    CC
        LDA     #C_YELLOW
        PULS    CC
.l4:
        PSHS    CC
        LDB     #AC_DESCY+29
        STB     <ZC
        PULS    CC
        PSHS    CC
        LDB     #0
        STB     <ZE
        PULS    CC
        BRA     MCENTER
; .band - 行 D から 8 行 (+影の 1 行) の帯を消す
.band:
        LDB     #9
        STB     <ZE
        LDB     #62
        STB     <ZB
        LDB     #9
        STB     <ZC
        LDA     #C_DARK
        BRA     FILLRECT

; ---------------------------------------------------------------------
; 文字列
; ---------------------------------------------------------------------
S_UNLOCKED:
        DB      "UNLOCKED!",0
S_HS_TITLE:
        DB      "HIGH SCORES",0
S_HS_HEAD:
        DB      "RANK  NAME    SCORE  STAGE",0
S_ANYKEY:
        DB      "PRESS ANY KEY",0
S_NE_TITLE:
        DB      "YOU GOT A HIGH SCORE!",0
S_NE_SCORE:
        DB      "SCORE 0000000   STAGE 00",0
S_NE_SCORE_END:
S_NE_ENTER:
        DB      "ENTER YOUR INITIALS",0
S_NE_HELP1:
        DB      "UP/DOWN OR TYPE: LETTER",0
S_NE_HELP2:
        DB      "LEFT/RIGHT: MOVE   RETURN: OK",0
S_NE_UP:
        DB      "^",0
S_NE_DN:
        DB      "v",0
S_AC_TITLE:
        DB      "ACHIEVEMENTS",0
S_AC_COUNT:
        DB      " / 24 UNLOCKED",0
S_AC_COUNT_END:
S_AC_HELP:
        DB      "ARROWS/2468: SELECT    ESC / SPACE: BACK",0
S_AC_Q:
        DB      "?",0
S_AC_Q6:
        DB      "??????",0
S_AC_Q18:
        DB      "??????????????????",0
S_AC_UNL:
        DB      "UNLOCKED",0
S_AC_LOCK:
        DB      "LOCKED",0

ACHNAME:
        DWL     AN_0, AN_1, AN_2, AN_3, AN_4, AN_5
        DWL     AN_6, AN_7, AN_8, AN_9, AN_10, AN_11
        DWL     AN_12, AN_13, AN_14, AN_15, AN_16, AN_17
        DWL     AN_18, AN_19, AN_20, AN_21, AN_22, AN_23
ACHDESC:
        DWL     AD_0, AD_1, AD_2, AD_3, AD_4, AD_5
        DWL     AD_6, AD_7, AD_8, AD_9, AD_10, AD_11
        DWL     AD_12, AD_13, AD_14, AD_15, AD_16, AD_17
        DWL     AD_18, AD_19, AD_20, AD_21, AD_22, AD_23
AN_0:
        DB      "MY FIRST TURF",0
AD_0:
        DB      "CLAIM YOUR FIRST TERRITORY.",0
AN_1:
        DB      "BIG TURF",0
AD_1:
        DB      "CLAIM 100 OR MORE TILES AT ONCE.",0
AN_2:
        DB      "HALF THE TOWN",0
AD_2:
        DB      "OWN HALF OF THE FIELD IN ONE STAGE.",0
AN_3:
        DB      "GOTCHA!",0
AD_3:
        DB      "SURROUND ANOTHER DOG WITH YOUR TERRITORY.",0
AN_4:
        DB      "DOUBLE CATCH",0
AD_4:
        DB      "SURROUND TWO OR MORE DOGS AT ONCE.",0
AN_5:
        DB      "GIANT SLAYER",0
AD_5:
        DB      "SURROUND THE BOSS DOG.",0
AN_6:
        DB      "SURROUNDED...",0
AD_6:
        DB      "GET SURROUNDED BY ANOTHER DOG",0x27,"S TERRITORY.",0
AN_7:
        DB      "WATCH THE ROAD",0
AD_7:
        DB      "GET HIT BY A CAR.",0
AN_8:
        DB      "MY POLE NOW",0
AD_8:
        DB      "PEE OVER ANOTHER DOG",0x27,"S MARK.",0
AN_9:
        DB      "WASHED AWAY",0
AD_9:
        DB      "HAVE YOUR MARKS WASHED AWAY BY THE RAIN.",0
AN_10:
        DB      "GOOD BOY",0
AD_10:
        DB      "PICK UP A BONE.",0
AN_11:
        DB      "NINJA DOG",0
AD_11:
        DB      "WALK THROUGH ANOTHER DOG",0x27,"S TERRITORY.",0
AN_12:
        DB      "I GIVE UP",0
AD_12:
        DB      "GIVE UP A STAGE FROM THE PAUSE MENU.",0
AN_13:
        DB      "ONE MORE LIFE",0
AD_13:
        DB      "EARN AN EXTRA LIFE.",0
AN_14:
        DB      "FLAWLESS",0
AD_14:
        DB      "CLEAR A STAGE WITHOUT A SINGLE MISS.",0
AN_15:
        DB      "SPEED RUN",0
AD_15:
        DB      "CLEAR A STAGE WITHIN 2 MINUTES.",0
AN_16:
        DB      "STAGE 4 CLEAR",0
AD_16:
        DB      "CLEAR STAGE 4.",0
AN_17:
        DB      "STAGE 8 CLEAR",0
AD_17:
        DB      "CLEAR STAGE 8.",0
AN_18:
        DB      "STAGE 16 CLEAR",0
AD_18:
        DB      "CLEAR STAGE 16.",0
AN_19:
        DB      "NIGHT WALK",0
AD_19:
        DB      "FINISH A BONUS STAGE.",0
AN_20:
        DB      "SWEET DREAMS",0
AD_20:
        DB      "SURROUND ALL THE SLEEPING DOGS IN A BONUS STAGE.",0
AN_21:
        DB      "BIG SCORE",0
AD_21:
        DB      "SCORE 100,000 POINTS IN ONE GAME.",0
AN_22:
        DB      "SHIBA TRIO",0
AD_22:
        DB      "CLEAR A STAGE WITH ALL THREE SHIBA COLORS.",0
AN_23:
        DB      "HALL OF FAME",0
AD_23:
        DB      "ENTER YOUR NAME IN THE HIGH SCORE TABLE.",0
