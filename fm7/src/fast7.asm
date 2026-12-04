; =====================================================================
; fast7.asm - よく呼ばれる小さなルーチンの手書き版 (FM-7)
; =====================================================================
; zsrc/render.asm の同じ名前のルーチンを 6809 で書き直したもの (z2m の
; 翻訳では 16 ビットの足し算やシフトが長くなるので)。
; 翻訳したコードからの約束は Z80 版と同じ: B = <ZB, C = <ZC, DE = <ZD <ZE,
; HL = U。A はそのまま返す。
; =====================================================================

; CELLIDX - マス (x = B, y = C) の配列添字 -> HL = y * 32 + x
CELLIDX:
        PSHS    A,B
        LDA     <ZC
        LDB     #CSTRIDE
        MUL
        ADDB    <ZB
        ADCA    #0
        TFR     D,U
        PULS    A,B,PC

; CELLPTR - 配列 DE のマス (x = B, y = C) のアドレス -> HL。DE はそのまま
CELLPTR:
        PSHS    A,B
        LDA     <ZC
        LDB     #CSTRIDE
        MUL
        ADDB    <ZB
        ADCA    #0
        ADDD    <ZD
        TFR     D,U
        PULS    A,B,PC

; DOGADDR - 犬 ID A から構造体のアドレス -> HL = DOGS + id * D_SIZE
DOGADDR:
        PSHS    A,B
        LDB     #D_SIZE
        MUL
        ADDD    #DOGS
        TFR     D,U
        PULS    A,B,PC

; BREEDPTR - 犬種 A の表のアドレス -> HL = BREEDTBL + breed * 6
BREEDPTR:
        PSHS    A,B
        LDB     #6
        MUL
        ADDD    #BREEDTBL
        TFR     D,U
        PULS    A,B,PC

; ---------------------------------------------------------------------
; FLBFS8 - 道さがしの待ち行列から 8 マス取り出して、まわりのマスに歩数を入れる
;   (zsrc/path.asm の Z80 版の書き直し)。待ち行列は QLOP*256 からの 256 語の
;   輪で、1 語がマスのアドレス。FL_HEAD / FL_TAIL は語の番号。
;   中では U = 先頭, Y = 末尾, X = いまのマス, B = となりに入れる歩数。
; ---------------------------------------------------------------------
FLQ     EQU     QLOP*256
FLQEND  EQU     FLQ+512

FLBFS8:
        PSHS    X,Y,U
        LDX     #FLQ
        LDB     FL_HEAD
        ABX
        ABX
        TFR     X,U
        LDX     #FLQ
        LDB     FL_TAIL
        ABX
        ABX
        TFR     X,Y
        LDA     #8
        STA     FL_CNT
.cell:
        PSHS    Y
        CMPU    ,S++
        BEQ     .empty
        LDX     ,U++
        CMPU    #FLQEND
        BNE     .got
        LDU     #FLQ
.got:
        LDB     ,X
        INCB
        CMPB    #FL_WALL
        BLO     .dok
        LDB     #FL_WALL-1              ; これ以上は数えない
.dok:
        LDA     -CSTRIDE,X                 ; 上
        INCA
        BNE     .n1
        STB     -CSTRIDE,X
        LEAX    -CSTRIDE,X
        STX     ,Y++
        LEAX    CSTRIDE,X
        CMPY    #FLQEND
        BNE     .n1
        LDY     #FLQ
.n1:
        LDA     -1,X                 ; 左
        INCA
        BNE     .n2
        STB     -1,X
        LEAX    -1,X
        STX     ,Y++
        LEAX    1,X
        CMPY    #FLQEND
        BNE     .n2
        LDY     #FLQ
.n2:
        LDA     1,X                 ; 右
        INCA
        BNE     .n3
        STB     1,X
        LEAX    1,X
        STX     ,Y++
        LEAX    -1,X
        CMPY    #FLQEND
        BNE     .n3
        LDY     #FLQ
.n3:
        LDA     CSTRIDE,X                 ; 下
        INCA
        BNE     .n4
        STB     CSTRIDE,X
        LEAX    CSTRIDE,X
        STX     ,Y++
        LEAX    -CSTRIDE,X
        CMPY    #FLQEND
        BNE     .n4
        LDY     #FLQ
.n4:
        DEC     FL_CNT
        BNE     .cell
.save:
        TFR     Y,D
        SUBD    #FLQ
        LSRA
        RORB
        STB     FL_TAIL
        TFR     U,D
        SUBD    #FLQ
        LSRA
        RORB
        STB     FL_HEAD
        PULS    X,Y,U,PC
.empty:
        LDA     #3
        STA     FL_STATE                ; できあがり
        CLR     FL_AGE
        BRA     .save

; ---------------------------------------------------------------------
; MOVECAR - 車 1 台を動かし、犬との当たりを見る (X = 車)
;   (zsrc/events.asm の Z80 版の書き直し。車 1 台ごとに犬を全部見るので重い)
;   X はそのまま返す。
; ---------------------------------------------------------------------
MOVECAR:
        ; 進む量 = (frac + speed) / 16
        LDA     CR_FRAC,X
        ADDA    CR_SPEED,X
        TFR     A,B
        ANDA    #0x0F
        STA     CR_FRAC,X
        LSRB
        LSRB
        LSRB
        LSRB
        PSHS    B
        LDA     CR_XHI,X
        LDB     CR_XLO,X
        TST     CR_SIGN,X
        BEQ     .right
        SUBB    ,S+
        SBCA    #0
        STB     CR_XLO,X
        STA     CR_XHI,X
        BPL     .alive
        CMPD    #-40                    ; 左へ: x < -40 で消す
        BGE     .alive
        CLR     CR_ACTIVE,X
        RTS
.right:
        ADDB    ,S+
        ADCA    #0
        STB     CR_XLO,X
        STA     CR_XHI,X
        BMI     .alive                  ; 左の画面外から入ってくるところ (x < 0)
        CMPD    #FW*16+8
        BLO     .alive
        CLR     CR_ACTIVE,X
        RTS
.alive:
        ; --- 犬との当たり ---
        LDB     NDOGS
        BEQ     .ret
        PSHS    Y,B                     ; ,S = 残りの犬の数
        LDY     #DOGS
        CLR     CDID
.dlp:
        LDA     D_Y,Y
        CMPA    CR_ROW,X
        BNE     .dnext
        LDA     D_FLAGS,Y
        BITA    #DF_ALIVE
        BEQ     .dnext
        TST     D_INVULN,Y
        BNE     .dnext
        ; 横の重なり: 0 < car.x - dog.x*16 + 28 < 40
        LDA     D_X,Y
        LDB     #16
        MUL
        PSHS    D
        LDA     CR_XHI,X
        LDB     CR_XLO,X
        SUBD    ,S++
        ADDD    #28
        TSTA
        BNE     .dnext                  ; 負 か 256 以上
        TSTB
        BEQ     .dnext
        CMPB    #40
        BHS     .dnext
        ; --- ひかれた ---
        PSHS    X,Y
        LDA     #SFX_CARHIT
        JSR     SFXPLAY
        LDY     2,S
        LDA     D_FLAGS,Y
        ANDA    #DF_PLAYER
        BEQ     .enemyhit
        JSR     ACH
        DB      ACH_CAR_HIT
        LDU     #S_OUCH
        LDA     #C_RED
        JSR     HUDMSG
        LDA     #25
        STA     MSGTIMER
        JSR     LOSELIFE
        PULS    X,Y
        LEAS    1,S
        PULS    Y,PC
.enemyhit:
        LDB     D_X,Y
        STB     <ZB
        LDB     D_Y,Y
        STB     <ZC
        JSR     MARKDIRTY
        LDY     2,S
        LDX     ,S
        JSR     RESPAWN
        PULS    X,Y
        LDA     #2*TICKHZ
        STA     D_INVULN,Y
        LDA     #30
        STA     D_THINK,Y
.dnext:
        LEAY    D_SIZE,Y
        INC     CDID
        DEC     ,S
        BNE     .dlp
        LEAS    1,S
        PULS    Y
.ret:
        RTS
