; =====================================================================
; sound7.asm - PSG と FM 音源カードのレジスタを書く (FM-7)
; =====================================================================
; PSG (AY-3-8910): FD0Eh にデータを置いて FD0Dh に 3 (アドレス) / 2 (書く) を
;   書き、すぐ 0 (休み) に戻す。
; FM 音源カード (YM2203): FD16h / FD15h で同じ手順。ステータスは 4 で読む
;   (bit7 = ビジー。書く前に下りるのを待つ)。
; どちらも翻訳したコードから呼ぶ: A = レジスタ番号, E (<ZE) = 値。
; A と CC を含めてレジスタは壊さない (PC-8801 版の OPNW と同じ約束)。
; =====================================================================

PSGW:
        PSHS    CC,A,B
        STA     IO_PSGDAT
        LDB     #3
        STB     IO_PSGCMD
        CLRB
        STB     IO_PSGCMD
        LDB     <ZE
        STB     IO_PSGDAT
        LDB     #2
        STB     IO_PSGCMD
        CLRB
        STB     IO_PSGCMD
        PULS    CC,A,B,PC

OPNW:
        PSHS    CC,A,B
        BSR     OPNBUSY
        STA     IO_OPNDAT
        LDB     #3
        STB     IO_OPNCMD
        CLRB
        STB     IO_OPNCMD
        BSR     OPNBUSY
        LDB     <ZE
        STB     IO_OPNDAT
        LDB     #2
        STB     IO_OPNCMD
        CLRB
        STB     IO_OPNCMD
        PULS    CC,A,B,PC

; OPNWA - レジスタ <ZT に A を書く (手書きの部分から使う)
OPNWA:
        PSHS    B
        LDB     <ZE
        PSHS    B
        STA     <ZE
        LDA     <ZT
        BSR     OPNW
        PULS    B
        STB     <ZE
        PULS    B,PC

; OPNBUSY - ステータスのビジーが下りるのを待つ (止まらないように上限つき)。壊す: B
OPNBUSY:
        PSHS    A
        LDA     #64
.w:
        LDB     #4
        STB     IO_OPNCMD
        LDB     IO_OPNDAT
        PSHS    B
        CLRB
        STB     IO_OPNCMD
        PULS    B
        BPL     .ok
        DECA
        BNE     .w
.ok:
        PULS    A,PC

; OPNR - レジスタ A を読む -> A
OPNR:
        PSHS    B
        STA     IO_OPNDAT
        LDB     #3
        STB     IO_OPNCMD
        CLRB
        STB     IO_OPNCMD
        LDB     #1
        STB     IO_OPNCMD
        LDA     IO_OPNDAT
        CLRB
        STB     IO_OPNCMD
        PULS    B,PC

; ---------------------------------------------------------------------
; FMDETECT - FM 音源カードがあるか (FMBOARD = 1)
;   SSG のレジスタ 0 に 55h と AAh を書いて読みもどせればある。
;   カードがなければ FD15h-FD17h は FFh を返す。
; ---------------------------------------------------------------------
FMDETECT:
        CLR     FMBOARD
        LDA     #0x55
        BSR     .try
        BNE     .no
        LDA     #0xAA
        BSR     .try
        BNE     .no
        LDA     #1
        STA     FMBOARD
.no:
        CLRA
        STA     <ZE
        LBRA    OPNW                ; レジスタ 0 を 0 に戻す (A = 0)
.try:
        STA     <ZE
        PSHS    A
        CLRA
        BSR     OPNW
        CLRA
        BSR     OPNR
        CMPA    ,S+
        RTS
