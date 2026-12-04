; z2m.py が diskport.asm から作りました。直接編集しないこと。
; =====================================================================
; diskport.asm - ハイスコアと実績の読み書きのうち機種によらない部分 (X1 版から)
; =====================================================================
; FDC を動かす DSTART / DREAD / DWRITE は FM-7 では src/disk7.asm (6809)。
; 論理トラック 78 (シリンダ 39 / 表) のセクタ 1 を使う。
; ドライブ 2 に柴犬陣取りの記録があるディスク (目印 HS_MAGIC2 か HS_MAGIC)
; が入っていれば、そちらを読み書きする。なければドライブ 1 (起動ディスク)。
; ほかのディスクを壊さないように、記録の目印がないディスクには書かない。
; 書き込み禁止のディスクでも落ちないように、書いた結果は見るだけ。
;   +0      目印 (HS_MAGIC2)
;   +1..80  ハイスコア 10 件 x 8 バイト (点 3 / 名前 3 / ステージ 1 / 予備)
;   +81..83 実績 24 個のビット
;   +84     途中経過 (3 色の柴犬でクリアしたか)
; 前の版の形 (目印 HS_MAGIC、1 位の点だけ) も読める。
; =====================================================================

HS_TRACK        EQU 78
HS_SECTOR       EQU 1
HS_MAGIC        EQU 0x8A        ; 前の版 (1 位の点だけ)
HS_MAGIC2       EQU 0x8B

; ---------------------------------------------------------------------
; LOADHISCORE - ディスクからハイスコアを読む
; ---------------------------------------------------------------------
LOADHISCORE:
        BSR     DPROBE2
        ; ドライブ 2 の記録を読んだ
        BEQ     .got
        CLRA
        STA     HSDRIVE
        BSR     DREAD
.got:
        ; 目印を確かめる
        ; まず最初の表に
        BSR     HSRESET
        LDA     SECBUF
        CMPA    #HS_MAGIC2
        BEQ     .new
        CMPA    #HS_MAGIC
        BEQ     .zz1
        RTS
.zz1
        ; 前の版: 1 位の点を "---" で載せる
        LDU     #SECBUF+1
        LDD     #HSNEW
        STD     <ZD
        LDD     #3
        STD     <ZB
        JSR     ZLDIR
        LDU     #S_OLDNAME
        LDD     #3
        STD     <ZB
        JSR     ZLDIR
        LDA     #1
        STA     [ZD]
        LDU     #HISCORES+9*8
        LDB     #((HSNEW)>>8)&0xFF
        STB     <ZD
        LDB     #(HSNEW)&0xFF
        STB     <ZE
        BSR     CMP24
        BLO     .zz2
        RTS
.zz2
        BSR     HSINSERT
        PSHS    CC
        LDA     #1
        PULS    CC
        ; 新しい形で書きなおす
        PSHS    CC
        STA     ACHDIRTY
        PULS    CC
        RTS
.new:
        PSHS    CC
        LDU     #SECBUF+1
        PULS    CC
        PSHS    CC
        LDD     #HISCORES
        STD     <ZD
        PULS    CC
        PSHS    CC
        LDD     #10*8
        STD     <ZB
        PULS    CC
        PSHS    CC
        JSR     ZLDIR
        PULS    CC
        PSHS    CC
        LDD     #ACHBITS
        STD     <ZD
        PULS    CC
        PSHS    CC
        LDD     #4
        STD     <ZB
        PULS    CC
        PSHS    CC
        JSR     ZLDIR
        PULS    CC
        BRA     HSSETTOP

S_OLDNAME:
        DB      "---"

; ---------------------------------------------------------------------
; DPROBE2 - ドライブ 2 に記録のあるディスクが入っているか
;   出力: Z = ある (SECBUF に読んである)。HSDRIVE = 1 になる
; ---------------------------------------------------------------------
DPROBE2:
        LDA     #1
        STA     HSDRIVE
        BSR     DREAD
        BEQ     .zz3
        RTS
.zz3
        LDA     SECBUF
        CMPA    #HS_MAGIC2
        BNE     .zz4
        RTS
.zz4
        CMPA    #HS_MAGIC
        RTS

; ---------------------------------------------------------------------
; SAVEHISCORE - ハイスコアをディスクに書く
;   ドライブ 2 に書くときは、記録のディスクがまだ入っているか確かめる。
;   抜かれたり入れ替えられたりしていれば、ここからドライブ 1 に書く。
; ---------------------------------------------------------------------
SAVEHISCORE:
        LDA     HSDRIVE
        TSTA
        BEQ     .fill
        BSR     DPROBE2
        BEQ     .fill
        CLRA
        STA     HSDRIVE
.fill:
        LDU     #SECBUF
        LDD     #256
        STD     <ZB
        CLRA
        BSR     MEMFILL
        LDA     #HS_MAGIC2
        STA     SECBUF
        LDU     #HISCORES
        LDB     #((SECBUF+1)>>8)&0xFF
        STB     <ZD
        LDB     #(SECBUF+1)&0xFF
        STB     <ZE
        LDB     #((10*8)>>8)&0xFF
        STB     <ZB
        LDB     #(10*8)&0xFF
        STB     <ZC
        JSR     ZLDIR
        LDU     #ACHBITS
        LDB     #((4)>>8)&0xFF
        STB     <ZB
        LDB     #(4)&0xFF
        STB     <ZC
        JSR     ZLDIR
        BRA     DWRITE
