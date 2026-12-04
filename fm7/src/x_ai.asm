; z2m.py が ai.asm から作りました。直接編集しないこと。
; =====================================================================
; ai.asm - 敵の犬の動き
; =====================================================================
; 4MHz の Z80 で 1 ティック (1/30 秒) に収めるため、元の版から次のように
; 作り変えてある。見た目の動きはほぼ同じになる。
;   ・幅優先探索は path.asm で、帰線を待つあいだに少しずつ進める。
;     目標を選ぶときに 1 回だけ探して道順を覚え、ふさがったら探しなおす。
;   ・3 本目の電柱は、外接箱の大きさで面積を見積もって候補を選び、
;     いちばん良いものだけ本物の三角形判定で確かめる。
;   ・評価式の掛け算はほとんど 8bit の足し引きに置き換えた。
; =====================================================================

; ---------------------------------------------------------------------
; AICTL - 敵 1 匹の思考
;   入力: IY = 犬, CURDOG = 犬 ID
; ---------------------------------------------------------------------
AICTL:
        ; 道さがしの結果が届いていれば受け取る
        BSR     AITAKE
        BLO     .taken
        LDA     D_THINK,Y
        TSTA
        BEQ     .maythink
        DECA
        STA     D_THINK,Y
        ; もうすぐ考える番で目標がないなら、いまのうちに道さがしを頼んでおく
        CMPA    #6
        BLO     .zz1
        RTS
.zz1
        LDA     D_TARGET,Y
        CMPA    #0xFF
        BEQ     .zz2
        RTS
.zz2
        ; DF_WANTPATH
        LDB     D_FLAGS,Y
        ORB     #(1<<(7))
        STB     D_FLAGS,Y
        RTS
.taken:
        LDA     D_THINK,Y
        TSTA
        ; まだ考える番ではない (道順は覚えておく)
        BEQ     .zz3
        RTS
.zz3
        BRA     .havetarget
.maythink:
        LDB     D_FLAGS,Y
        BITB    #(1<<(7))
        ; 道さがしの順番待ち (その場で待つ)
        BEQ     .zz4
        RTS
.zz4
        LDA     D_TARGET,Y
        CMPA    #0xFF
        BEQ     .ask
        BSR     CHAINHAS
        TSTA
        BEQ     .havetarget
        LDB     #0xFF
        STB     D_TARGET,Y
.ask:
        LDB     D_FLAGS,Y
        ORB     #(1<<(7))
        STB     D_FLAGS,Y
        RTS
.havetarget:
        LDA     D_TARGET,Y
        STA     TMPB0
        BSR     POLEPTR
        LDA     ,U
        STA     AI_PX
        LEAU    1,U
        LDA     ,U
        STA     AI_PY
        ; 電柱の隣にいるか
        LDB     D_X,Y
        STB     <ZB
        LDB     D_Y,Y
        STB     <ZC
        LDA     AI_PX
        STA     <ZD
        LDA     AI_PY
        STA     <ZE
        BSR     MANHATTAN
        CMPA    #1
        BNE     AIWALK

        ; --- 電柱の隣: 向きを合わせておしっこ ---
        LDB     #0
        STB     <ZC
.dirlp:
        LDA     <ZC
        LDB     <ZC
        PSHS    B
        LDB     <ZB
        PSHS    B
        ; B,C = 行き先
        BSR     DIRCELL
        LDA     AI_PX
        CMPA    <ZB
        BNE     .dirnext
        LDA     AI_PY
        CMPA    <ZC
        BNE     .dirnext
        PULS    D
        STD     <ZB
        LDA     <ZC
        STA     D_DIR,Y
        BRA     .dirdone
.dirnext:
        PULS    D
        STD     <ZB
        INC     <ZC
        LDA     <ZC
        CMPA    #4
        BLO     .dirlp
.dirdone:
        ; 3 本目なら、まだ三角形が作れるか確かめる
        LDA     D_CHAINN,Y
        CMPA    #2
        BLO     .pee
        BSR     SETTRI_FROMCHAIN
        ; 概算でなく正確に (本番と同じ結果になるように)
        LDA     #2
        STA     EVAL_COLLECT
        LDA     D_TERRID,Y
        STA     EVAL_ID
        LDA     D_FLAGS,Y
        ANDA    #DF_BOSS
        STA     EVAL_STEAL
        BSR     EVALUATE
        LDD     EV_N
        EXG     A,B
        TFR     D,U
        TFR     U,D
        STU     <ZH
        ORA     <ZL
        BNE     .pee
        LDB     #0xFF
        STB     D_TARGET,Y
        LDA     #6
        STA     D_THINK,Y
        RTS
.pee:
        LDA     TMPB0
        BSR     STARTPEE
        LDB     #0xFF
        STB     D_TARGET,Y
        ; 次に考えるまでの間
        LDA     STAGE
        CMPA    #6
        LDA     #18
        BLO     .dth
        LDA     #6
.dth:
        BSR     RANDMOD
        ADDA    #5
        STA     <ZB
        LDA     D_BREED,Y
        BSR     TEMPERPTR
        LDB     #((T_DITHER)>>8)&0xFF
        STB     <ZD
        LDB     #(T_DITHER)&0xFF
        STB     <ZE
        PSHS    A
        LDD     <ZD
        LEAU    D,U
        PULS    A
        LDB     ,U
        STB     <ZC
        BSR     MULU88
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
        TSTA
        BNE     .st
        LDA     #1
.st:
        STA     D_THINK,Y
        RTS

; ---------------------------------------------------------------------
; AITAKE - 道さがしの結果が自分のものなら受け取り、目標と道順を決める
;   出力: CY = 目標と道順ができた
; ---------------------------------------------------------------------
AITAKE:
        LDA     FL_STATE
        CMPA    #3
        BNE     .no
        LDA     FL_DOG
        LDU     #CURDOG
        CMPA    ,U
        BNE     .no
        ; 同じティックに何匹も考えると 1 フレームに収まらなくなるので、
        ; 1 ティックあたり AIBUDGET 匹まで。結果は次のティックまで取っておかれる。
        LDA     AITHINKS
        CMPA    #AIBUDGET
        BHS     .no
        INCA
        STA     AITHINKS
        ; 探しはじめた場所から動いていなければ使える
        LDA     FL_OX
        CMPA    D_X,Y
        BNE     .stale
        LDA     FL_OY
        CMPA    D_Y,Y
        BNE     .stale
        LDB     D_FLAGS,Y
        ANDB    #~(1<<(7))&0xFF
        STB     D_FLAGS,Y
        LDA     D_TARGET,Y
        CMPA    #0xFF
        BEQ     .choose
        BSR     CHAINHAS
        TSTA
        BNE     .choose0
        ; いまの目標へ行く道を作りなおす
        LDA     D_TARGET,Y
        BSR     POLETRAVEL
        CMPA    #0xFF
        BNE     .route
.choose0:
        LDB     #0xFF
        STB     D_TARGET,Y
.choose:
        BSR     CHOOSETARGET
        LDA     D_TARGET,Y
        CMPA    #0xFF
        BEQ     .none
        BSR     POLETRAVEL
        CMPA    #0xFF
        BEQ     .none
.route:
        BSR     BUILDROUTE
        CLRA
        ; 結果を手放す (次の犬の番)
        STA     FL_STATE
        ORCC    #0x01
        RTS
.none:
        ; 行ける電柱がない: ほかの犬のなわばりに閉じ込められている。
        ; 元の版と同じく、閉じ込められた範囲の中を歩き回るだけ。
        CLRA
        STA     FL_STATE
        LDB     #0xFF
        STB     D_TARGET,Y
        BSR     WANDER
        LDB     #8
        STB     D_THINK,Y
        TSTA
        ANDCC   #0xFE
        RTS
.stale:
        CLRA
        ; 動いてしまった: 捨てて頼みなおす
        STA     FL_STATE
        RTS
.no:
        TSTA
        ANDCC   #0xFE
        RTS

; ---------------------------------------------------------------------
; AIWALK - 目標へ 1 歩進む
; ---------------------------------------------------------------------
AIWALK:
        ; 覚えている道の次の一歩
        BSR     ROUTEPTR
        LDA     1,X
        CMPA    0,X
        ; 使い切った (遠くて途中までしか覚えていない)
        BHS     .replan
        ADDA    #2
        STA     <ZE
        LDB     #0
        STB     <ZD
        LDD     <ZD
        LEAX    D,X
        LDA     0,X
        STA     AI_DIR
        BSR     DIRCELL
        BSR     CANENTER
        TSTA
        BNE     .gotdir
.replan:
        ; 道がふさがった: 探しなおす
        LDB     D_FLAGS,Y
        ORB     #(1<<(7))
        STB     D_FLAGS,Y
        RTS
.gotdir:
        LDA     AI_DIR
        ; --- 道路を渡るときの用心 ---
        STA     <ZE
        LDB     #0
        STB     <ZD
        LDU     #DIRDY
        LDD     <ZD
        LEAU    D,U
        LDA     ,U
        ADDA    D_Y,Y
        CMPA    #FH
        BHS     .nocheck
        STA     <ZC
        LDU     #LANEOF
        LDB     #0
        STB     <ZD
        LDB     <ZC
        STB     <ZE
        LDD     <ZD
        LEAU    D,U
        LDA     ,U
        TSTA
        BEQ     .nocheck
        ; いま自分が道路の上なら急いで抜ける
        LDU     #LANEOF
        LDB     #0
        STB     <ZD
        LDB     D_Y,Y
        STB     <ZE
        LDD     <ZD
        LEAU    D,U
        LDA     ,U
        TSTA
        BNE     .nocheck
        LDA     D_BREED,Y
        BSR     TEMPERPTR
        LDD     #T_CAUTION
        STD     <ZD
        LDD     <ZD
        LEAU    D,U
        LDA     ,U
        TSTA
        BEQ     .nocheck
        STA     AI_CAUT
        ; 見る時間 = 1 歩の時間 * 2 * caution/16
        LDA     D_STEPTIME,Y
        ASLA
        STA     <ZB
        LDA     AI_CAUT
        STA     <ZC
        BSR     MULU88
        LDB     #4
        STB     <ZB
.sh2:
        STU     <ZH
        LSR     <ZH
        LDU     <ZH
        STU     <ZH
        ROR     <ZL
        LDU     <ZH
        DEC     <ZB
        BNE     .sh2
        TFR     U,D
        TFR     B,A
        TSTA
        BNE     .t2
        LDA     #1
.t2:
        STA     AI_LOOK
        LDA     AI_DIR
        BSR     DIRCELL
        LDA     AI_LOOK
        BSR     CARDANGER
        TSTA
        BEQ     .nocheck
        LDA     AI_DIR
        STA     D_DIR,Y
        LDA     #3
        STA     D_THINK,Y
        RTS
.nocheck:
        LDA     AI_DIR
        BSR     TRYMOVE
        TSTA
        BNE     .moved
        ; 入れなかった: 探しなおす
        LDB     D_FLAGS,Y
        ORB     #(1<<(7))
        STB     D_FLAGS,Y
        RTS
.moved:
        BSR     ROUTEPTR
        INC     1,X
        ; --- スタミナ ---
        LDA     D_BREED,Y
        BSR     TEMPERPTR
        LDD     #T_STAMINA
        STD     <ZD
        LDD     <ZD
        LEAU    D,U
        LDA     ,U
        TSTA
        BNE     .zz5
        RTS
.zz5
        STA     AI_STAM
        LDA     D_STEPS,Y
        TSTA
        BEQ     .rest
        DECA
        PSHS    CC
        STA     D_STEPS,Y
        PULS    CC
        BEQ     .zz6
        RTS
.zz6
.rest:
        LDU     #LANEOF
        LDB     #0
        STB     <ZD
        LDB     D_Y,Y
        STB     <ZE
        LDD     <ZD
        LEAU    D,U
        LDA     ,U
        TSTA
        BEQ     .dorest
        LDA     #1
        STA     D_STEPS,Y
        RTS
.dorest:
        LDA     AI_STAM
        BSR     RANDMOD
        STA     <ZB
        LDA     AI_STAM
        LSRA
        ADDA    <ZB
        STA     D_STEPS,Y
        LDA     D_BREED,Y
        BSR     TEMPERPTR
        LDD     #T_REST
        STD     <ZD
        LDD     <ZD
        LEAU    D,U
        LDA     ,U
        TSTA
        BNE     .zz7
        RTS
.zz7
        ; 30Hz なので半分
        LSRA
        STA     AI_REST
        LSRA
        BSR     RANDMOD
        STA     <ZB
        LDA     AI_REST
        ADDA    <ZB
        STA     D_THINK,Y
        ; 休むときのせりふ
        LDA     D_BREED,Y
        ASLA
        STA     <ZE
        LDB     #0
        STB     <ZD
        LDU     #RESTTBL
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
        LDA     ,U
        TSTA
        BNE     .zz8
        RTS
.zz8
        LDA     #C_WHITE
        BSR     HUDMSG
        LDA     #20
        STA     MSGTIMER
        RTS

; ---------------------------------------------------------------------
; DIRCELL - 方向 A の隣のマス -> B, C
;   入力: IY = 犬, A = 方向
; ---------------------------------------------------------------------
DIRCELL:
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
        RTS

; ---------------------------------------------------------------------
; OPPD - 方向 A の逆向き
; ---------------------------------------------------------------------
OPPD:
        LDB     <ZE
        PSHS    B
        LDB     <ZD
        PSHS    B
        STA     <ZE
        LDB     #0
        STB     <ZD
        LDU     #OPPDIR
        LDD     <ZD
        LEAU    D,U
        LDA     ,U
        PULS    D
        STD     <ZD
        RTS

OPPDIR:
        DB      3, 2, 1, 0

; ---------------------------------------------------------------------
; WANDER - でたらめに 1 歩 (道路には不用意に入らない)
; ---------------------------------------------------------------------
WANDER:
        LDA     #4
        BSR     RANDMOD
        STA     AI_DIR
        STA     <ZE
        LDB     #0
        STB     <ZD
        LDU     #DIRDY
        LDD     <ZD
        LEAU    D,U
        LDA     ,U
        ADDA    D_Y,Y
        CMPA    #FH
        BLO     .zz9
        RTS
.zz9
        STA     <ZC
        LDU     #LANEOF
        LDB     #0
        STB     <ZD
        LDB     <ZC
        STB     <ZE
        LDD     <ZD
        LEAU    D,U
        LDA     ,U
        TSTA
        BEQ     .ok
        LDU     #LANEOF
        LDB     #0
        STB     <ZD
        LDB     D_Y,Y
        STB     <ZE
        LDD     <ZD
        LEAU    D,U
        LDA     ,U
        TSTA
        BNE     .zz10
        RTS
.zz10
.ok:
        LDA     AI_DIR
        BRA     TRYMOVE

; ---------------------------------------------------------------------
; SCOREADD - AI_SCORE に符号付き 8bit の A を足す
; ---------------------------------------------------------------------
SCOREADD:
        PSHS    U
        LDB     <ZE
        PSHS    B
        LDB     <ZD
        PSHS    B
        STA     <ZE
        ASLA
        PSHS    A
        SBCA    ,S+
        STA     <ZD
        LDD     AI_SCORE
        EXG     A,B
        TFR     D,U
        LDD     <ZD
        LEAU    D,U
        TFR     U,D
        EXG     A,B
        STD     AI_SCORE
        PULS    D
        STD     <ZD
        PULS    U
        RTS

; ---------------------------------------------------------------------
; CHOOSETARGET - 次に向かう電柱を選ぶ
; ---------------------------------------------------------------------
CHOOSETARGET:
        LDA     D_BREED,Y
        BSR     TEMPERPTR
        LDD     #AITMP
        STD     <ZD
        LDD     #T_SIZE
        STD     <ZB
        JSR     ZLDIR
        ; 柴犬の位置を覚えておく
        PSHS    Y
        CLRA
        BSR     DOGADDR
        LDD     #D_X
        STD     <ZD
        LDD     <ZD
        LEAU    D,U
        LDA     ,U
        STA     AI_PLX
        LEAU    1,U
        LDA     ,U
        STA     AI_PLY
        PULS    Y
        LDA     #2
        STA     AI_ATTEMPT
CT_ATTEMPT:
        CLRA
        ; 選ばない電柱の一覧を空に
        STA     AI_EXN
CT_RETRY:
        ; いちばん低い値。0x8000 にすると引き算があふれて符号判定が狂うので
        ; 少し余裕をもたせてある
        LDU     #0xC000
        TFR     U,D
        EXG     A,B
        STD     BESTSCORE
        LDA     #0xFF
        STA     BESTIDX
        CLRA
        STA     POLEI
CT_LOOP:
        LDA     POLEI
        LDU     #NPOLES
        CMPA    ,U
        BHS     CT_ENDLOOP
        LDA     POLEI
        BSR     CHAINHAS
        TSTA
        BNE     CT_NEXT
        ; 選ばない電柱 (三角形が作れなかった候補 / 捨てたばかりの印)
        LDA     AI_EXN
        TSTA
        BEQ     .noex
        STA     <ZB
        LDU     #AI_EX
        LDA     POLEI
.exl:
        CMPA    ,U
        BEQ     CT_NEXT
        LEAU    1,U
        DEC     <ZB
        BNE     .exl
.noex:
        LDA     POLEI
        BSR     POLEPTR
        PSHS    U
        PULS    X
        LDA     PL_X,X
        STA     AI_PX
        LDA     PL_Y,X
        STA     AI_PY
        ; 歩数は道さがしの結果から。行けない電柱は選ばない
        LDA     POLEI
        BSR     POLETRAVEL
        CMPA    #0xFF
        BEQ     CT_NEXT
        CMPA    #100
        BLO     .tv
        LDA     #100
.tv:
        STA     AI_TRAVEL
        LDU     #100
        TFR     U,D
        EXG     A,B
        STD     AI_SCORE
        LDA     AI_TRAVEL
        NEGA
        BSR     SCOREADD
        ; 気まぐれ
        LDA     AITMP+T_NOISE
        LSRA
        LSRA
        TSTA
        BEQ     .nonoise
        BSR     RANDMOD
        BSR     SCOREADD
.nonoise:
        LDA     D_CHAINN,Y
        TSTA
        BEQ     CT_FIRST
        CMPA    #1
        BEQ     CT_SECOND
        BRA     CT_THIRD

CT_BACK:
        LDD     AI_SCORE
        EXG     A,B
        TFR     D,U
        LDD     BESTSCORE
        EXG     A,B
        STD     <ZD
        PSHS    U
        CLRA
        PSHS    A
        TFR     U,D
        SUBD    <ZD
        TFR     D,U
        PULS    A
        PULS    U
        BMI     CT_NEXT
        BEQ     CT_NEXT
        TFR     U,D
        EXG     A,B
        STD     BESTSCORE
        LDA     POLEI
        STA     BESTIDX
CT_NEXT:
        ; FM-7: 候補を 1 本見るごとに帰線を数える (翻訳したコードは遅く、
        ; 犬が多いと選ぶのに数フレームかかって曲が伸びるため)
        BSR     VBPOLL
        LDA     POLEI
        INCA
        STA     POLEI
        BRA     CT_LOOP

CT_ENDLOOP:
        LDA     BESTIDX
        CMPA    #0xFF
        BEQ     CT_FAILED
        LDA     D_CHAINN,Y
        CMPA    #2
        BLO     CT_ACCEPT
        ; 3 本目は本物の判定で確かめる
        LDA     BESTIDX
        STA     TMPB0
        BSR     SETTRI_FROMCHAIN
        ; 概算でなく正確に (本番で取り消されないように)
        LDA     #2
        STA     EVAL_COLLECT
        LDA     D_TERRID,Y
        STA     EVAL_ID
        LDA     D_FLAGS,Y
        ANDA    #DF_BOSS
        STA     EVAL_STEAL
        BSR     EVALUATE
        LDD     EV_N
        EXG     A,B
        TFR     D,U
        TFR     U,D
        STU     <ZH
        ORA     <ZL
        BEQ     CT_NEXTBEST
CT_ACCEPT:
        LDA     BESTIDX
        STA     D_TARGET,Y
        LDB     #0
        STB     D_STUCK,Y
        RTS
CT_FAILED:
        LDA     D_CHAINN,Y
        CMPA    #2
        BLO     CT_GIVEUP
        ; 組み直す: いちばん古い印を捨てる。捨てた電柱はすぐに 2 本目として
        ; 選びなおさない (同じ 2 本の電柱を行ったり来たりしないように)
        LDA     D_CHAIN,Y
        STA     AI_EX
        LDA     #1
        STA     AI_EXN
        LDA     D_CHAIN+1,Y
        STA     D_CHAIN,Y
        LDA     D_CHAIN+2,Y
        STA     D_CHAIN+1,Y
        LDA     D_CHAINN,Y
        DECA
        STA     D_CHAINN,Y
        LDA     AI_ATTEMPT
        DECA
        PSHS    CC
        STA     AI_ATTEMPT
        PULS    CC
        BNE     CT_RETRY
CT_GIVEUP:
        LDB     #0xFF
        STB     D_TARGET,Y
        RTS
CT_NEXTBEST:
        ; 3 本目の候補で三角形が作れなかった: その電柱を外して、次によい
        ; 候補を選びなおす (元の版は全部の候補を正確に判定している)。
        ; 判定は重いので 3 つまで。全部だめなら組み直す。
        LDA     AI_EXN
        CMPA    #AI_EXMAX-1
        BHS     CT_FAILED
        STA     <ZE
        LDB     #0
        STB     <ZD
        LDU     #AI_EX
        LDD     <ZD
        LEAU    D,U
        LDA     BESTIDX
        STA     ,U
        LDA     <ZE
        INCA
        STA     AI_EXN
        BRA     CT_RETRY

; --- 1 本目: 近くて、ほかの犬の印があればうれしい -------------------
CT_FIRST:
        LDA     PL_LOCKED,X
        TSTA
        BNE     .locked
        LDA     PL_OWNER,X
        CMPA    #0xFF
        BEQ     .aggro
        CMPA    D_TERRID,Y
        BEQ     .aggro
        LDA     AITMP+T_STEAL
        LSRA
        BSR     SCOREADD
        BRA     .aggro
.locked:
        LDA     PL_OWNER,X
        CMPA    D_TERRID,Y
        BEQ     .aggro
        LDA     #-20
        BSR     SCOREADD
.aggro:
        ; 攻撃的な犬は柴犬の近くから始める
        LDA     AITMP+T_AGGRO
        CMPA    #17
        BLO     CT_BACK
        LDA     AI_PX
        STA     <ZB
        LDA     AI_PY
        STA     <ZC
        LDA     AI_PLX
        STA     <ZD
        LDA     AI_PLY
        STA     <ZE
        BSR     MANHATTAN
        LSRA
        NEGA
        BSR     SCOREADD
        BRA     CT_BACK

; --- 2 本目: 1 本目から好みの距離だけ離れたところ -------------------
CT_SECOND:
        CLRA
        BSR     CHAINGET
        BSR     POLEPTR
        LDA     ,U
        STA     <ZB
        LEAU    1,U
        LDA     ,U
        STA     <ZC
        LDA     AI_PX
        STA     <ZD
        LDA     AI_PY
        STA     <ZE
        BSR     MANHATTAN
        STA     AI_TMP1
        ; 好みの距離 = min(15, reach + stage/3)
        LDA     STAGE
        LDB     #3
        STB     <ZC
        BSR     DIV8A
        STA     <ZC
        LDA     AITMP+T_REACH
        ADDA    <ZC
        CMPA    #16
        BLO     .id
        LDA     #15
.id:
        STA     <ZC
        LDA     AI_TMP1
        SUBA    <ZC
        BPL     .p
        NEGA
.p:
        STA     <ZB
        ASLA
        ; |dd-ideal| * 3
        ADDA    <ZB
        NEGA
        BSR     SCOREADD
        BRA     CT_BACK

; --- 3 本目: 外接箱が大きく、犬を囲めるところ -----------------------
CT_THIRD:
        ; 3 点の外接箱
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
        LDA     AI_PX
        STA     TRI_CX
        LDA     AI_PY
        STA     TRI_CY
        BSR     TRIBOX
        LDA     EV_X1
        LDU     #EV_X0
        SUBA    ,U
        STA     AI_BW
        LDA     EV_Y1
        LDU     #EV_Y0
        SUBA    ,U
        STA     AI_BH
        ; つぶれた三角形は選ばない
        LDA     AI_BW
        CMPA    #2
        BLO     .bad
        LDA     AI_BH
        CMPA    #2
        BLO     .bad
        ; (幅 + 高さ) * sizew / 16
        LDA     AI_BW
        LDU     #AI_BH
        ADDA    ,U
        STA     <ZB
        LDA     AITMP+T_SIZEW
        STA     <ZC
        BSR     MULU88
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
        BSR     SCOREADD
        ; 柴犬が外接箱の中なら狙う
        LDA     AITMP+T_AGGRO
        TSTA
        BEQ     .noaggro
        LDA     AI_PLX
        STA     <ZB
        LDA     AI_PLY
        STA     <ZC
        BSR     INBOX
        TSTA
        BEQ     .noaggro
        LDA     AITMP+T_AGGRO
        BSR     SCOREADD
.noaggro:
        ; 牧羊犬はほかの敵を囲みに行く
        LDA     AITMP+T_HERD
        TSTA
        BEQ     CT_BACK
        LDA     NDOGS
        STA     <ZB
        LDB     #0
        STB     <ZC
.hlp:
        LDD     <ZB
        PSHS    D
        LDA     <ZC
        BSR     DOGADDR
        PSHS    U
        PULS    X
        LDA     D_FLAGS,X
        ANDA    #DF_ALIVE
        BEQ     .hn
        LDA     D_FLAGS,X
        ANDA    #DF_PLAYER
        BNE     .hn
        LDA     D_TERRID,X
        CMPA    D_TERRID,Y
        BEQ     .hn
        LDB     D_X,X
        STB     <ZB
        LDB     D_Y,X
        STB     <ZC
        BSR     INBOX
        TSTA
        BEQ     .hn
        LDA     AITMP+T_HERD
        BSR     SCOREADD
.hn:
        PULS    D
        STD     <ZB
        INC     <ZC
        DEC     <ZB
        BNE     .hlp
        ; IX を候補の電柱に戻す
        LDA     POLEI
        BSR     POLEPTR
        PSHS    U
        PULS    X
        BRA     CT_BACK
.bad:
        LDU     #0xC000
        TFR     U,D
        EXG     A,B
        STD     AI_SCORE
        BRA     CT_BACK

; ---------------------------------------------------------------------
; INBOX - 点 (B,C) が EV_X0..EV_Y1 の箱の中か
;   出力: A != 0 なら中
; ---------------------------------------------------------------------
INBOX:
        LDA     <ZB
        LDU     #EV_X0
        CMPA    ,U
        BLO     .no
        LDU     #EV_X1
        CMPA    ,U
        BEQ     .x
        BHS     .no
.x:
        LDA     <ZC
        LDU     #EV_Y0
        CMPA    ,U
        BLO     .no
        LDU     #EV_Y1
        CMPA    ,U
        BEQ     .yes
        BHS     .no
.yes:
        LDA     #1
        RTS
.no:
        CLRA
        RTS

; ---------------------------------------------------------------------
; SETTRI_FROMCHAIN - chain の最後の 2 本 + 目標の電柱で TRI_* を作る
;   入力: IY = 犬, TMPB0 = 目標の電柱
; ---------------------------------------------------------------------
SETTRI_FROMCHAIN:
        LDA     D_CHAINN,Y
        SUBA    #2
        BSR     CHAINGET
        BSR     POLEPTR
        LDA     ,U
        STA     TRI_AX
        LEAU    1,U
        LDA     ,U
        STA     TRI_AY
        LDA     D_CHAINN,Y
        DECA
        BSR     CHAINGET
        BSR     POLEPTR
        LDA     ,U
        STA     TRI_BX
        LEAU    1,U
        LDA     ,U
        STA     TRI_BY
        LDA     TMPB0
        BSR     POLEPTR
        LDA     ,U
        STA     TRI_CX
        LEAU    1,U
        LDA     ,U
        STA     TRI_CY
        RTS

; ---------------------------------------------------------------------
; DIV8A - A / C -> A
; ---------------------------------------------------------------------
DIV8A:
        LDB     #0
        STB     <ZB
.lp:
        CMPA    <ZC
        BLO     .done
        SUBA    <ZC
        INC     <ZB
        BRA     .lp
.done:
        LDA     <ZB
        RTS

; ---------------------------------------------------------------------
; CARDANGER - マス (B,C) に A ティック以内に車が来るか
;   出力: A != 0 なら危ない
; ---------------------------------------------------------------------
CARDANGER:
        STA     AI_LOOK
        STU     <ZH
        LDB     <ZB
        STB     <ZL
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
        ; x*16 (x は 29 まであるので 16 ビット)
        TFR     U,D
        LEAU    D,U
        LDD     <ZD
        STU     <ZD
        TFR     D,U
        LDU     #-8
        LDD     <ZD
        LEAU    D,U
        TFR     U,D
        EXG     A,B
        STD     AI_CX0
        LDU     #24
        LDD     <ZD
        LEAU    D,U
        TFR     U,D
        EXG     A,B
        STD     AI_CX1
        LDA     <ZC
        STA     AI_CROW
        ; もうすぐ画面外から入ってくる車
        LDU     #LANESPAWN
        LDB     #0
        STB     <ZD
        LDB     <ZC
        STB     <ZE
        LDD     <ZD
        LEAU    D,U
        LDA     ,U
        LDU     #AI_LOOK
        CMPA    ,U
        BHS     .cars
        LDA     #1
        RTS
.cars:
        LDX     #CARS
        LDB     #NCAR
        STB     <ZB
.lp:
        LDA     CR_ACTIVE,X
        TSTA
        BEQ     .next
        LDA     CR_ROW,X
        LDU     #AI_CROW
        CMPA    ,U
        BNE     .next
        LDD     <ZB
        PSHS    D
        LDA     CR_SPEED,X
        STA     <ZB
        LDA     AI_LOOK
        STA     <ZC
        BSR     MULU88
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
        EXG     A,B
        STD     AI_REACH
        PULS    D
        STD     <ZB
        STU     <ZH
        LDB     CR_XLO,X
        STB     <ZL
        LDU     <ZH
        STU     <ZH
        LDB     CR_XHI,X
        STB     <ZH
        LDU     <ZH
        LDA     CR_SIGN,X
        TSTA
        BEQ     .toright
        PSHS    U
        LDD     AI_REACH
        EXG     A,B
        STD     <ZD
        CLRA
        TFR     U,D
        SUBD    <ZD
        TFR     D,U
        TFR     U,D
        EXG     A,B
        STD     AI_LO
        PULS    U
        LDD     #32
        STD     <ZD
        LDD     <ZD
        LEAU    D,U
        TFR     U,D
        EXG     A,B
        STD     AI_HI
        BRA     .test
.toright:
        TFR     U,D
        EXG     A,B
        STD     AI_LO
        LDD     #32
        STD     <ZD
        LDD     <ZD
        LEAU    D,U
        LDD     AI_REACH
        EXG     A,B
        STD     <ZD
        LDD     <ZD
        LEAU    D,U
        TFR     U,D
        EXG     A,B
        STD     AI_HI
.test:
        LDD     AI_HI
        EXG     A,B
        TFR     D,U
        LDD     AI_CX0
        EXG     A,B
        STD     <ZD
        CLRA
        TFR     U,D
        SUBD    <ZD
        TFR     D,U
        BMI     .next
        BEQ     .next
        LDD     AI_LO
        EXG     A,B
        TFR     D,U
        LDD     AI_CX1
        EXG     A,B
        STD     <ZD
        CLRA
        TFR     U,D
        SUBD    <ZD
        TFR     D,U
        BPL     .next
        LDA     #1
        RTS
.next:
        LDD     <ZB
        PSHS    D
        LDD     #CR_SIZE
        STD     <ZB
        LDD     <ZB
        LEAX    D,X
        PULS    D
        STD     <ZB
        DEC     <ZB
        BNE     .lp
        CLRA
        RTS

; ---------------------------------------------------------------------
; BONUSAI - ボーナス面の犬 (眠っている / 起きて逃げる)
; ---------------------------------------------------------------------
BONUSAI:
        PSHS    Y
        CLRA
        BSR     DOGADDR
        LDD     #D_X
        STD     <ZD
        LDD     <ZD
        LEAU    D,U
        LDA     ,U
        STA     AI_PLX
        LEAU    1,U
        LDA     ,U
        STA     AI_PLY
        PULS    Y
        LDB     D_X,Y
        STB     <ZB
        LDB     D_Y,Y
        STB     <ZC
        LDA     AI_PLX
        STA     <ZD
        LDA     AI_PLY
        STA     <ZE
        BSR     MANHATTAN
        STA     AI_DIST

        LDA     D_FLAGS,Y
        ANDA    #DF_ASLEEP
        BEQ     .awake
        ; --- 眠っている ---
        LDA     AI_DIST
        CMPA    #WAKEWALK+1
        BLO     .wake
        PSHS    Y
        CLRA
        BSR     DOGADDR
        PSHS    U
        PULS    X
        LDA     D_PEET,X
        ORA     D_PEET+1,X
        PULS    Y
        BNE     .zz11
        RTS
.zz11
        LDA     AI_DIST
        CMPA    #WAKEPEE+1
        BLO     .zz12
        RTS
.zz12
.wake:
        LDA     D_FLAGS,Y
        ANDA    #0xFF - DF_ASLEEP
        STA     D_FLAGS,Y
        LDA     #25
        STA     D_AWAKE,Y
        LDA     #SFX_BARK
        BSR     SFXPLAY
        LDB     D_X,Y
        STB     <ZB
        LDB     D_Y,Y
        STB     <ZC
        BRA     MARKDIRTY
.awake:
        LDA     D_AWAKE,Y
        TSTA
        BEQ     .maysleep
        DECA
        STA     D_AWAKE,Y
        BRA     .flee
.maysleep:
        LDA     AI_DIST
        CMPA    #6
        BLO     .flee
        LDA     D_FLAGS,Y
        ORA     #DF_ASLEEP
        STA     D_FLAGS,Y
        LDB     #0
        STB     D_DIR,Y
        LDB     D_X,Y
        STB     <ZB
        LDB     D_Y,Y
        STB     <ZC
        BRA     MARKDIRTY
.flee:
        ; 柴犬からいちばん遠ざかる向きへ
        LDA     #0xFF
        STA     AI_BESTD
        STA     AI_DIR
        LDB     #0
        STB     <ZC
.lp:
        LDD     <ZB
        PSHS    D
        LDA     <ZC
        BSR     DIRCELL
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
        BEQ     .next
        LDA     AI_PLX
        STA     <ZD
        LDA     AI_PLY
        STA     <ZE
        BSR     MANHATTAN
        STA     <ZB
        BSR     RANDB
        ANDA    #1
        ADDA    <ZB
        STA     <ZB
        LDA     AI_BESTD
        CMPA    #0xFF
        BEQ     .better
        CMPA    <ZB
        BHS     .next
.better:
        LDA     <ZB
        STA     AI_BESTD
        PULS    D
        STD     <ZB
        LDD     <ZB
        PSHS    D
        LDA     <ZC
        STA     AI_DIR
.next:
        PULS    D
        STD     <ZB
        INC     <ZC
        LDA     <ZC
        CMPA    #4
        BLO     .lp
        LDA     AI_DIR
        CMPA    #0xFF
        BNE     .zz13
        RTS
.zz13
        BRA     TRYMOVE
