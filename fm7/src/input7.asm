; =====================================================================
; input7.asm - キーボードとジョイスティック (FM-7)
; =====================================================================
; FM-7 のキーボードは押したときのコードとリピート (700ms のあと 70ms ごと) を
; 送るだけで、離したことは送らない。割り込み (rt.asm の IRQ) がコードと時刻を
; 取っておき、ここでは
;   ・はじめて押されたら、そのティックだけ押されている
;   ・リピートが来ているあいだは押されている (最後のリピートから 120ms)
; として、PC-8801 版のキーマトリクスの形 (KEYNOW, 1 = 押されている) に並べる。
; ゲームのほかの部分 (inputport.asm など) は PC-8801 版のまま。
; 押し続けると、1 歩動いてから 0.7 秒止まり、そのあと歩き続ける (FM-7 のゲームの常)。
; テンキーの 2 4 6 8 は数字キーと同じコードなので、どちらにも数える。
; ジョイスティックは FM 音源カードの I/O ポート A (レジスタ 0Eh、0Fh で 1 本目を選ぶ)。
; =====================================================================

; ---------------------------------------------------------------------
; READKEYS - キーを読んで KEYNOW に入れる。前の状態は KEYPREV に
;   壊すのは翻訳したコードと同じ (A, B..E, HL)。X, Y は保つ
; ---------------------------------------------------------------------
READKEYS:
        PSHS    X,Y
        LDX     #KEYNOW
        LDY     #KEYPREV
        LDB     #15
.cp:
        LDA     ,X
        STA     ,Y+
        CLR     ,X+
        DECB
        BNE     .cp
        ; 押されているか: はじめての押下が来ている / リピートの間合いの中
        ORCC    #0x10               ; 割り込みを止めて読む
        LDA     <KEYPRESS
        CLR     <KEYPRESS
        LDB     <KEYCODE
        STB     <GTMP
        PSHS    A
        LDD     <KEYHOLDEND
        SUBD    <TICKS
        BPL     .held               ; まだ間合いの中 (0 も含む)
        CLR     <KEYCODE            ; 切れた: 次に来たら新しい押下
.held2:
        ANDCC   #0xEF
        PULS    A
        TSTA
        BEQ     .joy
        BRA     .map
.held:
        ANDCC   #0xEF
        PULS    A
.map:
        LDA     <GTMP
        BSR     CODETOMAT
.joy:
        BSR     READJOY
        PULS    X,Y,PC

; ---------------------------------------------------------------------
; CODETOMAT - キーのコード A を KEYNOW のビットにする
;   英字 -> ポート 2..5、数字 -> ポート 6..7 (PC-8801 の並び)。2 4 6 8 は
;   テンキーのビットも立てる。カーソル・RETURN・ESC・スペース・ピリオドは表で
; ---------------------------------------------------------------------
CODETOMAT:
        CMPA    #0x61               ; 'a'
        BLO     .nolow
        CMPA    #0x7B
        BHS     .nolow
        SUBA    #0x20
.nolow:
        CMPA    #0x41               ; 'A'
        BLO     .notal
        CMPA    #0x5B
        BHS     .notal
        SUBA    #0x40               ; A = 1 (ポート 2 の bit1)
        BRA     .idx
.notal:
        CMPA    #0x30               ; '0'
        BLO     .tbl
        CMPA    #0x3A
        BHS     .tbl
        PSHS    A
        LDX     #TENTBL
        SUBA    #0x30
        LDB     A,X                 ; テンキー: (ポート << 4) | ビット番号, FF = なし
        CMPB    #0xFF
        BEQ     .noten
        TFR     B,A
        ANDB    #0x0F
        LSRA
        LSRA
        LSRA
        LSRA
        BSR     SETBIT
.noten:
        PULS    A
        SUBA    #0x30
        ADDA    #4*8                ; ポート 6 から
.idx:
        ADDA    #2*8                ; ポート * 8 + ビット
        TFR     A,B
        ANDB    #7
        LSRA
        LSRA
        LSRA
        BRA     SETBIT
.tbl:
        LDX     #CODETBL
.lp:
        LDB     ,X+
        CMPB    #0xFF
        BEQ     .ret
        CMPA    -1,X
        BEQ     .hit
        LEAX    2,X
        BRA     .lp
.hit:
        LDA     ,X                  ; ポート
        LDB     1,X                 ; ビットマスク
        LDX     #KEYNOW
        ORB     A,X
        STB     A,X
.ret:
        RTS

; SETBIT - KEYNOW のポート A のビット番号 B を立てる
SETBIT:
        LDX     #KEYNOW
        PSHS    A
        LDA     #1
        TSTB
        BEQ     .s
.sh:
        ASLA
        DECB
        BNE     .sh
.s:
        PULS    B                   ; B = ポート
        ABX
        ORA     ,X
        STA     ,X
        RTS

; 数字 0..9 のテンキーのビット ((ポート << 4) | ビット番号)
TENTBL:
        DB      0xFF, 0xFF, 0x02, 0xFF, 0x04, 0xFF, 0x06, 0xFF, 0x10, 0xFF

CODETBL:
        DB      0x1E, K_UP_P, K_UP_B
        DB      0x1F, K_DOWN_P, K_DOWN_B
        DB      0x1D, K_LEFT_P, K_LEFT_B
        DB      0x1C, K_RIGHT_P, K_RIGHT_B
        DB      0x0D, K_RET_P, K_RET_B
        DB      0x1B, K_ESC_P, K_ESC_B
        DB      0x20, K_SPACE_P, K_SPACE_B
        DB      0x2E, 0x07, 0x20        ; ピリオド
        DB      0xFF

; ---------------------------------------------------------------------
; READJOY - ジョイスティック 1 本目 (FM 音源カードがあるときだけ)
;   レジスタ 0Fh に 2Fh を書いて選び、0Eh を「ジョイスティック読み (9)」で読む。
;   bit0 上 / 1 下 / 2 左 / 3 右 / 4,5 トリガ。0 で押されている。
;   方向がなくてもトリガは読む。
; ---------------------------------------------------------------------
READJOY:
        LDA     FMBOARD
        BEQ     .ret
        LDA     #0x0F
        STA     <ZT
        LDA     #0x2F
        LBSR    OPNWA               ; レジスタ <ZT に A を書く
        LDA     #0x0E
        STA     IO_OPNDAT
        LDA     #3
        STA     IO_OPNCMD
        CLRA
        STA     IO_OPNCMD
        LDA     #9
        STA     IO_OPNCMD
        LDB     IO_OPNDAT
        CLRA
        STA     IO_OPNCMD
        STB     JOYRAW
        COMB
        LDX     #KEYNOW
        BITB    #0x01
        BEQ     .nu
        LDA     K_UP_P,X
        ORA     #K_UP_B
        STA     K_UP_P,X
.nu:
        BITB    #0x02
        BEQ     .nd
        LDA     K_DOWN_P,X
        ORA     #K_DOWN_B
        STA     K_DOWN_P,X
.nd:
        BITB    #0x04
        BEQ     .nl
        LDA     K_LEFT_P,X
        ORA     #K_LEFT_B
        STA     K_LEFT_P,X
.nl:
        BITB    #0x08
        BEQ     .nr
        LDA     K_RIGHT_P,X
        ORA     #K_RIGHT_B
        STA     K_RIGHT_P,X
.nr:
        BITB    #0x30
        BEQ     .ret
        LDA     K_SPACE_P,X
        ORA     #K_SPACE_B
        STA     K_SPACE_P,X
.ret:
        RTS
