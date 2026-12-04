; z2m.py が gfxport.asm から作りました。直接編集しないこと。
; gfxport.asm - 描画まわりのうち機種によらない部分 (X1 版 gfx.asm から)

; ---------------------------------------------------------------------
; FONTADDR - 文字コードからグリフ (8 バイト) のアドレス
;   入力: A = 文字 (ASCII)
;   出力: HL
; ---------------------------------------------------------------------
FONTADDR:
        SUBA    #32
        BHS     .ge
        CLRA
.ge:
        CMPA    #FONT_COUNT
        BLO     .lt
        CLRA
.lt:
        PSHS    CC
        STU     <ZH
        STA     <ZL
        LDU     <ZH
        PULS    CC
        PSHS    CC
        STU     <ZH
        LDB     #0
        STB     <ZH
        LDU     <ZH
        PULS    CC
        PSHS    CC
        PSHS    A
        TFR     U,D
        LEAU    D,U
        PULS    A
        PULS    CC
        PSHS    CC
        PSHS    A
        TFR     U,D
        LEAU    D,U
        PULS    A
        PULS    CC
        PSHS    CC
        PSHS    A
        TFR     U,D
        LEAU    D,U
        PULS    A
        PULS    CC
        PSHS    CC
        LDB     #((FONTDATA)>>8)&0xFF
        STB     <ZD
        LDB     #(FONTDATA)&0xFF
        STB     <ZE
        PULS    CC
        PSHS    A
        TFR     U,D
        ADDD    <ZD
        TFR     D,U
        PULS    A
        RTS

; ---------------------------------------------------------------------
; DRAWSTR - 0 終端の文字列を描く
;   入力: HL = 文字列, B = バイト列, C = ドット行, GFX_COL = 色
; ---------------------------------------------------------------------
DRAWSTR:
        LDA     ,U
        TSTA
        ANDCC   #0xFE
        BNE     .zz1
        RTS
.zz1
        PSHS    U
        LDB     <ZC
        PSHS    B
        LDB     <ZB
        PSHS    B
        BSR     DRAWCHAR
        PULS    D
        STD     <ZB
        PULS    U
        LEAU    1,U
        INC     <ZB
        LDA     <ZB
        CMPA    #80
        BLO     .zz2
        RTS
.zz2
        BRA     DRAWSTR

; ---------------------------------------------------------------------
; NUMSTR - 16bit の値を 10 進文字列にする (右詰め、上位はスペース)
;   入力: HL = 値, DE = 書き込み先, B = 桁数
;   出力: DE の先に 0 終端の文字列
; ---------------------------------------------------------------------
NUMSTR:
        LDD     <ZD
        PSHS    D
        LDB     <ZB
        STB     <ZC
        LDA     <ZE
        ADDA    <ZC
        STA     <ZE
        BHS     .n1
        INC     <ZD
.n1:
        CLRA
        ; 終端
        STA     [ZD]
.loop:
        TST     <ZE
        BNE     .zz3
        DEC     <ZD
.zz3
        DEC     <ZE
        ; HL /= 10, A = 余り  (DE は保たれる)
        BSR     DIV10
        ADDA    #'0'
        STA     [ZD]
        DEC     <ZC
        BEQ     .done
        TFR     U,D
        STU     <ZH
        ORA     <ZL
        BNE     .loop
.pad:
        TST     <ZE
        BNE     .zz4
        DEC     <ZD
.zz4
        DEC     <ZE
        LDA     #' '
        STA     [ZD]
        DEC     <ZC
        BNE     .pad
.done:
        PULS    B
        STB     <ZD
        PULS    B
        STB     <ZE
        RTS

; ---------------------------------------------------------------------
; DIV10 - HL / 10 -> HL, 余り -> A   (DE は保つ)
; ---------------------------------------------------------------------
DIV10:
        ; 呼び出し側は C を桁数に使っている
        LDD     <ZB
        PSHS    D
        LDB     #16
        STB     <ZB
        LDB     #0
        STB     <ZC
.lp:
        ; 上位ビットを CY に押し出す
        TFR     U,D
        ASLB
        ROLA
        TFR     D,U
        ; 余り = 余り*2 + CY
        ROL     <ZC
        LDA     <ZC
        SUBA    #10
        BLO     .skip
        STA     <ZC
        ; 商のビットを立てる
        STU     <ZH
        INC     <ZL
        LDU     <ZH
.skip:
        DEC     <ZB
        BNE     .lp
        LDA     <ZC
        PULS    B
        STB     <ZB
        PULS    B
        STB     <ZC
        RTS

; ---------------------------------------------------------------------
; HEXB - A を 16 進 2 桁にして (DE) に書く (デバッグ用)
; ---------------------------------------------------------------------
HEXB:
        STA     <ZC
        LSRA
        BCC     .zz5
        ORA     #0x80
.zz5
        LSRA
        BCC     .zz6
        ORA     #0x80
.zz6
        LSRA
        BCC     .zz7
        ORA     #0x80
.zz7
        LSRA
        BCC     .zz8
        ORA     #0x80
.zz8
        BSR     .nib
        LDA     <ZC
.nib:
        ANDA    #0x0F
        ADDA    #'0'
        CMPA    #'9'+1
        BLO     .put
        ADDA    #7
.put:
        STA     [ZD]
        INC     <ZE
        BNE     .zz9
        INC     <ZD
.zz9
        RTS

