; z2m.py が game.asm から作りました。直接編集しないこと。
; =====================================================================
; game.asm - 画面の移り変わり (PC-8801 版 / X1 版と同じ。FM-7 では z2m.py で翻訳)
; =====================================================================
; 入口・初期化・VBPOLL は FM-7 では手で書いている (src/main.asm, src/time.asm)。

OUTERLOOP:
        BSR     TITLESCREEN
        BSR     NEWGAME
        BRA     OUTERLOOP

; ---------------------------------------------------------------------
; NEWGAME - 1 回のゲーム
; ---------------------------------------------------------------------
NEWGAME:
        LDA     #1
        STA     STAGE
        LDA     #3
        STA     LIVES
        LDU     #0
        TFR     U,D
        EXG     A,B
        STD     SCORE
        CLRA
        STA     SCORE+2
        ; 最初の 1UP は 20000 点
        LDU     #FIRSTEXTEND & 0xFFFF
        TFR     U,D
        EXG     A,B
        STD     NEXTEXT
        CLRA
        STA     NEXTEXT+2
        STA     BONUSMODE
        STA     DEMOMODE
        STA     GAMEOVER
.stageloop:
        ; スコアをステージ開始時の値として覚えておく (ギブアップ用)
        LDD     SCORE
        EXG     A,B
        TFR     D,U
        TFR     U,D
        EXG     A,B
        STD     SCORE0
        LDA     SCORE+2
        STA     SCORE0+2
        BSR     PLAYSTAGE
        BSR     NIGHTOFF
        ; 実績が増えていたらステージの切れ目で書く
        BSR     ACHSAVEIF
        LDA     GAMEOVER
        TSTA
        BNE     .over
        LDA     QUITFLAG
        TSTA
        BEQ     .zz1
        RTS
.zz1
        LDA     CLEARED
        TSTA
        BEQ     .retry
        ; --- クリア ---
        LDA     BONUSMODE
        TSTA
        BEQ     .normalclear
        ; ボーナス面のあとは次のステージへ
        CLRA
        STA     BONUSMODE
        BRA     .stageloop
.normalclear:
        ; 4 の倍数のステージをクリアしたら夜のボーナス面
        LDA     STAGE
        LDB     #4
        STB     <ZC
        BSR     MOD8A
        TSTA
        BNE     .nextstage
        LDA     STAGE
        INCA
        STA     STAGE
        LDA     #1
        STA     BONUSMODE
        BRA     .stageloop
.nextstage:
        LDA     STAGE
        INCA
        STA     STAGE
        BRA     .stageloop
.retry:
        ; 面クリアできなかったので同じステージをやり直し
        LDD     SCORE0
        EXG     A,B
        TFR     D,U
        TFR     U,D
        EXG     A,B
        STD     SCORE
        LDA     SCORE0+2
        STA     SCORE+2
        BRA     .stageloop
.over:
        BSR     GAMEOVERSCREEN
        LDA     #BGM_TITLE
        BSR     BGMSTART
        LDA     #0xFF
        STA     NEWRANK
        BSR     HSQUALIFY
        ; 表に入るなら名前を入れる
        BHS     .zz2
        BSR     NAMEENTRY
.zz2
        BSR     ACHSAVEIF
        LDU     #8*TICKHZ
        STU     <ZH
        LDB     <ZL
        STB     HSVIEW
        LDB     <ZH
        STB     HSVIEW+1
        BRA     HSSCREEN

; ---------------------------------------------------------------------
; PLAYSTAGE - 1 ステージを遊ぶ
; ---------------------------------------------------------------------
PLAYSTAGE:
        CLRA
        STA     QUITFLAG
        STA     MISSES
        STA     ACHTT
        BSR     PALNORMAL
        BSR     STAGEINIT
        BSR     CLS
        BSR     DIRTYRESET
        BSR     DIRTYALL
        BSR     FLUSHDIRTY
        BSR     HUDALL
        ; 夜のボーナス面はテキスト面で暗がりを出す
        BSR     NIGHTSTART
        BSR     STAGEANNOUNCE
        BSR     STAGEBGM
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

        ; --- T で速さの表示を切り替える ---
        LDB     #K_T_P
        STB     <ZB
        LDB     #K_T_B
        STB     <ZC
        BSR     KEYHIT
        BEQ     .nodbg
        LDA     DBGON
        EORA    #1
        STA     DBGON
        TSTA
        BNE     .nodbg
        ; 消す
        BSR     HUDFPSCLR
.nodbg:
        ; --- ポーズ ---
        LDB     #K_P_P
        STB     <ZB
        LDB     #K_P_B
        STB     <ZC
        BSR     KEYHIT
        BEQ     .nopause
        LDA     PAUSED
        EORA    #1
        STA     PAUSED
        LDA     #SFX_SELECT
        BSR     SFXPLAY
        LDA     PAUSED
        TSTA
        BEQ     .unpause
        LDU     #S_PAUSE
        LDA     #C_YELLOW
        BSR     HUDMSG
        BRA     .nopause
.unpause:
        LDU     #S_EMPTY
        LDA     #C_WHITE
        BSR     HUDMSG
.nopause:
        ; --- BGM の切り替え ---
        LDB     #K_M_P
        STB     <ZB
        LDB     #K_M_B
        STB     <ZC
        BSR     KEYHIT
        BEQ     .nomusic
        LDA     MUSICON
        EORA    #1
        STA     MUSICON
        BSR     STAGEBGM
.nomusic:
        ; --- タイトルへ戻る ---
        LDB     #K_ESC_P
        STB     <ZB
        LDB     #K_ESC_B
        STB     <ZC
        BSR     KEYHIT
        BEQ     .noesc
        LDA     #1
        STA     QUITFLAG
        BSR     BGMSTOP
        RTS
.noesc:
        LDA     PAUSED
        TSTA
        BEQ     .running
        ; ポーズ中: R でギブアップ
        LDB     #K_R_P
        STB     <ZB
        LDB     #K_R_B
        STB     <ZC
        BSR     KEYHIT
        BEQ     .loop
        ; ステージをやり直す
        BSR     ACH
        DB      ACH_GIVE_UP
        LDD     SCORE0
        EXG     A,B
        TFR     D,U
        TFR     U,D
        EXG     A,B
        STD     SCORE
        LDA     SCORE0+2
        STA     SCORE+2
        BSR     BGMSTOP
        BRA     PLAYSTAGE

.running:
        CLRA
        STA     BFSUSED
        BSR     SCANINPUT
        BSR     SPRCLEAR
        BSR     WORLDTICK
        BSR     CHECKEXTEND
        BSR     CARSMARK
        ; FM-7: 車と犬の下のマスは描く直前に描き直し、残りのマスはあとで描く
        ; (FLUSHDIRTY の説明)。マスを描いてから犬を描くまでの間をあけない
        BSR     DRAWCARS
        BSR     DRAWDOGS
        BSR     FLUSHDIRTY
        BSR     NIGHTTICK
        LDA     DBGON
        TSTA
        BEQ     .zz3
        BSR     HUDFPS
.zz3
        LDA     NEEDHUD
        TSTA
        BEQ     .nohud
        CLRA
        STA     NEEDHUD
        BSR     HUDVALUES
.nohud:
        ; メッセージの時間切れ
        LDA     MSGTIMER
        TSTA
        BEQ     .nomsg
        DECA
        PSHS    CC
        STA     MSGTIMER
        PULS    CC
        BNE     .nomsg
        LDU     #S_EMPTY
        LDA     #C_WHITE
        BSR     HUDMSG
.nomsg:
        ; 実績の通知
        BSR     ACHTOAST
        ; 帰線までの空き時間で敵の道さがし
        BSR     FLOODSTEP
        LDA     GAMEOVER
        TSTA
        BNE     .fin
        LDA     FINISHED
        TSTA
        BEQ     .loop
.fin:
        ; 1 ティックに描くマスには上限があるので、最後に取ったなわばりが
        ; 塗りかけのまま止まらないよう、残りを全部描いてから先へ進む
.flush:
        BSR     FLUSHDIRTY
        LDB     DIRTYTAIL
        STB     <ZL
        LDB     DIRTYTAIL+1
        STB     <ZH
        LDU     <ZH
        LDB     #((ARR_DIRTYQ)>>8)&0xFF
        STB     <ZD
        LDB     #(ARR_DIRTYQ)&0xFF
        STB     <ZE
        TSTA
        ANDCC   #0xFE
        PSHS    A
        TFR     U,D
        SUBD    <ZD
        TFR     D,U
        PULS    A
        BNE     .flush
        ; 描き直したマスの上の車と犬を戻す
        BSR     DRAWCARS
        BSR     DRAWDOGS
        BSR     BGMSTOP
        BSR     HUDVALUES
        ; 結果の表示
        LDA     GAMEOVER
        TSTA
        BEQ     .zz4
        RTS
.zz4
        LDA     CLEARED
        TSTA
        BEQ     .failed
        BSR     STAGECLEARACH
        LDA     #BGM_CLEAR
        BSR     BGMSTART
        LDU     #S_CLEAR
        LDA     #C_YELLOW
        BSR     HUDMSG
        LDA     PERFECT
        TSTA
        BEQ     .w
        LDU     #S_PERFECT
        LDA     #C_YELLOW
        BSR     HUDMSG
.w:
        BSR     WAIT2SEC
        RTS
.failed:
        LDA     #BGM_FAIL
        BSR     BGMSTART
        LDU     #S_FAILED
        LDA     #C_RED
        BSR     HUDMSG
        BSR     WAIT2SEC
        RTS

; ---------------------------------------------------------------------
; STAGEBGM - ステージに合った曲をかける
; ---------------------------------------------------------------------
STAGEBGM:
        LDA     BONUSMODE
        TSTA
        PSHS    CC
        LDA     #BGM_BONUS
        PULS    CC
        BNE     .go
        LDA     HASBOSS
        TSTA
        PSHS    CC
        LDA     #BGM_BOSS
        PULS    CC
        BNE     .go
        LDA     #BGM_STAGE
.go:
        BRA     BGMSTART

; ---------------------------------------------------------------------
; STAGEANNOUNCE - ステージの始まりを知らせる
; ---------------------------------------------------------------------
STAGEANNOUNCE:
        LDA     BONUSMODE
        TSTA
        BEQ     .normal
        LDU     #S_BONUS
        LDA     #C_GREEN
        BSR     HUDMSG
        BRA     .wait
.normal:
        LDA     HASBOSS
        TSTA
        BEQ     .ready
        LDU     #S_BOSSCOME
        LDA     #C_RED
        BSR     HUDMSG
        BRA     .wait
.ready:
        LDU     #S_READY
        LDA     #C_WHITE
        BSR     HUDMSG
.wait:
        BSR     WAIT2SEC
        LDU     #S_EMPTY
        LDA     #C_WHITE
        BSR     HUDMSG
        RTS

; ---------------------------------------------------------------------
; CHECKEXTEND - 点数が次の 1UP に届いたら残機を増やす
;   元の版と同じく最初は 20000 点、そのあとは 40000 点ごと。
; ---------------------------------------------------------------------
CHECKEXTEND:
        ; 10 万点 (0x0186A0) の実績
        LDA     SCORE+2
        CMPA    #2
        BHS     .k100
        DECA
        BNE     .no100
        LDB     SCORE
        STB     <ZL
        LDB     SCORE+1
        STB     <ZH
        LDU     <ZH
        LDB     #((0x86A0)>>8)&0xFF
        STB     <ZD
        LDB     #(0x86A0)&0xFF
        STB     <ZE
        TSTA
        ANDCC   #0xFE
        PSHS    A
        TFR     U,D
        SUBD    <ZD
        TFR     D,U
        PULS    A
        BLO     .no100
.k100:
        BSR     ACH
        DB      ACH_SCORE_100K
.no100:
        ; SCORE >= NEXTEXT か (24bit を上の桁から比べる)
        LDA     SCORE+2
        LDU     #NEXTEXT+2
        CMPA    ,U
        BHS     .zz5
        RTS
.zz5
        BNE     .yes
        LDA     SCORE+1
        LEAU    -1,U
        CMPA    ,U
        BHS     .zz6
        RTS
.zz6
        BNE     .yes
        LDA     SCORE
        LEAU    -1,U
        CMPA    ,U
        BHS     .zz7
        RTS
.zz7
.yes:
        LDD     NEXTEXT
        EXG     A,B
        TFR     D,U
        LDD     #EXTENDEVERY & 0xFFFF
        STD     <ZD
        TFR     U,D
        ADDD    <ZD
        TFR     D,U
        TFR     U,D
        EXG     A,B
        STD     NEXTEXT
        LDA     NEXTEXT+2
        ADCA    #EXTENDEVERY >> 16
        STA     NEXTEXT+2
        LDA     LIVES
        CMPA    #9
        BHS     .full
        INCA
        STA     LIVES
.full:
        LDA     #1
        STA     NEEDHUD
        LDU     #S_1UP
        LDA     #C_RED
        BSR     HUDMSG
        LDA     #25
        STA     MSGTIMER
        BSR     ACH
        DB      ACH_ONE_UP
        LDA     #SFX_EXTEND
        BSR     SFXPLAY
        ; 一度に何回分も超えていたら続けて
        BRA     CHECKEXTEND

; ---------------------------------------------------------------------
; WAIT2SEC - 2 秒ほど待つ (キーで飛ばせる)
; ---------------------------------------------------------------------
WAIT2SEC:
        LDB     #2*TICKHZ
        STB     <ZB
.lp:
        LDB     <ZC
        PSHS    B
        LDB     <ZB
        PSHS    B
        BSR     WAITVSYNC
        BSR     ACHTOAST
        BSR     READKEYS
        BSR     ANYKEY
        PSHS    CC
        LDB     1,S
        STB     <ZB
        LDB     2,S
        STB     <ZC
        PULS    CC
        LEAS    2,S
        BEQ     .zz8
        RTS
.zz8
        DEC     <ZB
        BNE     .lp
        RTS

; ---------------------------------------------------------------------
; WAITVSYNC - 垂直帰線を 1 回待つ
; ---------------------------------------------------------------------
WAITVSYNC:
        ; FLOODSTEP が帰線の始まりを見つけて戻ってきたなら、もう待たない
        LDA     VBFRESH
        TSTA
        BEQ     .normal
        CLRA
        STA     VBFRESH
        LDA     VBCOUNT
        STA     VBTARGET
        BRA     .fps
.normal:
        ; 処理中に VBPOLL が数えた帰線のぶんはもう待たない。
        ; (重いときに 1 フレームぶん余計に待ってしまうのを防ぐ)
        LDA     VBCOUNT
        ; すくなくともつぎの帰線までは待つ
        INCA
        LDB     #VSYNCPERTICK
        STB     <ZB
        CMPA    <ZB
        BHS     .tgt
        LDA     <ZB
.tgt:
        STA     VBTARGET
.w:
        BSR     VBPOLL
        LDA     VBCOUNT
        LDU     #VBTARGET
        CMPA    ,U
        BLO     .w
.fps:
        ; --- 実際の速さを数える (帰線 60 回で 1 秒) ---
        LDA     VBTARGET
        STA     <ZB
        LDA     FPSVB
        ADDA    <ZB
        STA     FPSVB
        LDU     #FPSTICKS
        INC     ,U
        CMPA    #60
        BLO     .nosec
        SUBA    #60
        STA     FPSVB
        LDA     FPSTICKS
        STA     FPSVAL
        CLRA
        STA     FPSTICKS
.nosec:
        ; 描画の途中で鳴らせなかったぶん (ここはかならずメイン RAM)
        LDB     <ZC
        PSHS    B
        LDB     <ZB
        PSHS    B
        LDB     <ZE
        PSHS    B
        LDB     <ZD
        PSHS    B
        BSR     SNDPUMP
        PULS    D
        STD     <ZD
        PULS    D
        STD     <ZB
        CLRA
        STA     VBCOUNT
        RTS
