; =====================================================================
; subcomm.asm - メイン CPU からサブ CPU を動かす
; =====================================================================
; FD05h  書き: bit7 = 1 でサブを止める (HALT)、0 で再開
;        読み: bit7 = BUSY (サブが ROM のコマンドを処理中 / HALT 中)
; 共有 RAM はメインから FC80h-FCFFh (サブから D380h-D3FFh)。サブを止めて
; いるあいだだけ読み書きできる (止まっていないと読むと FFh)。
;
; 起動時: サブシステム ROM のコマンド 3Fh で、描画プログラム (sub.asm) を
;   64 バイトずつサブの C000h- に写し (サブコマンド 91h MOVE)、最後に
;   サブコマンド 93h CALL で C000h を呼ぶ。互換 ROM でも同じ形で動く。
; そのあと: 共有 RAM の FC82h (サブから D382h) がパケットの長さ、
;   FC83h- がコマンドの並び。0 のときだけ書ける。
; =====================================================================

SUB_ORG         EQU 0xC000          ; サブ側の置き場所

; ---------------------------------------------------------------------
; SUBWAITREADY - サブの BUSY が下りるのを待つ (ROM のコマンドの終わり)
; ---------------------------------------------------------------------
SUBWAITREADY:
        LDX     #0
.w:
        LDA     IO_SUBCTL
        BPL     .ok
        LEAX    -1,X
        BNE     .w
.ok:
        RTS

; ---------------------------------------------------------------------
; SUBHALT - サブを止めて共有 RAM を使えるようにする / SUBGO - 再開
;   壊す: A, X
; ---------------------------------------------------------------------
SUBHALT:
        LDA     #0x80
        STA     IO_SUBCTL
        LDX     #0
.w:
        LDA     IO_SUBCTL
        BMI     .ok
        LEAX    -1,X
        BNE     .w
.ok:
        RTS

SUBGO:
        CLRA
        STA     IO_SUBCTL
        RTS

; ---------------------------------------------------------------------
; SUBLOAD - 描画プログラムをサブの C000h- に写して動かす
; ---------------------------------------------------------------------
SUBLOAD:
        LDY     #SUBIMG
        LDU     #SUB_ORG
.chunk:
        BSR     SUBWAITREADY
        BSR     SUBHALT
        ; FCC0h- に 64 バイト
        LDX     #SHM+0x40
.cp:
        LDD     ,Y++
        STD     ,X++
        CMPX    #SHM+0x80
        BLO     .cp
        LEAY    -64,Y
        ; 3Fh "YAMAUCHI" 91h (D3C0h -> U, 64 バイト) 90h
        BSR     SUBYAMA
        LDA     #0x91
        STA     ,X+
        LDD     #0xD3C0
        STD     ,X++
        STU     ,X++
        LDD     #64
        STD     ,X++
        LDA     #0x90
        STA     ,X+
        BSR     SUBGO
        LEAY    64,Y
        LEAU    64,U
        CMPY    #SUBIMG_END
        BLO     .chunk
        ; CALL C000h
        BSR     SUBWAITREADY
        BSR     SUBHALT
        BSR     SUBYAMA
        LDA     #0x93
        STA     ,X+
        LDD     #SUB_ORG
        STD     ,X++
        LDA     #0x90
        STA     ,X+
        BSR     SUBGO
        ; 描画プログラムが D382h を 0 にするのを待つ
.wt:
        BSR     SUBHALT
        LDA     SHM_LEN
        PSHS    A
        BSR     SUBGO
        PULS    A
        TSTA
        BNE     .wt
        CLR     <CMDLEN
        CLR     <INFLUSH
        RTS

; SUBYAMA - FC80h- に 00 00 3F "YAMAUCHI" を置き、X をそのうしろにする
SUBYAMA:
        LDX     #SHM
        CLR     ,X+
        CLR     ,X+
        PSHS    Y
        LDY     #YAMA
        LDB     #9
.c:
        LDA     ,Y+
        STA     ,X+
        DECB
        BNE     .c
        PULS    Y,PC

YAMA:   DB      0x3F, "YAMAUCHI"

; ---------------------------------------------------------------------
; CMDOPEN - B バイトのコマンドを積む場所を作る
;   出力: X = 書き込み先 (CMDBUF の中)。CMDLEN は B だけ進めてある
;   足りなければ先に送る。壊す: A, X
; ---------------------------------------------------------------------
CMDOPEN:
        LDA     <CMDLEN
        PSHS    B
        ADDA    ,S
        CMPA    #SHM_MAX
        BLS     .ok
        BSR     SUBFLUSH
        LDA     ,S
.ok:
        LDX     #CMDBUF
        LDB     <CMDLEN
        ABX
        STA     <CMDLEN
        PULS    B,PC

; ---------------------------------------------------------------------
; SUBFLUSH - CMDBUF を共有 RAM に送る (サブが受け取れるまで待つ)
;   レジスタは壊さない
; ---------------------------------------------------------------------
SUBFLUSH:
        PSHS    CC,A,B,X,Y,U
        LDB     <CMDLEN
        BEQ     .done
        INC     <INFLUSH
.retry:
        ; サブは共有 RAM が空いて、待ち行列にも入るときだけ READY (BUSY を下ろす)。
        ; 止めて確かめるとそのあいだサブが描けないので、BUSY が下りるのを見て待つ
        LDA     IO_SUBCTL
        BPL     .ready
        LBSR    VBPOLL
        BRA     .retry
.ready:
        BSR     SUBHALT
        LDA     SHM_LEN
        BEQ     .free
        BSR     SUBGO               ; 念のため (FFh = 止まっていない)
        LBSR    VBPOLL
        BRA     .retry
.free:
        LDB     <CMDLEN
        INCB
        LSRB                        ; 2 バイトずつ (半端は 1 バイト余分に写す)
        LDA     #6                  ; 1 語 6 バイトの命令を、後ろから B 語ぶん実行する
        MUL
        COMA
        COMB
        ADDD    #.cpend+1           ; D = .cpend - 語数 * 6
        TFR     D,Y
        LDX     #CMDBUF
        LDU     #SHM_DATA
        JMP     ,Y
.cp:
        LDD     <122,X
        STD     <122,U
        LDD     <120,X
        STD     <120,U
        LDD     <118,X
        STD     <118,U
        LDD     <116,X
        STD     <116,U
        LDD     <114,X
        STD     <114,U
        LDD     <112,X
        STD     <112,U
        LDD     <110,X
        STD     <110,U
        LDD     <108,X
        STD     <108,U
        LDD     <106,X
        STD     <106,U
        LDD     <104,X
        STD     <104,U
        LDD     <102,X
        STD     <102,U
        LDD     <100,X
        STD     <100,U
        LDD     <98,X
        STD     <98,U
        LDD     <96,X
        STD     <96,U
        LDD     <94,X
        STD     <94,U
        LDD     <92,X
        STD     <92,U
        LDD     <90,X
        STD     <90,U
        LDD     <88,X
        STD     <88,U
        LDD     <86,X
        STD     <86,U
        LDD     <84,X
        STD     <84,U
        LDD     <82,X
        STD     <82,U
        LDD     <80,X
        STD     <80,U
        LDD     <78,X
        STD     <78,U
        LDD     <76,X
        STD     <76,U
        LDD     <74,X
        STD     <74,U
        LDD     <72,X
        STD     <72,U
        LDD     <70,X
        STD     <70,U
        LDD     <68,X
        STD     <68,U
        LDD     <66,X
        STD     <66,U
        LDD     <64,X
        STD     <64,U
        LDD     <62,X
        STD     <62,U
        LDD     <60,X
        STD     <60,U
        LDD     <58,X
        STD     <58,U
        LDD     <56,X
        STD     <56,U
        LDD     <54,X
        STD     <54,U
        LDD     <52,X
        STD     <52,U
        LDD     <50,X
        STD     <50,U
        LDD     <48,X
        STD     <48,U
        LDD     <46,X
        STD     <46,U
        LDD     <44,X
        STD     <44,U
        LDD     <42,X
        STD     <42,U
        LDD     <40,X
        STD     <40,U
        LDD     <38,X
        STD     <38,U
        LDD     <36,X
        STD     <36,U
        LDD     <34,X
        STD     <34,U
        LDD     <32,X
        STD     <32,U
        LDD     <30,X
        STD     <30,U
        LDD     <28,X
        STD     <28,U
        LDD     <26,X
        STD     <26,U
        LDD     <24,X
        STD     <24,U
        LDD     <22,X
        STD     <22,U
        LDD     <20,X
        STD     <20,U
        LDD     <18,X
        STD     <18,U
        LDD     <16,X
        STD     <16,U
        LDD     <14,X
        STD     <14,U
        LDD     <12,X
        STD     <12,U
        LDD     <10,X
        STD     <10,U
        LDD     <8,X
        STD     <8,U
        LDD     <6,X
        STD     <6,U
        LDD     <4,X
        STD     <4,U
        LDD     <2,X
        STD     <2,U
        LDD     <0,X
        STD     <0,U
.cpend:
        LDA     <CMDLEN
        STA     SHM_LEN
        BSR     SUBGO
        CLR     <CMDLEN
        CLR     <INFLUSH
.done:
        PULS    CC,A,B,X,Y,U,PC
