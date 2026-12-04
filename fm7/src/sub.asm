; =====================================================================
; sub.asm - サブ CPU (表示サブシステム) で動かす描画プログラム
; =====================================================================
; メイン CPU がサブシステムのコマンド 3Fh (MOVE 91h) でサブの C000h- に
; 写し、CALL 93h で呼ぶ。呼ばれたらもう ROM のコマンド待ちには戻らない。
;
; サブ側のメモリ:
;   0000h-3FFFh VRAM 青 / 4000h- 赤 / 8000h- 緑 (1 行 80 バイト、左が MSB)
;   C000h-      このプログラム
;   RING-RINGEND  コマンドの待ち行列
;   CF00h-CFFFh スタック (S = D000h から下へ)
;   D000h-D37Fh ROM の作業域 (さわらない。20ms ごとの NMI で ROM が使う)
;   D380h-D3FFh 共有 RAM (メインからは FC80h-FCFFh。メインがサブを HALT して書く)
; DP は D0h のままにしておく (ROM の NMI ハンドラが DP 相対で D009h-D01Bh を書く)。
;
; メインとの約束 (共有 RAM):
;   D382h  パケットの長さ (0 = 空き)。メインは 0 のときだけ書く
;   D383h- パケット (コマンドの並び)
; サブはパケットを待ち行列へ写して D382h を 0 にし、あとは自分の速さで描く。
;
; コマンド (先頭 1 バイト。row = ドット行 0..199, col = バイト列 0..79):
;   01 CLS
;   02 FILL  row col e0 e1 e2 o0 o1 o2      16x8 を偶数行 e / 奇数行 o の模様で
;   03 SPR   row col color d[48]           16x8 スプライト (art.py の形)
;   04 OPQ   row col w h d[w*h*3]          透明なしの絵 (プレーンごとに h 行 x w)
;   05 EDGE  row col bits                  なわばりの縁 (色 1。bit0 上 1 下 2 左 3 右)
;   06 ROADW row col m[16]                 白線 (3 プレーンとも OR)
;   07 CHAR  row col fg bg g[8]            8x8 の文字 (背景も塗る)
;   08 PAINT row col h w color mask        マスクのビットだけ色で塗る
;   09 RECT  row col w h color             長方形を塗る
;   0A FRAME row col w h color             1 ドットの枠 (色のビットを立てる / 消す)
;   0B BLIT1 row col w h color d[w*h]      1 ビットの絵を重ねる
;   0C TXT   row col fg sh flags g[8]      影つき・横 2 倍の文字 (背景は残す)
;   0D NIGHT row col level parity          夜の暗がり (2 = 全部 / 1 = 8x8 の市松 / 0 = なし)
;                                          row = FFh なら暗がりの表を全部消す
;   0E BAR   row col d[54]                 HUD の帯 (18 バイト x 3 プレーン を 5 行)
;   0F DEF   slot w d[w*8*3]               絵を置き場に覚える (プレーンごとに 8 行 x w)
;   10 IMG   row col slot w                覚えた絵を描く (透明なし、8 行、幅 w <= 4)
;
; 絵の置き場: VRAM の見えないところ (各プレーンの 3E80h-3FFFh, 640x200 の
; うしろの 384 バイト) に 4 バイト x 8 行の置き場が 12 個。車 8 つと道路 4 つを
; 覚えておき、毎フレームの車は 5 バイトのコマンドで描く (CLS で消えるので
; メインは CLS のたびに送りなおす)
; VRAM をさわるあいだは D409h を読んで (アクセス ON) から、書いて戻す (OFF)。
;
; 夜の暗がり: NIGHT で受けたマスの暗さを表 (NMASK, 30 x 25) に持っておき、
; フィールドに描くコマンドのあとで、描いたマスのうち暗いところを塗りなおす
; (PC-8801 / X1 版のテキスト面の重ね合わせの代わり)。描くマスがすべて真っ暗なら
; 描かずに飛ばす。暗いマスが 1 つもないあいだ (NIGHTON = 0) は何もしない。
; =====================================================================

SH_LEN          EQU 0xD382
SH_DATA         EQU 0xD383
IO_READY        EQU 0xD40A          ; 読むと READY (BUSY を下ろす)
IO_VRAM         EQU 0xD409          ; 読むと VRAM アクセス ON / 書くと OFF
NMW             EQU 30              ; 暗がりの表: 30 マス x 25 行 (1 マス 1 バイト)
NMH             EQU 25
NMASK           EQU SUBEND          ; プログラムのうしろ (イメージには入れない)
RING            EQU NMASK + NMW * NMH
RINGEND         EQU 0xCF00

        ORG     0xC000
SUBENTRY:
        ORCC    #0x50               ; 割り込みは使わない (NMI だけは ROM のまま)
        LDS     #0xD000
        LDX     #RING
        STX     RPTR
        STX     WPTR
        LBSR    NCLEAR
        LDA     #0
        STA     SH_LEN
        LDA     IO_READY
; ---------------------------------------------------------------------
; メインループ: パケットを受け取り、待ち行列のコマンドを 1 つずつ実行する
;   BUSY: メインが HALT すると立つ。パケットを受け取って D382h を 0 にしてから
;   D40Ah を読んで下ろす (= 次のパケットを書いてよい)。メインはそれを見て待つ
; ---------------------------------------------------------------------
LOOP:
        LDB     SH_LEN
        BNE     .pkt
        LDA     IO_READY            ; 空いている (メインが HALT で立てた BUSY を下ろす)
        BRA     .run
.pkt:
        ; 待ち行列に入るか: WPTR + B が RINGEND を越えるなら、空になるまで待って先頭へ
        LDX     WPTR
        ABX
        CMPX    #RINGEND
        BLS     .fits
        LDX     RPTR
        CMPX    WPTR
        BNE     .run                ; まだ残っている: 先に描く
        LDX     #RING
        STX     RPTR
        STX     WPTR
.fits:
        LDX     WPTR
        PSHS    X,B
        LDU     #SH_DATA
.cp:
        LDA     ,U+
        STA     ,X+
        DECB
        BNE     .cp
        STX     WPTR
        PULS    X,B                 ; 検査用: 受け取り終えたパケットの場所と長さと番号
        STX     PKTST
        STB     PKTLN
        INC     PKTNO
        LDA     #0
        STA     SH_LEN              ; 受け取った
        LDA     IO_READY            ; メインは次を書ける
.run:
        LDX     RPTR
        CMPX    WPTR
        BEQ     LOOP
        LDB     ,X+                 ; コマンド
        CMPB    #NCMD
        BHS     .bad
        LDA     IO_VRAM             ; VRAM アクセス ON
        TST     NIGHTON
        BNE     .night
        ASLB
        LDU     #CMDTBL
        JSR     [B,U]               ; X = 引数。終わったら引数のうしろを指す
.done:
        STX     RPTR
        STA     IO_VRAM             ; OFF (書けば何でもよい)
        BRA     LOOP
.night:
        STX     ARGP
        STB     CMDNO
        LBSR    NRECT               ; 描くマスの範囲
        BEQ     .nplain
        LBSR    NSKIP               ; すべて真っ暗なら X = 引数のうしろ、C = 1
        BCS     .done
.nplain:
        LDX     ARGP
        LDB     CMDNO
        ASLB
        LDU     #CMDTBL
        JSR     [B,U]
        STX     RPTR
        LDA     NRVALID
        BEQ     .noff
        LBSR    NREDARK             ; 描いたマスの暗がりを塗りなおす
.noff:
        STA     IO_VRAM
        BRA     LOOP
.bad:
        LDX     WPTR                ; 知らないコマンド: 残りを捨てる
        STX     RPTR
        BRA     LOOP

CMDTBL:
        DW      C_NOP, C_CLS, C_FILL, C_SPR, C_OPQ, C_EDGE, C_ROADW, C_CHAR
        DW      C_PAINT, C_RECT, C_FRAME, C_BLIT1, C_TXT, C_NIGHT, C_BAR
        DW      C_DEF, C_IMG
NCMD            EQU 17
SLOTS           EQU 0x3E80          ; 絵の置き場 (青。赤 / 緑は +4000h / +8000h)

C_NOP:
        RTS

; ---------------------------------------------------------------------
; 共通: ARGRC - X の row col を読んで U = 青のアドレス、X を 2 進める
;   壊す: A, B
; ---------------------------------------------------------------------
ARGRC:
        LDA     ,X+
        LDB     #80
        MUL
        ADDB    ,X+
        ADCA    #0
        TFR     D,U
        RTS

; PLANEV - 色 COLOR のプレーン PL (0..2) のビットを 00 / FF で A に。壊す: B
PLANEV:
        LDA     COLOR
        LDB     PL
        BEQ     .s
.sh:
        LSRA
        DECB
        BNE     .sh
.s:
        ANDA    #1
        NEGA                        ; 1 -> FF, 0 -> 00
        RTS

; PLADDR - U (青のアドレス) にプレーン PL の足し分を足したものを Y に。壊す: D
PLADDR:
        LDB     PL
        LDA     #0x40
        MUL                         ; D = PL * 40h -> 上位バイトに足す
        TFR     B,A
        CLRB
        LEAY    D,U
        RTS

; ---------------------------------------------------------------------
; 01 CLS
; ---------------------------------------------------------------------
C_CLS:
        PSHS    X
        LDX     #0
        LDD     #0
.lp:
        STD     ,X++
        STD     ,X++
        STD     ,X++
        STD     ,X++
        CMPX    #0xC000
        BLO     .lp
        PULS    X,PC

; ---------------------------------------------------------------------
; 02 FILL row col e0 e1 e2 o0 o1 o2
; ---------------------------------------------------------------------
C_FILL:
        BSR     ARGRC
        LDY     #0
        BSR     .plane
        LEAX    1,X
        LDY     #0x4000
        BSR     .plane
        LEAX    1,X
        LDY     #0x8000
        BSR     .plane
        LEAX    4,X
        RTS
.plane:
        PSHS    U
        TFR     U,D
        LEAU    D,Y
        LDA     ,X
        LDB     ,X
        STD     ,U
        STD     160,U
        STD     320,U
        STD     480,U
        LDA     3,X
        LDB     3,X
        STD     80,U
        STD     240,U
        STD     400,U
        STD     560,U
        PULS    U,PC

; ---------------------------------------------------------------------
; 03 SPR row col color d[48]
;   d は 1 バイト列ごとに (マスク, 青の下地, 赤緑の下地)。体のビットは
;   マスク and not (下地のどちらか)。色に合わせて SPRW に
;   (反転マスク, OR青, OR赤, OR緑) x 16 を作ってから描く。
; ---------------------------------------------------------------------
C_SPR:
        LDA     2,X                 ; 色
        CLRB
        LSRA
        BCC     .c0
        COMB
.c0:
        STB     CM0
        CLRB
        LSRA
        BCC     .c1
        COMB
.c1:
        STB     CM1
        CLRB
        LSRA
        BCC     .c2
        COMB
.c2:
        STB     CM2
        PSHS    X
        LEAX    3,X
        LDY     #SPRW
        LDA     #16
        STA     CNT
.mk:
        LDA     1,X
        ORA     2,X
        COMA
        ANDA    ,X                  ; 体
        STA     TMP0
        ANDA    CM0
        ORA     1,X
        STA     1,Y                 ; OR青
        LDA     TMP0
        ANDA    CM1
        ORA     2,X
        STA     2,Y                 ; OR赤
        LDA     TMP0
        ANDA    CM2
        ORA     2,X
        STA     3,Y                 ; OR緑
        LDA     ,X
        COMA
        STA     ,Y                  ; 反転マスク
        LEAX    3,X
        LEAY    4,Y
        DEC     CNT
        BNE     .mk
        PULS    X
        LBSR    ARGRC
        LEAX    49,X                ; 色と絵のうしろへ
        PSHS    X
        LDX     #SPRW
        LDA     #8
        STA     CNT
.row:
        BSR     .byte
        LEAU    1,U
        BSR     .byte
        LEAU    79,U
        DEC     CNT
        BNE     .row
        PULS    X,PC
.byte:
        LDB     ,X
        CMPB    #0xFF
        BEQ     .skip
        LDA     ,U
        ANDA    ,X
        ORA     1,X
        STA     ,U
        LDA     0x4000,U
        ANDA    ,X
        ORA     2,X
        STA     0x4000,U
        LDA     0x8000,U
        ANDA    ,X
        ORA     3,X
        STA     0x8000,U
.skip:
        LEAX    4,X
        RTS

; ---------------------------------------------------------------------
; 04 OPQ row col w h d[w*h*3]
; ---------------------------------------------------------------------
C_OPQ:
        LBSR    ARGRC
        LDA     ,X+
        STA     WID
        LDA     ,X+
        STA     HGT
        CLR     PL
.pl:
        LBSR    PLADDR              ; Y = このプレーンの左上
        LDA     HGT
        STA     CNT
.row:
        PSHS    Y
        LDB     WID
.b:
        LDA     ,X+
        STA     ,Y+
        DECB
        BNE     .b
        PULS    Y
        LEAY    80,Y
        DEC     CNT
        BNE     .row
        INC     PL
        LDA     PL
        CMPA    #3
        BLO     .pl
        RTS

; ---------------------------------------------------------------------
; 05 EDGE row col bits  (色 1 = 青だけ。赤と緑は消す)
; ---------------------------------------------------------------------
C_EDGE:
        LBSR    ARGRC
        LDA     ,X+
        STA     TMP0
        CLR     PL
.pl:
        LBSR    PLADDR
        LDA     PL
        BEQ     .set
        CLRA
        BRA     .v
.set:
        LDA     #0xFF
.v:
        STA     TMP1                ; このプレーンの縁の値
        LDB     TMP0
        BITB    #1
        BEQ     .nt
        STA     ,Y
        STA     1,Y
.nt:
        BITB    #2
        BEQ     .nb
        STA     560,Y
        STA     561,Y
.nb:
        BITB    #4
        BEQ     .nl
        PSHS    Y
        LDB     #8
.l:
        LDA     ,Y
        ORA     #0x80
        TST     TMP1
        BNE     .l1
        ANDA    #0x7F
.l1:
        STA     ,Y
        LEAY    80,Y
        DECB
        BNE     .l
        PULS    Y
.nl:
        LDB     TMP0
        BITB    #8
        BEQ     .nr
        PSHS    Y
        LDB     #8
.r:
        LDA     1,Y
        ORA     #0x01
        TST     TMP1
        BNE     .r1
        ANDA    #0xFE
.r1:
        STA     1,Y
        LEAY    80,Y
        DECB
        BNE     .r
        PULS    Y
.nr:
        INC     PL
        LDA     PL
        CMPA    #3
        BLO     .pl
        RTS

; ---------------------------------------------------------------------
; 06 ROADW row col m[16]  (白線のビットを 3 プレーンとも 1 に)
; ---------------------------------------------------------------------
C_ROADW:
        LBSR    ARGRC
        LDB     #8
.row:
        LDA     ,X
        ORA     ,U
        STA     ,U
        LDA     ,X
        ORA     0x4000,U
        STA     0x4000,U
        LDA     ,X+
        ORA     0x8000,U
        STA     0x8000,U
        LDA     ,X
        ORA     1,U
        STA     1,U
        LDA     ,X
        ORA     0x4001,U
        STA     0x4001,U
        LDA     ,X+
        ORA     0x8001,U
        STA     0x8001,U
        LEAU    80,U
        DECB
        BNE     .row
        RTS

; ---------------------------------------------------------------------
; 07 CHAR row col fg bg g[8]  (8x8。背景も塗る)
; ---------------------------------------------------------------------
C_CHAR:
        LBSR    ARGRC
        LDA     ,X+
        STA     COLOR               ; 文字の色
        LDA     ,X+
        STA     COLOR2              ; 背景の色
        CLR     PL
.pl:
        LBSR    PLADDR
        LBSR    PLANEV
        STA     TMP0                ; 文字のビット (00/FF)
        LDA     COLOR
        PSHS    A
        LDA     COLOR2
        STA     COLOR
        LBSR    PLANEV
        STA     TMP1                ; 背景のビット
        PULS    A
        STA     COLOR
        PSHS    X
        LDB     #8
.row:
        LDA     ,X+                 ; 字の形
        ANDA    TMP0
        STA     CM0
        LDA     -1,X
        COMA
        ANDA    TMP1
        ORA     CM0
        STA     ,Y
        LEAY    80,Y
        DECB
        BNE     .row
        PULS    X
        INC     PL
        LDA     PL
        CMPA    #3
        BLO     .pl
        LEAX    8,X
        RTS

; ---------------------------------------------------------------------
; 08 PAINT row col h w color mask
;   新しい値 = ((今の値 xor V) and not マスク) xor V
; ---------------------------------------------------------------------
C_PAINT:
        LBSR    ARGRC
        LDA     ,X+
        STA     HGT
        LDA     ,X+
        STA     WID
        LDA     ,X+
        STA     COLOR
        LDA     ,X+
        COMA
        STA     TMP1                ; not マスク
        CLR     PL
.pl:
        LBSR    PLADDR
        LBSR    PLANEV
        STA     TMP0                ; V
        LDA     HGT
        STA     CNT
.row:
        PSHS    Y
        LDB     WID
.b:
        LDA     ,Y
        EORA    TMP0
        ANDA    TMP1
        EORA    TMP0
        STA     ,Y+
        DECB
        BNE     .b
        PULS    Y
        LEAY    80,Y
        DEC     CNT
        BNE     .row
        INC     PL
        LDA     PL
        CMPA    #3
        BLO     .pl
        RTS

; ---------------------------------------------------------------------
; 09 RECT row col w h color
; ---------------------------------------------------------------------
C_RECT:
        LBSR    ARGRC
        LDA     ,X+
        STA     WID
        LDA     ,X+
        STA     HGT
        LDA     ,X+
        STA     COLOR
        CLR     PL
.pl:
        LBSR    PLADDR
        LBSR    PLANEV
        STA     TMP0
        LDA     HGT
        STA     CNT
.row:
        PSHS    Y
        LDB     WID
        LDA     TMP0
.b:
        STA     ,Y+
        DECB
        BNE     .b
        PULS    Y
        LEAY    80,Y
        DEC     CNT
        BNE     .row
        INC     PL
        LDA     PL
        CMPA    #3
        BLO     .pl
        RTS

; OPBITS - A のビットを (Y) で、SETP が 0 でなければ立て、0 なら消す。壊す: A
OPBITS:
        TST     SETP
        BEQ     .clr
        ORA     ,Y
        STA     ,Y
        RTS
.clr:
        COMA
        ANDA    ,Y
        STA     ,Y
        RTS

; ---------------------------------------------------------------------
; 0A FRAME row col w h color
; ---------------------------------------------------------------------
C_FRAME:
        LBSR    ARGRC
        LDA     ,X+
        STA     WID
        LDA     ,X+
        STA     HGT
        LDA     ,X+
        STA     COLOR
        CLR     PL
.pl:
        LBSR    PLADDR
        LBSR    PLANEV
        STA     SETP
        ; 上と下の辺
        PSHS    Y
        BSR     .hline
        LDA     HGT
        DECA
        LDB     #80
        MUL
        LDY     ,S
        LEAY    D,Y
        BSR     .hline
        ; 左右の辺
        LDY     ,S
        LEAY    80,Y
        LDA     HGT
        SUBA    #2
        STA     CNT
.v:
        LDA     #0x80
        BSR     OPBITS
        LDB     WID
        DECB
        LEAY    B,Y
        LDA     #0x01
        BSR     OPBITS
        LDB     WID
        DECB
        NEGB
        LEAY    B,Y
        LEAY    80,Y
        DEC     CNT
        BNE     .v
        PULS    Y
        INC     PL
        LDA     PL
        CMPA    #3
        BLO     .pl
        RTS
.hline:
        PSHS    Y
        LDB     WID
.h:
        LDA     #0xFF
        BSR     OPBITS
        LEAY    1,Y
        DECB
        BNE     .h
        PULS    Y,PC

; ---------------------------------------------------------------------
; 0B BLIT1 row col w h color d[w*h]
; ---------------------------------------------------------------------
C_BLIT1:
        LBSR    ARGRC
        LDA     ,X+
        STA     WID
        LDA     ,X+
        STA     HGT
        LDA     ,X+
        STA     COLOR
        CLR     PL
.pl:
        LBSR    PLADDR
        LBSR    PLANEV
        STA     SETP
        PSHS    X
        LDA     HGT
        STA     CNT
.row:
        PSHS    Y
        LDB     WID
.b:
        LDA     ,X+
        BEQ     .z
        BSR     OPBITS
.z:
        LEAY    1,Y
        DECB
        BNE     .b
        PULS    Y
        LEAY    80,Y
        DEC     CNT
        BNE     .row
        INC     PL
        LDA     PL
        CMPA    #3
        BHS     .done
        PULS    X
        BRA     .pl
.done:
        LEAS    2,S                 ; 最後のプレーンの X (データのうしろ) をそのまま使う
        RTS

; ---------------------------------------------------------------------
; 0C TXT row col fg sh flags g[8]
;   flags: bit0 横 2 倍 / bit1 影 (1 ドット右・1 行下)。背景は残す。
;   1 行ぶんを 3 バイトの並び (TXB0..2) に作ってから重ねる。
; ---------------------------------------------------------------------
C_TXT:
        LBSR    ARGRC
        STU     TXU                 ; 青のアドレス (.glyph が U を表引きに使う)
        LDA     ,X+
        STA     COLOR2              ; 字の色
        LDA     ,X+
        STA     TXSH                ; 影の色
        LDA     ,X+
        STA     TXFL
        STX     TXG                 ; 字の形
        CLR     PL
.pl:
        LDU     TXU
        LBSR    PLADDR
        STY     TXVA
        ; 影
        LDA     TXFL
        BITA    #2
        BEQ     .nosh
        LDA     TXSH
        STA     COLOR
        LBSR    PLANEV
        STA     SETP
        LDY     TXVA
        LEAY    80,Y
        LDA     #1
        STA     TXSHIFT
        BSR     .glyph
.nosh:
        LDA     COLOR2
        STA     COLOR
        LBSR    PLANEV
        STA     SETP
        LDY     TXVA
        CLR     TXSHIFT
        BSR     .glyph
        INC     PL
        LDA     PL
        CMPA    #3
        BLO     .pl
        LDX     TXG
        LEAX    8,X
        RTS
; 8 行を Y から重ねる (TXSHIFT = 1 なら 1 ドット右へ)
.glyph:
        LDX     TXG
        LDA     #8
        STA     CNT
.gr:
        LDA     ,X+
        CLR     TXB1
        CLR     TXB2
        LDB     TXFL
        BITB    #1
        BEQ     .narrow
        ; 横 2 倍: 上位 4 ビットと下位 4 ビットをそれぞれ 8 ビットに
        PSHS    A
        LSRA
        LSRA
        LSRA
        LSRA
        LDU     #DBLTBL
        LDB     A,U
        STB     TXB0
        PULS    A
        ANDA    #0x0F
        LDB     A,U
        STB     TXB1
        BRA     .sh
.narrow:
        STA     TXB0
.sh:
        TST     TXSHIFT
        BEQ     .put
        LSR     TXB0
        ROR     TXB1
        ROR     TXB2
.put:
        PSHS    Y
        LDA     TXB0
        BEQ     .p1
        LBSR    OPBITS
.p1:
        LEAY    1,Y
        LDA     TXB1
        BEQ     .p2
        LBSR    OPBITS
.p2:
        LEAY    1,Y
        LDA     TXB2
        BEQ     .p3
        LBSR    OPBITS
.p3:
        PULS    Y
        LEAY    80,Y
        DEC     CNT
        BNE     .gr
        RTS

DBLTBL:
        DB      0x00,0x03,0x0C,0x0F,0x30,0x33,0x3C,0x3F
        DB      0xC0,0xC3,0xCC,0xCF,0xF0,0xF3,0xFC,0xFF

; ---------------------------------------------------------------------
; 0D NIGHT row col level parity
;   マスの暗さを表に入れて描く (row = ドット行, col = バイト列。どちらもマスの角)
;   level 2: 16x8 を色 1 で塗りつぶす
;   level 1: 左右どちらかの 8x8 だけ (parity 0 = 左, 1 = 右)
;   level 0: 表から消すだけ (描き直しはメインがする)
;   row = FFh: 表を全部消す
;   表の値: 0 なし / 1 左の 8x8 / 2 全部 / 3 右の 8x8
; ---------------------------------------------------------------------
C_NIGHT:
        LDA     ,X
        CMPA    #0xFF
        BNE     .one
        LEAX    4,X
        PSHS    X
        BSR     NCLEAR
        PULS    X,PC
.one:
        CMPA    #NMH*8              ; フィールドの外は捨てる
        BHS     .skip
        LDB     1,X
        CMPB    #NMW*2
        BHS     .skip
        LDA     2,X                 ; level
        BEQ     .v
        CMPA    #2
        BEQ     .v
        LDA     3,X                 ; parity
        ASLA
        INCA                        ; 1 / 3
.v:
        PSHS    A
        LDA     ,X                  ; 表の場所: (row / 8) * 30 + col / 2
        LSRA
        LSRA
        LSRA
        LDB     #NMW
        MUL
        PSHS    B
        LDB     1,X
        LSRB
        ADDB    ,S+
        ADCA    #0
        ADDD    #NMASK
        TFR     D,Y
        PULS    A
        STA     ,Y
        BEQ     .skip
        STA     NIGHTON
        PSHS    A
        LBSR    ARGRC               ; U = 青のアドレス、X += 2
        LEAX    2,X
        PULS    A
        BRA     NDRAW
.skip:
        LEAX    4,X
        RTS

; NCLEAR - 暗がりの表を消す。壊す: X, A
NCLEAR:
        LDX     #NMASK
.c:
        CLR     ,X+
        CMPX    #NMASK+NMW*NMH
        BLO     .c
        CLR     NIGHTON
        RTS

; NDRAW - U = マスの青のアドレス、A = 表の値 (1/2/3) で暗がりを塗る。壊す: A, B, U
NDRAW:
        CMPA    #2
        BEQ     .full
        CMPA    #1
        BEQ     .one
        LEAU    1,U
.one:
        LDB     #8
.o:
        LDA     #0xFF
        STA     ,U
        CLR     0x4000,U
        CLR     0x8000,U
        LEAU    80,U
        DECB
        BNE     .o
        RTS
.full:
        LDB     #8
.f:
        LDA     #0xFF
        STA     ,U
        STA     1,U
        CLR     0x4000,U
        CLR     0x4001,U
        CLR     0x8000,U
        CLR     0x8001,U
        LEAU    80,U
        DECB
        BNE     .f
        RTS

; ---------------------------------------------------------------------
; NRECT - ARGP / CMDNO のコマンドが描くマスの範囲を NR0..NR1 / NC0..NC1 に
;   フィールド (30 x 25 マス) にかからなければ NRVALID = 0 で Z = 1
;   壊す: A, B, X, U
; ---------------------------------------------------------------------
NRECT:
        CLR     NRVALID
        LDB     CMDNO
        LDX     #NCTAB
        ASLB
        ASLB
        ABX
        LDU     ARGP
        LDA     ,X                  ; 形
        BEQ     .none
        CMPA    #2
        BEQ     .k2
        BHI     .k34
        LDD     1,X                 ; 決まった幅と高さ
        BRA     .wh
.k34:
        CMPA    #3
        BEQ     .k3
        LDA     3,U                 ; 4: 引数 slot w, 高さ 8
        LDB     #8
        BRA     .wh
.k2:
        LDD     2,U                 ; w h
        BRA     .wh
.k3:
        LDB     2,U                 ; h w
        LDA     3,U
.wh:
        TSTA
        BEQ     .none
        TSTB
        BEQ     .none
        STD     NRR                 ; NRR = 幅, NRC = 高さ (仮置き)
        LDA     1,U                 ; col
        CMPA    #NMW*2
        BHS     .none
        LSRA
        STA     NC0
        LDA     1,U
        ADDA    NRR
        DECA
        LSRA
        CMPA    #NMW-1
        BLS     .c1
        LDA     #NMW-1
.c1:
        STA     NC1
        LDA     ,U                  ; row
        CMPA    #NMH*8
        BHS     .none
        LSRA
        LSRA
        LSRA
        STA     NR0
        LDB     ,U
        CLRA
        ADDB    NRC
        ADCA    #0
        SUBD    #1
        LSRA
        RORB
        LSRA
        RORB
        LSRA
        RORB
        CMPB    #NMH-1
        BLS     .r1
        LDB     #NMH-1
.r1:
        STB     NR1
        INC     NRVALID
.none:
        LDA     NRVALID
        RTS

; NCELLP - 行 NRR 桁 NRC の表の場所 -> Y。壊す: A, B
NCELLP:
        LDA     NRR
        LDB     #NMW
        MUL
        ADDB    NRC
        ADCA    #0
        ADDD    #NMASK
        TFR     D,Y
        RTS

; ---------------------------------------------------------------------
; NSKIP - 範囲のマスがすべて真っ暗で、引数の長さが決まっているコマンドなら
;   X = 引数のうしろにして C = 1。そうでなければ C = 0
; ---------------------------------------------------------------------
NSKIP:
        LDB     CMDNO
        LDX     #NCTAB
        ASLB
        ASLB
        ABX
        LDB     3,X                 ; 引数の長さ
        BEQ     .no
        PSHS    B
        LDA     NR0
.r:
        STA     NRR
        LDA     NC0
.c:
        STA     NRC
        BSR     NCELLP
        LDA     ,Y
        CMPA    #2
        BNE     .no1
        LDA     NRC
        INCA
        CMPA    NC1
        BLS     .c
        LDA     NRR
        INCA
        CMPA    NR1
        BLS     .r
        PULS    B
        LDX     ARGP
        ABX
        ORCC    #1
        RTS
.no1:
        PULS    B
.no:
        ANDCC   #0xFE
        RTS

; ---------------------------------------------------------------------
; NREDARK - 範囲のマスのうち表で暗いところを塗りなおす。X はそのまま
; ---------------------------------------------------------------------
NREDARK:
        PSHS    X
        LDA     NR0
.r:
        STA     NRR
        LDA     NC0
.c:
        STA     NRC
        BSR     NCELLP
        LDA     ,Y
        BEQ     .next
        PSHS    A
        LDA     NRR                 ; U = 行 * 640 + 桁 * 2
        LDB     #80
        MUL
        ASLB
        ROLA
        ASLB
        ROLA
        ASLB
        ROLA
        ADDB    NRC
        ADCA    #0
        ADDB    NRC
        ADCA    #0
        TFR     D,U
        PULS    A
        LBSR    NDRAW
.next:
        LDA     NRC
        INCA
        CMPA    NC1
        BLS     .c
        LDA     NRR
        INCA
        CMPA    NR1
        BLS     .r
        PULS    X,PC

; コマンドごとの描く範囲: 形 (0 描かない / 1 決まった幅と高さ / 2 引数 w h /
;   3 引数 h w / 4 IMG の w と高さ 8), 幅 (バイト), 高さ (ドット),
;   引数の長さ (0 = 飛ばせない)
NCTAB:
        DB      0, 0, 0, 0          ; 00 NOP
        DB      0, 0, 0, 0          ; 01 CLS
        DB      1, 2, 8, 8          ; 02 FILL
        DB      1, 2, 8, 51         ; 03 SPR
        DB      2, 0, 0, 0          ; 04 OPQ
        DB      1, 2, 8, 3          ; 05 EDGE
        DB      1, 2, 8, 18         ; 06 ROADW
        DB      1, 1, 8, 12         ; 07 CHAR
        DB      3, 0, 0, 0          ; 08 PAINT
        DB      2, 0, 0, 0          ; 09 RECT
        DB      2, 0, 0, 0          ; 0A FRAME
        DB      2, 0, 0, 0          ; 0B BLIT1
        DB      1, 3, 9, 0          ; 0C TXT (影の分を大きめに)
        DB      0, 0, 0, 0          ; 0D NIGHT
        DB      0, 0, 0, 0          ; 0E BAR
        DB      0, 0, 0, 0          ; 0F DEF
        DB      4, 0, 0, 4          ; 10 IMG

; ---------------------------------------------------------------------
; 0F DEF slot w d[w*8*3] - 絵を置き場に覚える (1 行 4 バイトの間隔で)
; ---------------------------------------------------------------------
C_DEF:
        LDA     ,X+
        LDB     #32
        MUL
        ADDD    #SLOTS
        TFR     D,U
        LDB     ,X+
        STB     WID
        LDA     #3
        STA     PL
.pl:
        PSHS    U
        LDA     #8
        STA     CNT
.r:
        PSHS    U
        LDB     WID
.b:
        LDA     ,X+
        STA     ,U+
        DECB
        BNE     .b
        PULS    U
        LEAU    4,U
        DEC     CNT
        BNE     .r
        PULS    U
        LEAU    0x4000,U
        DEC     PL
        BNE     .pl
        RTS

; ---------------------------------------------------------------------
; 10 IMG row col slot w - 覚えた絵を描く
; ---------------------------------------------------------------------
C_IMG:
        LBSR    ARGRC
        LDA     ,X+
        LDB     #32
        MUL
        ADDD    #SLOTS
        TFR     D,Y
        LDB     ,X+
        STB     WID
        PSHS    X
        LDA     #3
        STA     PL
.pl:
        PSHS    U,Y
        LDA     #8
        STA     CNT
.r:
        LDB     WID
        CMPB    #4
        BNE     .n2
        LDD     ,Y
        STD     ,U
        LDD     2,Y
        STD     2,U
        BRA     .nx
.n2:
        CMPB    #2
        BNE     .narrow
        LDD     ,Y
        STD     ,U
        BRA     .nx
.narrow:
        PSHS    U,Y
.b:
        LDA     ,Y+
        STA     ,U+
        DECB
        BNE     .b
        PULS    U,Y
.nx:
        LEAY    4,Y
        LEAU    80,U
        DEC     CNT
        BNE     .r
        PULS    U,Y
        LEAU    0x4000,U
        LEAY    0x4000,Y
        DEC     PL
        BNE     .pl
        PULS    X,PC

; ---------------------------------------------------------------------
; 0E BAR row col d[54]  (18 バイト x 3 プレーン を 5 行に)
; ---------------------------------------------------------------------
C_BAR:
        LBSR    ARGRC
        CLR     PL
.pl:
        LBSR    PLADDR
        LDA     #5
        STA     CNT
.row:
        PSHS    X,Y
        LDB     #18
.b:
        LDA     ,X+
        STA     ,Y+
        DECB
        BNE     .b
        PULS    X,Y
        LEAY    80,Y
        DEC     CNT
        BNE     .row
        LEAX    18,X
        INC     PL
        LDA     PL
        CMPA    #3
        BLO     .pl
        RTS

; ---------------------------------------------------------------------
; 変数
; ---------------------------------------------------------------------
RPTR:   DW      0
WPTR:   DW      0
TXU:    DW      0
PKTST:  DW      0                   ; 検査用 (tools から読む)
PKTLN:  DB      0
PKTNO:  DB      0
NIGHTON: DB     0                   ; 暗いマスがあるか
ARGP:   DW      0                   ; 今のコマンドの引数
CMDNO:  DB      0
NRVALID: DB     0                   ; NRECT が範囲を出したか
NR0:    DB      0                   ; 描くマスの範囲 (行 NR0..NR1, 桁 NC0..NC1)
NR1:    DB      0
NC0:    DB      0
NC1:    DB      0
NRR:    DB      0
NRC:    DB      0
CM0:    DB      0
CM1:    DB      0
CM2:    DB      0
TMP0:   DB      0
TMP1:   DB      0
CNT:    DB      0
PL:     DB      0
WID:    DB      0
HGT:    DB      0
COLOR:  DB      0
COLOR2: DB      0
SETP:   DB      0
TXSH:   DB      0
TXFL:   DB      0
TXSHIFT: DB     0
TXB0:   DB      0
TXB1:   DB      0
TXB2:   DB      0
TXG:    DW      0
TXVA:   DW      0
SPRW:   DS      64
SUBEND:
        ASSERT  SUBEND <= RING, "サブのプログラムが待ち行列にかかります"
