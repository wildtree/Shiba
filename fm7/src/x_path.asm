; z2m.py が path.asm から作りました。直接編集しないこと。
; =====================================================================
; path.asm - 敵の犬の道さがし
; =====================================================================
; 元の版は毎歩、電柱までの幅優先探索をしている。4MHz の Z80 では 1 回で
; 数ティックかかるので、次のようにしてある。
;   ・探索は 1 度に 1 匹ぶんだけ。犬は DF_WANTPATH を立てて順番を待つ。
;   ・探索はメインループの最後、帰線を待っているはずの時間に少しずつ進める
;     (FLOODSTEP)。だから探索のせいでゲームが遅くなることはない。
;   ・犬の位置から全部のマスへの歩数を求める (元の版の Flood と同じ)。
;     どの電柱に何歩で行けるかがわかるので、行けない電柱は狙わない。
;   ・選んだ電柱から歩数をたどって道順を作り、ROUTES に覚えて歩く。
;     道がふさがったら (なわばりができたなど) 探しなおす。
;
; DIST の中身 (CSTRIDE = 32 の並び。上下に 1 行ずつ番兵の壁):
;   FL_DBASE + d  犬から d 歩 (16..253)
;   0xFF          まだ届いていない
;   0xFE          壁 (電柱 / 右端の 2 列 / 番兵)
;   0..8          ほかの犬のなわばり (壁として扱う)
; =====================================================================

; ---------------------------------------------------------------------
; FLOODRESET - ステージの最初に呼ぶ
; ---------------------------------------------------------------------
FLOODRESET:
        CLRA
        STA     FL_STATE
        STA     FL_NEXT
        STA     VBFRESH
        LDU     #DISTB
        LDD     #CSTRIDE
        STD     <ZB
        LDA     #FL_WALL
        BSR     MEMFILL
        LDU     #DIST0+NCELL
        LDD     #CSTRIDE
        STD     <ZB
        LDA     #FL_WALL
        BRA     MEMFILL

; ---------------------------------------------------------------------
; FLOODSTEP - 道さがしを少し進める (メインループの最後、WAITVSYNC の前)
;   WAITVSYNC が待つはずの帰線が来るまで続ける。帰線をここで見つけたら
;   VBFRESH を立てて、WAITVSYNC がもう 1 回待たないようにする。
; ---------------------------------------------------------------------
FLOODSTEP:
        LDA     FL_STATE
        TSTA
        BNE     .busy
        BSR     FLPICK
        ; 頼んでいる犬がいない
        BLO     .zz1
        RTS
.zz1
        LDA     FL_STATE
.busy:
        CMPA    #3
        BEQ     FLDONECHK
        ; WAITVSYNC が待つはずの帰線 (= max(2, いまの数 + 1)) が来るまで使う。
        ; 重くて 2 フレームを超えたティックは、もともと次の帰線まで丸ごと待つので
        ; そのぶんがまるまる道さがしに使える。
        LDA     VBCOUNT
        INCA
        CMPA    #VSYNCPERTICK
        BHS     .tgt
        LDA     #VSYNCPERTICK
.tgt:
        ; この数の帰線が来たら終わり
        STA     FL_EARLY
.lp:
        BSR     VBPOLL
        LDA     FL_EARLY
        STA     <ZB
        LDA     VBCOUNT
        CMPA    <ZB
        BLO     .work
        LDA     #1
        ; 帰線の始まりをここで見つけた
        STA     VBFRESH
        RTS
.work:
        LDA     FL_STATE
        CMPA    #1
        BNE     .bfs
        BSR     FLINITCHUNK
        BRA     .lp
.bfs:
        BSR     FLBFS8
        LDA     FL_STATE
        CMPA    #3
        BNE     .lp
        RTS

; ---------------------------------------------------------------------
; FLDONECHK - 結果を持ち主が取りに来るのを待つ。来なければ捨てる
; ---------------------------------------------------------------------
FLDONECHK:
        LDA     FL_AGE
        INCA
        STA     FL_AGE
        ; 1.5 秒
        CMPA    #45
        BHS     .drop
        LDA     FL_DOG
        BSR     DOGADDR
        PSHS    U
        PULS    X
        LDA     D_FLAGS,X
        ANDA    #DF_ALIVE | DF_WANTPATH
        CMPA    #DF_ALIVE | DF_WANTPATH
        BNE     .zz2
        RTS
.zz2
.drop:
        CLRA
        STA     FL_STATE
        RTS

; ---------------------------------------------------------------------
; FLPICK - 道さがしを頼んでいる犬を順番に探し、見つかれば始める
;   出力: CY = 始めた
; ---------------------------------------------------------------------
FLPICK:
        LDA     NDOGS
        TSTA
        ANDCC   #0xFE
        BNE     .zz3
        RTS
.zz3
        STA     <ZB
        LDA     FL_NEXT
        STA     <ZC
.lp:
        LDA     <ZC
        LDU     #NDOGS
        CMPA    ,U
        BLO     .ok
        CLRA
.ok:
        STA     <ZC
        ; 次に見る番号
        INC     <ZC
        LDB     <ZC
        PSHS    B
        LDB     <ZB
        PSHS    B
        STA     FL_DOG
        BSR     DOGADDR
        PSHS    U
        PULS    X
        PULS    D
        STD     <ZB
        LDA     D_FLAGS,X
        ANDA    #DF_ALIVE | DF_WANTPATH
        CMPA    #DF_ALIVE | DF_WANTPATH
        BEQ     .start
        DEC     <ZB
        BNE     .lp
        ; CY = 0
        TSTA
        ANDCC   #0xFE
        RTS
.start:
        LDA     <ZC
        STA     FL_NEXT
        LDA     D_X,X
        STA     FL_OX
        LDA     D_Y,X
        STA     FL_OY
        LDA     D_TERRID,X
        STA     FL_ID
        ; ボスと巻物の効果中の犬は、なわばりを気にしない
        LDB     #0
        STB     <ZB
        LDA     D_FLAGS,X
        ANDA    #DF_BOSS
        BNE     .all
        LDA     D_PASST,X
        ORA     D_PASST+1,X
        BEQ     .notall
.all:
        INC     <ZB
.notall:
        LDA     <ZB
        STA     FL_ALL
        CLRA
        STA     FL_CHUNK
        LDA     #1
        STA     FL_STATE
        ORCC    #0x01
        RTS

; ---------------------------------------------------------------------
; FLINITCHUNK - なわばりの地図を 5 行 (160 バイト) ぶん DIST に写す
;   ほかの犬のなわばりは犬の番号 (0..8) のまま残るので壁になる。
;   自分のなわばりは 0xFF (通れる) に直す。5 かたまりで終わり。
; ---------------------------------------------------------------------
FLINITCHUNK:
        LDA     FL_CHUNK
        STU     <ZH
        STA     <ZL
        LDU     <ZH
        STU     <ZH
        LDB     #0
        STB     <ZH
        LDU     <ZH
        TFR     U,D
        LEAU    D,U
        ; *4
        TFR     U,D
        LEAU    D,U
        TFR     U,D
        STA     <ZD
        TFR     U,D
        STB     <ZE
        TFR     U,D
        LEAU    D,U
        ; *16
        TFR     U,D
        LEAU    D,U
        ; *20
        LDD     <ZD
        LEAU    D,U
        TFR     U,D
        LEAU    D,U
        TFR     U,D
        LEAU    D,U
        ; *160
        TFR     U,D
        LEAU    D,U
        PSHS    U
        LDD     #DIST0
        STD     <ZD
        LDD     <ZD
        LEAU    D,U
        ; DE = DIST0 + off
        LDD     <ZD
        STU     <ZD
        TFR     D,U
        PULS    U
        LDD     <ZD
        PSHS    D
        LDD     #ARR_TERR
        STD     <ZB
        ; HL = ARR_TERR + off
        LDD     <ZB
        LEAU    D,U
        LDD     #5*CSTRIDE
        STD     <ZB
        LDA     FL_ALL
        TSTA
        BNE     .fill
        JSR     ZLDIR
        PULS    U
        PSHS    U
        LDD     #5*CSTRIDE
        STD     <ZB
        LDA     FL_ID
.own:
        JSR     ZCPIR
        ; もうない
        BNE     .done
        LEAU    -1,U
        LDB     #0xFF
        STB     ,U
        LEAU    1,U
        STA     <ZE
        LDA     <ZB
        ORA     <ZC
        PSHS    CC
        LDA     <ZE
        PULS    CC
        BNE     .own
        BRA     .done
.fill:
        ; HL = DIST0 + off
        LDD     <ZD
        STU     <ZD
        TFR     D,U
        LDB     #0xFF
        STB     ,U
        TFR     U,D
        STA     <ZD
        TFR     U,D
        STB     <ZE
        INC     <ZE
        BNE     .zz4
        INC     <ZD
.zz4
        LDD     #5*CSTRIDE-1
        STD     <ZB
        JSR     ZLDIR
.done:
        ; DIST0 + off
        PULS    U
        ; 右の 2 列 (x = 30, 31) は壁
        LDD     #FW
        STD     <ZD
        LDD     <ZD
        LEAU    D,U
        LDD     #CSTRIDE-1
        STD     <ZD
        LDB     #5
        STB     <ZB
.pad:
        LDB     #FL_WALL
        STB     ,U
        LEAU    1,U
        LDB     #FL_WALL
        STB     ,U
        LDD     <ZD
        LEAU    D,U
        DEC     <ZB
        BNE     .pad
        LDA     FL_CHUNK
        INCA
        STA     FL_CHUNK
        CMPA    #FH/5
        BHS     .zz5
        RTS
.zz5
        ; ---- 地図ができた: 電柱を壁にして、犬のいるマスから始める ----
        LDA     NPOLES
        TSTA
        BEQ     .np
        STA     <ZB
        LDU     #POLES
.pl:
        LDB     <ZC
        PSHS    B
        LDB     <ZB
        PSHS    B
        PSHS    U
        LDB     ,U
        STB     <ZB
        LEAU    1,U
        LDB     ,U
        STB     <ZC
        BSR     DISTPTR
        LDB     #FL_WALL
        STB     ,U
        PULS    U
        LDB     #((PL_SIZE)>>8)&0xFF
        STB     <ZD
        LDB     #(PL_SIZE)&0xFF
        STB     <ZE
        PSHS    A
        LDD     <ZD
        LEAU    D,U
        PULS    A
        PULS    B
        STB     <ZB
        PULS    B
        STB     <ZC
        DEC     <ZB
        BNE     .pl
.np:
        LDA     FL_OX
        STA     <ZB
        LDA     FL_OY
        STA     <ZC
        BSR     DISTPTR
        LDB     #FL_DBASE
        STB     ,U
        ; 待ち行列の 0 番 (FM-7 では 1 語ずつ
        TFR     U,D
        ; 上位バイトを先に並べる)
        STA     QLOP*256
        TFR     U,D
        TFR     B,A
        STA     QLOP*256+1
        CLRA
        STA     FL_HEAD
        INCA
        STA     FL_TAIL
        LDA     #2
        STA     FL_STATE
        RTS

; FLBFS8 は src/fast7.asm に 6809 で書いた (FM-7)。待ち行列は QLOP*256 からの
; 256 語の輪 (1 語 = マスのアドレス、上位バイトが先)。

; 待ち行列は 256 個の輪。幅優先探索の「これから広げるマス」は、30x25 の
; 盤では多くても 120 個ほどなのであふれない。

; ---------------------------------------------------------------------
; DISTPTR - HL = DIST0 + y*32 + x   (B = x, C = y)。DE, A を壊す
; ---------------------------------------------------------------------
DISTPTR:
        STU     <ZH
        LDB     <ZC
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
        TFR     U,D
        LEAU    D,U
        TFR     U,D
        LEAU    D,U
        TFR     U,D
        TFR     B,A
        ADDA    <ZB
        STU     <ZH
        STA     <ZL
        LDU     <ZH
        LDB     #((DIST0)>>8)&0xFF
        STB     <ZD
        LDB     #(DIST0)&0xFF
        STB     <ZE
        PSHS    A
        LDD     <ZD
        LEAU    D,U
        PULS    A
        RTS

; ---------------------------------------------------------------------
; POLETRAVEL - 電柱 A の隣のマスまでの歩数 (探索の結果から)
;   出力: A = 歩数 (0xFF = 行けない), HL = いちばん近い隣のマス
;   IX, IY は壊さない
; ---------------------------------------------------------------------
POLETRAVEL:
        BSR     POLEPTR
        LDB     ,U
        STB     <ZB
        LEAU    1,U
        LDB     ,U
        STB     <ZC
        BSR     DISTPTR
        LDA     #0xFF
        STA     PT_MIN
        LDB     #((-CSTRIDE)>>8)&0xFF
        STB     <ZD
        LDB     #(-CSTRIDE)&0xFF
        STB     <ZE
        PSHS    A
        LDD     <ZD
        LEAU    D,U
        PULS    A
        ; 上
        BSR     .try
        LDB     #((CSTRIDE-1)>>8)&0xFF
        STB     <ZD
        LDB     #(CSTRIDE-1)&0xFF
        STB     <ZE
        PSHS    A
        LDD     <ZD
        LEAU    D,U
        PULS    A
        ; 左
        BSR     .try
        LEAU    1,U
        LEAU    1,U
        ; 右
        BSR     .try
        LDB     #((CSTRIDE-1)>>8)&0xFF
        STB     <ZD
        LDB     #(CSTRIDE-1)&0xFF
        STB     <ZE
        PSHS    A
        LDD     <ZD
        LEAU    D,U
        PULS    A
        ; 下
        BSR     .try
        LDA     PT_MIN
        CMPA    #0xFF
        BNE     .zz6
        RTS
.zz6
        SUBA    #FL_DBASE
        LDB     PT_ADDR
        STB     <ZL
        LDB     PT_ADDR+1
        STB     <ZH
        LDU     <ZH
        RTS
.try:
        LDA     ,U
        CMPA    #FL_DBASE
        ; なわばり
        BHS     .zz7
        RTS
.zz7
        CMPA    #FL_WALL
        ; 壁 / 届いていない
        BLO     .zz8
        RTS
.zz8
        PSHS    U
        LDU     #PT_MIN
        CMPA    ,U
        PULS    U
        BLO     .zz9
        RTS
.zz9
        STA     PT_MIN
        STU     <ZH
        LDB     <ZL
        STB     PT_ADDR
        LDB     <ZH
        STB     PT_ADDR+1
        RTS

; ---------------------------------------------------------------------
; ROUTEPTR - IX = この犬の道順 (ROUTES + id*48)
;   +0 長さ / +1 いま何歩目 / +2.. 向き (RT_MAX 歩まで)
; ---------------------------------------------------------------------
ROUTEPTR:
        LDA     D_TERRID,Y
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
        ; *16
        TFR     U,D
        LEAU    D,U
        TFR     U,D
        STA     <ZD
        TFR     U,D
        STB     <ZE
        ; *32
        TFR     U,D
        LEAU    D,U
        ; *48
        LDD     <ZD
        LEAU    D,U
        LDD     #ROUTES
        STD     <ZD
        LDD     <ZD
        LEAU    D,U
        PSHS    U
        PULS    X
        RTS

; ---------------------------------------------------------------------
; BUILDROUTE - 目的のマスから歩数を 1 ずつ減らしてたどり、道順を作る
;   入力: IY = 犬, HL = 目的のマス (POLETRAVEL の出力), A = 歩数
; ---------------------------------------------------------------------
BUILDROUTE:
        STU     <ZH
        LDB     <ZL
        STB     RT_GOAL
        LDB     <ZH
        STB     RT_GOAL+1
        STA     RT_D
        BSR     ROUTEPTR
        LDA     RT_D
        CMPA    #RT_MAX+1
        BLO     .len
        ; 遠いときは途中まで覚えて、着いたら探しなおす
        LDA     #RT_MAX
.len:
        STA     0,X
        LDB     #0
        STB     1,X
        ; たどる向きを毎回少し変えて、いつも同じ曲がり方にならないようにする
        BSR     RANDB
        ANDA    #1
        STA     RT_FLIP
        LDD     RT_GOAL
        EXG     A,B
        TFR     D,U
        LDA     RT_D
        ; C = いまのマスの歩数
        STA     <ZC
.back:
        LDA     <ZC
        TSTA
        BNE     .zz10
        RTS
.zz10
        LDA     ,U
        DECA
        ; ひとつ手前のマスの値
        STA     <ZB
        LDA     RT_FLIP
        TSTA
        BNE     .vfirst
        ; 横を先に見る
        LEAU    -1,U
        LDA     ,U
        CMPA    <ZB
        ; 左から来た = 右へ歩いた
        PSHS    CC
        LDA     #2
        PULS    CC
        BEQ     .got
        LEAU    1,U
        LEAU    1,U
        LDA     ,U
        CMPA    <ZB
        ; 右から来た = 左へ
        PSHS    CC
        LDA     #1
        PULS    CC
        BEQ     .got
        LDD     #-CSTRIDE-1
        STD     <ZD
        LDD     <ZD
        LEAU    D,U
        LDA     ,U
        CMPA    <ZB
        ; 上から来た = 下へ
        PSHS    CC
        LDA     #0
        PULS    CC
        BEQ     .got
        LDD     #2*CSTRIDE
        STD     <ZD
        LDD     <ZD
        LEAU    D,U
        LDA     ,U
        CMPA    <ZB
        ; 下から来た = 上へ
        PSHS    CC
        LDA     #3
        PULS    CC
        BEQ     .got
        BRA     .lost
.vfirst:
        ; 縦を先に見る
        LDD     #-CSTRIDE
        STD     <ZD
        LDD     <ZD
        LEAU    D,U
        LDA     ,U
        CMPA    <ZB
        PSHS    CC
        LDA     #0
        PULS    CC
        BEQ     .got
        LDD     #2*CSTRIDE
        STD     <ZD
        LDD     <ZD
        LEAU    D,U
        LDA     ,U
        CMPA    <ZB
        PSHS    CC
        LDA     #3
        PULS    CC
        BEQ     .got
        LDD     #-CSTRIDE-1
        STD     <ZD
        LDD     <ZD
        LEAU    D,U
        LDA     ,U
        CMPA    <ZB
        PSHS    CC
        LDA     #2
        PULS    CC
        BEQ     .got
        LEAU    1,U
        LEAU    1,U
        LDA     ,U
        CMPA    <ZB
        PSHS    CC
        LDA     #1
        PULS    CC
        BEQ     .got
.lost:
        ; たどれない (起きないはず)
        LDB     #0
        STB     0,X
        RTS
.got:
        ; HL = ひとつ手前のマス、A = そこからの向き。これが C-1 歩目
        DEC     <ZC
        STA     <ZE
        LDA     <ZC
        CMPA    #RT_MAX
        BHS     .back
        PSHS    U
        PSHS    X
        PULS    U
        ADDA    #2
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
        LDB     <ZE
        STB     ,U
        PULS    U
        BRA     .back
