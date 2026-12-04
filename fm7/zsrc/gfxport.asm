; gfxport.asm - 描画まわりのうち機種によらない部分 (X1 版 gfx.asm から)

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

