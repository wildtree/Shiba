; z2m.py が events.asm から作りました。直接編集しないこと。
; =====================================================================
; events.asm - 車・雨・アイテム
; =====================================================================

; ---------------------------------------------------------------------
; UPDATECARS
; ---------------------------------------------------------------------
UPDATECARS:
        ; --- 車を出す ---
        LDB     #0
        STB     <ZC
.spawnlp:
        LDU     #LANEOF
        LDB     #0
        STB     <ZD
        LDB     <ZC
        STB     <ZE
        LDD     <ZD
        LEAU    D,U
        LDA     ,U
        TSTA
        BEQ     .spawnnext
        LDU     #LANESPAWN
        LDD     <ZD
        LEAU    D,U
        LDA     ,U
        TSTA
        BEQ     .spawnnext
        DECA
        STA     ,U
        TSTA
        BNE     .spawnnext
        LDB     <ZC
        PSHS    B
        LDB     <ZB
        PSHS    B
        BSR     SPAWNCAR
        PULS    D
        STD     <ZB
        ; 次の車までの時間
        LDA     STAGE
        STA     <ZB
        ASLA
        ASLA
        ASLA
        ; stage*9
        ADDA    <ZB
        STA     <ZB
        LDA     #100
        CMPA    <ZB
        BHS     .ok
        LDB     #70
        STB     <ZB
.ok:
        LDA     #100
        SUBA    <ZB
        CMPA    #30
        BHS     .base
        LDA     #30
.base:
        STA     <ZB
        ; 0..base-1
        BSR     RANDMOD
        STA     <ZE
        LDA     <ZB
        LSRA
        ; base/2 + rand(base)
        ADDA    <ZE
        LDU     #LANESPAWN
        LDB     #0
        STB     <ZD
        LDB     <ZC
        STB     <ZE
        PSHS    A
        LDD     <ZD
        LEAU    D,U
        PULS    A
        STA     ,U
.spawnnext:
        INC     <ZC
        LDA     <ZC
        CMPA    #FH
        BLO     .spawnlp

        ; --- 車を動かす ---
        LDX     #CARS
        LDB     #NCAR
        STB     <ZB
.movelp:
        LDA     CR_ACTIVE,X
        TSTA
        BEQ     .movenext
        LDB     <ZC
        PSHS    B
        LDB     <ZB
        PSHS    B
        BSR     MOVECAR
        BSR     VBPOLL
        PULS    D
        STD     <ZB
.movenext:
        LDD     <ZB
        PSHS    D
        LDD     #CR_SIZE
        STD     <ZB
        LDD     <ZB
        LEAX    D,X
        PULS    D
        STD     <ZB
        DEC     <ZB
        BNE     .movelp
        RTS

; ---------------------------------------------------------------------
; SPAWNCAR - 行 C に車を 1 台出す
; ---------------------------------------------------------------------
SPAWNCAR:
        LDA     <ZC
        STA     TMPB0
        ; 空いている枠を探す
        LDX     #CARS
        LDB     #NCAR
        STB     <ZB
.find:
        LDA     CR_ACTIVE,X
        TSTA
        BEQ     .got
        LDD     <ZB
        PSHS    D
        LDD     #CR_SIZE
        STD     <ZB
        LDD     <ZB
        LEAX    D,X
        PULS    D
        STD     <ZB
        DEC     <ZB
        BNE     .find
        ; 空きがない
        RTS
.got:
        LDA     TMPB0
        STA     CR_ROW,X
        LDB     #1
        STB     CR_ACTIVE,X
        LDB     #0
        STB     CR_FRAC,X
        ; 車線の向き (1 = 左へ, 2 = 右へ)
        LDU     #LANEOF
        LDB     #0
        STB     <ZD
        STA     <ZE
        LDD     <ZD
        LEAU    D,U
        LDA     ,U
        CMPA    #1
        BNE     .toright
        LDB     #1
        STB     CR_SIGN,X
        LDB     #FW*16 & 0xFF
        STB     CR_XLO,X
        LDB     #FW*16 >> 8
        STB     CR_XHI,X
        BRA     .spd
.toright:
        LDB     #0
        STB     CR_SIGN,X
        ; -32
        LDB     #0xE0
        STB     CR_XLO,X
        LDB     #0xFF
        STB     CR_XHI,X
.spd:
        LDA     TMPB0
        LDU     #LANESPEED
        LDB     #0
        STB     <ZD
        STA     <ZE
        LDD     <ZD
        LEAU    D,U
        LDA     ,U
        STA     CR_SPEED,X
        LDA     #4
        BSR     RANDMOD
        STA     CR_COLOR,X
        RTS

; ---------------------------------------------------------------------
; MOVECAR - 車 1 台を動かし、当たりを見る
;   入力: IX = 車
; ---------------------------------------------------------------------
; (FM-7 では src/fast7.asm に 6809 で書いた)

; ---------------------------------------------------------------------
; UPDATERAIN - 雨
;   5 秒の予告のあと降りだし、降りだした瞬間になわばりになっていない印が流れる
; ---------------------------------------------------------------------
UPDATERAIN:
        LDD     RAINT
        EXG     A,B
        TFR     D,U
        TFR     U,D
        STU     <ZH
        ORA     <ZL
        BEQ     .nofall
        LEAU    -1,U
        TFR     U,D
        EXG     A,B
        STD     RAINT
        TFR     U,D
        STU     <ZH
        ORA     <ZL
        BEQ     .zz1
        RTS
.zz1
        BSR     PALNORMAL
        LDU     #S_EMPTY
        LDA     #C_WHITE
        BSR     HUDMSG
        RTS
.nofall:
        LDD     RAINWARN
        EXG     A,B
        TFR     D,U
        TFR     U,D
        STU     <ZH
        ORA     <ZL
        BEQ     .nowarn
        LEAU    -1,U
        TFR     U,D
        EXG     A,B
        STD     RAINWARN
        TFR     U,D
        STU     <ZH
        ORA     <ZL
        BEQ     .zz2
        RTS
.zz2
        ; --- 降りだす ---
        LDU     #4*TICKHZ
        STU     <ZH
        LDB     <ZL
        STB     RAINT
        LDB     <ZH
        STB     RAINT+1
        BSR     RANDB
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
        ; 0..1020
        PSHS    A
        TFR     U,D
        LEAU    D,U
        PULS    A
        LDB     #((35*TICKHZ)>>8)&0xFF
        STB     <ZD
        LDB     #(35*TICKHZ)&0xFF
        STB     <ZE
        PSHS    A
        LDD     <ZD
        LEAU    D,U
        PULS    A
        STU     <ZH
        LDB     <ZL
        STB     RAINNEXT
        LDB     <ZH
        STB     RAINNEXT+1
        BSR     WASHMARKS
        BSR     PALRAIN
        LDU     #S_RAIN
        LDA     #C_BLUE
        BSR     HUDMSG
        LDA     #SFX_RAIN
        BRA     SFXPLAY
.nowarn:
        LDD     RAINNEXT
        EXG     A,B
        TFR     D,U
        TFR     U,D
        STU     <ZH
        ORA     <ZL
        BNE     .zz3
        RTS
.zz3
        LEAU    -1,U
        TFR     U,D
        EXG     A,B
        STD     RAINNEXT
        TFR     U,D
        STU     <ZH
        ORA     <ZL
        BEQ     .zz4
        RTS
.zz4
        LDU     #5*TICKHZ
        TFR     U,D
        EXG     A,B
        STD     RAINWARN
        LDU     #S_RAINCOME
        LDA     #C_YELLOW
        BSR     HUDMSG
        LDA     #SFX_THUNDER
        BRA     SFXPLAY

; ---------------------------------------------------------------------
; WASHMARKS - なわばりになっていない印を全部流す
; ---------------------------------------------------------------------
WASHMARKS:
        LDA     NPOLES
        TSTA
        BEQ     .dogs
        CLRA
        STA     POLEI
.lp:
        LDA     POLEI
        BSR     POLEPTR
        PSHS    U
        PULS    X
        LDA     PL_LOCKED,X
        TSTA
        BNE     .next
        LDA     PL_OWNER,X
        CMPA    #0xFF
        BEQ     .next
        LDB     #0xFF
        STB     PL_OWNER,X
        LDB     PL_X,X
        STB     <ZB
        LDB     PL_Y,X
        STB     <ZC
        BSR     MARKDIRTY
.next:
        LDA     POLEI
        INCA
        STA     POLEI
        LDU     #NPOLES
        CMPA    ,U
        BLO     .lp
.dogs:
        LDA     NDOGS
        STA     <ZB
        LDB     #0
        STB     <ZC
.dlp:
        LDD     <ZB
        PSHS    D
        LDA     <ZC
        BSR     DOGADDR
        PSHS    U
        PULS    Y
        LDA     D_CHAINN,Y
        TSTA
        BEQ     .dn
        LDA     D_FLAGS,Y
        ANDA    #DF_PLAYER
        BEQ     .dn2
        BSR     ACH
        DB      ACH_WASHED
        LDU     #S_WASHED
        LDA     #C_BLUE
        BSR     HUDMSG
        LDA     #30
        STA     MSGTIMER
.dn2:
        LDB     #0
        STB     D_CHAINN,Y
.dn:
        LDB     #0xFF
        STB     D_TARGET,Y
        LDB     #0
        STB     D_STUCK,Y
        PULS    B
        STB     <ZB
        PULS    B
        STB     <ZC
        INC     <ZC
        DEC     <ZB
        BNE     .dlp
        RTS

; ---------------------------------------------------------------------
; PALRAIN / PALNORMAL - 雨のあいだ地面の色を暗く青くする
; PALTITLE - タイトル: 草を暗くした背景 (元の版は草の上に 0x102018 を半分重ねている)
;   X1 はデジタル 8 色なので、色番号に割り当てる色を入れ替える (tools/art.py)
; ---------------------------------------------------------------------
PALRAIN:
        LDU     #PALRAINDATA
        BRA     SETPALHL

PALNORMAL:
        BRA     SETPAL

PALTITLE:
        LDU     #PALTITLEDATA
        BRA     SETPALHL

; ---------------------------------------------------------------------
; UPDATEITEMS - アイテム
; ---------------------------------------------------------------------
UPDATEITEMS:
        ; --- 消える ---
        LDX     #ITEMS
        LDB     #NITEM
        STB     <ZB
.lp:
        LDA     IT_ACTIVE,X
        TSTA
        BEQ     .next
        STU     <ZH
        LDB     IT_T,X
        STB     <ZL
        LDU     <ZH
        STU     <ZH
        LDB     IT_T+1,X
        STB     <ZH
        LDU     <ZH
        LEAU    -1,U
        STU     <ZH
        LDB     <ZL
        STB     IT_T,X
        STU     <ZH
        LDB     <ZH
        STB     IT_T+1,X
        TFR     U,D
        STU     <ZH
        ORA     <ZL
        BNE     .blink
        LDB     #0
        STB     IT_ACTIVE,X
        LDB     <ZC
        PSHS    B
        LDB     <ZB
        PSHS    B
        LDB     IT_X,X
        STB     <ZB
        LDB     IT_Y,X
        STB     <ZC
        BSR     MARKDIRTY
        PULS    D
        STD     <ZB
        BRA     .next
.blink:
        ; 消える前は点滅させるのでマスを描き直し続ける
        TFR     U,D
        TSTA
        BNE     .next
        LDB     <ZC
        PSHS    B
        LDB     <ZB
        PSHS    B
        LDB     IT_X,X
        STB     <ZB
        LDB     IT_Y,X
        STB     <ZC
        BSR     MARKDIRTY
        PULS    D
        STD     <ZB
.next:
        LDD     <ZB
        PSHS    D
        LDD     #IT_SIZE
        STD     <ZB
        LDD     <ZB
        LEAX    D,X
        PULS    D
        STD     <ZB
        DEC     <ZB
        BNE     .lp

        ; --- 新しく出す ---
        LDA     BONUSMODE
        TSTA
        BNE     .pickup
        LDA     STAGE
        CMPA    #ITEMFROMSTAGE
        BLO     .pickup
        LDD     ITEMSPAWN
        EXG     A,B
        TFR     D,U
        TFR     U,D
        STU     <ZH
        ORA     <ZL
        BEQ     .pickup
        LEAU    -1,U
        TFR     U,D
        EXG     A,B
        STD     ITEMSPAWN
        TFR     U,D
        STU     <ZH
        ORA     <ZL
        BNE     .pickup
        BSR     RANDB
        STU     <ZH
        STA     <ZL
        LDU     <ZH
        STU     <ZH
        LDB     #0
        STB     <ZH
        LDU     <ZH
        ; 0..510
        PSHS    A
        TFR     U,D
        LEAU    D,U
        PULS    A
        LDB     #((9*TICKHZ)>>8)&0xFF
        STB     <ZD
        LDB     #(9*TICKHZ)&0xFF
        STB     <ZE
        PSHS    A
        LDD     <ZD
        LEAU    D,U
        PULS    A
        STU     <ZH
        LDB     <ZL
        STB     ITEMSPAWN
        LDB     <ZH
        STB     ITEMSPAWN+1
        BSR     SPAWNITEM

.pickup:
        ; --- 効果の時間と拾い上げ ---
        LDA     NDOGS
        STA     <ZB
        LDB     #0
        STB     <ZC
.plp:
        LDD     <ZB
        PSHS    D
        LDA     <ZC
        BSR     DOGADDR
        PSHS    U
        PULS    Y
        LDA     D_FLAGS,Y
        ANDA    #DF_ALIVE
        BEQ     .pn
        ; 骨
        STU     <ZH
        LDB     D_BONET,Y
        STB     <ZL
        LDU     <ZH
        STU     <ZH
        LDB     D_BONET+1,Y
        STB     <ZH
        LDU     <ZH
        TFR     U,D
        STU     <ZH
        ORA     <ZL
        BEQ     .nobone
        LEAU    -1,U
        STU     <ZH
        LDB     <ZL
        STB     D_BONET,Y
        STU     <ZH
        LDB     <ZH
        STB     D_BONET+1,Y
.nobone:
        ; 巻物
        STU     <ZH
        LDB     D_PASST,Y
        STB     <ZL
        LDU     <ZH
        STU     <ZH
        LDB     D_PASST+1,Y
        STB     <ZH
        LDU     <ZH
        TFR     U,D
        STU     <ZH
        ORA     <ZL
        BEQ     .nopass
        LEAU    -1,U
        STU     <ZH
        LDB     <ZL
        STB     D_PASST,Y
        STU     <ZH
        LDB     <ZH
        STB     D_PASST+1,Y
        TFR     U,D
        STU     <ZH
        ORA     <ZL
        BNE     .nopass
        ; 効果が切れた。他のなわばりの中にいたら放り出される
        LDA     D_FLAGS,Y
        ANDA    #DF_BOSS
        BNE     .nopass
        LDB     D_X,Y
        STB     <ZB
        LDB     D_Y,Y
        STB     <ZC
        LDB     #((ARR_TERR)>>8)&0xFF
        STB     <ZD
        LDB     #(ARR_TERR)&0xFF
        STB     <ZE
        BSR     CELLPTR
        LDA     ,U
        CMPA    #0xFF
        BEQ     .nopass
        CMPA    D_TERRID,Y
        BEQ     .nopass
        LDA     D_FLAGS,Y
        ANDA    #DF_PLAYER
        BEQ     .kick
        LDU     #S_KICKED
        LDA     #C_BLUE
        BSR     HUDMSG
        LDA     #30
        STA     MSGTIMER
        LDA     #SFX_KICKED
        BSR     SFXPLAY
.kick:
        BSR     RESPAWN
        LDA     #45
        STA     D_INVULN,Y
.nopass:
        ; アイテムを踏んだか
        BSR     PICKITEM
.pn:
        PULS    B
        STB     <ZB
        PULS    B
        STB     <ZC
        INC     <ZC
        DEC     <ZB
        BNE     .plp
        RTS

; ---------------------------------------------------------------------
; SPAWNITEM - アイテムを 1 つ出す
; ---------------------------------------------------------------------
SPAWNITEM:
        ; 2 つ以上あるなら出さない
        LDX     #ITEMS
        LDB     #NITEM
        STB     <ZB
        LDB     #0
        STB     <ZC
.cnt:
        LDA     IT_ACTIVE,X
        TSTA
        BEQ     .c2
        INC     <ZC
.c2:
        LDD     <ZB
        PSHS    D
        LDD     #IT_SIZE
        STD     <ZB
        LDD     <ZB
        LEAX    D,X
        PULS    D
        STD     <ZB
        DEC     <ZB
        BNE     .cnt
        LDA     <ZC
        CMPA    #NITEM
        BLO     .zz5
        RTS
.zz5
        ; 空き枠
        LDX     #ITEMS
        LDB     #NITEM
        STB     <ZB
.find:
        LDA     IT_ACTIVE,X
        TSTA
        BEQ     .got
        LDD     <ZB
        PSHS    D
        LDD     #IT_SIZE
        STD     <ZB
        LDD     <ZB
        LEAX    D,X
        PULS    D
        STD     <ZB
        DEC     <ZB
        BNE     .find
        RTS
.got:
        LDA     #4
        BSR     FINDCELL
        LDA     FOUNDX
        STA     <ZB
        LDA     FOUNDY
        STA     <ZC
        LDB     <ZC
        PSHS    B
        LDB     <ZB
        PSHS    B
        BSR     CELLFREE
        PULS    B
        STB     <ZB
        PULS    B
        STB     <ZC
        TSTA
        BNE     .zz6
        RTS
.zz6
        LDB     <ZB
        STB     IT_X,X
        LDB     <ZC
        STB     IT_Y,X
        LDB     #1
        STB     IT_ACTIVE,X
        LDU     #ITEMLIFE
        STU     <ZH
        LDB     <ZL
        STB     IT_T,X
        STU     <ZH
        LDB     <ZH
        STB     IT_T+1,X
        ; RANDMOD は BC を壊す
        LDD     <ZB
        PSHS    D
        LDA     #3
        BSR     RANDMOD
        TSTA
        PSHS    CC
        LDA     #0
        PULS    CC
        BNE     .kind
        LDA     #1
.kind:
        STA     IT_KIND,X
        PULS    B
        STB     <ZB
        PULS    B
        STB     <ZC
        BSR     MARKDIRTY
        RTS

; ---------------------------------------------------------------------
; PICKITEM - IY の犬がアイテムを踏んでいたら拾う
; ---------------------------------------------------------------------
PICKITEM:
        LDX     #ITEMS
        LDB     #NITEM
        STB     <ZB
.lp:
        LDA     IT_ACTIVE,X
        TSTA
        BEQ     .next
        LDA     IT_X,X
        CMPA    D_X,Y
        BNE     .next
        LDA     IT_Y,X
        CMPA    D_Y,Y
        BNE     .next
        ; 拾った
        LDB     #0
        STB     IT_ACTIVE,X
        LDB     <ZC
        PSHS    B
        LDB     <ZB
        PSHS    B
        LDB     IT_X,X
        STB     <ZB
        LDB     IT_Y,X
        STB     <ZC
        BSR     MARKDIRTY
        PULS    D
        STD     <ZB
        LDA     IT_KIND,X
        TSTA
        BNE     .scroll
        LDU     #BONETIME
        STU     <ZH
        LDB     <ZL
        STB     D_BONET,Y
        STU     <ZH
        LDB     <ZH
        STB     D_BONET+1,Y
        BSR     ACHPL
        DB      ACH_BONE
        LDD     #S_BONE
        STD     <ZD
        BRA     .msg
.scroll:
        LDU     #PASSTIME
        STU     <ZH
        LDB     <ZL
        STB     D_PASST,Y
        STU     <ZH
        LDB     <ZH
        STB     D_PASST+1,Y
        LDD     #S_NINJA
        STD     <ZD
.msg:
        LDA     D_FLAGS,Y
        ANDA    #DF_PLAYER
        BEQ     .next
        LDD     <ZD
        STU     <ZD
        TFR     D,U
        LDA     #C_YELLOW
        BSR     HUDMSG
        LDA     #25
        STA     MSGTIMER
        LDU     #100
        BSR     ADDSCORE
        LDA     #SFX_ITEM
        BSR     SFXPLAY
.next:
        LDB     <ZC
        PSHS    B
        LDB     <ZB
        PSHS    B
        LDB     #((IT_SIZE)>>8)&0xFF
        STB     <ZB
        LDB     #(IT_SIZE)&0xFF
        STB     <ZC
        PSHS    A
        LDD     <ZB
        LEAX    D,X
        PULS    A
        PULS    B
        STB     <ZB
        PULS    B
        STB     <ZC
        DEC     <ZB
        BNE     .lp
        RTS
