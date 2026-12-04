; z2m.py が screens.asm から作りました。直接編集しないこと。
; =====================================================================
; screens.asm - ゲームオーバー / デモ  (タイトルは title.asm)
; =====================================================================

; ---------------------------------------------------------------------
; GAMEOVERSCREEN
; ---------------------------------------------------------------------
GAMEOVERSCREEN:
        LDA     #BGM_OVER
        BSR     BGMSTART
        LDU     #S_GAMEOVER
        LDA     #C_RED
        BSR     HUDMSG
        LDA     #C_RED
        STA     GFX_COL
        LDU     #S_GAMEOVER
        LDB     #10
        STB     <ZB
        LDB     #96
        STB     <ZC
        BSR     DRAWSTR
        LDB     #3*TICKHZ
        STB     <ZB
.lp:
        LDB     <ZC
        PSHS    B
        LDB     <ZB
        PSHS    B
        BSR     WAITVSYNC
        BSR     READKEYS
        BSR     ACHTOAST
        BSR     ANYKEY
        PSHS    CC
        LDB     1,S
        STB     <ZB
        LDB     2,S
        STB     <ZC
        PULS    CC
        LEAS    2,S
        BNE     .done
        DEC     <ZB
        BNE     .lp
.done:
        RTS

; ---------------------------------------------------------------------
; DEMOPLAY - デモ (柴犬も AI が動かす)
; ---------------------------------------------------------------------
DEMOPLAY:
        LDA     #1
        STA     DEMOMODE
        LDA     #3
        STA     STAGE
        LDA     #3
        STA     LIVES
        CLRA
        STA     BONUSMODE
        STA     GAMEOVER
        LDU     #0
        TFR     U,D
        EXG     A,B
        STD     SCORE
        CLRA
        STA     SCORE+2
        BSR     PALNORMAL
        BSR     STAGEINIT
        BSR     CLS
        BSR     DIRTYRESET
        BSR     DIRTYALL
        BSR     FLUSHDIRTY
        BSR     HUDALL
        ; 30 秒ほど
        LDU     #30*TICKHZ
        STU     <ZH
        LDB     <ZL
        STB     IDLETIMER
        LDB     <ZH
        STB     IDLETIMER+1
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
        CLRA
        STA     BFSUSED
        LDA     #0xFF
        STA     HELDDIR
        CLRA
        STA     ACTPRESS
        BSR     SPRCLEAR
        BSR     WORLDTICK
        BSR     CARSMARK
        BSR     FLUSHDIRTY
        BSR     DRAWCARS
        BSR     DRAWDOGS
        LDA     NEEDHUD
        TSTA
        BEQ     .nh
        CLRA
        STA     NEEDHUD
        BSR     HUDVALUES
.nh:
        BSR     FLOODSTEP
        BSR     ANYKEY
        BNE     .quit
        LDA     FINISHED
        TSTA
        BNE     .quit
        LDA     GAMEOVER
        TSTA
        BNE     .quit
        LDD     IDLETIMER
        EXG     A,B
        TFR     D,U
        LEAU    -1,U
        TFR     U,D
        EXG     A,B
        STD     IDLETIMER
        TFR     U,D
        STU     <ZH
        ORA     <ZL
        BNE     .loop
.quit:
        CLRA
        STA     DEMOMODE
        STA     GAMEOVER
        RTS
