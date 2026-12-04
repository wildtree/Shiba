; z2m.py が stage.asm から作りました。直接編集しないこと。
; =====================================================================
; stage.asm - ステージの生成と 1 フレーム分の更新
; =====================================================================

; ---------------------------------------------------------------------
; STAGEINIT - 1 ステージ分の状態を作る
;   入力: STAGE, BONUSMODE, SHIBACOLOR, DEMOMODE
; ---------------------------------------------------------------------
STAGEINIT:
        ; 配列の初期化
        LDU     #ARR_TERR
        LDD     #NCELL
        STD     <ZB
        LDA     #0xFF
        BSR     MEMFILL
        LDU     #ARR_POLEAT
        LDD     #NCELL
        STD     <ZB
        LDA     #0xFF
        BSR     MEMFILL
        BSR     DIRTYRESET
        LDU     #LANEOF
        LDD     #FH
        STD     <ZB
        CLRA
        BSR     MEMFILL
        LDU     #CARS
        LDD     #NCAR*CR_SIZE
        STD     <ZB
        CLRA
        BSR     MEMFILL
        BSR     CARSINIT
        BSR     FLOODRESET
        LDU     #ITEMS
        LDD     #NITEM*IT_SIZE
        STD     <ZB
        CLRA
        BSR     MEMFILL
        LDU     #DOGS
        LDD     #NDOG*D_SIZE
        STD     <ZB
        CLRA
        BSR     MEMFILL

        LDU     #0
        TFR     U,D
        EXG     A,B
        STD     CLAIMED
        TFR     U,D
        EXG     A,B
        STD     RAINWARN
        TFR     U,D
        EXG     A,B
        STD     RAINT
        CLRA
        STA     FINISHED
        STA     CLEARED
        STA     PERFECT
        STA     BONUSCAUGHT
        STA     PAUSED
        STA     GIVEUP
        STA     SPRCOUNT
        STA     CURDOG
        STA     MSGTIMER

        ; 制限時間 (秒 + フレーム)
        LDA     #STAGETIME
        LDU     #BONUSMODE
        LDB     ,U
        STB     <ZB
        INC     <ZB
        DEC     <ZB
        BEQ     .t1
        LDA     #BONUSTIME
.t1:
        STA     SECLEFT
        LDA     #TICKHZ
        STA     SECTICK

        ; 雨の予告までの時間
        LDU     #0x7FFF
        TFR     U,D
        EXG     A,B
        STD     RAINNEXT
        LDA     BONUSMODE
        TSTA
        BNE     .norain
        LDA     STAGE
        CMPA    #RAINFROMSTAGE
        BLO     .norain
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
        LDB     #((22*TICKHZ)>>8)&0xFF
        STB     <ZD
        LDB     #(22*TICKHZ)&0xFF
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
.norain:
        ; アイテムの出る間隔
        LDU     #6*TICKHZ
        STU     <ZH
        LDB     <ZL
        STB     ITEMSPAWN
        LDB     <ZH
        STB     ITEMSPAWN+1

        BSR     GENROADS
        BSR     GENPOLES
        BSR     GENDOGS
        RTS

; ---------------------------------------------------------------------
; MEMFILL - HL から BC バイトを A で埋める
; ---------------------------------------------------------------------
MEMFILL:
        STA     ,U
        TFR     U,D
        STA     <ZD
        TFR     U,D
        STB     <ZE
        INC     <ZE
        BNE     .zz1
        INC     <ZD
.zz1
        TST     <ZC
        BNE     .zz2
        DEC     <ZB
.zz2
        DEC     <ZC
        LDA     <ZB
        ORA     <ZC
        ANDCC   #0xFE
        BNE     .zz3
        RTS
.zz3
        PSHS    CC
        JSR     ZLDIR
        PULS    CC
        RTS

; ---------------------------------------------------------------------
; GENROADS - 道路を作る
; ---------------------------------------------------------------------
GENROADS:
        LDA     BONUSMODE
        TSTA
        ; ボーナス面は道路なし
        BEQ     .zz4
        RTS
.zz4
        LDB     #1
        STB     <ZB
        LDA     STAGE
        CMPA    #4
        BLO     .one
        LDB     #2
        STB     <ZB
.one:
        LDA     <ZB
        ; 作る本数
        STA     TMPB3
        CLRA
        ; 作った本数
        STA     TMPB2
        LDB     #100
        STB     <ZB
.tries:
        LDD     <ZB
        PSHS    D
        LDA     TMPB2
        LDU     #TMPB3
        CMPA    ,U
        BHS     .done
        LDA     #FH-10
        BSR     RANDMOD
        ; 4 .. FH-7
        ADDA    #4
        STA     <ZC
        ; ほかの車線から 6 マス以上離れているか
        LDU     #LANEOF
        LDB     #FH
        STB     <ZB
        LDB     #0
        STB     <ZD
.chk:
        LDA     ,U
        TSTA
        BEQ     .chknext
        LDA     <ZD
        SUBA    <ZC
        BPL     .abs
        NEGA
.abs:
        CMPA    #6
        BLO     .bad
.chknext:
        LEAU    1,U
        INC     <ZD
        DEC     <ZB
        BNE     .chk
        ; 置く
        LDU     #LANEOF
        LDB     #0
        STB     <ZD
        LDB     <ZC
        STB     <ZE
        LDD     <ZD
        LEAU    D,U
        LDB     #1
        STB     ,U
        LEAU    1,U
        LDB     #2
        STB     ,U
        ; 速さと次の車までの時間
        LDB     #2
        STB     <ZB
        LDU     #LANESPEED
        LDB     #0
        STB     <ZD
        LDB     <ZC
        STB     <ZE
        LDD     <ZD
        LEAU    D,U
.spd:
        LDD     <ZB
        PSHS    D
        PSHS    U
        LDA     #60
        BSR     RANDMOD
        STA     <ZB
        LDA     STAGE
        ASLA
        ASLA
        ; stage*8 (元は stage*5 相当)
        ASLA
        ADDA    <ZB
        ADDA    #95
        BHS     .nocap
        LDA     #210
.nocap:
        CMPA    #210
        BLO     .ok2
        LDA     #210
.ok2:
        ; 1/16 ドット毎ティックの速さ
        LSRA
        PULS    U
        STA     ,U
        LEAU    1,U
        PULS    D
        STD     <ZB
        DEC     <ZB
        BNE     .spd
        ; 次の車まで
        LDU     #LANESPAWN
        LDB     #0
        STB     <ZD
        LDB     <ZC
        STB     <ZE
        LDD     <ZD
        LEAU    D,U
        LDB     #2
        STB     <ZB
.spw:
        LDD     <ZB
        PSHS    D
        LDA     #60
        BSR     RANDMOD
        ADDA    #30
        STA     ,U
        LEAU    1,U
        PULS    D
        STD     <ZB
        DEC     <ZB
        BNE     .spw
        LDA     TMPB2
        INCA
        STA     TMPB2
.bad:
        PULS    B
        STB     <ZB
        PULS    B
        STB     <ZC
        DEC     <ZB
        BNE     .tries
        RTS
.done:
        PULS    B
        STB     <ZB
        PULS    B
        STB     <ZC
        RTS

; ---------------------------------------------------------------------
; GENPOLES - 電柱を 5x6 のブロックごとに 1 本ずつ置く
; ---------------------------------------------------------------------
GENPOLES:
        CLRA
        STA     NPOLES
        STA     GP_BY
.byl:
        CLRA
        STA     GP_BX
.bxl:
        LDB     #60
        STB     <ZB
.tries:
        BSR     VBPOLL
        LDD     <ZB
        PSHS    D
        LDA     GP_BX
        STA     <ZB
        LDA     GP_BY
        STA     <ZC
        BSR     GENPOLE1
        PULS    B
        STB     <ZB
        PULS    B
        STB     <ZC
        TSTA
        BNE     .placed
        DEC     <ZB
        BNE     .tries
.placed:
        LDA     GP_BX
        INCA
        STA     GP_BX
        CMPA    #6
        BLO     .bxl
        LDA     GP_BY
        INCA
        STA     GP_BY
        CMPA    #5
        BLO     .byl
        RTS

; GENPOLE1 - ブロック (B=bx, C=by) に 1 本試す / 出力: A != 0 なら置けた
GENPOLE1:
        LDA     <ZB
        STA     TMPB0
        LDA     <ZC
        STA     TMPB1
        ; x = bx*5 + rand(5)
        LDA     #5
        BSR     RANDMOD
        STA     <ZE
        LDA     TMPB0
        STA     <ZB
        ASLA
        ASLA
        ; bx*5
        ADDA    <ZB
        ADDA    <ZE
        STA     <ZB
        ; 外周のブロックは端に寄せる
        LDA     TMPB0
        TSTA
        BNE     .nx0
        LDA     #2
        BSR     RANDMOD
        STA     <ZB
.nx0:
        LDA     TMPB0
        CMPA    #5
        BNE     .nx5
        LDA     #2
        BSR     RANDMOD
        STA     <ZB
        LDA     #FW-1
        SUBA    <ZB
        STA     <ZB
.nx5:
        ; y = by*5 + rand(5)
        LDA     #5
        BSR     RANDMOD
        STA     <ZE
        LDA     TMPB1
        STA     <ZC
        ASLA
        ASLA
        ; by*5
        ADDA    <ZC
        ADDA    <ZE
        STA     <ZC
        LDA     TMPB1
        TSTA
        BNE     .ny0
        LDA     #2
        BSR     RANDMOD
        STA     <ZC
.ny0:
        LDA     TMPB1
        CMPA    #4
        BNE     .ny4
        LDA     #2
        BSR     RANDMOD
        STA     <ZC
        LDA     #FH-1
        SUBA    <ZC
        STA     <ZC
.ny4:
        ; 範囲の外はだめ
        LDA     <ZB
        CMPA    #FW
        BHS     .no
        LDA     <ZC
        CMPA    #FH
        BHS     .no
        ; 道路の上はだめ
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
        ; ほかの電柱と隣り合ってはだめ
        LDA     NPOLES
        TSTA
        BEQ     .place
        STA     TMPB2
        LDX     #POLES
.near:
        LDA     PL_X,X
        SUBA    <ZB
        BPL     .a1
        NEGA
.a1:
        CMPA    #2
        BHS     .farx
        LDA     PL_Y,X
        SUBA    <ZC
        BPL     .a2
        NEGA
.a2:
        CMPA    #2
        BLO     .no
.farx:
        LDD     <ZB
        PSHS    D
        LDD     #PL_SIZE
        STD     <ZB
        LDD     <ZB
        LEAX    D,X
        PULS    D
        STD     <ZB
        LDA     TMPB2
        DECA
        PSHS    CC
        STA     TMPB2
        PULS    CC
        BNE     .near
.place:
        LDA     NPOLES
        LDB     <ZC
        PSHS    B
        LDB     <ZB
        PSHS    B
        BSR     POLEPTR
        PULS    B
        STB     <ZB
        PULS    B
        STB     <ZC
        ; PL_X
        LDB     <ZB
        STB     ,U
        LEAU    1,U
        ; PL_Y
        LDB     <ZC
        STB     ,U
        LEAU    1,U
        ; PL_OWNER
        LDB     #0xFF
        STB     ,U
        LEAU    1,U
        ; PL_LOCKED
        LDB     #0
        STB     ,U
        LDB     #((ARR_POLEAT)>>8)&0xFF
        STB     <ZD
        LDB     #(ARR_POLEAT)&0xFF
        STB     <ZE
        BSR     CELLPTR
        LDA     NPOLES
        STA     ,U
        INCA
        STA     NPOLES
        LDA     #1
        RTS
.no:
        CLRA
        RTS

; ---------------------------------------------------------------------
; GENDOGS - 柴犬と敵の犬を置く
; ---------------------------------------------------------------------
GENDOGS:
        ; --- 柴犬 ---
        CLRA
        BSR     DOGADDR
        PSHS    U
        PULS    Y
        LDA     SHIBACOLOR
        STA     D_BREED,Y
        LDA     #DF_ALIVE | DF_PLAYER
        STA     D_FLAGS,Y
        LDB     #0
        STB     D_TERRID,Y
        LDB     #4
        STB     D_STEPTIME,Y
        LDB     #0xFF
        STB     D_PEEPOLE,Y
        LDB     #0xFF
        STB     D_TARGET,Y
        LDB     #0
        STB     D_DIR,Y
        ; 真ん中あたり
        LDA     #1
        BSR     FINDCELL
        LDA     FOUNDX
        STA     D_X,Y
        STA     D_FROMX,Y
        LDA     FOUNDY
        STA     D_Y,Y
        STA     D_FROMY,Y

        ; --- 敵の数 ---
        LDA     STAGE
        TSTA
        BNE     .ns
        LDA     #1
.ns:
        CMPA    #9
        BLO     .ne
        LDA     #8
.ne:
        STA     NENEMY
        INCA
        STA     NDOGS
        ; ボスの出るステージか
        CLRA
        STA     HASBOSS
        LDA     BONUSMODE
        TSTA
        BNE     .noboss
        LDA     STAGE
        CMPA    #BOSSEVERY
        BLO     .noboss
        LDB     #BOSSEVERY
        STB     <ZC
        BSR     MOD8A
        TSTA
        BNE     .noboss
        LDA     #1
        STA     HASBOSS
.noboss:
        LDA     NENEMY
        TSTA
        BNE     .zz5
        RTS
.zz5
        STA     <ZB
        ; 犬 ID
        LDB     #1
        STB     <ZC
.dogl:
        LDD     <ZB
        PSHS    D
        LDA     <ZC
        BSR     GENONEDOG
        PULS    B
        STB     <ZB
        PULS    B
        STB     <ZC
        INC     <ZC
        DEC     <ZB
        BNE     .dogl
        RTS

; MOD8A - A mod C -> A
MOD8A:
        CMPA    <ZC
        BHS     .zz6
        RTS
.zz6
        SUBA    <ZC
        BRA     MOD8A

; GENONEDOG - 犬 ID A の敵を作る
GENONEDOG:
        STA     TMPB2
        BSR     DOGADDR
        PSHS    U
        PULS    Y
        ; 犬種を決める
        LDA     TMPB2
        ; B = id (1..8)
        STA     <ZB
        LDA     #DF_ALIVE
        STA     D_FLAGS,Y
        ; ボスは最後の 1 匹
        LDA     HASBOSS
        TSTA
        BEQ     .normal
        LDA     NENEMY
        CMPA    <ZB
        BNE     .normal
        LDA     #BOSSBREED
        STA     D_BREED,Y
        LDA     D_FLAGS,Y
        ORA     #DF_BOSS
        STA     D_FLAGS,Y
        BRA     .breeddone
.normal:
        LDA     <ZB
        DECA
        LDB     #ENEMYBREEDS
        STB     <ZC
        BSR     MOD8A
        ADDA    #SHIBACOUNT
        STA     D_BREED,Y
.breeddone:
        LDA     TMPB2
        STA     D_TERRID,Y
        LDB     #0xFF
        STB     D_PEEPOLE,Y
        LDB     #0xFF
        STB     D_TARGET,Y
        LDB     #0
        STB     D_DIR,Y
        ; 1 歩の時間 = 基本 * 性格の倍率 / 16
        LDA     STAGE
        DECA
        LSRA
        STA     <ZB
        LDA     #9
        SUBA    <ZB
        CMPA    #5
        BHS     .base
        LDA     #5
.base:
        ; B = 基本フレーム
        STA     <ZB
        LDA     D_BREED,Y
        BSR     TEMPERPTR
        ; T_SPEED
        LDA     ,U
        STA     <ZC
        ; HL = base * speed
        BSR     MULS88
        ; /16
        LDB     #4
        STB     <ZB
.sh:
        STU     <ZH
        LSR     <ZH
        LDU     <ZH
        STU     <ZH
        ROR     <ZL
        LDU     <ZH
        DEC     <ZB
        BNE     .sh
        TFR     U,D
        TFR     B,A
        CMPA    #4
        BHS     .spdok
        LDA     #4
.spdok:
        STA     D_STEPTIME,Y
        ; ボーナス面では一定
        LDA     BONUSMODE
        TSTA
        BEQ     .nb
        LDB     #6
        STB     D_STEPTIME,Y
        LDA     D_FLAGS,Y
        ORA     #DF_ASLEEP
        STA     D_FLAGS,Y
.nb:
        ; スタミナ
        LDA     D_BREED,Y
        BSR     TEMPERPTR
        LDD     #T_STAMINA
        STD     <ZD
        LDD     <ZD
        LEAU    D,U
        LDA     ,U
        STA     D_STEPS,Y
        ; 考えるまでの時間
        LDA     #30
        BSR     RANDMOD
        ADDA    #15
        STA     D_THINK,Y
        ; 置き場所
        LDA     #2
        BSR     FINDCELL
        LDA     FOUNDX
        STA     D_X,Y
        STA     D_FROMX,Y
        LDA     FOUNDY
        STA     D_Y,Y
        STA     D_FROMY,Y
        RTS

; ---------------------------------------------------------------------
; FINDCELL - 条件に合う空きマスを探す
;   入力: A = モード
;         0 = 空いているだけ
;         1 = 画面の真ん中あたり (±4)
;         2 = ほかの犬から離れている
;         3 = 復活用 (隣に空きがある)
;         4 = アイテム用 (犬から 3 マス以上、アイテムが重ならない)
;   出力: FOUNDX, FOUNDY
; ---------------------------------------------------------------------
FINDCELL:
        ; 中で FINDCHECK などが IX/IY を使うので、呼び出し側のために残す
        PSHS    X
        PSHS    Y
        BSR     FINDCELL0
        PULS    Y
        PULS    X
        RTS

FINDCELL0:
        STA     FINDMODE
        LDU     #600
.lp:
        BSR     VBPOLL
        ; 残り試行回数
        PSHS    U
        LDA     #FW
        BSR     RANDMOD
        STA     <ZB
        LDA     #FH
        BSR     RANDMOD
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
        BEQ     .next
        ; 試行回数が残り少なくなったら追加条件は見ない
        PULS    U
        PSHS    U
        TFR     U,D
        TSTA
        ANDCC   #0xFE
        BEQ     .accept
        BSR     FINDCHECK
        TSTA
        ANDCC   #0xFE
        BNE     .accept
.next:
        PULS    U
        LEAU    -1,U
        TFR     U,D
        STU     <ZH
        ORA     <ZL
        BNE     .lp
        BRA     .scan
.accept:
        PULS    U
        PSHS    CC
        LDA     <ZB
        PULS    CC
        PSHS    CC
        STA     FOUNDX
        PULS    CC
        PSHS    CC
        LDA     <ZC
        PULS    CC
        PSHS    CC
        STA     FOUNDY
        PULS    CC
        RTS
.scan:
        ; 見つからなければ順番に探す
        LDB     #0
        STB     <ZC
.sy:
        LDB     #0
        STB     <ZB
.sx:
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
        ANDCC   #0xFE
        BNE     .take
        INC     <ZB
        LDA     <ZB
        CMPA    #FW
        BLO     .sx
        INC     <ZC
        LDA     <ZC
        CMPA    #FH
        BLO     .sy
        PSHS    CC
        LDB     #0
        STB     <ZB
        PULS    CC
        PSHS    CC
        LDB     #0
        STB     <ZC
        PULS    CC
.take:
        PSHS    CC
        LDA     <ZB
        PULS    CC
        PSHS    CC
        STA     FOUNDX
        PULS    CC
        PSHS    CC
        LDA     <ZC
        PULS    CC
        PSHS    CC
        STA     FOUNDY
        PULS    CC
        RTS

; FINDCHECK - モードごとの追加条件 / 出力: A != 0 なら合格
FINDCHECK:
        LDA     FINDMODE
        TSTA
        BNE     .m1
        LDA     #1
        RTS
.m1:
        DECA
        BNE     .m2
        ; 真ん中あたり
        LDA     <ZB
        SUBA    #FW/2
        BPL     .p1
        NEGA
.p1:
        BHS     .no
        LDA     <ZC
        SUBA    #FH/2
        BPL     .p2
        NEGA
.p2:
        BHS     .no
        LDA     #1
        RTS
.m2:
        DECA
        BNE     .m3
        ; ほかの犬から離れている
        LDA     NDOGS
        TSTA
        BEQ     .yes
        STA     <ZD
        LDX     #DOGS
        ; 犬 ID
        LDB     #0
        STB     <ZE
.dlp:
        LDA     D_FLAGS,X
        ANDA    #DF_ALIVE
        BEQ     .dnext
        LDB     <ZE
        PSHS    B
        LDB     <ZD
        PSHS    B
        LDB     <ZC
        PSHS    B
        LDB     <ZB
        PSHS    B
        LDB     D_X,X
        STB     <ZD
        LDB     D_Y,X
        STB     <ZE
        BSR     MANHATTAN
        PULS    D
        STD     <ZB
        PULS    D
        STD     <ZD
        STU     <ZH
        LDB     #4
        STB     <ZH
        LDU     <ZH
        LDA     D_FLAGS,X
        ANDA    #DF_PLAYER
        BEQ     .lim
        STU     <ZH
        LDB     #9
        STB     <ZH
        LDU     <ZH
.lim:
        STU     <ZH
        CMPA    <ZH
        BLO     .no
.dnext:
        LDD     <ZD
        PSHS    D
        LDD     #D_SIZE
        STD     <ZD
        LDD     <ZD
        LEAX    D,X
        PULS    D
        STD     <ZD
        INC     <ZE
        DEC     <ZD
        BNE     .dlp
        BRA     .yes
.m3:
        DECA
        BNE     .m4
        ; 復活用: 隣に空きがあるか
        LDB     #0
        STB     <ZD
.nlp:
        LDD     <ZD
        PSHS    D
        LDD     <ZB
        PSHS    D
        LDA     <ZD
        STA     <ZE
        LDB     #0
        STB     <ZD
        LDU     #DIRDX
        LDD     <ZD
        LEAU    D,U
        LDA     ,U
        ADDA    <ZB
        STA     <ZB
        LDU     #DIRDY
        LDD     <ZD
        LEAU    D,U
        LDA     ,U
        ADDA    <ZC
        STA     <ZC
        BSR     CELLFREE
        PULS    B
        STB     <ZB
        PULS    B
        STB     <ZC
        PULS    B
        STB     <ZD
        PULS    B
        STB     <ZE
        TSTA
        BNE     .yes
        INC     <ZD
        LDA     <ZD
        CMPA    #4
        BLO     .nlp
        BRA     .no
.m4:
        ; アイテム用
        LDA     NDOGS
        STA     <ZD
        LDX     #DOGS
.ilp:
        LDA     D_FLAGS,X
        ANDA    #DF_ALIVE
        BEQ     .inext
        LDB     <ZE
        PSHS    B
        LDB     <ZD
        PSHS    B
        LDB     <ZC
        PSHS    B
        LDB     <ZB
        PSHS    B
        LDB     D_X,X
        STB     <ZD
        LDB     D_Y,X
        STB     <ZE
        BSR     MANHATTAN
        PULS    B
        STB     <ZB
        PULS    B
        STB     <ZC
        PULS    B
        STB     <ZD
        PULS    B
        STB     <ZE
        CMPA    #3
        BLO     .no
.inext:
        LDD     <ZD
        PSHS    D
        LDD     #D_SIZE
        STD     <ZD
        LDD     <ZD
        LEAX    D,X
        PULS    D
        STD     <ZD
        DEC     <ZD
        BNE     .ilp
        ; アイテムが重ならないか
        LDX     #ITEMS
        LDB     #NITEM
        STB     <ZD
.jlp:
        LDA     IT_ACTIVE,X
        TSTA
        BEQ     .jnext
        LDA     IT_X,X
        CMPA    <ZB
        BNE     .jnext
        LDA     IT_Y,X
        CMPA    <ZC
        BEQ     .no
.jnext:
        LDD     <ZD
        PSHS    D
        LDD     #IT_SIZE
        STD     <ZD
        LDD     <ZD
        LEAX    D,X
        PULS    D
        STD     <ZD
        DEC     <ZD
        BNE     .jlp
.yes:
        LDA     #1
        RTS
.no:
        CLRA
        RTS

; ---------------------------------------------------------------------
; TICKTIME - 残り時間を 1 フレーム分進める
;   出力: A != 0 なら時間切れ
; ---------------------------------------------------------------------
TICKTIME:
        LDA     SECTICK
        DECA
        STA     SECTICK
        TSTA
        BEQ     .sec
        CLRA
        RTS
.sec:
        LDA     #TICKHZ
        STA     SECTICK
        LDA     #1
        STA     NEEDHUD
        LDA     SECLEFT
        TSTA
        BEQ     .over
        DECA
        STA     SECLEFT
        TSTA
        BEQ     .over
        CLRA
        RTS
.over:
        LDA     #1
        RTS
