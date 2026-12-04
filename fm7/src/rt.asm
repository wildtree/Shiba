; =====================================================================
; rt.asm - 翻訳したコードが使う補助ルーチンと、時間 (タイマー割り込み)
; =====================================================================
; 翻訳したコードのレジスタ: A = A, B C D E = <ZB <ZC <ZD <ZE, HL = U,
; IX = X, IY = Y。ここのルーチンも同じ約束で受け渡しする。
; =====================================================================

; ---------------------------------------------------------------------
; ZLDIR - Z80 の LDIR: (HL) から (DE) へ BC バイト。HL, DE は進み BC = 0
; ZLDDR - Z80 の LDDR: うしろから
; ZCPIR - Z80 の CPIR: (HL) を A と比べながら進む。見つかれば Z
;   X, Y, A と CC (LDIR / LDDR) は保つ
; ---------------------------------------------------------------------
ZLDIR:
        PSHS    CC,A,X,Y
        LDX     <ZB
        BEQ     .done
        LDY     <ZD
.lp:
        LDA     ,U+
        STA     ,Y+
        LEAX    -1,X
        BNE     .lp
        STY     <ZD
        CLR     <ZB
        CLR     <ZC
.done:
        PULS    CC,A,X,Y,PC

ZLDDR:
        PSHS    CC,A,X,Y
        LDX     <ZB
        BEQ     .done
        LDY     <ZD
.lp:
        LDA     ,U
        STA     ,Y
        LEAU    -1,U
        LEAY    -1,Y
        LEAX    -1,X
        BNE     .lp
        STY     <ZD
        CLR     <ZB
        CLR     <ZC
.done:
        PULS    CC,A,X,Y,PC

ZCPIR:
        PSHS    X
        LDX     <ZB
.lp:
        LEAX    -1,X
        CMPA    ,U+
        BEQ     .found
        CMPX    #0
        BNE     .lp
        STX     <ZB
        ANDCC   #0xFB               ; 見つからない: NZ
        PULS    X,PC
.found:
        STX     <ZB
        ORCC    #0x04               ; Z
        PULS    X,PC

; ---------------------------------------------------------------------
; IRQ - タイマー (2.0345ms ごと) とキー
;   タイマー: TICKS を数え、60Hz のフレームを FRAMES60 に数える
;   キー: コードを KEYCODE に。前と同じキーが短い間隔で来たらリピートとみなし、
;         しばらく押されていることにする (FM-7 のキーボードは離したことを送らない)
; ---------------------------------------------------------------------
IRQ:
        LDA     IO_IRQSTAT          ; 読むとタイマーの印が下りる
        BITA    #0x04
        BNE     .notimer
        LDX     <TICKS
        LEAX    1,X
        STX     <TICKS
        LDD     <FRAMEACC
        ADDD    #FRAME_ACC_STEP
        CMPD    #FRAME_ACC_ONE
        BLO     .nf
        SUBD    #FRAME_ACC_ONE
        INC     <FRAMES60
.nf:
        STD     <FRAMEACC
        LDA     IO_IRQSTAT
.notimer:
        BITA    #0x01
        BNE     .nokey
        LDB     IO_KEYHI            ; bit7 = コードの bit8 (PF キーなど)
        LDA     IO_KEY              ; 読むとキーの割り込みが下りる
        TSTB
        BMI     .nokey              ; PF キーは使わない
        CMPA    <KEYCODE
        BNE     .new
        LDD     <TICKS
        SUBD    <KEYLAST
        CMPD    #KEY_REPEAT_TK
        BHI     .new2
        ; リピート: しばらく押されていることにする
        LDD     <TICKS
        STD     <KEYLAST
        ADDD    #KEY_HOLD_TK
        STD     <KEYHOLDEND
        BRA     .pressed
.new:
        STA     <KEYCODE
.new2:
        LDD     <TICKS
        STD     <KEYLAST
        STD     <KEYHOLDEND         ; はじめの 1 回はそのティックだけ
.pressed:
        LDA     #1
        STA     <KEYPRESS
.nokey:
        RTI

NOINT:
        RTI

; ---------------------------------------------------------------------
; VBPOLL - 60Hz のフレームを数える (PC-8801 版の「垂直帰線の立ち上がり」の代わり)
;   重い処理の途中でときどき呼ぶ。レジスタは壊さない。
;   VSYNCPERTICK 回ごとに音 (BGM と効果音) も 1 ティック進める。
;   FM-7 には垂直帰線を読むところがないので、タイマー割り込みで数えた時間を使う。
; ---------------------------------------------------------------------
VBPOLL:
        PSHS    CC,A,B
        LDA     <FRAMES60
        CMPA    <VBSEEN
        BEQ     .snd
.lp:
        INC     <VBSEEN
        INC     VBCOUNT
        LDA     SNDPHASE
        BEQ     .tick
        DEC     SNDPHASE
        BRA     .next
.tick:
        LDA     #VSYNCPERTICK-1
        STA     SNDPHASE
        INC     SNDPEND
.next:
        LDA     <FRAMES60
        CMPA    <VBSEEN
        BNE     .lp
        ; フレームごとに、たまっているコマンドをサブが空いていれば送る。
        ; (CMDBUF がいっぱいになるまで待つと、そのあと何も描かない場面
        ; (ステージの終わりの待ちなど) で最後のコマンドが届かない)
        LDA     <CMDLEN
        BEQ     .snd
        LDA     <INFLUSH
        BNE     .snd
        LDA     IO_SUBCTL
        BMI     .snd                ; サブが忙しい -> つぎのフレームで
        LBSR    SUBFLUSH
.snd:
        LDA     SNDPEND
        BEQ     .ret
        ; 音を進める (翻訳したコードなので、レジスタの置き場を取っておく)
        PSHS    X,Y,U
        LDD     <ZB
        STD     <SAVEZ
        LDD     <ZD
        STD     <SAVEZ+2
        LDD     <ZH
        STD     <SAVEZ+4
        LDD     <ZT
        STD     <SAVEZ+6
        JSR     SNDPUMP
        LDD     <SAVEZ
        STD     <ZB
        LDD     <SAVEZ+2
        STD     <ZD
        LDD     <SAVEZ+4
        STD     <ZH
        LDD     <SAVEZ+6
        STD     <ZT
        PULS    X,Y,U
.ret:
        PULS    CC,A,B,PC
