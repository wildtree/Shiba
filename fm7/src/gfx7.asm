; =====================================================================
; gfx7.asm - 描画の部品 (FM-7): サブ CPU へのコマンドにする
; =====================================================================
; VRAM はサブ CPU の中にしかないので、ここでは描き方をコマンドにして
; CMDBUF にためる (subcomm.asm)。サブの描画プログラムは sub.asm。
; VRAM のアドレスは「行 * 256 + バイト列」で持つ (HL = U の上位が行)。
;   VADDR_CELL: B = マスの x, C = マスの y -> HL
;   VADDR_PX:   D = ドット行, E = バイト列  -> HL
; 受け渡しは翻訳したコードと同じ (A, B..E = <ZB..<ZE, HL = U, IX = X, IY = Y)。
; X と Y はどのルーチンでも保つ。
; =====================================================================

; --- コマンドの番号 (sub.asm と合わせる) ---
SC_CLS          EQU 1
SC_FILL         EQU 2
SC_SPR          EQU 3
SC_OPQ          EQU 4
SC_EDGE         EQU 5
SC_ROADW        EQU 6
SC_CHAR         EQU 7
SC_PAINT        EQU 8
SC_RECT         EQU 9
SC_FRAME        EQU 10
SC_BLIT1        EQU 11
SC_TXT          EQU 12
SC_NIGHT        EQU 13
SC_BAR          EQU 14
SC_DEF          EQU 15
SC_IMG          EQU 16

; ---------------------------------------------------------------------
; GFX_INIT - パレットと画面の消去
; ---------------------------------------------------------------------
GFX_INIT:
        BSR     SETPAL
        BRA     CLS

; ---------------------------------------------------------------------
; SETPAL / SETPALHL - パレット (色番号 -> FM-7 の 8 色)
;   HL = 3 バイト (青, 赤, 緑。bit n が色 n)。X1 版と同じ形 (tools/art.py)
; ---------------------------------------------------------------------
SETPAL:
        LDU     #PALDATA
SETPALHL:
        PSHS    X
        LDX     #IO_PAL
        LDB     #1                  ; 調べる色のビット
.lp:
        CLRA
        BITB    ,U
        BEQ     .nb
        ORA     #1
.nb:
        BITB    1,U
        BEQ     .nr
        ORA     #2
.nr:
        BITB    2,U
        BEQ     .ng
        ORA     #4
.ng:
        STA     ,X+
        ASLB
        BNE     .lp
        PULS    X,PC

; ---------------------------------------------------------------------
; CLS - 3 プレーンとも 0 にする
; ---------------------------------------------------------------------
CLS:
        PSHS    X
        CLR     HUDBG               ; HUD の背景は HUDALL が設定しなおす
        LDB     #1
        LBSR    CMDOPEN
        LDA     #SC_CLS
        STA     ,X
        LBSR    SUBFLUSH
        PULS    X
        ; CLS は絵の置き場も消すので覚えなおさせる (そのまま続く)

; ---------------------------------------------------------------------
; SLOTDEF - 車 8 つと道路 4 つの絵をサブ CPU の置き場に覚えさせる
;   置き場の番号は OPQFIND の順 (SPRCAR の 8 つ、SPRROAD の 4 つ)
; ---------------------------------------------------------------------
SLOTDEF:
        PSHS    X,Y,U,D
        CLR     <GTMP+3             ; 置き場の番号
.lp:
        LDA     <GTMP+3
        LDY     #SPRCAR
        LDB     #4                  ; 車は 4 バイト幅
        CMPA    #8
        BLO     .tb
        LDY     #SPRROAD-16
        LDB     #2                  ; 道路は 2 バイト幅
.tb:
        STB     <GTMP               ; 幅
        ASLA
        LDD     A,Y                 ; 絵 (翻訳した表は Z80 の並び: 下位が先)
        EXG     A,B
        TFR     D,U
        LDB     <GTMP
        LDA     #24
        MUL
        ADDB    #3
        LBSR    CMDOPEN
        LDA     #SC_DEF
        STA     ,X+
        LDA     <GTMP+3
        STA     ,X+
        LDB     <GTMP
        STB     ,X+
        LDA     #24
        MUL                         ; B = w * 24 (<= 96)
.cp:
        LDA     ,U+
        STA     ,X+
        DECB
        BNE     .cp
        LBSR    SUBFLUSH
        INC     <GTMP+3
        LDA     <GTMP+3
        CMPA    #12
        BLO     .lp
        PULS    X,Y,U,D,PC

; OPQFIND - U の絵が置き場にあれば A = 番号 / C = 0。なければ C = 1
;   SPRCAR / SPRROAD は翻訳した表なので Z80 の並び (下位が先) で比べる
OPQFIND:
        PSHS    X,Y,B
        TFR     U,D
        EXG     A,B
        TFR     D,Y
        CLRA
        LDX     #SPRCAR
.c:
        CMPY    ,X++
        BEQ     .f
        INCA
        CMPA    #8
        BLO     .c
        LDX     #SPRROAD
.r:
        CMPY    ,X++
        BEQ     .f
        INCA
        CMPA    #12
        BLO     .r
        ORCC    #1
        PULS    X,Y,B,PC
.f:
        ANDCC   #0xFE
        PULS    X,Y,B,PC

; TEXTINIT - FM-7 にはテキスト面がないので何もしない
TEXTINIT:
        RTS

; NIGHTOFF - 夜の暗がりの記録を消す (NM_OUT とサブ CPU の暗がりの表)
;   VRAM に描いた暗がりはそのまま (次に描き直すところで消える)
NIGHTOFF:
        PSHS    X,D
        LDX     #NM_OUT
        LDD     #0
.clr:
        STD     ,X++
        CMPX    #NM_OUT+NM_OUTSZ
        BLO     .clr
        LDB     #5
        LBSR    CMDOPEN
        LDA     #SC_NIGHT
        STA     ,X+
        LDA     #0xFF               ; 行 FFh = 全部消す
        STA     ,X+
        CLR     ,X+
        CLR     ,X+
        CLR     ,X
        PULS    X,D,PC

; ---------------------------------------------------------------------
; VADDR_CELL / VADDR_PX
; ---------------------------------------------------------------------
VADDR_CELL:
        LDA     <ZC
        ASLA
        ASLA
        ASLA
        LDB     <ZB
        ASLB
        TFR     D,U
        RTS

VADDR_PX:
        LDD     <ZD
        TFR     D,U
        RTS

; HDR - コマンド A と U (行, 列) を積む。B = 全体のバイト数。X = 続きを書く場所
HDR:
        PSHS    A
        LBSR    CMDOPEN
        PULS    A
        STA     ,X+
        STU     ,X++
        RTS

; HDRDE - 同じく、行と列は DE (<ZD <ZE)
HDRDE:
        PSHS    A
        LBSR    CMDOPEN
        PULS    A
        STA     ,X+
        LDD     <ZD
        STD     ,X++
        RTS

; ---------------------------------------------------------------------
; FILLCELL - マス 1 個を模様で塗る。HL = VRAM, DE = 模様 (6 バイト)
; ---------------------------------------------------------------------
FILLCELL:
        PSHS    X,Y
        LDB     #9
        LDA     #SC_FILL
        BSR     HDR
        LDY     <ZD
        LDD     ,Y
        STD     ,X
        LDD     2,Y
        STD     2,X
        LDD     4,Y
        STD     4,X
        PULS    X,Y,PC

; ---------------------------------------------------------------------
; EDGECELL - なわばりの縁取り。HL = VRAM, A = 縁のビット
; ---------------------------------------------------------------------
EDGECELL:
        TSTA
        BEQ     .ret
        PSHS    X,Y
        PSHS    A
        LDB     #4
        LDA     #SC_EDGE
        BSR     HDR
        PULS    A
        STA     ,X
        PULS    X,Y
.ret:
        RTS

; ---------------------------------------------------------------------
; DRAWSPR - 16x8 のスプライト。IX = 絵 (48 バイト), A = 色, D = 行, E = 列
; ---------------------------------------------------------------------
DRAWSPR:
        LBSR    VBPOLL
        PSHS    Y
        TFR     X,Y                 ; Y = 絵
        PSHS    A
        LDB     #52
        LDA     #SC_SPR
        BSR     HDRDE
        PULS    A
        STA     ,X+
        LDB     #3                  ; 48 バイト = 16 バイト x 3
.cp:
        LDU     ,Y
        STU     ,X
        LDU     2,Y
        STU     2,X
        LDU     4,Y
        STU     4,X
        LDU     6,Y
        STU     6,X
        LDU     8,Y
        STU     8,X
        LDU     10,Y
        STU     10,X
        LDU     12,Y
        STU     12,X
        LDU     14,Y
        STU     14,X
        LEAY    16,Y
        LEAX    16,X
        DECB
        BNE     .cp
        TFR     Y,X
        PULS    Y,PC

; ---------------------------------------------------------------------
; BLITOPQ2 / BLITOPQ4 - 透明なしの絵 (プレーンごとに 8 行 x 2 / 4 バイト)
;   HL = 絵, DE = VRAM
; BLITOPQW - 4 バイト幅の絵の左 A バイトだけ (画面の端)
; ---------------------------------------------------------------------
BLITOPQ2:
        LDA     #2
        LDB     #2                  ; 絵の 1 行のバイト数
        BRA     BLITOPQ
BLITOPQ4:
        LDA     #4
BLITOPQW:
        LDB     #4
BLITOPQ:
        LBSR    VBPOLL
        PSHS    X,Y
        STA     <GTMP               ; 描く幅
        STB     <GTMP+2             ; 絵の幅
        BSR     OPQFIND             ; 置き場にある絵 (車と道路) なら番号だけ送る
        BCS     .send
        STA     <GTMP+1
        LDB     #5
        LDA     #SC_IMG
        LBSR    HDRDE
        LDA     <GTMP+1
        STA     ,X+
        LDA     <GTMP
        STA     ,X
        PULS    X,Y,PC
.send:
        LDA     <GTMP
        LDB     #24
        MUL                         ; 幅 * 24 バイト
        ADDB    #5
        PSHS    U
        LDA     #SC_OPQ
        LBSR    HDRDE
        PULS    Y                   ; Y = 絵
        LDA     <GTMP
        STA     ,X+
        LDA     #8
        STA     ,X+
        LDB     #24                 ; 3 プレーン x 8 行
        STB     <GTMP+1
.row:
        LDB     <GTMP
.b:
        LDA     ,Y+
        STA     ,X+
        DECB
        BNE     .b
        LDB     <GTMP+2
        SUBB    <GTMP
        LEAY    B,Y                 ; 描かない右側を飛ばす
        DEC     <GTMP+1
        BNE     .row
        PULS    X,Y,PC

; ---------------------------------------------------------------------
; ROADWHITE - 白線だけを重ねる。HL = マスク (16 バイト), DE = VRAM
; ---------------------------------------------------------------------
ROADWHITE:
        PSHS    X,Y
        TFR     U,Y
        LDB     #19
        LDA     #SC_ROADW
        BSR     HDRDE
        LDB     #8
.cp:
        LDU     ,Y++
        STU     ,X++
        DECB
        BNE     .cp
        PULS    X,Y,PC

; ---------------------------------------------------------------------
; DRAWCHAR - 8x8 の文字 (背景も塗る)。A = 文字, B = 列, C = 行, GFX_COL = 色
;   背景は HUD (右側) なら HUDBG、それ以外は 0
; ---------------------------------------------------------------------
DRAWCHAR:
        LBSR    VBPOLL
        PSHS    X,Y
        JSR     FONTADDR            ; U = 字の形 (A を壊す)
        TFR     U,Y
        CLRA
        LDB     HUDBG
        BEQ     .bg
        LDB     <ZB
        CMPB    #HUD_X
        BLO     .bg
        LDA     HUDBG
.bg:
        STA     <GTMP
        LDB     #13
        LBSR    CMDOPEN
        LDA     #SC_CHAR
        STA     ,X+
        LDA     <ZC                 ; 行
        STA     ,X+
        LDA     <ZB                 ; 列
        STA     ,X+
        LDA     GFX_COL
        STA     ,X+
        LDA     <GTMP
        STA     ,X+
        LDD     ,Y
        STD     ,X
        LDD     2,Y
        STD     2,X
        LDD     4,Y
        STD     4,X
        LDD     6,Y
        STD     6,X
        PULS    X,Y,PC

; ---------------------------------------------------------------------
; TXTCHAR - 文字 A を (列 B, 行 C) に。TXTCOL / TXSHCOL / TXTFLG。背景は残す
; ---------------------------------------------------------------------
TXTCHAR:
        LBSR    VBPOLL
        PSHS    X,Y
        JSR     FONTADDR
        TFR     U,Y
        LDB     #14
        LBSR    CMDOPEN
        LDA     #SC_TXT
        STA     ,X+
        LDA     <ZC
        STA     ,X+
        LDA     <ZB
        STA     ,X+
        LDA     TXTCOL
        STA     ,X+
        LDA     TXSHCOL
        STA     ,X+
        LDA     TXTFLG
        STA     ,X+
        LDD     ,Y
        STD     ,X
        LDD     2,Y
        STD     2,X
        LDD     4,Y
        STD     4,X
        LDD     6,Y
        STD     6,X
        PULS    X,Y,PC

; ---------------------------------------------------------------------
; VPAINT - マスクのビットだけを色で塗る。HL = VRAM, D = 行数, E = 幅, A = 色, C = マスク
; ---------------------------------------------------------------------
VPAINT:
        PSHS    X,Y
        PSHS    A
        LDB     #7
        LDA     #SC_PAINT
        LBSR    HDR
        LDD     <ZD                 ; 行数, 幅
        STD     ,X++
        PULS    A
        STA     ,X+
        LDA     <ZC
        STA     ,X
        PULS    X,Y,PC

; ---------------------------------------------------------------------
; FILLRECT - 長方形を 1 色で。D = 行, E = 列, B = 幅, C = 高さ, A = 色
; FRAME    - 1 ドットの枠。色は TXTCOL
; ---------------------------------------------------------------------
FILLRECT:
        PSHS    X,Y
        PSHS    A
        LDB     #6
        LDA     #SC_RECT
        LBSR    HDRDE
        LDD     <ZB                 ; 幅, 高さ
        STD     ,X++
        PULS    A
        STA     ,X
        PULS    X,Y,PC

FRAME:
        PSHS    X,Y
        LDB     #6
        LDA     #SC_FRAME
        LBSR    HDRDE
        LDD     <ZB
        STD     ,X++
        LDA     TXTCOL
        STA     ,X
        PULS    X,Y,PC

; ---------------------------------------------------------------------
; BLIT1 - 1 ビットの絵を色 TXTCOL で重ねる。HL = 絵 (幅 B x 高さ C), D = 行, E = 列
;   1 回に送れる行数ずつに分ける
; ---------------------------------------------------------------------
BLIT1:
        PSHS    X,Y
        TFR     U,Y                 ; Y = 絵
        ; 1 回の行数 = 115 / 幅
        LDA     #115
        CLRB
.dv:
        SUBA    <ZB
        BLO     .dvd
        INCB
        BRA     .dv
.dvd:
        STB     <GTMP               ; 1 回の行数
        LDA     <ZD
        STA     <GTMP+1             ; 今の行
        LDA     <ZC
        STA     <GTMP+2             ; 残りの行数
.chunk:
        LDA     <GTMP+2
        BEQ     .done
        CMPA    <GTMP
        BLS     .n
        LDA     <GTMP
.n:
        STA     <GTMP+3             ; この回の行数
        LDB     <ZB
        MUL                         ; この回のバイト数 (D, 上位は 0)
        STB     <GTMP+4
        ADDB    #6
        LBSR    CMDOPEN
        LDA     #SC_BLIT1
        STA     ,X+
        LDA     <GTMP+1
        STA     ,X+
        LDA     <ZE
        STA     ,X+
        LDA     <ZB
        STA     ,X+
        LDA     <GTMP+3
        STA     ,X+
        LDA     TXTCOL
        STA     ,X+
        LDB     <GTMP+4
.cp:
        LDA     ,Y+
        STA     ,X+
        DECB
        BNE     .cp
        LDA     <GTMP+1
        ADDA    <GTMP+3
        STA     <GTMP+1
        LDA     <GTMP+2
        SUBA    <GTMP+3
        STA     <GTMP+2
        LBSR    VBPOLL
        BRA     .chunk
.done:
        PULS    X,Y,PC

; ---------------------------------------------------------------------
; BLITBAR - HUD の帯 (TMPBUF の 18 バイト x 3 プレーン) を 5 行に。D = 行, E = 列
; ---------------------------------------------------------------------
BLITBAR:
        PSHS    X,Y
        LDB     #57
        LDA     #SC_BAR
        LBSR    HDRDE
        LDY     #TMPBUF
        LDB     #27
.cp:
        LDU     ,Y++
        STU     ,X++
        DECB
        BNE     .cp
        PULS    X,Y,PC

; ---------------------------------------------------------------------
; NMOUT - 夜の暗さ A (00h / A5h / FFh) をマスに出す
;   DE = 行 * 256 + 列 * 2 (night.asm の NMTADDR)、NM_PAR = 行の偶奇
;   night.asm は計算するたびにすべてのマスについて呼ぶので、前に出した段階
;   (NM_OUT に 2 ビットずつ。0 明るい / 1 半分 / 2 暗い) と同じなら何もしない。
;   変わったらサブ CPU に NIGHT を送る (サブは暗がりの表を持っていて、そのマスに
;   あとから何を描いても暗がりを塗りなおす)。明るくなったマスは描き直させる。
;   DE, HL はそのまま。A, BC を壊す
; ---------------------------------------------------------------------
NMOUT:
        PSHS    X,Y,U
        LDB     <ZD                 ; フィールドの外の行は何もしない
        CMPB    #FH
        BLO     .in
        PULS    X,Y,U,PC
.in:
        TSTA
        BEQ     .lv
        INCA
        BEQ     .dark               ; FFh
        LDA     #1
        BRA     .lv
.dark:
        LDA     #2
.lv:
        PSHS    A                   ; 新しい段階
        LDA     <ZD                 ; NM_OUT + 行 * 8 + 列 / 4
        LDB     #8
        MUL
        ADDD    #NM_OUT
        TFR     D,X
        LDB     <ZE
        LSRB
        LSRB
        LSRB
        ABX
        LDB     <ZE
        ANDB    #6                  ; (列 & 3) * 2 = ずらす量
        PSHS    B
        LDA     ,X
        TSTB
        BEQ     .g
.sr:
        LSRA
        DECB
        BNE     .sr
.g:
        ANDA    #3
        CMPA    1,S
        BEQ     .same
        PSHS    A                   ; 0,S 前の段階 / 1,S ずらす量 / 2,S 新しい段階
        LDA     #3
        LDB     2,S
        TST     1,S
        BEQ     .w
.sl:
        ASLA
        ASLB
        DEC     1,S
        BNE     .sl
.w:
        COMA
        ANDA    ,X
        PSHS    B
        ORA     ,S+
        STA     ,X
        LDB     #5
        LBSR    CMDOPEN
        LDA     #SC_NIGHT
        STA     ,X+
        LDA     <ZD                 ; マスの行 -> ドット行
        ASLA
        ASLA
        ASLA
        STA     ,X+
        LDA     <ZE
        STA     ,X+
        LDA     2,S
        STA     ,X+
        LDA     NM_PAR
        STA     ,X
        PULS    A                   ; 前の段階
        CMPA    1,S
        BLS     .same               ; 暗くなっただけなら描き直さなくてよい
        ; 描き直させる (MARKDIRTY は B = x, C = y)
        LDD     <ZD
        PSHS    D
        LSRB
        STB     <ZB
        STA     <ZC
        JSR     MARKDIRTY
        PULS    D
        STD     <ZD
.same:
        LEAS    2,S
        PULS    X,Y,U,PC
