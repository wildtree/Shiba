; z2m.py が tick.asm から作りました。直接編集しないこと。
; =====================================================================
; tick.asm - 1 フレーム分のルールの進行
; =====================================================================

; ---------------------------------------------------------------------
; WORLDTICK
; ---------------------------------------------------------------------
WORLDTICK:
        ; おしっこの先行入力を覚えておく (元の版の _actionBuffer)
        LDA     ACTPRESS
        TSTA
        BEQ     .nobuf
        LDA     #8
        STA     ACTBUF
        BRA     .dirbuf
.nobuf:
        LDA     ACTBUF
        TSTA
        BEQ     .dirbuf
        DECA
        STA     ACTBUF
.dirbuf:
        ; 方向の先行入力
        LDA     HELDDIR
        CMPA    #0xFF
        BEQ     .nodir
        STA     DIRBUF
        LDA     #9
        STA     DIRBUFT
        BRA     .time
.nodir:
        LDA     DIRBUFT
        TSTA
        BEQ     .time
        DECA
        STA     DIRBUFT
.time:
        BSR     TICKTIME
        TSTA
        BNE     FINISHSTAGE

        CLRA
        ; AI の思考はティックごとに数えなおす
        STA     AITHINKS
        BSR     UPDATECARS
        LDA     GAMEOVER
        TSTA
        BEQ     .zz1
        RTS
.zz1
        BSR     UPDATERAIN
        BSR     UPDATEITEMS
        BSR     UPDATEDOGS
        LDA     FINISHED
        TSTA
        BEQ     .zz2
        RTS
.zz2
        LDA     GAMEOVER
        TSTA
        BEQ     .zz3
        RTS
.zz3
        BSR     CHECKTRAPPED
        RTS

; ---------------------------------------------------------------------
; UPDATEDOGS - すべての犬を 1 フレーム進める
; ---------------------------------------------------------------------
UPDATEDOGS:
        LDA     NDOGS
        STA     <ZB
        ; 犬 ID
        LDB     #0
        STB     <ZC
.lp:
        LDD     <ZB
        PSHS    D
        LDA     <ZC
        BSR     UPDATEONEDOG
        BSR     VBPOLL
        PULS    D
        STD     <ZB
        LDA     FINISHED
        TSTA
        BEQ     .zz4
        RTS
.zz4
        LDA     GAMEOVER
        TSTA
        BEQ     .zz5
        RTS
.zz5
        INC     <ZC
        DEC     <ZB
        BNE     .lp
        RTS

; ---------------------------------------------------------------------
; UPDATEONEDOG - 犬 1 匹
;   入力: A = 犬 ID
; ---------------------------------------------------------------------
UPDATEONEDOG:
        STA     CURDOG
        BSR     DOGADDR
        PSHS    U
        PULS    Y
        LDA     D_FLAGS,Y
        ANDA    #DF_ALIVE
        BNE     .zz6
        RTS
.zz6
        ; 無敵時間
        LDA     D_INVULN,Y
        TSTA
        BEQ     .noinv
        DECA
        STA     D_INVULN,Y
.noinv:
        ; 移動中か
        LDA     D_FLAGS,Y
        ANDA    #DF_MOVING
        BEQ     .notmoving
        LDA     D_MOVET,Y
        INCA
        STA     D_MOVET,Y
        CMPA    D_STEPTIME,Y
        BHS     .zz7
        RTS
.zz7
        LDA     D_FLAGS,Y
        ANDA    #0xFF - DF_MOVING
        STA     D_FLAGS,Y
        ; ここで RET していたので 1 マスにつき 1 ティック無駄にしていた。
        ; そのまま下の「次の行動を決める」に落として、元の版と同じ速さにする。
.notmoving:
        ; おしっこ中か
        STU     <ZH
        LDB     D_PEET,Y
        STB     <ZL
        LDU     <ZH
        STU     <ZH
        LDB     D_PEET+1,Y
        STB     <ZH
        LDU     <ZH
        TFR     U,D
        STU     <ZH
        ORA     <ZL
        BEQ     .notpeeing
        LEAU    -1,U
        STU     <ZH
        LDB     <ZL
        STB     D_PEET,Y
        STU     <ZH
        LDB     <ZH
        STB     D_PEET+1,Y
        ; AI の犬は、おしっこが終わる少し前に次の道さがしを頼んでおく
        ; (道さがしはふつう 10 ティックほど。終わるころに結果がそろう)
        TFR     U,D
        TSTA
        BNE     .noask
        TFR     U,D
        TFR     B,A
        CMPA    #12
        BNE     .noask
        LDA     D_FLAGS,Y
        ANDA    #DF_PLAYER
        BEQ     .ask
        LDA     DEMOMODE
        TSTA
        BEQ     .noask
.ask:
        ; DF_WANTPATH
        LDB     D_FLAGS,Y
        ORB     #(1<<(7))
        STB     D_FLAGS,Y
.noask:
        ; 柴犬なら 0.13 秒 (4 ティック) ごとにしずくの音 (元の版の PeeDrip)
        LDA     D_FLAGS,Y
        ANDA    #DF_PLAYER
        BEQ     .nodrip
        PSHS    U
        LDA     DRIPT
        TSTA
        BEQ     .drip
        DECA
        STA     DRIPT
        BRA     .dripdone
.drip:
        ; このティックを入れて 4 ティックごと
        LDA     #3
        STA     DRIPT
        LDA     #SFX_PEEDRIP
        BSR     SFXPLAY
.dripdone:
        PULS    U
.nodrip:
        TFR     U,D
        STU     <ZH
        ORA     <ZL
        BEQ     .zz8
        RTS
.zz8
        ; 柴犬ならしずくの音
        LDA     D_FLAGS,Y
        ANDA    #DF_PLAYER
        BEQ     .cp
        LDA     #SFX_MARK
        BSR     SFXPLAY
.cp:
        BSR     COMPLETEPEE
        RTS
.notpeeing:
        ; 行動を決める
        LDA     D_FLAGS,Y
        ANDA    #DF_PLAYER
        BEQ     .enemy
        LDA     DEMOMODE
        TSTA
        BEQ     PLAYERCTL
        ; デモでは柴犬も AI が動かす
        BRA     AICTL
.enemy:
        LDA     BONUSMODE
        TSTA
        BNE     BONUSAI
        BRA     AICTL

; ---------------------------------------------------------------------
; PLAYERCTL - 柴犬の操作
;   入力: IY = 柴犬
; ---------------------------------------------------------------------
PLAYERCTL:
        LDA     ACTBUF
        TSTA
        BEQ     .move
        ; 向いている方向の電柱
        BSR     POLEINFRONT
        CMPA    #0xFF
        BNE     .gotpole
        ; 周りの 4 方向を見る
        LDB     #0
        STB     <ZC
.look:
        LDA     <ZC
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
        LDB     <ZC
        PSHS    B
        LDB     <ZB
        PSHS    B
        STA     <ZC
        LDA     <ZB
        CMPA    #FW
        BHS     .looknext
        LDA     <ZC
        CMPA    #FH
        BHS     .looknext
        LDB     #((ARR_POLEAT)>>8)&0xFF
        STB     <ZD
        LDB     #(ARR_POLEAT)&0xFF
        STB     <ZE
        BSR     CELLPTR
        LDA     ,U
        CMPA    #0xFF
        BEQ     .looknext
        PULS    B
        STB     <ZB
        PULS    B
        STB     <ZC
        LDB     <ZC
        STB     D_DIR,Y
        BRA     .gotpole
.looknext:
        PULS    D
        STD     <ZB
        INC     <ZC
        LDA     <ZC
        CMPA    #4
        BLO     .look
        BRA     .move
.gotpole:
        STA     TMPB0
        CLRA
        STA     ACTBUF
        LDA     TMPB0
        BSR     CHAINHAS
        TSTA
        BEQ     .startpee
        ; すでに印をつけた電柱
        LDU     #S_MARKED
        LDA     #C_WHITE
        BSR     HUDMSG
        LDA     #20
        STA     MSGTIMER
        LDA     #SFX_INVALID
        BSR     SFXPLAY
        BRA     .move
.startpee:
        LDA     TMPB0
        BSR     STARTPEE
        RTS
.move:
        LDA     HELDDIR
        CMPA    #0xFF
        BNE     .go
        LDA     DIRBUFT
        TSTA
        BNE     .zz9
        RTS
.zz9
        LDA     DIRBUF
.go:
        CMPA    #0xFF
        BNE     .zz10
        RTS
.zz10
        CLRA
        STA     DIRBUFT
        LDA     HELDDIR
        CMPA    #0xFF
        BNE     .use
        LDA     DIRBUF
.use:
        BSR     TRYMOVE
        TSTA
        BNE     .zz11
        RTS
.zz11
        ; 巻物の力でほかの犬のなわばりに入った
        LDA     D_PASST,Y
        ORA     D_PASST+1,Y
        BEQ     .step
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
        BEQ     .step
        CMPA    D_TERRID,Y
        BEQ     .step
        BSR     ACH
        DB      ACH_NINJA
.step:
        LDA     #SFX_STEP
        BRA     SFXPLAY

; ---------------------------------------------------------------------
; POLEINFRONT - 向いている方向の電柱番号 (なければ 0xFF)
;   入力: IY = 犬
; ---------------------------------------------------------------------
POLEINFRONT:
        LDA     D_DIR,Y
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
        RTS
.no:
        LDA     #0xFF
        RTS

; ---------------------------------------------------------------------
; COMPLETEPEE - おしっこが終わった
;   入力: IY = 犬
; ---------------------------------------------------------------------
COMPLETEPEE:
        LDA     D_PEEPOLE,Y
        CMPA    #0xFF
        BNE     .zz12
        RTS
.zz12
        STA     TMPB0
        LDB     #0xFF
        STB     D_PEEPOLE,Y
        BSR     POLEPTR
        PSHS    U
        PULS    X
        LDA     PL_LOCKED,X
        TSTA
        BNE     .locked
        ; なわばりに入っていない電柱は上書きできる
        LDA     PL_OWNER,X
        CMPA    #0xFF
        BEQ     .setowner
        CMPA    D_TERRID,Y
        BEQ     .setowner
        ; 前の持ち主の chain から外す
        STA     TMPB1
        PSHS    Y
        LDA     TMPB1
        BSR     DOGADDR
        PSHS    U
        PULS    Y
        LDA     TMPB0
        STA     <ZC
        BSR     CHAINREM
        LDA     D_FLAGS,Y
        ANDA    #DF_PLAYER
        PULS    Y
        ; 柴犬がほかの犬の印を上書きした (フラグは残る)
        BSR     ACHPL
        DB      ACH_OVERWRITE
        BEQ     .setowner
        ; 柴犬の印が取られた
        LDU     #S_LOST
        LDA     #C_RED
        BSR     HUDMSG
        LDA     #20
        STA     MSGTIMER
        LDA     #SFX_OVERWRITE
        BSR     SFXPLAY
.setowner:
        LDA     D_TERRID,Y
        STA     PL_OWNER,X
        BRA     .mark
.locked:
        ; なわばりの頂点になった電柱は共有できるが、印は 1 匹分だけ
        BSR     STEALSHARED
.mark:
        LDA     TMPB0
        BSR     CHAINADD
        ; 電柱のマスを描き直す
        LDB     PL_X,X
        STB     <ZB
        LDB     PL_Y,X
        STB     <ZC
        BSR     MARKDIRTY
        LDA     D_CHAINN,Y
        CMPA    #3
        BHS     .zz13
        RTS
.zz13
        BRA     TRYTERRITORY

; ---------------------------------------------------------------------
; STEALSHARED - なわばりに取り込まれた電柱 (TMPB0) に印をつけたとき、
;   ほかの犬の chain からその電柱を外す (上書き)。IX は残す
;   入力: IY = 印をつけた犬
; ---------------------------------------------------------------------
STEALSHARED:
        PSHS    X
        LDA     D_TERRID,Y
        STA     SSID
        CLRA
        STA     SSHIT
        PSHS    Y
        LDA     NDOGS
        STA     <ZB
        LDB     #0
        STB     <ZC
.lp:
        LDD     <ZB
        PSHS    D
        LDA     <ZC
        BSR     DOGADDR
        PSHS    U
        PULS    Y
        LDA     D_TERRID,Y
        LDU     #SSID
        CMPA    ,U
        BEQ     .next
        LDA     TMPB0
        STA     <ZC
        BSR     CHAINHAS
        TSTA
        BEQ     .next
        LDA     TMPB0
        STA     <ZC
        BSR     CHAINREM
        LDA     #1
        STA     SSHIT
        LDA     D_FLAGS,Y
        ANDA    #DF_PLAYER
        BEQ     .next
        ; 柴犬の印が取られた
        LDU     #S_LOST
        LDA     #C_RED
        BSR     HUDMSG
        LDA     #20
        STA     MSGTIMER
        LDA     #SFX_OVERWRITE
        BSR     SFXPLAY
.next:
        PULS    D
        STD     <ZB
        INC     <ZC
        DEC     <ZB
        BNE     .lp
        PULS    Y
        PULS    X
        LDA     SSHIT
        TSTA
        BNE     .zz14
        RTS
.zz14
        ; 柴犬がほかの犬の印を上書きした
        BSR     ACHPL
        DB      ACH_OVERWRITE
        RTS

; ---------------------------------------------------------------------
; TRYTERRITORY - chain の 3 本でなわばりができるか試す
;   入力: IY = 犬
; ---------------------------------------------------------------------
TRYTERRITORY:
        ; 3 本の電柱の座標を TRI_* に入れる
        CLRA
        BSR     CHAINGET
        BSR     POLEPTR
        LDA     ,U
        STA     TRI_AX
        LEAU    1,U
        LDA     ,U
        STA     TRI_AY
        LDA     #1
        BSR     CHAINGET
        BSR     POLEPTR
        LDA     ,U
        STA     TRI_BX
        LEAU    1,U
        LDA     ,U
        STA     TRI_BY
        LDA     #2
        BSR     CHAINGET
        BSR     POLEPTR
        LDA     ,U
        STA     TRI_CX
        LEAU    1,U
        LDA     ,U
        STA     TRI_CY

        LDA     D_TERRID,Y
        STA     EVAL_ID
        LDA     D_FLAGS,Y
        ANDA    #DF_BOSS
        STA     EVAL_STEAL
        LDA     #1
        STA     EVAL_COLLECT
        LDU     #ARR_FILLQ
        TFR     U,D
        EXG     A,B
        STD     FILLHEAD
        TFR     U,D
        EXG     A,B
        STD     FILLTAIL
        ; 前回の「新しく取ったマス」の印が残らないよう全部消しておく
        LDU     #ARR_INTRI
        LDD     #NCELL
        STD     <ZB
        CLRA
        BSR     MEMFILL
        BSR     EVALUATE
        LDD     EV_N
        EXG     A,B
        TFR     D,U
        TFR     U,D
        STU     <ZH
        ORA     <ZL
        BNE     .ok

        ; --- 作れない三角形: 印を全部取り消す ---
        BSR     CHAINDROP
        LDA     D_FLAGS,Y
        ANDA    #DF_PLAYER
        BNE     .zz15
        RTS
.zz15
        LDU     #S_NOGOOD
        LDA     #C_WHITE
        BSR     HUDMSG
        LDA     #30
        STA     MSGTIMER
        LDA     #SFX_INVALID
        BRA     SFXPLAY

.ok:
        TFR     U,D
        EXG     A,B
        STD     TERRCNT
        ; --- 取ったマスを塗る ---
        LDD     FILLHEAD
        EXG     A,B
        TFR     D,U
.filllp:
        LDD     FILLTAIL
        EXG     A,B
        STD     <ZD
        TFR     U,D
        TFR     B,A
        CMPA    <ZE
        BNE     .go
        TFR     U,D
        CMPA    <ZD
        BEQ     .filldone
.go:
        LDB     ,U
        STB     <ZE
        LEAU    1,U
        LDB     ,U
        STB     <ZD
        LEAU    1,U
        PSHS    U
        ; DE = セルの添字
        LDU     #ARR_TERR
        LDD     <ZD
        LEAU    D,U
        LDA     ,U
        CMPA    #0xFF
        BEQ     .wasfree
        ; ほかの犬のなわばりを奪った
        PSHS    U
        LDB     <ZE
        PSHS    B
        LDB     <ZD
        PSHS    B
        BSR     DOGADDR
        LDD     #D_AREA
        STD     <ZD
        LDD     <ZD
        LEAU    D,U
        LDB     ,U
        STB     <ZE
        LEAU    1,U
        LDB     ,U
        STB     <ZD
        TST     <ZE
        BNE     .zz16
        DEC     <ZD
.zz16
        DEC     <ZE
        LDB     <ZD
        STB     ,U
        LEAU    -1,U
        LDB     <ZE
        STB     ,U
        PULS    D
        STD     <ZD
        PULS    U
        BRA     .setterr
.wasfree:
        LDD     CLAIMED
        EXG     A,B
        STD     <ZB
        INC     <ZC
        BNE     .zz17
        INC     <ZB
.zz17
        LDD     <ZB
        EXG     A,B
        STD     CLAIMED
.setterr:
        LDA     D_TERRID,Y
        STA     ,U
        ; 描き直す対象にする (まわりも縁が変わるので一緒に)
        LDB     <ZE
        PSHS    B
        LDB     <ZD
        PSHS    B
        BSR     MARKDIRTYI
        PULS    B
        STB     <ZD
        PULS    B
        STB     <ZE
        BSR     MARKNEIGH
        PULS    U
        BRA     .filllp
.filldone:
        ; 自分の面積を増やす
        PSHS    Y
        PULS    U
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
        LDB     TERRCNT
        STB     <ZC
        LDB     TERRCNT+1
        STB     <ZB
        PSHS    A
        LDD     <ZD
        STU     <ZD
        TFR     D,U
        PULS    A
        PSHS    A
        LDD     <ZB
        LEAU    D,U
        PULS    A
        PSHS    A
        LDD     <ZD
        STU     <ZD
        TFR     D,U
        PULS    A
        LDB     <ZD
        STB     ,U
        LEAU    -1,U
        LDB     <ZE
        STB     ,U
        LDB     #0
        STB     D_CHAINN,Y

        ; --- なわばりの中の電柱をロックする ---
        BSR     LOCKPOLES
        ; --- なわばりの中のアイテムを消す ---
        BSR     CLEARITEMSINTERR
        ; --- 点数 ---
        LDA     D_FLAGS,Y
        ANDA    #DF_PLAYER
        BEQ     .enemysound
        ; 1 マス 10 点 (ボーナス面は 30 点)
        LDD     TERRCNT
        EXG     A,B
        TFR     D,U
        ; 2n
        TFR     U,D
        LEAU    D,U
        TFR     U,D
        STA     <ZB
        TFR     U,D
        STB     <ZC
        LDA     BONUSMODE
        TSTA
        BNE     .b30
        ; 4n
        PSHS    A
        TFR     U,D
        LEAU    D,U
        PULS    A
        ; 8n
        PSHS    A
        TFR     U,D
        LEAU    D,U
        PULS    A
        ; 10n
        PSHS    A
        LDD     <ZB
        LEAU    D,U
        PULS    A
        BRA     .sc
.b30:
        ; 4n
        TFR     U,D
        LEAU    D,U
        ; 8n
        TFR     U,D
        LEAU    D,U
        ; 16n
        TFR     U,D
        LEAU    D,U
        ; 32n
        TFR     U,D
        LEAU    D,U
        CLRA
        ; 30n
        PSHS    A
        TFR     U,D
        SUBD    <ZB
        TFR     D,U
        PULS    A
.sc:
        BSR     ADDSCORE
        BSR     ACH
        DB      ACH_FIRST_TURF
        LDB     TERRCNT
        STB     <ZL
        LDB     TERRCNT+1
        STB     <ZH
        LDU     <ZH
        LDB     #((100)>>8)&0xFF
        STB     <ZD
        LDB     #(100)&0xFF
        STB     <ZE
        TSTA
        ANDCC   #0xFE
        PSHS    A
        TFR     U,D
        SUBD    <ZD
        TFR     D,U
        PULS    A
        BLO     .nobig
        BSR     ACH
        DB      ACH_BIG_TURF
.nobig:
        STU     <ZH
        LDB     D_AREA,Y
        STB     <ZL
        LDU     <ZH
        STU     <ZH
        LDB     D_AREA+1,Y
        STB     <ZH
        LDU     <ZH
        ; 半分以上
        LDB     #(((FW*FH+1)/2)>>8)&0xFF
        STB     <ZD
        LDB     #((FW*FH+1)/2)&0xFF
        STB     <ZE
        TSTA
        ANDCC   #0xFE
        PSHS    A
        TFR     U,D
        SUBD    <ZD
        TFR     D,U
        PULS    A
        BLO     .nohalf
        BSR     ACH
        DB      ACH_HALF
.nohalf:
        LDA     #SFX_TERRITORY
        BSR     SFXPLAY
        BRA     .caught
.enemysound:
        LDA     #SFX_ENEMYTERR
        BSR     SFXPLAY
.caught:
        ; HUD の面積の帯と数字を描きなおす
        LDA     #1
        STA     NEEDHUD
        STA     AREADIRTY
        BSR     CATCHDOGS
        LDA     GAMEOVER
        TSTA
        BEQ     .zz18
        RTS
.zz18
        ; --- 終了の判定 ---
        LDA     BONUSMODE
        TSTA
        BEQ     .normal
        ; ボーナス面: 全員囲んだらパーフェクト
        BSR     COUNTALIVEENEMY
        TSTA
        BEQ     .zz19
        RTS
.zz19
        LDA     #1
        STA     PERFECT
        LDU     #5000
        BSR     ADDSCORE
        BRA     FINISHSTAGE
.normal:
        LDD     CLAIMED
        EXG     A,B
        TFR     D,U
        LDD     #GOALCELL
        STD     <ZD
        CLRA
        PSHS    A
        TFR     U,D
        SUBD    <ZD
        TFR     D,U
        PULS    A
        BHS     .zz20
        RTS
.zz20
        BRA     FINISHSTAGE

; ---------------------------------------------------------------------
; MARKNEIGH - 添字 DE のマスの上下左右も描き直す対象にする
;   (なわばりの縁取りは隣のマスの持ち主で変わるため)
; ---------------------------------------------------------------------
MARKNEIGH:
        LDB     <ZE
        PSHS    B
        LDB     <ZD
        PSHS    B
        BSR     IDXTOXY
        LDA     <ZB
        STA     TMPB2
        LDA     <ZC
        STA     TMPB3
        ; 上
        LDA     TMPB3
        TSTA
        BEQ     .nodown
        DECA
        STA     <ZC
        LDA     TMPB2
        STA     <ZB
        BSR     MARKDIRTY
.nodown:
        LDA     TMPB3
        INCA
        CMPA    #FH
        BHS     .noup
        STA     <ZC
        LDA     TMPB2
        STA     <ZB
        BSR     MARKDIRTY
.noup:
        LDA     TMPB2
        TSTA
        BEQ     .noleft
        DECA
        STA     <ZB
        LDA     TMPB3
        STA     <ZC
        BSR     MARKDIRTY
.noleft:
        LDA     TMPB2
        INCA
        CMPA    #FW
        BHS     .noright
        STA     <ZB
        LDA     TMPB3
        STA     <ZC
        BSR     MARKDIRTY
.noright:
        PULS    D
        STD     <ZD
        RTS

; ---------------------------------------------------------------------
; LOCKPOLES - 自分のなわばりに入った電柱をロックする
;   入力: IY = 犬
; ---------------------------------------------------------------------
LOCKPOLES:
        LDA     NPOLES
        TSTA
        BNE     .zz21
        RTS
.zz21
        CLRA
        STA     POLEI
.lp:
        LDA     POLEI
        BSR     POLEPTR
        PSHS    U
        PULS    X
        LDB     PL_X,X
        STB     <ZB
        LDB     PL_Y,X
        STB     <ZC
        LDB     #((ARR_TERR)>>8)&0xFF
        STB     <ZD
        LDB     #(ARR_TERR)&0xFF
        STB     <ZE
        BSR     CELLPTR
        LDA     ,U
        CMPA    D_TERRID,Y
        BNE     .next
        LDA     PL_LOCKED,X
        TSTA
        BEQ     .dolock
        LDA     PL_OWNER,X
        CMPA    D_TERRID,Y
        BEQ     .next
.dolock:
        LDB     #1
        STB     PL_LOCKED,X
        LDA     D_TERRID,Y
        STA     PL_OWNER,X
        LDB     PL_X,X
        STB     <ZB
        LDB     PL_Y,X
        STB     <ZC
        BSR     MARKDIRTY
        LDA     POLEI
        STA     <ZC
        BSR     REMOVEFROMOTHERS
.next:
        LDA     POLEI
        INCA
        STA     POLEI
        LDU     #NPOLES
        CMPA    ,U
        BLO     .lp
        RTS

; ---------------------------------------------------------------------
; REMOVEFROMOTHERS - 電柱 C を、IY 以外の犬の chain から外す。
;   その電柱におしっこ中の犬がいれば、おしっこも取り消す (終わったら印が
;   つく、ではおかしい)。すでに取り込まれた電柱へのおしっこ(共有)はよい
; ---------------------------------------------------------------------
REMOVEFROMOTHERS:
        LDA     <ZC
        STA     RFOPOLE
        PSHS    Y
        LDA     NDOGS
        STA     <ZB
        LDB     #0
        STB     <ZC
.lp:
        LDD     <ZB
        PSHS    D
        LDA     <ZC
        BSR     DOGADDR
        PSHS    U
        PULS    Y
        LDA     D_TERRID,Y
        LDU     #EVAL_ID
        CMPA    ,U
        BEQ     .next
        ; おしっこ中の電柱だった (chain にはまだ入っていない)
        LDA     D_PEEPOLE,Y
        LDU     #RFOPOLE
        CMPA    ,U
        BNE     .chain
        CLRA
        STA     D_PEET,Y
        STA     D_PEET+1,Y
        LDB     #0xFF
        STB     D_PEEPOLE,Y
        BRA     .lost
.chain:
        LDA     RFOPOLE
        STA     <ZC
        BSR     CHAINHAS
        TSTA
        BEQ     .next
        LDA     RFOPOLE
        STA     <ZC
        BSR     CHAINREM
.lost:
        LDA     D_FLAGS,Y
        ANDA    #DF_PLAYER
        BEQ     .next
        LDU     #S_LOST
        LDA     #C_RED
        BSR     HUDMSG
        LDA     #20
        STA     MSGTIMER
.next:
        PULS    D
        STD     <ZB
        INC     <ZC
        DEC     <ZB
        BNE     .lp
        PULS    Y
        RTS

; ---------------------------------------------------------------------
; CLEARITEMSINTERR - なわばりになったマスのアイテムを消す
; ---------------------------------------------------------------------
CLEARITEMSINTERR:
        LDX     #ITEMS
        LDB     #NITEM
        STB     <ZB
.lp:
        LDA     IT_ACTIVE,X
        TSTA
        BEQ     .next
        LDB     <ZC
        PSHS    B
        LDB     <ZB
        PSHS    B
        LDB     IT_X,X
        STB     <ZB
        LDB     IT_Y,X
        STB     <ZC
        LDB     #((ARR_TERR)>>8)&0xFF
        STB     <ZD
        LDB     #(ARR_TERR)&0xFF
        STB     <ZE
        BSR     CELLPTR
        LDA     ,U
        CMPA    #0xFF
        BEQ     .keep
        LDB     #0
        STB     IT_ACTIVE,X
.keep:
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
        RTS

; ---------------------------------------------------------------------
; CATCHDOGS - 今回取ったマスの上にいた犬を退場させる
;   入力: IY = 取った犬
; ---------------------------------------------------------------------
CATCHDOGS:
        CLRA
        STA     CDCOUNT
        LDA     NDOGS
        STA     <ZB
        LDB     #0
        STB     <ZC
.lp:
        LDD     <ZB
        PSHS    D
        LDA     <ZC
        STA     CDID
        BSR     DOGADDR
        PSHS    U
        PULS    X
        LDA     D_FLAGS,X
        ANDA    #DF_ALIVE
        BEQ     .next
        LDA     D_TERRID,X
        CMPA    D_TERRID,Y
        BEQ     .next
        ; 今回新しく取ったマスにいるか (ARR_INTRI の bit3)
        LDB     <ZC
        PSHS    B
        LDB     <ZB
        PSHS    B
        LDB     D_X,X
        STB     <ZB
        LDB     D_Y,X
        STB     <ZC
        LDB     #((ARR_INTRI)>>8)&0xFF
        STB     <ZD
        LDB     #(ARR_INTRI)&0xFF
        STB     <ZE
        BSR     CELLPTR
        PULS    D
        STD     <ZB
        LDA     ,U
        ANDA    #8
        BEQ     .next
        ; 柴犬か?
        LDA     D_FLAGS,X
        ANDA    #DF_PLAYER
        BEQ     .enemyout
        ; 囲まれた
        BSR     ACH
        DB      ACH_GOT_CAUGHT
        LDU     #S_CAUGHT
        LDA     #C_RED
        BSR     HUDMSG
        LDA     #30
        STA     MSGTIMER
        BSR     LOSELIFE
        LDA     GAMEOVER
        TSTA
        BNE     .fin
        BRA     .next
.enemyout:
        LDA     #1
        ; HUD の一覧を "OUT" に
        STA     LISTDIRTY
        LDA     D_FLAGS,X
        STA     CDFLAGS
        ; 退場
        LDB     #0
        STB     D_FLAGS,X
        LDB     D_X,X
        STB     <ZB
        LDB     D_Y,X
        STB     <ZC
        LDD     <ZB
        PSHS    D
        ; 点数 (囲んだのが柴犬のときだけ)
        LDA     D_FLAGS,Y
        ANDA    #DF_PLAYER
        BEQ     .nopts
        LDU     #500
        LDA     BONUSMODE
        TSTA
        BEQ     .chkboss
        LDU     #2000
        LDA     CDFLAGS
        ANDA    #DF_ASLEEP
        BNE     .pts
        LDU     #1000
        BRA     .pts
.chkboss:
        LDA     CDFLAGS
        ANDA    #DF_BOSS
        BEQ     .pts
        LDU     #3000
.pts:
        BSR     ADDSCORE
        BSR     ACH
        DB      ACH_CATCH_DOG
        LDA     CDFLAGS
        ANDA    #DF_BOSS
        BEQ     .nboss
        BSR     ACH
        DB      ACH_BOSS_DOWN
.nboss:
        LDU     #CDCOUNT
        INC     ,U
        LDU     #S_OUT
        LDA     #C_YELLOW
        BSR     HUDMSG
        LDA     #25
        STA     MSGTIMER
.nopts:
        LDA     BONUSMODE
        TSTA
        BEQ     .snd
        LDA     BONUSCAUGHT
        INCA
        STA     BONUSCAUGHT
.snd:
        LDA     #SFX_ENEMYOUT
        BSR     SFXPLAY
        ; 退場した犬の chain を落とす
        PSHS    Y
        LDA     CDID
        BSR     DOGADDR
        PSHS    U
        PULS    Y
        BSR     CHAINDROP
        PULS    Y
        PULS    B
        STB     <ZB
        PULS    B
        STB     <ZC
        BSR     MARKDIRTY
        BRA     .next
.next:
        PULS    D
        STD     <ZB
        INC     <ZC
        DEC     <ZB
        BNE     .lp
        LDA     CDCOUNT
        CMPA    #2
        BHS     .zz22
        RTS
.zz22
        BSR     ACH
        DB      ACH_DOUBLE_CATCH
        RTS
.fin:
        PULS    D
        STD     <ZB
        RTS

; ---------------------------------------------------------------------
; COUNTALIVEENEMY - 生きている敵の数 -> A
; ---------------------------------------------------------------------
COUNTALIVEENEMY:
        LDA     NDOGS
        STA     <ZB
        LDB     #0
        STB     <ZC
        LDB     #0
        STB     <ZE
        LDX     #DOGS
.lp:
        LDA     D_FLAGS,X
        ANDA    #DF_ALIVE
        BEQ     .next
        LDA     D_FLAGS,X
        ANDA    #DF_PLAYER
        BNE     .next
        INC     <ZE
.next:
        LDD     <ZD
        PSHS    D
        LDD     #D_SIZE
        STD     <ZD
        LDD     <ZD
        LEAX    D,X
        PULS    D
        STD     <ZD
        DEC     <ZB
        BNE     .lp
        LDA     <ZE
        RTS

; ---------------------------------------------------------------------
; ADDSCORE - スコアに HL を足す
; ---------------------------------------------------------------------
ADDSCORE:
        LDA     DEMOMODE
        TSTA
        BEQ     .zz23
        RTS
.zz23
        LDD     <ZD
        PSHS    D
        LDD     SCORE
        EXG     A,B
        STD     <ZD
        TFR     U,D
        ADDD    <ZD
        TFR     D,U
        TFR     U,D
        EXG     A,B
        STD     SCORE
        BHS     .nc
        LDA     SCORE+2
        INCA
        STA     SCORE+2
.nc:
        PULS    D
        STD     <ZD
        LDA     #1
        STA     NEEDHUD
        RTS

; ---------------------------------------------------------------------
; LOSELIFE - 柴犬が 1 機失う
; ---------------------------------------------------------------------
LOSELIFE:
        LDA     #SFX_MISS
        BSR     SFXPLAY
        LDA     DEMOMODE
        TSTA
        BNE     .resp
        LDA     BONUSMODE
        TSTA
        ; ボーナス面では減らない
        BNE     .resp
        LDU     #MISSES
        INC     ,U
        LDA     LIVES
        TSTA
        ANDCC   #0xFE
        BEQ     .over
        DECA
        STA     LIVES
        LDA     #1
        STA     NEEDHUD
        LDA     LIVES
        TSTA
        ANDCC   #0xFE
        BEQ     .over
.resp:
        PSHS    Y
        CLRA
        BSR     DOGADDR
        PSHS    U
        PULS    Y
        BSR     RESPAWN
        PSHS    CC
        LDA     #3*TICKHZ
        PULS    CC
        PSHS    CC
        STA     D_INVULN,Y
        PULS    CC
        PULS    Y
        RTS
.over:
        PSHS    CC
        LDA     #1
        PULS    CC
        PSHS    CC
        STA     GAMEOVER
        PULS    CC
        RTS

; ---------------------------------------------------------------------
; RESPAWN - 犬をなわばりの外に出し直す
;   入力: IY = 犬
; ---------------------------------------------------------------------
RESPAWN:
        LDU     #0
        STU     <ZH
        LDB     <ZL
        STB     D_PEET,Y
        STU     <ZH
        LDB     <ZH
        STB     D_PEET+1,Y
        LDB     #0xFF
        STB     D_PEEPOLE,Y
        LDB     #0xFF
        STB     D_TARGET,Y
        LDB     #0
        STB     D_STUCK,Y
        LDA     D_FLAGS,Y
        ANDA    #0xFF - DF_MOVING
        STA     D_FLAGS,Y
        ; 元の位置を描き直す
        LDB     D_X,Y
        STB     <ZB
        LDB     D_Y,Y
        STB     <ZC
        BSR     MARKDIRTY
        LDA     #3
        BSR     FINDCELL
        PSHS    CC
        LDA     FOUNDX
        PULS    CC
        PSHS    CC
        STA     D_X,Y
        PULS    CC
        PSHS    CC
        STA     D_FROMX,Y
        PULS    CC
        PSHS    CC
        LDA     FOUNDY
        PULS    CC
        PSHS    CC
        STA     D_Y,Y
        PULS    CC
        PSHS    CC
        STA     D_FROMY,Y
        PULS    CC
        RTS

; ---------------------------------------------------------------------
; CHECKTRAPPED - 柴犬が身動きできなくなったら囲まれた扱い
; ---------------------------------------------------------------------
CHECKTRAPPED:
        LDA     BONUSMODE
        TSTA
        BEQ     .zz24
        RTS
.zz24
        PSHS    Y
        CLRA
        BSR     DOGADDR
        PSHS    U
        PULS    Y
        LDA     D_FLAGS,Y
        ANDA    #DF_MOVING
        BNE     .out
        LDA     D_PEET,Y
        ORA     D_PEET+1,Y
        BNE     .out
        LDA     D_INVULN,Y
        TSTA
        BNE     .out
        LDB     #0
        STB     <ZC
.lp:
        LDA     <ZC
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
        LDB     <ZC
        PSHS    B
        LDB     <ZB
        PSHS    B
        STA     <ZC
        BSR     CANENTER
        PULS    B
        STB     <ZB
        PULS    B
        STB     <ZC
        TSTA
        ; 動けるところがある
        BNE     .out
        INC     <ZC
        LDA     <ZC
        CMPA    #4
        BLO     .lp
        ; どこにも動けない
        LDU     #S_TRAPPED
        LDA     #C_RED
        BSR     HUDMSG
        LDA     #30
        STA     MSGTIMER
        BSR     LOSELIFE
.out:
        PULS    Y
        RTS

; ---------------------------------------------------------------------
; FINISHSTAGE - ステージの終わり
; ---------------------------------------------------------------------
FINISHSTAGE:
        LDA     FINISHED
        TSTA
        BEQ     .zz25
        RTS
.zz25
        LDA     #1
        STA     FINISHED
        LDA     BONUSMODE
        TSTA
        BEQ     .normal
        LDA     #1
        STA     CLEARED
        RTS
.normal:
        ; 自分の面積が敵のどれよりも小さくなければクリア
        CLRA
        BSR     DOGADDR
        LDD     #D_AREA
        STD     <ZD
        LDD     <ZD
        LEAU    D,U
        LDB     ,U
        STB     <ZE
        LEAU    1,U
        LDB     ,U
        STB     <ZD
        ; 自分の面積
        LDD     <ZD
        EXG     A,B
        STD     TMPW0
        LDU     #0
        ; 敵の最大
        TFR     U,D
        EXG     A,B
        STD     TMPW1
        LDA     NDOGS
        STA     <ZB
        LDX     #DOGS
.lp:
        LDD     <ZB
        PSHS    D
        LDA     D_FLAGS,X
        ANDA    #DF_PLAYER
        BNE     .next
        STU     <ZH
        LDB     D_AREA,X
        STB     <ZL
        LDU     <ZH
        STU     <ZH
        LDB     D_AREA+1,X
        STB     <ZH
        LDU     <ZH
        LDD     TMPW1
        EXG     A,B
        STD     <ZD
        CLRA
        TFR     U,D
        SUBD    <ZD
        TFR     D,U
        BLO     .next
        STU     <ZH
        LDB     D_AREA,X
        STB     <ZL
        LDU     <ZH
        STU     <ZH
        LDB     D_AREA+1,X
        STB     <ZH
        LDU     <ZH
        TFR     U,D
        EXG     A,B
        STD     TMPW1
.next:
        LDD     <ZD
        PSHS    D
        LDD     #D_SIZE
        STD     <ZD
        LDD     <ZD
        LEAX    D,X
        PULS    D
        STD     <ZD
        PULS    D
        STD     <ZB
        DEC     <ZB
        BNE     .lp
        ; 自分 >= 敵の最大 かつ 自分 > 0 ならクリア
        LDD     TMPW0
        EXG     A,B
        TFR     D,U
        TFR     U,D
        STU     <ZH
        ORA     <ZL
        BNE     .zz26
        RTS
.zz26
        LDD     TMPW1
        EXG     A,B
        STD     <ZD
        CLRA
        PSHS    A
        TFR     U,D
        SUBD    <ZD
        TFR     D,U
        PULS    A
        BHS     .zz27
        RTS
.zz27
        LDA     #1
        STA     CLEARED
        RTS
