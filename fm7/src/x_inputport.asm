; z2m.py が inputport.asm から作りました。直接編集しないこと。
; inputport.asm - キー判定のうち機種によらない部分 (X1 版 input.asm から)

K_UP_P          EQU 0x08
K_UP_B          EQU 0x02
K_RIGHT_P       EQU 0x08
K_RIGHT_B       EQU 0x04
K_DOWN_P        EQU 0x0A
K_DOWN_B        EQU 0x02
K_LEFT_P        EQU 0x0A
K_LEFT_B        EQU 0x04
K_W_P           EQU 0x04
K_W_B           EQU 0x80
K_A_P           EQU 0x02
K_A_B           EQU 0x02
K_S_P           EQU 0x04
K_S_B           EQU 0x08
K_D_P           EQU 0x02
K_D_B           EQU 0x10
K_SPACE_P       EQU 0x09
K_SPACE_B       EQU 0x40
K_Z_P           EQU 0x05
K_Z_B           EQU 0x04
K_X_P           EQU 0x05
K_X_B           EQU 0x01
K_P_P           EQU 0x04
K_P_B           EQU 0x01
K_R_P           EQU 0x04
K_R_B           EQU 0x04
K_T_P           EQU 0x04
K_T_B           EQU 0x10
K_M_P           EQU 0x03
K_M_B           EQU 0x20
K_ESC_P         EQU 0x09
K_ESC_B         EQU 0x80
K_RET_P         EQU 0x01
K_RET_B         EQU 0x80
K_STOP_P        EQU 0x09
K_STOP_B        EQU 0x01
K_N2_P          EQU 0x00
K_N2_B          EQU 0x04
K_N4_P          EQU 0x00
K_N4_B          EQU 0x10
K_N6_P          EQU 0x00
K_N6_B          EQU 0x40
K_N8_P          EQU 0x01
K_N8_B          EQU 0x01
K_1_P           EQU 0x06
K_1_B           EQU 0x02

; ---------------------------------------------------------------------
; KEYCHK - キーが押されているか
;   入力: B = ポート番号, C = ビットマスク / 出力: A != 0 なら押されている
; ---------------------------------------------------------------------
KEYCHK:
        LDU     #KEYNOW
        LDB     #0
        STB     <ZD
        LDB     <ZB
        STB     <ZE
        LDD     <ZD
        LEAU    D,U
        LDA     ,U
        ANDA    <ZC
        BNE     .zz1
        RTS
.zz1
        LDA     #1
        TSTA
        RTS

; ---------------------------------------------------------------------
; KEYHIT - このフレームに押されたか (前のフレームは離れていた)
;   入力: B = ポート番号, C = ビットマスク
; ---------------------------------------------------------------------
KEYHIT:
        LDU     #KEYNOW
        LDB     #0
        STB     <ZD
        LDB     <ZB
        STB     <ZE
        LDD     <ZD
        LEAU    D,U
        LDA     ,U
        ANDA    <ZC
        ; いま押されていない
        BNE     .zz2
        RTS
.zz2
        LDU     #KEYPREV
        LDD     <ZD
        LEAU    D,U
        LDA     ,U
        ANDA    <ZC
        BEQ     .new
        ; 前も押されていた = 新しい入力ではない
        CLRA
        RTS
.new:
        LDA     #1
        TSTA
        RTS

; ---------------------------------------------------------------------
; SCANINPUT - 押されている方向と決定キーをまとめる
;   出力: HELDDIR (0xFF = なし), TAPDIR, ACTPRESS
; ---------------------------------------------------------------------
SCANINPUT:
        LDA     #0xFF
        STA     TAPDIR
        CLRA
        STA     ACTPRESS
        STA     DIRMASK

        ; --- 4 方向それぞれ押されているか (bit0 下 / bit1 左 / bit2 右 / bit3 上) ---
        ;     矢印キー / WASD / テンキー 2468 のどれでもよい
        LDB     #K_DOWN_P
        STB     <ZB
        LDB     #K_DOWN_B
        STB     <ZC
        BSR     KEYCHK
        BNE     .on0
        LDB     #K_S_P
        STB     <ZB
        LDB     #K_S_B
        STB     <ZC
        BSR     KEYCHK
        BNE     .on0
        LDB     #K_N2_P
        STB     <ZB
        LDB     #K_N2_B
        STB     <ZC
        BSR     KEYCHK
        BEQ     .off0
.on0:
        LDU     #DIRMASK
        LDB     ,U
        ORB     #(1<<(0))
        STB     ,U
.off0:
        LDB     #K_LEFT_P
        STB     <ZB
        LDB     #K_LEFT_B
        STB     <ZC
        BSR     KEYCHK
        BNE     .on1
        LDB     #K_A_P
        STB     <ZB
        LDB     #K_A_B
        STB     <ZC
        BSR     KEYCHK
        BNE     .on1
        LDB     #K_N4_P
        STB     <ZB
        LDB     #K_N4_B
        STB     <ZC
        BSR     KEYCHK
        BEQ     .off1
.on1:
        LDU     #DIRMASK
        LDB     ,U
        ORB     #(1<<(1))
        STB     ,U
.off1:
        LDB     #K_RIGHT_P
        STB     <ZB
        LDB     #K_RIGHT_B
        STB     <ZC
        BSR     KEYCHK
        BNE     .on2
        LDB     #K_D_P
        STB     <ZB
        LDB     #K_D_B
        STB     <ZC
        BSR     KEYCHK
        BNE     .on2
        LDB     #K_N6_P
        STB     <ZB
        LDB     #K_N6_B
        STB     <ZC
        BSR     KEYCHK
        BEQ     .off2
.on2:
        LDU     #DIRMASK
        LDB     ,U
        ORB     #(1<<(2))
        STB     ,U
.off2:
        LDB     #K_UP_P
        STB     <ZB
        LDB     #K_UP_B
        STB     <ZC
        BSR     KEYCHK
        BNE     .on3
        LDB     #K_W_P
        STB     <ZB
        LDB     #K_W_B
        STB     <ZC
        BSR     KEYCHK
        BNE     .on3
        LDB     #K_N8_P
        STB     <ZB
        LDB     #K_N8_B
        STB     <ZC
        BSR     KEYCHK
        BEQ     .off3
.on3:
        LDU     #DIRMASK
        LDB     ,U
        ORB     #(1<<(3))
        STB     ,U
.off3:

        ; --- いちばん新しく押した方向を使う (元の版の Input.Held と同じ) ---
        ; 決まった優先順で選ぶと、前のキーがまだ押されているあいだ
        ; 新しく押したキーが無視されて「向きが変わらない」ことになる。
        LDA     DIRPREV
        EORA    #0xFF
        STA     <ZB
        LDA     DIRMASK
        ; 次のティックのために覚えておく
        STA     DIRPREV
        ; このティックで新しく押された方向
        ANDA    <ZB
        BEQ     .nonew
        BSR     LOWBIT
        STA     LASTDIR
        BRA     .resolve
.nonew:
        ; 新しい押下がないとき: いちばん新しい方向がまだ押されていればそのまま
        LDA     LASTDIR
        CMPA    #4
        BHS     .pickany
        STA     <ZE
        LDB     #0
        STB     <ZD
        LDU     #BIT4TBL
        LDD     <ZD
        LEAU    D,U
        LDA     DIRMASK
        ANDA    ,U
        BNE     .resolve
.pickany:
        ; 離された: 残っている方向があればそれ、なければ「なし」
        LDA     DIRMASK
        TSTA
        PSHS    CC
        LDA     #0xFF
        PULS    CC
        BEQ     .setlast
        LDA     DIRMASK
        BSR     LOWBIT
.setlast:
        STA     LASTDIR
.resolve:
        LDA     LASTDIR
        STA     HELDDIR
.act:
        ; おしっこ (スペース / Z / X)
        LDB     #K_SPACE_P
        STB     <ZB
        LDB     #K_SPACE_B
        STB     <ZC
        BSR     KEYHIT
        BNE     .doact
        LDB     #K_Z_P
        STB     <ZB
        LDB     #K_Z_B
        STB     <ZC
        BSR     KEYHIT
        BNE     .doact
        LDB     #K_X_P
        STB     <ZB
        LDB     #K_X_B
        STB     <ZC
        BSR     KEYHIT
        BNE     .zz3
        RTS
.zz3
.doact:
        LDA     #1
        STA     ACTPRESS
        RTS

; ---------------------------------------------------------------------
; LOWBIT - A (0 でない) のいちばん下の立っているビットの番号を A に返す
; ---------------------------------------------------------------------
LOWBIT:
        LDB     #0
        STB     <ZB
.lp:
        LSRA
        BCC     .zz4
        ORA     #0x80
.zz4
        BLO     .got
        INC     <ZB
        BRA     .lp
.got:
        LDA     <ZB
        RTS

BIT4TBL:
        DB      0x01,0x02,0x04,0x08

; ---------------------------------------------------------------------
; ANYKEY - 決定キーが押されたか (A != 0)
; ---------------------------------------------------------------------
ANYKEY:
        LDB     #K_SPACE_P
        STB     <ZB
        LDB     #K_SPACE_B
        STB     <ZC
        BSR     KEYHIT
        BEQ     .zz5
        RTS
.zz5
        LDB     #K_RET_P
        STB     <ZB
        LDB     #K_RET_B
        STB     <ZC
        BSR     KEYHIT
        BEQ     .zz6
        RTS
.zz6
        LDB     #K_Z_P
        STB     <ZB
        LDB     #K_Z_B
        STB     <ZC
        BSR     KEYHIT
        RTS

; ---------------------------------------------------------------------
; KEYUP / KEYDOWN / KEYLEFT / KEYRIGHT - メニューで方向が新しく押されたか (NZ)
;   矢印キーとテンキー 8 2 4 6。WASD は名前入力で文字として使うので見ない。
; ---------------------------------------------------------------------
KEYUP:
        LDB     #K_UP_P
        STB     <ZB
        LDB     #K_UP_B
        STB     <ZC
        BSR     KEYHIT
        BEQ     .zz7
        RTS
.zz7
        LDB     #K_N8_P
        STB     <ZB
        LDB     #K_N8_B
        STB     <ZC
        BRA     KEYHIT
KEYDOWN:
        LDB     #K_DOWN_P
        STB     <ZB
        LDB     #K_DOWN_B
        STB     <ZC
        BSR     KEYHIT
        BEQ     .zz8
        RTS
.zz8
        LDB     #K_N2_P
        STB     <ZB
        LDB     #K_N2_B
        STB     <ZC
        BRA     KEYHIT
KEYLEFT:
        LDB     #K_LEFT_P
        STB     <ZB
        LDB     #K_LEFT_B
        STB     <ZC
        BSR     KEYHIT
        BEQ     .zz9
        RTS
.zz9
        LDB     #K_N4_P
        STB     <ZB
        LDB     #K_N4_B
        STB     <ZC
        BRA     KEYHIT
KEYRIGHT:
        LDB     #K_RIGHT_P
        STB     <ZB
        LDB     #K_RIGHT_B
        STB     <ZC
        BSR     KEYHIT
        BEQ     .zz10
        RTS
.zz10
        LDB     #K_N6_P
        STB     <ZB
        LDB     #K_N6_B
        STB     <ZC
        BRA     KEYHIT
