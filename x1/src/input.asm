; =====================================================================
; input.asm - キーボードとジョイスティック (X1)
; =====================================================================
; X1 のキーボードはサブ CPU (80C49) がつないでいて、ポート 1900h で
; コマンドを送って答えを読む。8255 ポート B (1A01h) の
;   bit6 = 1 : サブ CPU がまだ受け取っていない (送るのを待つ)
;   bit5 = 1 : サブ CPU から読むものがない      (読むのを待つ)
; ゲームの残りの部分は PC-8801 版のキーマトリクス (KEYNOW, 15 バイト,
; 1 = 押されている) を見ているので、ここで X1 のキーをその形に並べなおす。
;
; 使うコマンド:
;   E3h ゲームキー: 3 バイト。同時押しがわかる (1 = 押されている)。
;       Q W E A D Z X C / テンキー 7 4 1 8 2 9 6 3 / ESC 1 - + * TAB SPACE RETURN
;       X1turbo で足されたコマンドで、初代 X1 は答えないことがある。
;       答えがなければ (待ちきれなければ) 使うのをやめる (GKNONE)。
;   E6h キーデータ: 2 バイト (フラグ, コード)。最後に押されたキー 1 つだけ。
;       フラグ bit6 = 0 なら押されている。離すと FFh, 00h。
;       カーソルキー 1Eh 上 / 1Fh 下 / 1Dh 左 / 1Ch 右、英数字はその文字。
; E6h は同時押しがわからないので、ゲームキーでわかるキー (スペースなど) は
; E6h では見ない。矢印を押したままスペースを押して離すと E6h は「離した」に
; なるが、そのときゲームキーの何かが離れていれば矢印はそのまま押されている
; ことにする。
; ジョイスティックは PSG の I/O ポート A (レジスタ 0Eh)。
; =====================================================================

; キーの位置 (PC-8801 版のキーマトリクスの ポート, ビットマスク)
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

SUB_WAIT        EQU 2000        ; サブ CPU を待つ回数 (1 回 50 サイクルほど = 25ms)

; ---------------------------------------------------------------------
; SUBPUT - サブ CPU に 1 バイト送る (A)。CY = 待ちきれなかった
; SUBGET - サブ CPU から 1 バイト読む (A)。CY = 待ちきれなかった
;   壊す: AF, BC, DE
; ---------------------------------------------------------------------
SUBPUT:
        PUSH    AF
        LD      DE,SUB_WAIT
        LD      BC,P_PPI_B
.w:
        IN      A,(C)
        AND     0x40
        JR      Z,.go
        DEC     DE
        LD      A,D
        OR      E
        JR      NZ,.w
        POP     AF
        SCF
        RET
.go:
        POP     AF
        LD      BC,P_SUB
        OUT     (C),A
        OR      A
        RET

SUBGET:
        LD      DE,SUB_WAIT
        LD      BC,P_PPI_B
.w:
        IN      A,(C)
        AND     0x20
        JR      Z,.go
        DEC     DE
        LD      A,D
        OR      E
        JR      NZ,.w
        SCF
        RET
.go:
        LD      BC,P_SUB
        IN      A,(C)
        OR      A
        RET

; SUBDRAIN - 前のコマンドの答えが残っていれば読み捨てる
SUBDRAIN:
        LD      BC,P_PPI_B
        IN      A,(C)
        AND     0x20
        RET     NZ
        LD      BC,P_SUB
        IN      A,(C)
        JR      SUBDRAIN

; ---------------------------------------------------------------------
; SUBINIT - キーの割り込みを止める (E4h, 00h)。起動時に 1 回
; ---------------------------------------------------------------------
SUBINIT:
        CALL    SUBDRAIN
        LD      A,0xE4
        CALL    SUBPUT
        RET     C
        XOR     A
        CALL    SUBPUT
        JP      SUBDRAIN

; ---------------------------------------------------------------------
; READKEYS - キーを読んで KEYNOW に入れる (1 = 押されている)
;            前の状態は KEYPREV に残す
; ---------------------------------------------------------------------
READKEYS:
        LD      HL,KEYNOW
        LD      DE,KEYPREV
        LD      BC,15
        LDIR
        LD      HL,KEYNOW
        LD      B,15
.clr:
        LD      (HL),0
        INC     HL
        DJNZ    .clr
        CALL    SUBDRAIN
        ; --- ゲームキー (E3h) ---
        LD      HL,GKNOW
        LD      DE,GKPREV
        LD      BC,3
        LDIR
        LD      A,(GKNONE)
        OR      A
        JR      NZ,.nogk
        LD      A,0xE3
        CALL    SUBPUT
        JR      C,.gkfail
        LD      HL,GKNOW
        LD      B,3
.gk:
        PUSH    BC
        PUSH    HL
        CALL    SUBGET
        POP     HL
        POP     BC
        JR      C,.gkfail
        LD      (HL),A
        INC     HL
        DJNZ    .gk
        JR      .gkok
.gkfail:
        LD      A,1                     ; 答えない: このあとは E6h だけで読む
        LD      (GKNONE),A
.nogk:
        LD      HL,GKNOW
        LD      (HL),0
        INC     HL
        LD      (HL),0
        INC     HL
        LD      (HL),0
        CALL    SUBDRAIN
.gkok:
        LD      HL,GKMAP
        CALL    GKTOMAT
        ; --- キーデータ (E6h) ---
        LD      A,0xE6
        CALL    SUBPUT
        JR      C,.e6done
        CALL    SUBGET
        JR      C,.e6done
        LD      L,A                     ; フラグ
        PUSH    HL
        CALL    SUBGET
        POP     HL
        JR      C,.e6done
        LD      H,A                     ; コード
        BIT     6,L
        JR      Z,.press
        ; 離した: ゲームキーのどれかが離れたのなら、それのこととみなす
        LD      HL,GKPREV
        LD      DE,GKNOW
        LD      B,3
.rel:
        LD      A,(DE)
        CPL
        AND     (HL)
        JR      NZ,.e6done
        INC     HL
        INC     DE
        DJNZ    .rel
        XOR     A
        LD      (E6KEY),A
        JR      .e6done
.press:
        LD      A,H
        PUSH    HL
        CALL    GKCOVERED               ; ゲームキーでわかるキーは見ない
        POP     HL
        JR      Z,.e6done
        LD      A,H
        LD      (E6KEY),A
.e6done:
        LD      A,(E6KEY)
        OR      A
        CALL    NZ,CODETOMAT
        ; ジョイスティックを方向キーに合わせて取り込む
        JP      READJOY

; ---------------------------------------------------------------------
; GKCOVERED - コード A がゲームキーでわかるキーなら Z
;   ゲームキーが使えないときは何も覆わない (NZ)
; ---------------------------------------------------------------------
GKCOVERED:
        LD      C,A
        LD      A,(GKNONE)
        OR      A
        RET     NZ
        LD      A,C
        CP      0x61                    ; 'a'
        JR      C,.up
        CP      0x7B                    ; 'z' + 1
        JR      NC,.up
        SUB     0x20
.up:
        LD      HL,GKCODES
        LD      B,GKCODES_N
.lp:
        CP      (HL)
        RET     Z
        INC     HL
        DJNZ    .lp
        OR      1                       ; NZ
        RET

GKCODES:        DB      "QWEADZXC1 ",0x0D,0x1B,"-+*",0x09
GKCODES_N       EQU 16

; ---------------------------------------------------------------------
; GKTOMAT - ゲームキー (GKNOW の 3 バイト) を KEYNOW に移す
;   HL = 表 (24 組の ポート, ビット。ポート FFh = 使わない)
; ---------------------------------------------------------------------
GKTOMAT:
        LD      DE,GKNOW
        LD      C,3
.byte:
        LD      A,(DE)
        INC     DE
        LD      B,8
.bit:
        RLA                             ; bit7 から
        PUSH    AF
        LD      A,(HL)
        INC     HL
        JR      NC,.skip
        CP      0xFF
        JR      Z,.skip
        PUSH    HL
        PUSH    DE
        LD      E,A
        LD      D,0
        LD      A,(HL)
        LD      HL,KEYNOW
        ADD     HL,DE
        OR      (HL)
        LD      (HL),A
        POP     DE
        POP     HL
.skip:
        INC     HL
        POP     AF
        DJNZ    .bit
        DEC     C
        JR      NZ,.byte
        RET

GKMAP:
        ; Q W E A D Z X C (Q E C は名前入力の文字として)
        DB      0x04,0x02, K_W_P,K_W_B, 0x02,0x20, K_A_P,K_A_B
        DB      K_D_P,K_D_B, K_Z_P,K_Z_B, K_X_P,K_X_B, 0x02,0x08
        ; テンキー 7 4 1 8 2 9 6 3
        DB      0xFF,0, K_N4_P,K_N4_B, 0xFF,0, K_N8_P,K_N8_B
        DB      K_N2_P,K_N2_B, 0xFF,0, K_N6_P,K_N6_B, 0xFF,0
        ; ESC 1 - + * TAB SPACE RETURN
        DB      K_ESC_P,K_ESC_B, K_1_P,K_1_B, 0xFF,0, 0xFF,0
        DB      0xFF,0, 0xFF,0, K_SPACE_P,K_SPACE_B, K_RET_P,K_RET_B

; ---------------------------------------------------------------------
; CODETOMAT - キーのコード A を KEYNOW のビットにする
;   英字 -> ポート 2..5、数字 -> ポート 6..7 (PC-8801 の並び)、
;   カーソル・RETURN・ESC・スペース・ピリオドは表で
; ---------------------------------------------------------------------
CODETOMAT:
        CP      0x61                    ; 'a'
        JR      C,.nolow
        CP      0x7B                    ; 'z' + 1
        JR      NC,.nolow
        SUB     0x20
.nolow:
        CP      0x41                    ; 'A'
        JR      C,.notal
        CP      0x5B                    ; 'Z' + 1
        JR      NC,.notal
        SUB     0x40                    ; A = 1 (ポート 2 の bit1)
        JR      .idx
.notal:
        CP      0x30                    ; '0'
        JR      C,.notdig
        CP      0x3A                    ; '9' + 1
        JR      NC,.notdig
        SUB     0x30
        ADD     A,4*8                   ; ポート 6 から
.idx:
        ADD     A,2*8                   ; 2*8 + 番号 = ポート*8 + ビット
        LD      C,A
        AND     7
        LD      B,A
        LD      A,C
        RRCA
        RRCA
        RRCA
        AND     0x1F
        LD      E,A                     ; ポート
        LD      A,1
        INC     B
.sh:
        DEC     B
        JR      Z,.set
        ADD     A,A
        JR      .sh
.notdig:
        LD      HL,CODETBL
        LD      C,A
.lp:
        LD      A,(HL)
        INC     HL
        CP      0xFF
        RET     Z                       ; 表の終わり
        CP      C
        JR      Z,.hit
        INC     HL
        INC     HL
        JR      .lp
.hit:
        LD      E,(HL)
        INC     HL
        LD      A,(HL)
.set:
        LD      D,0
        LD      HL,KEYNOW
        ADD     HL,DE
        OR      (HL)
        LD      (HL),A
        RET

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
; READJOY - ジョイスティックを PSG の I/O ポート A (レジスタ 0Eh) から読む
;   bit0 上 / bit1 下 / bit2 左 / bit3 右 / bit5 トリガ 1 / bit6 トリガ 2。
;   いずれも 0 で押されている。ポート A/B を入力にするのは SNDINIT の一度きり
;   (レジスタ 07h の bit6/7)。
; ---------------------------------------------------------------------
READJOY:
        LD      BC,P_PSG_A
        LD      A,0x0E
        OUT     (C),A
        LD      B,P_PSG_D>>8
        IN      A,(C)
        LD      (JOYRAW),A              ; 診断表示用 (FF = 何もつながっていない)
        CPL
        LD      C,A
        AND     0x0F
        JR      Z,.trig                 ; 何も倒れていない
        BIT     0,C
        JR      Z,.nu
        LD      A,(KEYNOW+K_UP_P)
        OR      K_UP_B
        LD      (KEYNOW+K_UP_P),A
.nu:
        BIT     1,C
        JR      Z,.nd
        LD      A,(KEYNOW+K_DOWN_P)
        OR      K_DOWN_B
        LD      (KEYNOW+K_DOWN_P),A
.nd:
        BIT     2,C
        JR      Z,.nl
        LD      A,(KEYNOW+K_LEFT_P)
        OR      K_LEFT_B
        LD      (KEYNOW+K_LEFT_P),A
.nl:
        BIT     3,C
        JR      Z,.trig
        LD      A,(KEYNOW+K_RIGHT_P)
        OR      K_RIGHT_B
        LD      (KEYNOW+K_RIGHT_P),A
.trig:
        LD      A,C
        AND     0x60
        RET     Z
        LD      A,(KEYNOW+K_SPACE_P)
        OR      K_SPACE_B
        LD      (KEYNOW+K_SPACE_P),A
        RET

; ---------------------------------------------------------------------
; KEYCHK - キーが押されているか
;   入力: B = ポート番号, C = ビットマスク / 出力: A != 0 なら押されている
; ---------------------------------------------------------------------
KEYCHK:
        LD      HL,KEYNOW
        LD      D,0
        LD      E,B
        ADD     HL,DE
        LD      A,(HL)
        AND     C
        RET     Z
        LD      A,1
        OR      A
        RET

; ---------------------------------------------------------------------
; KEYHIT - このフレームに押されたか (前のフレームは離れていた)
;   入力: B = ポート番号, C = ビットマスク
; ---------------------------------------------------------------------
KEYHIT:
        LD      HL,KEYNOW
        LD      D,0
        LD      E,B
        ADD     HL,DE
        LD      A,(HL)
        AND     C
        RET     Z                       ; いま押されていない
        LD      HL,KEYPREV
        ADD     HL,DE
        LD      A,(HL)
        AND     C
        JR      Z,.new
        XOR     A                       ; 前も押されていた = 新しい入力ではない
        RET
.new:
        LD      A,1
        OR      A
        RET

; ---------------------------------------------------------------------
; SCANINPUT - 押されている方向と決定キーをまとめる
;   出力: HELDDIR (0xFF = なし), TAPDIR, ACTPRESS
; ---------------------------------------------------------------------
SCANINPUT:
        LD      A,0xFF
        LD      (TAPDIR),A
        XOR     A
        LD      (ACTPRESS),A
        LD      (DIRMASK),A

        ; --- 4 方向それぞれ押されているか (bit0 下 / bit1 左 / bit2 右 / bit3 上) ---
        ;     矢印キー / WASD / テンキー 2468 のどれでもよい
        LD      B,K_DOWN_P
        LD      C,K_DOWN_B
        CALL    KEYCHK
        JR      NZ,.on0
        LD      B,K_S_P
        LD      C,K_S_B
        CALL    KEYCHK
        JR      NZ,.on0
        LD      B,K_N2_P
        LD      C,K_N2_B
        CALL    KEYCHK
        JR      Z,.off0
.on0:
        LD      HL,DIRMASK
        SET     0,(HL)
.off0:
        LD      B,K_LEFT_P
        LD      C,K_LEFT_B
        CALL    KEYCHK
        JR      NZ,.on1
        LD      B,K_A_P
        LD      C,K_A_B
        CALL    KEYCHK
        JR      NZ,.on1
        LD      B,K_N4_P
        LD      C,K_N4_B
        CALL    KEYCHK
        JR      Z,.off1
.on1:
        LD      HL,DIRMASK
        SET     1,(HL)
.off1:
        LD      B,K_RIGHT_P
        LD      C,K_RIGHT_B
        CALL    KEYCHK
        JR      NZ,.on2
        LD      B,K_D_P
        LD      C,K_D_B
        CALL    KEYCHK
        JR      NZ,.on2
        LD      B,K_N6_P
        LD      C,K_N6_B
        CALL    KEYCHK
        JR      Z,.off2
.on2:
        LD      HL,DIRMASK
        SET     2,(HL)
.off2:
        LD      B,K_UP_P
        LD      C,K_UP_B
        CALL    KEYCHK
        JR      NZ,.on3
        LD      B,K_W_P
        LD      C,K_W_B
        CALL    KEYCHK
        JR      NZ,.on3
        LD      B,K_N8_P
        LD      C,K_N8_B
        CALL    KEYCHK
        JR      Z,.off3
.on3:
        LD      HL,DIRMASK
        SET     3,(HL)
.off3:

        ; --- いちばん新しく押した方向を使う (元の版の Input.Held と同じ) ---
        ; 決まった優先順で選ぶと、前のキーがまだ押されているあいだ
        ; 新しく押したキーが無視されて「向きが変わらない」ことになる。
        LD      A,(DIRPREV)
        CPL
        LD      B,A
        LD      A,(DIRMASK)
        LD      (DIRPREV),A             ; 次のティックのために覚えておく
        AND     B                       ; このティックで新しく押された方向
        JR      Z,.nonew
        CALL    LOWBIT
        LD      (LASTDIR),A
        JR      .resolve
.nonew:
        ; 新しい押下がないとき: いちばん新しい方向がまだ押されていればそのまま
        LD      A,(LASTDIR)
        CP      4
        JR      NC,.pickany
        LD      E,A
        LD      D,0
        LD      HL,BIT4TBL
        ADD     HL,DE
        LD      A,(DIRMASK)
        AND     (HL)
        JR      NZ,.resolve
.pickany:
        ; 離された: 残っている方向があればそれ、なければ「なし」
        LD      A,(DIRMASK)
        OR      A
        LD      A,0xFF
        JR      Z,.setlast
        LD      A,(DIRMASK)
        CALL    LOWBIT
.setlast:
        LD      (LASTDIR),A
.resolve:
        LD      A,(LASTDIR)
        LD      (HELDDIR),A
.act:
        ; おしっこ (スペース / Z / X)
        LD      B,K_SPACE_P
        LD      C,K_SPACE_B
        CALL    KEYHIT
        JR      NZ,.doact
        LD      B,K_Z_P
        LD      C,K_Z_B
        CALL    KEYHIT
        JR      NZ,.doact
        LD      B,K_X_P
        LD      C,K_X_B
        CALL    KEYHIT
        RET     Z
.doact:
        LD      A,1
        LD      (ACTPRESS),A
        RET

; ---------------------------------------------------------------------
; LOWBIT - A (0 でない) のいちばん下の立っているビットの番号を A に返す
; ---------------------------------------------------------------------
LOWBIT:
        LD      B,0
.lp:
        RRCA
        JR      C,.got
        INC     B
        JR      .lp
.got:
        LD      A,B
        RET

BIT4TBL:        DB      0x01,0x02,0x04,0x08

; ---------------------------------------------------------------------
; ANYKEY - 決定キーが押されたか (A != 0)
; ---------------------------------------------------------------------
ANYKEY:
        LD      B,K_SPACE_P
        LD      C,K_SPACE_B
        CALL    KEYHIT
        RET     NZ
        LD      B,K_RET_P
        LD      C,K_RET_B
        CALL    KEYHIT
        RET     NZ
        LD      B,K_Z_P
        LD      C,K_Z_B
        CALL    KEYHIT
        RET

; ---------------------------------------------------------------------
; KEYUP / KEYDOWN / KEYLEFT / KEYRIGHT - メニューで方向が新しく押されたか (NZ)
;   矢印キーとテンキー 8 2 4 6。WASD は名前入力で文字として使うので見ない。
; ---------------------------------------------------------------------
KEYUP:
        LD      B,K_UP_P
        LD      C,K_UP_B
        CALL    KEYHIT
        RET     NZ
        LD      B,K_N8_P
        LD      C,K_N8_B
        JP      KEYHIT
KEYDOWN:
        LD      B,K_DOWN_P
        LD      C,K_DOWN_B
        CALL    KEYHIT
        RET     NZ
        LD      B,K_N2_P
        LD      C,K_N2_B
        JP      KEYHIT
KEYLEFT:
        LD      B,K_LEFT_P
        LD      C,K_LEFT_B
        CALL    KEYHIT
        RET     NZ
        LD      B,K_N4_P
        LD      C,K_N4_B
        JP      KEYHIT
KEYRIGHT:
        LD      B,K_RIGHT_P
        LD      C,K_RIGHT_B
        CALL    KEYHIT
        RET     NZ
        LD      B,K_N6_P
        LD      C,K_N6_B
        JP      KEYHIT
