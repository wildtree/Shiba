; =====================================================================
; gfx.asm - 画面まわり (X1)
; =====================================================================
; X1 のグラフィック VRAM は I/O 空間にある。プレーンごとに 16KB で
;   4000h- 青 / 8000h- 赤 / C000h- 緑
; 80 桁・25 行・1 行 8 ラスタのとき、ドット (x, y) のバイトは
;   プレーンの先頭 + (y & 7) * 800h + (y >> 3) * 80 + x / 8
; にある (テキスト VRAM の並びにラスタごとの 800h が付いた形)。
;
; ここでは VRAM のアドレスを「青のプレーンのアドレス」(4000h + オフセット)
; で持ち、赤と緑は上位バイトに 40h / 80h を足して求める。
; 書くときは BC にアドレスを入れて OUT (C),A、読むときは IN A,(C)。
;   色番号のビット 0/1/2 がそれぞれ青/赤/緑のプレーンに対応する
;   (実際の色はパレット (1000h-1200h) で決まる)。
; 色 0 は書き込みゼロのまま = 地面の色にしてあるので、地面は描かなくてよい。
;
; スプライトの形式 (16x8 ドット、64 バイト): tools/art.py の sprite_bytes
; =====================================================================

; ---------------------------------------------------------------------
; GFX_INIT - 画面モードとパレットの設定、GVRAM の消去
; ---------------------------------------------------------------------
GFX_INIT:
        CALL    CRTCINIT
        CALL    SETPAL
        XOR     A                       ; テキストがいつも上
        LD      BC,P_PRI
        OUT     (C),A
        CALL    TEXTCLR
        JP      CLS

; ---------------------------------------------------------------------
; CRTCINIT - CRTC (HD46505) を 80 桁 x 25 行、1 行 8 ラスタにする
;   8255 ポート C の bit6 = 0 (80 桁のドットクロック)、bit5 = 1 (同時書き込みの
;   ための立ち下がりを作れるように)。
; ---------------------------------------------------------------------
CRTCINIT:
        LD      BC,P_PPI_CTL
        LD      A,0x0C                  ; bit6 = 0
        OUT     (C),A
        LD      A,0x0B                  ; bit5 = 1
        OUT     (C),A
        LD      HL,CRTCTBL
        LD      E,0
.lp:
        LD      BC,P_CRTC_A
        OUT     (C),E
        INC     C                       ; 1801h
        LD      A,(HL)
        OUT     (C),A
        INC     HL
        INC     E
        LD      A,E
        CP      14
        JR      C,.lp
        RET

; 0: 水平全体 / 1: 表示桁 / 2: 水平同期位置 / 3: 同期幅 / 4: 垂直全体 /
; 5: 垂直調整 / 6: 表示行 / 7: 垂直同期位置 / 8: インターレース /
; 9: ラスタ数 - 1 / 10, 11: カーソル / 12, 13: 表示開始
CRTCTBL:        DB      CRTC_R0, 80, CRTC_R2, CRTC_R3, CRTC_R4, CRTC_R5, 25, CRTC_R7
                DB      0, 7, 0x20, 0, 0, 0

; ---------------------------------------------------------------------
; SETPAL - パレット (色番号 -> X1 の 8 色)
;   1000h / 1100h / 1200h の bit n が、色 n の 青 / 赤 / 緑 になる。
;   入力 (SETPALHL): HL = 3 バイト (青, 赤, 緑)
; ---------------------------------------------------------------------
SETPAL:
        LD      HL,PALDATA
SETPALHL:
        LD      BC,P_PALB
        LD      A,(HL)
        OUT     (C),A
        INC     HL
        INC     B                       ; 1100h
        LD      A,(HL)
        OUT     (C),A
        INC     HL
        INC     B                       ; 1200h
        LD      A,(HL)
        OUT     (C),A
        RET

; ---------------------------------------------------------------------
; DAMON - 同時書き込みを始める (8255 ポート C bit5 の立ち下がり)
;   このあと I/O を読むまで、I/O への書き込みはすべてグラフィック VRAM に入る
;   (0000h-3FFFh なら 3 プレーンとも)。I/O を読む処理 (VBPOLL など) を
;   はさむと終わるので、その後はもう一度 DAMON する。
; DAMOFF - 終える (I/O を 1 回読む) / bit5 を 1 に戻す
; ---------------------------------------------------------------------
DAMON:
        LD      BC,P_PPI_CTL
        LD      A,0x0B                  ; bit5 = 1
        OUT     (C),A
        DEC     A                       ; 0Ah: bit5 = 0 -> 同時書き込み
        OUT     (C),A
        RET

DAMOFF:
        LD      BC,P_PPI_B
        IN      A,(C)                   ; 読むと終わる
        LD      BC,P_PPI_CTL
        LD      A,0x0B
        OUT     (C),A
        RET

; ---------------------------------------------------------------------
; CLS - GVRAM の 3 プレーンすべてを 0 にする
;   同時書き込みで 0000h-3FFFh に書けば 3 プレーンに入る。あいだで帰線を
;   数える (音も止めない) ので、そのたびに同時書き込みをかけなおす。
; ---------------------------------------------------------------------
CLS:
        XOR     A
        LD      (HUDBG),A               ; HUD の背景は HUDALL が設定しなおす
        LD      HL,0                    ; 書くアドレス
.chunk:
        PUSH    HL
        CALL    VBPOLL
        CALL    DAMON
        POP     BC
        LD      E,0                     ; 256 バイトずつ
        XOR     A
.lp:
        OUT     (C),A
        INC     BC
        DEC     E
        JR      NZ,.lp
        LD      H,B
        LD      L,C
        LD      A,H
        CP      0x40
        JR      C,.chunk
        JP      DAMOFF

; ---------------------------------------------------------------------
; TEXTCLR - テキスト VRAM を空白、属性を 7 (白) にする
;   夜の面の暗がりはテキスト面で作る (night.asm)。ふだんは何も出さない。
; ---------------------------------------------------------------------
TEXTCLR:
        LD      BC,P_TEXT
        LD      DE,0x800
.t:
        LD      A,' '
        OUT     (C),A
        RES     4,B                     ; 3xxxh -> 2xxxh (属性)
        LD      A,7
        OUT     (C),A
        SET     4,B
        INC     BC
        DEC     DE
        LD      A,D
        OR      E
        JR      NZ,.t
        RET

; JPHL - HL へ飛ぶ (CALL JPHL で HL のルーチンを呼ぶ)
JPHL:
        JP      (HL)

; ---------------------------------------------------------------------
; VDOWN - BC を 1 ドット下のアドレスにする (文字の行をまたいでもよい)
;   ラスタは上位バイトの bit3-5。7 から増えるとプレーンのビットに桁が
;   あふれるので、それを戻して 1 文字行 (80 バイト) 進める。
;   壊す: A
; ---------------------------------------------------------------------
VDOWN:
        LD      A,B
        ADD     A,8
        LD      B,A
        AND     0x38
        RET     NZ
        LD      A,C
        ADD     A,80
        LD      C,A
        LD      A,B
        ADC     A,0xC0                  ; -40h (+ 桁上がり)
        LD      B,A
        RET

; ---------------------------------------------------------------------
; VADDR_CELL - マス (x,y) の VRAM アドレス
;   入力: B = セル x (0..29), C = セル y (0..24)
;   出力: HL = VRAM アドレス (青のプレーン)
;   壊す: A, DE
; ---------------------------------------------------------------------
VADDR_CELL:
        LD      H,0
        LD      L,C
        ADD     HL,HL
        LD      DE,ROWADDR
        ADD     HL,DE
        LD      E,(HL)
        INC     HL
        LD      D,(HL)                  ; DE = そのマス行の先頭
        LD      H,0
        LD      L,B
        ADD     HL,HL                   ; x * 2 バイト
        ADD     HL,DE
        RET

; ---------------------------------------------------------------------
; VADDR_PX - ドット位置の VRAM アドレス
;   入力: D = ドット行 (0..199), E = バイト列 (0..79)
;   出力: HL = VRAM アドレス (青のプレーン)
;   壊す: A, BC
; ---------------------------------------------------------------------
VADDR_PX:
        LD      H,0
        LD      L,D
        ADD     HL,HL
        LD      BC,ROWOFS
        ADD     HL,BC
        LD      A,(HL)
        INC     HL
        LD      H,(HL)
        LD      L,A
        LD      B,0
        LD      C,E
        ADD     HL,BC
        RET

; ---------------------------------------------------------------------
; FILLCELL - マス 1 個を模様で塗る
;   入力: HL = VRAM アドレス (マスの左上。マスは文字の行にそろっている)
;         DE = 模様 (6 バイト: 偶数行 p0,p1,p2 / 奇数行 p0,p1,p2)
;   壊す: すべて
; ---------------------------------------------------------------------
FILLCELL:
        LD      (GFX_VA),HL
        EX      DE,HL                   ; HL = 模様
        XOR     A
.plane:
        LD      (GFX_PL),A
        LD      D,(HL)                  ; 偶数行
        INC     HL
        INC     HL
        INC     HL
        LD      E,(HL)                  ; 奇数行
        DEC     HL
        DEC     HL                      ; 次のプレーンの偶数行
        PUSH    HL
        LD      HL,(GFX_VA)
        ADD     A,H
        LD      B,A
        LD      C,L                     ; マスの左は偶数番地なので INC C であふれない
        OUT     (C),D
        INC     C
        OUT     (C),D
        LD      A,B
        ADD     A,8
        LD      B,A
        OUT     (C),E
        DEC     C
        OUT     (C),E
        LD      A,B
        ADD     A,8
        LD      B,A
        OUT     (C),D
        INC     C
        OUT     (C),D
        LD      A,B
        ADD     A,8
        LD      B,A
        OUT     (C),E
        DEC     C
        OUT     (C),E
        LD      A,B
        ADD     A,8
        LD      B,A
        OUT     (C),D
        INC     C
        OUT     (C),D
        LD      A,B
        ADD     A,8
        LD      B,A
        OUT     (C),E
        DEC     C
        OUT     (C),E
        LD      A,B
        ADD     A,8
        LD      B,A
        OUT     (C),D
        INC     C
        OUT     (C),D
        LD      A,B
        ADD     A,8
        LD      B,A
        OUT     (C),E
        DEC     C
        OUT     (C),E
        POP     HL
        LD      A,(GFX_PL)
        ADD     A,0x40
        CP      0xC0
        JR      C,.plane
        RET

; ---------------------------------------------------------------------
; EDGECELL - なわばりの縁取りを描く (色は 1 番 = 青のプレーンだけ)
;   入力: HL = VRAM アドレス, A = 縁のビット
;         bit0 上 / bit1 下 / bit2 左 / bit3 右
; ---------------------------------------------------------------------
EDGECELL:
        OR      A
        RET     Z
        LD      (GFX_EDGE),A
        LD      (GFX_VA),HL
        XOR     A
.plane:
        LD      (GFX_PL),A
        ; このプレーンでの縁の色のビット (色 1 = 青のプレーンだけ 1)
        OR      A
        LD      A,0xFF
        JR      Z,.full
        XOR     A
.full:
        LD      (GFX_EV),A              ; 行全体の値
        LD      E,A
        ; --- 上の辺 ---
        LD      A,(GFX_EDGE)
        BIT     0,A
        JR      Z,.notop
        CALL    .base
        OUT     (C),E
        INC     C
        OUT     (C),E
.notop:
        ; --- 下の辺 (ラスタ 7) ---
        LD      A,(GFX_EDGE)
        BIT     1,A
        JR      Z,.nobot
        CALL    .base
        LD      A,B
        ADD     A,7*8
        LD      B,A
        OUT     (C),E
        INC     C
        OUT     (C),E
.nobot:
        ; --- 左の辺 (各行の bit7) ---
        LD      A,(GFX_EDGE)
        BIT     2,A
        JR      Z,.noleft
        CALL    .base
        LD      D,0x80
        CALL    .side
.noleft:
        ; --- 右の辺 (各行の bit0) ---
        LD      A,(GFX_EDGE)
        BIT     3,A
        JR      Z,.noright
        CALL    .base
        INC     C
        LD      D,0x01
        CALL    .side
.noright:
        LD      A,(GFX_PL)
        ADD     A,0x40
        CP      0xC0
        JR      C,.plane
        RET
; BC = このプレーンのマスの左上
.base:
        LD      HL,(GFX_VA)
        LD      A,(GFX_PL)
        ADD     A,H
        LD      B,A
        LD      C,L
        RET
; 8 行の bit D を E (FF = 立てる / 0 = 消す) に
.side:
        LD      H,8
.sl:
        IN      A,(C)
        OR      D
        BIT     0,E
        JR      NZ,.sput
        XOR     D
.sput:
        OUT     (C),A
        LD      A,B
        ADD     A,8
        LD      B,A
        DEC     H
        JR      NZ,.sl
        RET

; ---------------------------------------------------------------------
; DRAWSPR - 16x8 のスプライトを重ねて描く
;   入力: IX = 絵 (64 バイト), A = 体の色 (0..7), D = ドット行, E = バイト列
;   8 行ぶんのアドレス (文字の行をまたぐことがある) を先に SPRROWS に作り、
;   プレーンごとの展開したルーチン (gen_spr.asm) で「読む・AND・OR・書く」。
;   壊す: AF, BC, DE, HL, IX (IY は保つ)
; ---------------------------------------------------------------------
DRAWSPR:
        CALL    VBPOLL
        LD      (GFX_COL),A
        PUSH    IY
        ; SPRROWS[r] = ROWOFS[D + r] + E
        LD      H,0
        LD      L,D
        ADD     HL,HL
        LD      BC,ROWOFS
        ADD     HL,BC
        LD      IY,SPRROWS
        LD      D,8
        LD      B,0                     ; 行の左が xxFFh になったら 1 以上
.rows:
        LD      A,(HL)
        INC     HL
        ADD     A,E
        LD      (IY+0),A
        LD      C,A
        LD      A,(HL)
        INC     HL
        ADC     A,0
        LD      (IY+1),A
        INC     C
        JR      NZ,.nff
        INC     B
.nff:
        INC     IY
        INC     IY
        DEC     D
        JR      NZ,.rows
        LD      IY,SPRROWS
        ; ふつうは色ごとのルーチン (3 プレーンまとめて。E000h- の gen_sprc.asm)
        LD      A,B
        OR      A
        JR      NZ,.planes
        LD      A,(GFX_COL)
        AND     7
        ADD     A,A
        LD      L,A
        LD      H,0
        LD      DE,SPRCTBL
        ADD     HL,DE
        LD      A,(HL)
        INC     HL
        LD      H,(HL)
        LD      L,A
        CALL    JPHL
        POP     IY
        RET
.planes:
        ; 行の左が xxFFh のときは右のバイトで上位が変わるので、プレーンごとに描く
        ; --- 青: 下地 = 輪郭 | 白 ---
        LD      H,0x00
        LD      A,(GFX_COL)
        RRCA
        JR      NC,.p0n
        CALL    SPRB0
        JR      .pl1
.p0n:   CALL    SPRN0
.pl1:
        ; --- 赤: 下地 = 白 ---
        LD      H,0x40
        LD      A,(GFX_COL)
        BIT     1,A
        JR      Z,.p1n
        CALL    SPRB1
        JR      .pl2
.p1n:   CALL    SPRN1
.pl2:
        ; --- 緑: 下地 = 白 ---
        LD      H,0x80
        LD      A,(GFX_COL)
        BIT     2,A
        JR      Z,.p2n
        CALL    SPRB1
        JR      .done
.p2n:   CALL    SPRN1
.done:
        POP     IY
        RET


; ---------------------------------------------------------------------
; BLITOPQ2 / BLITOPQ4 - 透明なしの絵をそのまま流し込む
;   入力: HL = 絵 (プレーン 0,1,2 の順に 8 行 x 2 or 4 バイト)
;         DE = 書き込み先 VRAM (左上)
;   壊す: すべて
; ---------------------------------------------------------------------
;   車と道路のマスはいつも文字の行にそろっている (ラスタ 0 から始まる) ので、
;   そのときは展開したルーチン (gen_spr.asm の OPQPL2 / OPQPL4) で描く。
;   そろっていないとき (HUD の顔など) だけ、行をまたぐのを直しながら描く。
; ---------------------------------------------------------------------
BLITOPQ2:
        CALL    VBPOLL
        LD      A,D
        AND     0x38
        LD      A,2
        JR      NZ,BLITOPQ
        PUSH    IX                      ; 車を描くループは IX を使っている
        LD      IX,OPQPL2
        JR      BLITFAST
BLITOPQ4:
        CALL    VBPOLL
        LD      A,D
        AND     0x38
        LD      A,4
        JR      NZ,BLITOPQ
        PUSH    IX
        LD      IX,OPQPL4
; BLITFAST - 3 プレーンぶん IX のルーチンを呼ぶ (HL = 絵, DE = VRAM)
;   呼ぶ前に IX をスタックに積んでおくこと (ここで戻す)
BLITFAST:
        LD      (OPQ_VA),DE
        CALL    JPIX                    ; 青
        LD      DE,(OPQ_VA)
        LD      A,D
        ADD     A,0x40
        LD      D,A
        CALL    JPIX                    ; 赤
        LD      DE,(OPQ_VA)
        LD      A,D
        ADD     A,0x80
        LD      D,A
        CALL    JPIX                    ; 緑
        POP     IX
        RET
; BLITOPQ - 文字の行にそろっていないとき。A = 幅 (バイト)
BLITOPQ:
        PUSH    AF
        CALL    VBPOLL
        POP     AF
        LD      (OPQ_W),A
        LD      (OPQ_VA),DE
        XOR     A
.plane:
        LD      (OPQ_PL),A
        LD      DE,(OPQ_VA)
        ADD     A,D
        LD      B,A
        LD      C,E
        LD      D,8
.row:
        PUSH    BC
        LD      A,(OPQ_W)
        LD      E,A
.byte:
        LD      A,(HL)
        OUT     (C),A
        INC     HL
        INC     BC
        DEC     E
        JR      NZ,.byte
        POP     BC
        CALL    VDOWN
        DEC     D
        JR      NZ,.row
        LD      A,(OPQ_PL)
        ADD     A,0x40
        CP      0xC0
        JR      C,.plane
        RET

; ---------------------------------------------------------------------
; ROADWHITE - 道路の白線だけを今の絵に重ねる (なわばりの上の道路)
;   入力: HL = 白線のマスク (8 行 x 2 バイト), DE = VRAM (左上)
;   白線のビットを 3 プレーンとも 1 にする = 色 7。
;   壊す: すべて
; ---------------------------------------------------------------------
ROADWHITE:
        LD      (OPQ_VA),DE
        LD      (OPQ_SRC),HL
        XOR     A
.plane:
        LD      (OPQ_PL),A
        LD      HL,(OPQ_VA)
        ADD     A,H
        LD      B,A
        LD      C,L
        LD      HL,(OPQ_SRC)
        LD      D,8
.row:
        IN      A,(C)
        OR      (HL)
        OUT     (C),A
        INC     HL
        INC     C
        IN      A,(C)
        OR      (HL)
        OUT     (C),A
        INC     HL
        DEC     C
        LD      A,B
        ADD     A,8
        LD      B,A
        DEC     D
        JR      NZ,.row
        LD      A,(OPQ_PL)
        ADD     A,0x40
        CP      0xC0
        JR      C,.plane
        RET

; ---------------------------------------------------------------------
; BLITOPQW - 不透明な 32x8 の絵を左から A バイトだけ描く (画面端のクリップ用)
;   入力: HL = 絵 (1 行 4 バイト), DE = VRAM, A = 1..4
; ---------------------------------------------------------------------
BLITOPQW:
        PUSH    AF
        CALL    VBPOLL
        POP     AF
        LD      (OPQ_W),A
        LD      (OPQ_VA),DE
        XOR     A
.plane:
        LD      (OPQ_PL),A
        LD      DE,(OPQ_VA)
        ADD     A,D
        LD      B,A
        LD      C,E
        LD      D,8
.row:
        PUSH    BC
        PUSH    HL
        LD      A,(OPQ_W)
        LD      E,A
.byte:
        LD      A,(HL)
        OUT     (C),A
        INC     HL
        INC     BC
        DEC     E
        JR      NZ,.byte
        POP     HL
        LD      BC,4                    ; 絵は 1 行 4 バイト
        ADD     HL,BC
        POP     BC
        CALL    VDOWN
        DEC     D
        JR      NZ,.row
        LD      A,(OPQ_PL)
        ADD     A,0x40
        CP      0xC0
        JR      C,.plane
        RET

; ---------------------------------------------------------------------
; DRAWCHAR - 8x8 の文字を描く (背景は塗りつぶす)
;   入力: A = 文字 (ASCII), B = バイト列 (0..79), C = ドット行 (0..192)
;         GFX_COL = 色
;   壊す: すべて
; ---------------------------------------------------------------------
DRAWCHAR:
        CALL    VBPOLL
        PUSH    BC
        CALL    FONTADDR
        LD      (GFX_SRC),HL
        POP     BC
        LD      D,C
        LD      E,B
        ; 背景色: HUD (右側) なら HUDBG、それ以外は 0
        LD      A,(HUDBG)
        OR      A
        JR      Z,.bgset
        LD      A,E
        CP      HUD_X
        LD      A,0
        JR      C,.bgset
        LD      A,(HUDBG)
.bgset:
        LD      (GFX_BGT),A
        CALL    VADDR_PX
        LD      (GFX_VA),HL
        LD      A,(GFX_COL)
        LD      (GFX_TMP),A
        XOR     A
.plane:
        LD      (GFX_PL),A
        LD      HL,(GFX_VA)
        ADD     A,H
        LD      B,A
        LD      C,L
        LD      HL,(GFX_SRC)
        LD      D,8
        ; 文字色と背景色のこのプレーンのビットで 4 通り
        LD      A,(GFX_BGT)
        AND     1
        JR      NZ,.bg1
        LD      A,(GFX_TMP)
        AND     1
        JR      Z,.zero
        JR      .ink
.bg1:
        LD      A,(GFX_TMP)
        AND     1
        JR      NZ,.full
.inv:                                   ; 背景だけ: 字の形を抜く
        LD      A,(HL)
        CPL
        OUT     (C),A
        INC     HL
        CALL    VDOWN
        DEC     D
        JR      NZ,.inv
        JR      .next
.full:                                  ; 文字も背景も: 全部 1
        LD      A,0xFF
        OUT     (C),A
        CALL    VDOWN
        DEC     D
        JR      NZ,.full
        JR      .next
.ink:
        LD      A,(HL)
        OUT     (C),A
        INC     HL
        CALL    VDOWN
        DEC     D
        JR      NZ,.ink
        JR      .next
.zero:
        XOR     A
        OUT     (C),A
        CALL    VDOWN
        DEC     D
        JR      NZ,.zero
.next:
        LD      A,(GFX_TMP)
        SRL     A
        LD      (GFX_TMP),A
        LD      A,(GFX_BGT)
        SRL     A
        LD      (GFX_BGT),A
        LD      A,(GFX_PL)
        ADD     A,0x40
        CP      0xC0
        JR      C,.plane
        RET

; ---------------------------------------------------------------------
; FONTADDR - 文字コードからグリフ (8 バイト) のアドレス
;   入力: A = 文字 (ASCII)
;   出力: HL
; ---------------------------------------------------------------------
FONTADDR:
        SUB     32
        JR      NC,.ge
        XOR     A
.ge:
        CP      FONT_COUNT
        JR      C,.lt
        XOR     A
.lt:
        LD      L,A
        LD      H,0
        ADD     HL,HL
        ADD     HL,HL
        ADD     HL,HL
        LD      DE,FONTDATA
        ADD     HL,DE
        RET

; ---------------------------------------------------------------------
; DRAWSTR - 0 終端の文字列を描く
;   入力: HL = 文字列, B = バイト列, C = ドット行, GFX_COL = 色
; ---------------------------------------------------------------------
DRAWSTR:
        LD      A,(HL)
        OR      A
        RET     Z
        PUSH    HL
        PUSH    BC
        CALL    DRAWCHAR
        POP     BC
        POP     HL
        INC     HL
        INC     B
        LD      A,B
        CP      80
        RET     NC
        JR      DRAWSTR

; ---------------------------------------------------------------------
; NUMSTR - 16bit の値を 10 進文字列にする (右詰め、上位はスペース)
;   入力: HL = 値, DE = 書き込み先, B = 桁数
;   出力: DE の先に 0 終端の文字列
; ---------------------------------------------------------------------
NUMSTR:
        PUSH    DE
        LD      C,B
        LD      A,E
        ADD     A,C
        LD      E,A
        JR      NC,.n1
        INC     D
.n1:
        XOR     A
        LD      (DE),A                  ; 終端
.loop:
        DEC     DE
        CALL    DIV10                   ; HL /= 10, A = 余り  (DE は保たれる)
        ADD     A,'0'
        LD      (DE),A
        DEC     C
        JR      Z,.done
        LD      A,H
        OR      L
        JR      NZ,.loop
.pad:
        DEC     DE
        LD      A,' '
        LD      (DE),A
        DEC     C
        JR      NZ,.pad
.done:
        POP     DE
        RET

; ---------------------------------------------------------------------
; DIV10 - HL / 10 -> HL, 余り -> A   (DE は保つ)
; ---------------------------------------------------------------------
DIV10:
        PUSH    BC                      ; 呼び出し側は C を桁数に使っている
        LD      B,16
        LD      C,0
.lp:
        ADD     HL,HL                   ; 上位ビットを CY に押し出す
        RL      C                       ; 余り = 余り*2 + CY
        LD      A,C
        SUB     10
        JR      C,.skip
        LD      C,A
        INC     L                       ; 商のビットを立てる
.skip:
        DJNZ    .lp
        LD      A,C
        POP     BC
        RET

; ---------------------------------------------------------------------
; HEXB - A を 16 進 2 桁にして (DE) に書く (デバッグ用)
; ---------------------------------------------------------------------
HEXB:
        LD      C,A
        RRCA
        RRCA
        RRCA
        RRCA
        CALL    .nib
        LD      A,C
.nib:
        AND     0x0F
        ADD     A,'0'
        CP      '9'+1
        JR      C,.put
        ADD     A,7
.put:
        LD      (DE),A
        INC     DE
        RET

; ---------------------------------------------------------------------
; VPAINT - 長方形のうちマスクのビットだけを色で塗る (ほかのビットはそのまま)
;   入力: HL = VRAM (左上), D = 行数, E = 幅 (バイト), A = 色, C = マスク
;   新しい値 = ((今の値 xor V) and not マスク) xor V   (V = そのプレーンで 00 / FF)
;   壊す: すべて
; ---------------------------------------------------------------------
VPAINT:
        LD      (VP_COL),A
        LD      A,C
        CPL
        LD      (VP_NMASK),A
        LD      (GFX_VA),HL
        LD      A,D
        LD      (VP_ROWS),A
        LD      A,E
        LD      (VP_W),A
        XOR     A
.plane:
        LD      (GFX_PL),A
        LD      A,(VP_COL)
        RRCA
        LD      (VP_COL),A
        SBC     A,A                     ; このプレーンのビット -> 00 / FF
        LD      H,A
        LD      A,(VP_NMASK)
        LD      L,A
        LD      DE,(GFX_VA)
        LD      A,(GFX_PL)
        ADD     A,D
        LD      D,A
        LD      A,(VP_ROWS)
.row:
        PUSH    AF
        PUSH    DE
        LD      B,D
        LD      C,E
        LD      A,(VP_W)
        LD      D,A
.byte:
        IN      A,(C)
        XOR     H
        AND     L
        XOR     H
        OUT     (C),A
        INC     BC
        DEC     D
        JR      NZ,.byte
        POP     BC
        CALL    VDOWN
        LD      D,B
        LD      E,C
        CALL    VBPOLL                  ; 大きな長方形は数フレームかかる
        POP     AF
        DEC     A
        JR      NZ,.row
        LD      A,(GFX_PL)
        ADD     A,0x40
        CP      0xC0
        JR      C,.plane
        RET
