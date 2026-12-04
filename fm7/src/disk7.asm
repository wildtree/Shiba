; =====================================================================
; disk7.asm - FDC (MB8877) を直接動かして記録のセクタを読み書きする (FM-7)
; =====================================================================
;   FD18h コマンド / ステータス, FD19h トラック, FD1Ah セクタ, FD1Bh データ
;   FD1Ch bit0 面, FD1Dh bit7 モーター / bit1-0 ドライブ
;   FD1Fh bit7 データ要求 (DRQ) / bit6 コマンドの終わり (IRQ)
; 割り込みは止めて、FD1Fh を見て 1 バイトずつ受け渡す (1 バイト 32us =
; メイン 57 クロックのうちに 22 クロックほどで回るループ)。
; 記録のセクタは論理トラック 78 = シリンダ 39 の表 (面 0)、セクタ 1。
; LOADHISCORE / DPROBE2 / SAVEHISCORE は zsrc/diskport.asm (翻訳)。
; ここは翻訳したコードから呼ばれる: 結果は Z (Z = できた)。
; =====================================================================

FDC_CYL         EQU HS_TRACK / 2
FDC_RESTORE     EQU 0x0A            ; ヘッドを載せる / 20ms ステップ
FDC_SEEK        EQU 0x1A
FDC_READ        EQU 0x84            ; 1 セクタ (ヘッドが落ち着くのを待つ)
FDC_WRITE       EQU 0xA4
FDC_FORCE       EQU 0xD0

; ---------------------------------------------------------------------
; DSTART - HSDRIVE のモーターを回してレディを待ち、記録のシリンダへ動かす
;   Z = 準備できた / NZ = ディスクがない。待つあいだは VBPOLL で音を進める
; ---------------------------------------------------------------------
DSTART:
        LDA     HSDRIVE
        ORA     #0x80
        STA     IO_FDCDRV
        CLRA
        STA     IO_FDCSIDE
        LDA     #FDC_FORCE
        STA     IO_FDCCMD
        BSR     DSHORT
        LDX     #12000              ; 1 回 130 クロックほど = 0.9 秒
.rdy:
        LDA     IO_FDCCMD
        BPL     .ready
        LBSR    VBPOLL
        LEAX    -1,X
        BNE     .rdy
        STA     FDCERR
        ANDCC   #0xFB               ; NZ
        RTS
.ready:
        ; 前にこのドライブを記録のシリンダへ動かしていれば、リストアは要らない
        BSR     DHEADP
        TST     ,X
        BNE     .known
        LDA     #FDC_RESTORE
        BSR     DTYPE1
        BNE     .fail
        BRA     .seek
.known:
        LDA     #FDC_CYL
        STA     IO_FDCTRK
.seek:
        LDA     #FDC_CYL
        STA     IO_FDCDAT
        LDA     #FDC_SEEK
        BSR     DTYPE1
        BNE     .fail
        BSR     DHEADP
        LDA     #1
        STA     ,X
        ORCC    #0x04               ; Z
        RTS
.fail:
        BSR     DHEADP
        CLR     ,X
        ANDCC   #0xFB
        RTS

; DHEADP - X = DHEAD + HSDRIVE
DHEADP:
        LDX     #DHEAD
        LDB     HSDRIVE
        ABX
        RTS

; DTYPE1 - シークなどのコマンド A を出して終わるのを待つ。Z = 終わった
DTYPE1:
        STA     IO_FDCCMD
        BSR     DSHORT
        LDX     #40000              ; 最大 5 秒ほど
.w:
        LDA     IO_FDCFLAG
        BITA    #0x40
        BNE     .done
        LBSR    VBPOLL
        LEAX    -1,X
        BNE     .w
        LDA     #FDC_FORCE
        STA     IO_FDCCMD
        LDA     #0xFF
        STA     FDCERR
        ANDCC   #0xFB
        RTS
.done:
        LDA     IO_FDCCMD           ; ステータスを読むと終わりの印が下りる
        ORCC    #0x04
        RTS

; DSHORT - コマンドを書いてからステータスが変わるまでの少しの間
DSHORT:
        LDB     #20
.d:
        DECB
        BNE     .d
        RTS

; DSTOP - モーターを止める (少しのあいだは回っている)
DSTOP:
        LDA     HSDRIVE
        STA     IO_FDCDRV
        RTS

; ---------------------------------------------------------------------
; DREAD - HSDRIVE の記録セクタを SECBUF に読む。Z = 読めた
; ---------------------------------------------------------------------
DREAD:
        PSHS    X,Y
        BSR     DSTART
        BNE     .out
        LDA     #HS_SECTOR
        STA     IO_FDCSEC
        LDA     #FDC_CYL
        STA     IO_FDCTRK
        PSHS    CC                  ; 転送のあいだは割り込みを止める (2ms のタイマーで
        ORCC    #0x50               ; 1 バイト 32us の受け渡しに遅れないように)
        LDA     #FDC_READ
        STA     IO_FDCCMD
        BSR     DSHORT
        LDX     #SECBUF
        LDY     #0                  ; データを待つ回数
.r:
        LDA     IO_FDCFLAG
        BMI     .data
        BITA    #0x40
        BNE     .end
        LEAY    -1,Y
        BNE     .r
        LDA     #FDC_FORCE
        STA     IO_FDCCMD
        PULS    CC
        BRA     .bad
.data:
        LDA     IO_FDCDAT
        STA     ,X+
        BRA     .r
.end:
        PULS    CC
        LDA     IO_FDCCMD
        STA     FDCERR
        BITA    #0x9C               ; ノットレディ / 見つからない / CRC / 取りこぼし
        BNE     .bad
        CMPX    #SECBUF+256
        BNE     .bad
        BSR     DSTOP
        ORCC    #0x04
        PULS    X,Y,PC
.bad:
        CLR     SECBUF              ; 途中まで読んだものを記録と間違えないように
        BSR     DSTOP
.out:
        ANDCC   #0xFB
        PULS    X,Y,PC

; ---------------------------------------------------------------------
; DWRITE - SECBUF を HSDRIVE の記録セクタに書く。Z = 書けた
; ---------------------------------------------------------------------
DWRITE:
        PSHS    X,Y
        LBSR    DSTART
        BNE     .out
        LDA     #HS_SECTOR
        STA     IO_FDCSEC
        LDA     #FDC_CYL
        STA     IO_FDCTRK
        PSHS    CC                  ; 転送のあいだは割り込みを止める (2ms のタイマーで
        ORCC    #0x50               ; 1 バイト 32us の受け渡しに遅れないように)
        LDA     #FDC_WRITE
        STA     IO_FDCCMD
        LBSR    DSHORT
        LDX     #SECBUF
        LDY     #0
.w:
        LDA     IO_FDCFLAG
        BMI     .data
        BITA    #0x40
        BNE     .end
        LEAY    -1,Y
        BNE     .w
        LDA     #FDC_FORCE
        STA     IO_FDCCMD
        PULS    CC
        BRA     .bad
.data:
        LDA     ,X+
        STA     IO_FDCDAT
        BRA     .w
.end:
        PULS    CC
        LDA     IO_FDCCMD
        STA     FDCERR
        BITA    #0xDC               ; 書き込み禁止も失敗
        BNE     .bad
        LBSR    DSTOP
        ORCC    #0x04
        PULS    X,Y,PC
.bad:
        LBSR    DSTOP
.out:
        ANDCC   #0xFB
        PULS    X,Y,PC
