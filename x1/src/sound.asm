; =====================================================================
; sound.asm - BGM と効果音 (X1)
; =====================================================================
; FM 音源ボード (CZ-8BS1, YM2151 = OPM) があれば BGM は FM 3 声
; (チャンネル 0,1,2 = 主旋律 / 和音 / ベース)。音色は PC-8801 版 (YM2203)
; と同じ値で、OPN と OPM のオペレータの並び (S1,S3,S2,S4) は同じなので
; レジスタの場所だけ読み替えて積む。
; ボードがなければ PSG (AY-3-8910) のチャンネル B = 主旋律、C = ベースで鳴らす
; (和音は鳴らさない)。PSG には音量の形がないので、ここで少しずつ下げる。
; 効果音はどちらでも PSG のチャンネル A。
;
; PSG: 1C00h にレジスタ番号、1B00h にデータ。クロック 2MHz で
;      音の高さ = 125000 / 周期。PC-8801 版の SSG (62400 / 周期) の倍の周期にする。
; OPM: 0700h にレジスタ番号、0701h にデータ (読むとステータス, bit7 = ビジー)。
;      X1 のボードはクロックが 4MHz (標準の 3.58MHz より 1.92 半音高い) なので、
;      2 半音下の音を指定して KF で 8 セントほど上げる。
; PSG の I/O ポート A/B はジョイスティック用に入力のままにしておく。
; =====================================================================

; 効果音の番号
; ==== sfxgen.py ここから (効果音の番号) ====
SFX_STEP        EQU 0
SFX_MARK        EQU 1
SFX_INVALID     EQU 2
SFX_OVERWRITE   EQU 3
SFX_TERRITORY   EQU 4
SFX_ENEMYTERR   EQU 5
SFX_ENEMYOUT    EQU 6
SFX_MISS        EQU 7
SFX_CARHIT      EQU 8
SFX_ITEM        EQU 9
SFX_RAIN        EQU 10
SFX_THUNDER     EQU 11
SFX_KICKED      EQU 12
SFX_BARK        EQU 13
SFX_PEEDRIP     EQU 14
SFX_SELECT      EQU 15
SFX_START       EQU 16
SFX_EXTEND      EQU 17
SFX_ACHIEVE     EQU 18
SFX_NAMEOK      EQU 19
SFX_NSFX        EQU 20
; ==== sfxgen.py ここまで (効果音の番号) ====

; BGM の番号
BGM_TITLE       EQU 0
BGM_STAGE       EQU 1
BGM_BONUS       EQU 2
BGM_BOSS        EQU 3
BGM_CLEAR       EQU 4
BGM_OVER        EQU 5
BGM_FAIL        EQU 6
BGM_NONE        EQU 0xFF

OPM_KF          EQU 5 << 2      ; 4MHz の分を合わせる KF (+7.8 セント)
PSG_VOL0        EQU 13          ; PSG の BGM: 鳴らしはじめの音量
PSG_VOLMIN      EQU 9           ; 下げていく下限
PSG_BASSDOWN    EQU 2           ; ベースは主旋律より少し小さく

; ---------------------------------------------------------------------
; PSGW - PSG のレジスタ A に E を書く。A 以外は保つ
; ---------------------------------------------------------------------
PSGW:
        PUSH    BC
        LD      BC,P_PSG_A
        OUT     (C),A
        LD      B,P_PSG_D>>8
        OUT     (C),E
        POP     BC
        RET

; ---------------------------------------------------------------------
; OPMW - OPM のレジスタ A に E を書く (ビジーが下りるのを待ってから)。A 以外は保つ
; ---------------------------------------------------------------------
OPMW:
        PUSH    BC
        PUSH    HL
        LD      H,A
        LD      L,64                    ; ボードが変でも止まらないように
        LD      BC,P_OPM_D
.busy:
        IN      A,(C)
        RLA
        JR      NC,.ok
        DEC     L
        JR      NZ,.busy
.ok:
        DEC     C                       ; 0700h
        OUT     (C),H
        INC     C                       ; 0701h
        OUT     (C),E
        LD      A,H
        POP     HL
        POP     BC
        RET

; ---------------------------------------------------------------------
; FMDETECT - FM 音源ボードがあるか (FMBOARD = 1)
;   ステータスの使わないビット (bit2-6) が 0 であること、
;   タイマー A を回してフラグ (bit0) が立つことで確かめる。
;   割り込みは禁止のままなので、タイマーの割り込みは CPU に届かない。
; ---------------------------------------------------------------------
FMDETECT:
        XOR     A
        LD      (FMBOARD),A
        LD      BC,P_OPM_D
        IN      A,(C)
        AND     0x7C
        RET     NZ                      ; 何もつながっていない (FFh など)
        LD      A,0x14
        LD      E,0x30                  ; フラグを消してタイマーを止める
        CALL    OPMW
        LD      A,0x10
        LD      E,0xFF                  ; タイマー A = 1023 (いちばん短い)
        CALL    OPMW
        LD      A,0x11
        LD      E,0x03
        CALL    OPMW
        LD      A,0x14
        LD      E,0x05                  ; タイマー A を動かしてフラグを有効に
        CALL    OPMW
        LD      DE,2000                 ; 数ミリ秒待つ
.w:
        LD      BC,P_OPM_D
        IN      A,(C)
        RRA
        JR      C,.yes
        DEC     DE
        LD      A,D
        OR      E
        JR      NZ,.w
        JR      .stop
.yes:
        LD      A,1
        LD      (FMBOARD),A
.stop:
        LD      A,0x14
        LD      E,0x30
        JP      OPMW

; ---------------------------------------------------------------------
; SNDINIT - 音源の初期化
; ---------------------------------------------------------------------
SNDINIT:
        ; PSG: 全部切って、I/O ポートは入力のまま (レジスタ 07h の bit6/7 = 0)
        LD      A,0x3F
        LD      (MIXER),A
        LD      E,A
        LD      A,0x07
        CALL    PSGW
        LD      B,3
        LD      C,0x08
.ssgvol:
        LD      A,C
        LD      E,0
        CALL    PSGW
        INC     C
        DJNZ    .ssgvol
        LD      A,0x0D                  ; エンベロープは使わない
        LD      E,0
        CALL    PSGW
        XOR     A
        LD      (PSGVOL),A
        LD      (PSGVOL+1),A
        LD      (PSGVOL+2),A
        CALL    FMDETECT
        LD      A,(FMBOARD)
        OR      A
        JR      Z,.nofm
        ; CTC は割り込みを出さないようにリセットしておく
        LD      BC,P_CTC
        LD      D,4
.ctc:
        LD      A,0x03
        OUT     (C),A
        INC     C
        DEC     D
        JR      NZ,.ctc
        ; OPM: 8 声ともキーオフ、LFO とノイズは使わない、使わない声は音量 0
        LD      C,0
.off:
        LD      A,0x08
        LD      E,C
        CALL    OPMW
        INC     C
        LD      A,C
        CP      8
        JR      C,.off
        LD      A,0x0F
        LD      E,0
        CALL    OPMW
        LD      A,0x18
        LD      E,0
        CALL    OPMW
        LD      A,0x19
        LD      E,0
        CALL    OPMW
        LD      A,0x19
        LD      E,0x80
        CALL    OPMW
        LD      A,0x1B
        LD      E,0
        CALL    OPMW
        LD      C,0x60                  ; TL (60h-7Fh) を全部 7Fh
.tl:
        LD      A,C
        LD      E,0x7F
        CALL    OPMW
        INC     C
        LD      A,C
        CP      0x80
        JR      C,.tl
        CALL    FMLOADALL
.nofm:
        XOR     A
        LD      (SFXTIMER),A
        LD      (BGMWAIT),A
        LD      A,BGM_NONE
        LD      (BGMTUNE),A
        LD      HL,0
        LD      (SFXPTR),HL
        LD      (BGMPTR),HL
        RET

; ---------------------------------------------------------------------
; FMLOADALL - 3 つのチャンネルに音色を積む
; ---------------------------------------------------------------------
FMLOADALL:
        LD      C,0
        LD      HL,FMPATCH0
        CALL    FMLOAD
        LD      C,1
        LD      HL,FMPATCH1
        CALL    FMLOAD
        LD      C,2
        LD      HL,FMPATCH2
        JP      FMLOAD

; ---------------------------------------------------------------------
; FMLOAD - チャンネル C に HL の音色を積む (OPM)
;   音色は 4 オペレータ x 6 バイト (DT|MUL, TL, KS|AR, AM|D1R, D2R, D1L|RR)
;   のあとに FB|ALG が 1 バイト (PC-8801 版の YM2203 の値のまま)。
;   OPM のレジスタは 40h/60h/80h/A0h/C0h/E0h + スロット*8 + チャンネル。
;   スロットの並び (M1, M2, C1, C2) は OPN の op1, op3, op2, op4 と同じ。
;   OPN の AM (D1R の bit7) は OPM の AMS-EN と同じ場所。
; ---------------------------------------------------------------------
FMLOAD:
        LD      A,(FMBOARD)
        OR      A
        RET     Z
        LD      B,4                     ; オペレータ 4 つ
        LD      D,0                     ; スロットのオフセット (0,8,16,24)
.op:
        PUSH    BC
        LD      A,0x40                  ; DT1|MUL
        CALL    .put
        LD      A,0x60                  ; TL
        CALL    .put
        LD      A,0x80                  ; KS|AR
        CALL    .put
        LD      A,0xA0                  ; AMS-EN|D1R
        CALL    .put
        LD      A,0xC0                  ; DT2|D2R (DT2 = 0)
        CALL    .put
        LD      A,0xE0                  ; D1L|RR
        CALL    .put
        LD      A,D
        ADD     A,8
        LD      D,A
        POP     BC
        DJNZ    .op
        ; 左右に出す | フィードバック | アルゴリズム
        LD      A,(HL)
        OR      0xC0
        LD      E,A
        LD      A,0x20
        ADD     A,C
        JP      OPMW
.put:
        ADD     A,D
        ADD     A,C
        LD      E,(HL)
        INC     HL
        JP      OPMW

; ---------------------------------------------------------------------
; FMKEY - チャンネル (SND_CH) を 音階 (SND_NOTE) で鳴らす
;   SND_NOTE = 0 ならキーオフ。FM 音源ボードがなければ PSG で鳴らす
; ---------------------------------------------------------------------
FMKEY:
        LD      A,(FMBOARD)
        OR      A
        JP      Z,PSGKEY
        LD      A,(SND_NOTE)
        OR      A
        JR      NZ,.on
        LD      A,(SND_CH)
        LD      E,A
        LD      A,0x08
        JP      OPMW
.on:
        ; 音階 1 = C2。OPM の KC はオクターブ x 16 + 音名 (C# = 0 ... C = 14)。
        ; 4MHz の分 2 半音下げると、音階 n の (n + 20) を 12 で割ったものが
        ; オクターブ、余りが C# から数えた半音になる
        ADD     A,20
        LD      D,0
.div:
        CP      12
        JR      C,.divdone
        SUB     12
        INC     D
        JR      .div
.divdone:
        LD      E,A                     ; 半音 0..11 -> 音名 = 半音 + 半音 / 3
        LD      C,0
.d3:
        CP      3
        JR      C,.d3d
        SUB     3
        INC     C
        JR      .d3
.d3d:
        LD      A,E
        ADD     A,C
        LD      E,A
        LD      A,D
        CP      8
        JR      C,.oct
        LD      A,7
.oct:
        ADD     A,A
        ADD     A,A
        ADD     A,A
        ADD     A,A
        OR      E
        LD      (SND_FH),A              ; KC
        ; キーオフ -> 高さ -> キーオン
        LD      A,(SND_CH)
        LD      E,A
        LD      A,0x08
        CALL    OPMW
        LD      A,(SND_FH)
        LD      E,A
        LD      A,(SND_CH)
        ADD     A,0x28
        CALL    OPMW
        LD      E,OPM_KF
        LD      A,(SND_CH)
        ADD     A,0x30
        CALL    OPMW
        LD      A,(SND_CH)
        OR      0x78                    ; 4 スロットともキーオン
        LD      E,A
        LD      A,0x08
        JP      OPMW

; ---------------------------------------------------------------------
; PSGKEY - FM 音源ボードがないとき: チャンネル 0 -> PSG B, 2 -> PSG C
;   (チャンネル 1 の和音は鳴らさない)
; ---------------------------------------------------------------------
PSGKEY:
        LD      A,(SND_CH)
        CP      1
        RET     Z
        OR      A
        LD      C,1                     ; PSG のチャンネル B
        JR      Z,.ch
        LD      C,2                     ; C
.ch:
        LD      A,(SND_NOTE)
        OR      A
        JR      NZ,.on
        ; 休み: 音量 0
        LD      B,0
        LD      HL,PSGVOL
        ADD     HL,BC
        LD      (HL),0
        LD      A,0x08
        ADD     A,C
        LD      E,0
        JP      PSGW
.on:
        ; 周期 = PSGTPTBL[半音] >> オクターブ
        DEC     A
        LD      D,0
.div:
        CP      12
        JR      C,.divdone
        SUB     12
        INC     D
        JR      .div
.divdone:
        ADD     A,A
        LD      L,A
        LD      H,0
        LD      DE,PSGTPTBL
        ADD     HL,DE
        LD      E,(HL)
        INC     HL
        LD      H,(HL)
        LD      L,E                     ; HL = 周期 (いちばん低いオクターブ)
        LD      A,(SND_NOTE)
        DEC     A
        LD      B,0
.oct:
        SUB     12
        JR      C,.octd
        SRL     H
        RR      L
        JR      .oct
.octd:
        ; 周期を書く (下位 = レジスタ C*2, 上位 = C*2+1)
        LD      A,C
        ADD     A,A
        LD      E,L
        CALL    PSGW
        INC     A
        LD      E,H
        CALL    PSGW
        ; 音量を鳴らしはじめに戻す
        LD      A,PSG_VOL0
        LD      B,A
        LD      A,C
        CP      2
        LD      A,B
        JR      NZ,.v
        SUB     PSG_BASSDOWN
.v:
        LD      B,0
        LD      HL,PSGVOL
        ADD     HL,BC
        LD      (HL),A
        LD      E,A
        LD      A,0x08
        ADD     A,C
        CALL    PSGW
        ; ミキサ: このチャンネルのトーンを出す
        LD      A,(MIXER)
        LD      B,0xFD                  ; B: bit1
        DEC     C
        JR      Z,.mx
        LD      B,0xFB                  ; C: bit2
.mx:
        AND     B
        LD      (MIXER),A
        LD      E,A
        LD      A,0x07
        JP      PSGW

; ---------------------------------------------------------------------
; PSGDECAY - PSG の BGM の音量を 1 ティックぶん下げる (下限 PSG_VOLMIN)
; ---------------------------------------------------------------------
PSGFADE:
        LD      A,(FMBOARD)
        OR      A
        RET     NZ
        LD      HL,FRAMECNT
        LD      A,(HL)
        AND     3                       ; 4 ティックに 1 段
        RET     NZ
        LD      C,1
.lp:
        LD      B,0
        LD      HL,PSGVOL
        ADD     HL,BC
        LD      A,(HL)
        CP      PSG_VOLMIN+1
        JR      C,.next
        DEC     A
        LD      (HL),A
        LD      E,A
        LD      A,0x08
        ADD     A,C
        CALL    PSGW
.next:
        INC     C
        LD      A,C
        CP      3
        JR      C,.lp
        RET

; ---------------------------------------------------------------------
; SNDTICK - 1 ティック分
; ---------------------------------------------------------------------
SNDTICK:
        CALL    SFXTICK
        CALL    PSGFADE
        JP      BGMTICK

; ---------------------------------------------------------------------
; SNDPUMP - VBPOLL が数えておいたぶん音を進める
;   たまりすぎていたら (長く鳴らせなかったら) 3 ティックぶんだけにする
;   壊す: AF, BC, DE, HL
; ---------------------------------------------------------------------
SNDPUMP:
        LD      A,(SNDPEND)
        OR      A
        RET     Z
        CP      4
        JR      C,.lp
        LD      A,3
.lp:
        DEC     A
        LD      (SNDPEND),A
        CALL    SNDTICK
        LD      A,(SNDPEND)
        OR      A
        JR      NZ,.lp
        RET

; ---------------------------------------------------------------------
; SFXPLAY - 効果音 A を鳴らす (優先度が高いものだけ差し替える)
; ---------------------------------------------------------------------
SFXPLAY:
        CP      SFX_NSFX
        RET     NC
        LD      (SFXREQ),A
        LD      HL,SFXPRIO
        LD      D,0
        LD      E,A
        ADD     HL,DE
        LD      C,(HL)
        LD      A,(SFXTIMER)
        OR      A
        JR      Z,.go
        LD      A,(SFXCUR)
        LD      HL,SFXPRIO
        LD      D,0
        LD      E,A
        ADD     HL,DE
        LD      A,(HL)
        CP      C
        RET     NC
.go:
        LD      A,(SFXREQ)
        LD      (SFXCUR),A
        ADD     A,A
        LD      E,A
        LD      D,0
        LD      HL,SFXTBL
        ADD     HL,DE
        LD      A,(HL)
        INC     HL
        LD      H,(HL)
        LD      L,A
        LD      (SFXPTR),HL
        JP      SFXNEXT

SFXTICK:
        LD      A,(SFXTIMER)
        OR      A
        RET     Z
        DEC     A
        LD      (SFXTIMER),A
        RET     NZ
        ; つづき
SFXNEXT:
        LD      HL,(SFXPTR)
        LD      A,(HL)
        CP      0xFF
        JP      Z,SFXSTOP
        LD      B,(HL)
        INC     HL
        LD      C,(HL)
        INC     HL
        LD      A,(HL)
        INC     HL
        LD      (SFXVOL),A
        LD      A,(HL)
        INC     HL
        LD      (SFXTIMER),A
        LD      (SFXPTR),HL
        ; ミキサ (bit7 が立っていたらノイズ)
        LD      A,(SFXVOL)
        AND     0x80
        JR      Z,.tone
        ; ノイズの行は「周期下位」がノイズ周期。X1 の PSG は倍にする (上限 31)
        LD      A,C
        AND     0x1F
        ADD     A,A
        CP      32
        JR      C,.np
        LD      A,31
.np:
        LD      E,A
        LD      A,0x06
        CALL    PSGW
        LD      A,(MIXER)
        AND     0xF6
        OR      0x01                    ; ch A はノイズだけ
        JR      .mix
.tone:
        ; 周期: PC-8801 版の SSG の倍 (上限 0FFFh)
        SLA     C
        RL      B
        LD      A,B
        CP      0x10
        JR      C,.tp
        LD      BC,0x0FFF
.tp:
        LD      A,0x00
        LD      E,C
        CALL    PSGW
        LD      A,0x01
        LD      E,B
        CALL    PSGW
        LD      A,(MIXER)
        AND     0xF6
        OR      0x08                    ; ch A はトーンだけ
.mix:
        LD      (MIXER),A
        LD      E,A
        LD      A,0x07
        CALL    PSGW
        LD      A,(SFXVOL)
        AND     0x0F
        LD      E,A
        LD      A,0x08
        JP      PSGW

SFXSTOP:
        XOR     A
        LD      (SFXTIMER),A
        LD      E,0
        LD      A,0x08
        CALL    PSGW
        LD      A,(MIXER)
        OR      0x09                    ; ch A のトーンもノイズも止める
        LD      (MIXER),A
        LD      E,A
        LD      A,0x07
        JP      PSGW

; ---------------------------------------------------------------------
; BGMSTART - 曲 A をかける (A = BGM_NONE なら止める)
;   同じ曲がまだ鳴っているなら、そのまま続ける (画面を切り替えても途切れない)
; ---------------------------------------------------------------------
BGMSTART:
        LD      HL,(BGMPTR)
        LD      E,A
        LD      A,H
        OR      L
        LD      A,E
        JR      Z,.new                  ; いまは何も鳴っていない
        LD      HL,BGMTUNE
        CP      (HL)
        RET     Z                       ; 同じ曲が鳴っている
.new:
        LD      (BGMTUNE),A
        CP      BGM_NONE
        JP      Z,BGMSTOP
        LD      C,A
        LD      A,(MUSICON)
        OR      A
        JP      Z,BGMSTOP
        ; テンポ (1 ステップのティック数)
        LD      B,0
        LD      HL,BGMTEMPOS
        ADD     HL,BC
        LD      A,(HL)
        LD      (BGMTEMPO),A
        ; 主旋律の音色 (変わったときだけ積みなおす)
        LD      HL,BGMLEADS
        ADD     HL,BC
        LD      A,(HL)
        LD      HL,LEADNOW
        CP      (HL)
        JR      Z,.lead
        LD      (HL),A
        PUSH    BC
        LD      HL,FMPATCH0
        OR      A
        JR      Z,.ld
        LD      HL,FMPATCH3
.ld:
        PUSH    HL
        XOR     A
        LD      (SND_NOTE),A
        LD      (SND_CH),A
        CALL    FMKEY                   ; 主旋律をキーオフしてから積む
        POP     HL
        LD      C,0
        CALL    FMLOAD
        POP     BC
.lead:
        LD      A,C
        ADD     A,A
        LD      E,A
        LD      D,0
        LD      HL,BGMTBL
        ADD     HL,DE
        LD      A,(HL)
        INC     HL
        LD      H,(HL)
        LD      L,A
        LD      (BGMHEAD),HL
        LD      (BGMPTR),HL
        XOR     A
        LD      (BGMWAIT),A
        RET

BGMSTOP:
        LD      HL,0
        LD      (BGMPTR),HL
        XOR     A
        LD      (SND_NOTE),A
        LD      B,3
        LD      C,0
.off:
        PUSH    BC
        LD      A,C
        LD      (SND_CH),A
        CALL    FMKEY
        POP     BC
        INC     C
        DJNZ    .off
        RET

; ---------------------------------------------------------------------
; BGMTICK - BGM を 1 ティック進める
;   データ: 主旋律, 和音, ベース, 長さ   (音階 0 = 休み / 0xFE = そのまま
;           / 先頭が 0xFF なら最初に戻る / 0xFD なら止める)
;   長さ L の行は (L + 1) x BGMTEMPO ティック鳴らす
; ---------------------------------------------------------------------
BGMTICK:
        LD      HL,(BGMPTR)
        LD      A,H
        OR      L
        RET     Z
        LD      A,(BGMWAIT)
        OR      A
        JR      Z,.next
        DEC     A
        LD      (BGMWAIT),A
        RET
.next:
        LD      HL,(BGMPTR)
        LD      A,(HL)
        CP      0xFD
        JP      Z,BGMSTOP               ; ジングルの終わり: 鳴らしっぱなしにしない
        CP      0xFF
        JR      NZ,.play
        LD      HL,(BGMHEAD)
        LD      (BGMPTR),HL
.play:
        LD      HL,(BGMPTR)
        LD      B,3
        LD      C,0                     ; チャンネル
.chlp:
        PUSH    BC
        LD      A,(HL)
        INC     HL
        CP      0xFE
        JR      Z,.hold
        PUSH    HL
        LD      (SND_NOTE),A
        LD      A,C
        LD      (SND_CH),A
        CALL    FMKEY
        POP     HL
.hold:
        POP     BC
        INC     C
        DJNZ    .chlp
        ; 長さ: (L + 1) x テンポ ティック鳴らす
        LD      B,(HL)
        INC     HL
        LD      (BGMPTR),HL
        INC     B
        LD      A,(BGMTEMPO)
        LD      C,A
        XOR     A
.mul:
        ADD     A,C
        DJNZ    .mul
        DEC     A
        LD      (BGMWAIT),A
        RET

; =====================================================================
; データ
; =====================================================================

; --- FM の音色 -------------------------------------------------------
; 4 オペレータ x (DT|MUL, TL, KS|AR, AM|D1R, D2R, D1L|RR) + FB|ALG
; 並びは op1, op3, op2, op4 (OPN のレジスタの並びと同じ)

; 主旋律: 少し明るいリード
FMPATCH0:
        DB      0x01, 0x20, 0x1F, 0x0A, 0x00, 0x27   ; op1 (変調)
        DB      0x02, 0x2C, 0x1F, 0x0C, 0x00, 0x37   ; op3 (変調)
        DB      0x01, 0x0E, 0x1F, 0x08, 0x02, 0x2A   ; op2 (出力)
        DB      0x01, 0x10, 0x1F, 0x07, 0x02, 0x2A   ; op4 (出力)
        DB      0x1C                                 ; FB=3 ALG=4

; 和音: やわらかい音
FMPATCH1:
        DB      0x01, 0x28, 0x1A, 0x08, 0x00, 0x18
        DB      0x02, 0x30, 0x1A, 0x08, 0x00, 0x18
        DB      0x01, 0x18, 0x1A, 0x06, 0x02, 0x1A
        DB      0x02, 0x1A, 0x1A, 0x06, 0x02, 0x1A
        DB      0x0C                                 ; FB=1 ALG=4

; ベース: 太く短め
FMPATCH2:
        DB      0x01, 0x1C, 0x1F, 0x0E, 0x00, 0x3A
        DB      0x00, 0x30, 0x1F, 0x0E, 0x00, 0x3A
        DB      0x01, 0x0C, 0x1F, 0x0A, 0x04, 0x3A
        DB      0x00, 0x14, 0x1F, 0x0A, 0x04, 0x3A
        DB      0x14                                 ; FB=2 ALG=4

; タイトルの主旋律: 元の版の三角波に近い、やわらかいサイン波
FMPATCH3:
        DB      0x01, 0x7F, 0x1F, 0x00, 0x00, 0x0F   ; op1 (使わない)
        DB      0x01, 0x7F, 0x1F, 0x00, 0x00, 0x0F   ; op3 (使わない)
        DB      0x01, 0x7F, 0x1F, 0x00, 0x00, 0x0F   ; op2 (使わない)
        DB      0x01, 0x0A, 0x1C, 0x06, 0x02, 0x28   ; op4 (出力)
        DB      0x07                                 ; FB=0 ALG=7

; --- PSG の周期 (いちばん低いオクターブ C2..B2。オクターブごとに半分) ----
; クロック 2MHz のとき f = 125000 / 周期
PSGTPTBL:
        DW      1911, 1804, 1703, 1607, 1517, 1432
        DW      1351, 1276, 1204, 1136, 1073, 1012

; 音階番号: 1 = C2 (65Hz) から半音ごとに 1。0 = 休み
HOLD    EQU 0xFE

; 曲ごとの データ / テンポ (1 ステップのティック数) / 主旋律の音色
; 元の版はタイトルと夜のボーナスが「ゆっくり・三角波」、
; ステージとボスが「速め・矩形波」の同じ曲 (Audio.RenderTune)
BGMTBL:
        DW      BGM_D_MAIN, BGM_D_MAIN, BGM_D_MAIN
        DW      BGM_D_MAIN, BGM_D_CLEAR, BGM_D_OVER, BGM_D_FAIL
BGMTEMPOS:      ; 元の版 0.21 秒 / 0.16 秒 -> 6 / 5 ティック。ジングルは 1 = ティック単位
        DB      6, 5, 6, 5, 1, 1, 1
BGMLEADS:       ; 0 = FMPATCH0 (明るいリード) / 1 = FMPATCH3 (やわらかい)
        DB      1, 0, 1, 0, 0, 0, 0

; ==== sfxgen.py ここから (BGM) — 直接編集しないこと ====
; 元の版の BGM (16 小節 = 128 ステップでくり返す)
; 主旋律, 和音, ベース, ステップ数-1   (0xFF で最初に戻る)
BGM_D_MAIN:
        DB      41, 0, 13, 0
        DB      41, 29, HOLD, 0
        DB      44, 0, 8, 0
        DB      41, 29, HOLD, 0
        DB      49, 0, 13, 0
        DB      HOLD, 29, HOLD, 0
        DB      44, 0, 8, 0
        DB      HOLD, 29, HOLD, 0
        DB      39, 0, 8, 0
        DB      39, 36, HOLD, 0
        DB      44, 0, 15, 0
        DB      39, 36, HOLD, 0
        DB      48, 0, 8, 0
        DB      HOLD, 36, HOLD, 0
        DB      44, 0, 15, 0
        DB      HOLD, 36, HOLD, 0
        DB      37, 0, 10, 0
        DB      37, 37, HOLD, 0
        DB      41, 0, 17, 0
        DB      37, 37, HOLD, 0
        DB      46, 0, 10, 0
        DB      HOLD, 37, HOLD, 0
        DB      41, 0, 17, 0
        DB      HOLD, 37, HOLD, 0
        DB      42, 0, 6, 0
        DB      44, 34, HOLD, 0
        DB      46, 0, 13, 0
        DB      44, 34, HOLD, 0
        DB      42, 0, 6, 0
        DB      HOLD, 34, HOLD, 0
        DB      0, 0, 13, 0
        DB      HOLD, 34, HOLD, 0
        DB      41, 0, 13, 0
        DB      41, 29, HOLD, 0
        DB      44, 0, 8, 0
        DB      41, 29, HOLD, 0
        DB      49, 0, 13, 0
        DB      HOLD, 29, HOLD, 0
        DB      53, 0, 8, 0
        DB      HOLD, 29, HOLD, 0
        DB      51, 0, 8, 0
        DB      49, 36, HOLD, 0
        DB      48, 0, 15, 0
        DB      46, 36, HOLD, 0
        DB      44, 0, 8, 0
        DB      HOLD, 36, HOLD, 0
        DB      48, 0, 15, 0
        DB      HOLD, 36, HOLD, 0
        DB      46, 0, 6, 0
        DB      42, 34, HOLD, 0
        DB      46, 0, 13, 0
        DB      49, 34, HOLD, 0
        DB      48, 0, 8, 0
        DB      44, 36, HOLD, 0
        DB      48, 0, 15, 0
        DB      51, 36, HOLD, 0
        DB      49, 0, 13, 0
        DB      HOLD, 29, HOLD, 0
        DB      HOLD, 0, 8, 0
        DB      HOLD, 29, HOLD, 0
        DB      0, 0, 13, 0
        DB      HOLD, 29, HOLD, 0
        DB      44, 0, 8, 0
        DB      HOLD, 29, HOLD, 0
        DB      46, 0, 6, 0
        DB      HOLD, 34, HOLD, 0
        DB      49, 0, 13, 0
        DB      46, 34, HOLD, 0
        DB      42, 0, 6, 0
        DB      HOLD, 34, HOLD, 0
        DB      46, 0, 13, 0
        DB      HOLD, 34, HOLD, 0
        DB      44, 0, 13, 0
        DB      HOLD, 29, HOLD, 0
        DB      49, 0, 8, 0
        DB      44, 29, HOLD, 0
        DB      41, 0, 13, 0
        DB      HOLD, 29, HOLD, 0
        DB      44, 0, 8, 0
        DB      HOLD, 29, HOLD, 0
        DB      46, 0, 6, 0
        DB      HOLD, 34, HOLD, 0
        DB      49, 0, 13, 0
        DB      46, 34, HOLD, 0
        DB      42, 0, 6, 0
        DB      HOLD, 34, HOLD, 0
        DB      49, 0, 13, 0
        DB      HOLD, 34, HOLD, 0
        DB      48, 0, 8, 0
        DB      46, 36, HOLD, 0
        DB      44, 0, 15, 0
        DB      46, 36, HOLD, 0
        DB      48, 0, 8, 0
        DB      HOLD, 36, HOLD, 0
        DB      51, 0, 15, 0
        DB      HOLD, 36, HOLD, 0
        DB      49, 0, 10, 0
        DB      HOLD, 37, HOLD, 0
        DB      46, 0, 17, 0
        DB      41, 37, HOLD, 0
        DB      46, 0, 10, 0
        DB      HOLD, 37, HOLD, 0
        DB      49, 0, 17, 0
        DB      HOLD, 37, HOLD, 0
        DB      48, 0, 5, 0
        DB      HOLD, 32, HOLD, 0
        DB      44, 0, 12, 0
        DB      41, 32, HOLD, 0
        DB      44, 0, 5, 0
        DB      HOLD, 32, HOLD, 0
        DB      48, 0, 12, 0
        DB      HOLD, 32, HOLD, 0
        DB      46, 0, 6, 0
        DB      42, 34, HOLD, 0
        DB      46, 0, 13, 0
        DB      49, 34, HOLD, 0
        DB      51, 0, 8, 0
        DB      48, 36, HOLD, 0
        DB      44, 0, 15, 0
        DB      48, 36, HOLD, 0
        DB      49, 0, 13, 0
        DB      HOLD, 29, HOLD, 0
        DB      HOLD, 0, 8, 0
        DB      HOLD, 29, HOLD, 0
        DB      0, 0, 13, 0
        DB      HOLD, 29, HOLD, 0
        DB      HOLD, 0, 8, 0
        DB      HOLD, 29, HOLD, 0
        DB      0xFF
; ==== sfxgen.py ここまで (BGM) ====

; ==== sfxgen.py ここから (ジングル) — 直接編集しないこと ====
; 主旋律, 主旋律の 1 オクターブ下, ベース, 長さ-1   (0xFD で止まる)
BGM_D_CLEAR:
        DB      37, 25, 25, 2
        DB      37, 25, HOLD, 2
        DB      37, 25, HOLD, 2
        DB      41, 29, 32, 5
        DB      44, 32, 25, 5
        DB      41, 29, 29, 2
        DB      44, 32, 32, 2
        DB      49, 37, 37, 17
        DB      0xFD
BGM_D_FAIL:
        DB      29, 17, 5, 7
        DB      28, 16, 4, 7
        DB      27, 15, 3, 7
        DB      26, 14, 2, 23
        DB      0xFD
BGM_D_OVER:
        DB      37, 25, 13, 7
        DB      32, 20, HOLD, 7
        DB      29, 17, HOLD, 7
        DB      34, 22, 18, 3
        DB      36, 24, HOLD, 3
        DB      34, 22, HOLD, 3
        DB      33, 21, HOLD, 7
        DB      32, 20, 13, 23
        DB      0, 0, HOLD, 7
        DB      0xFD
; ==== sfxgen.py ここまで (ジングル) ====

; --- 効果音 ---------------------------------------------------------
; ==== sfxgen.py ここから (効果音) — 直接編集しないこと ====
; 優先度 (大きいほど強い。鳴っている音以下の優先度の音は鳴らない)
SFXPRIO:
        DB      1       ; STEP
        DB      5       ; MARK
        DB      5       ; INVALID
        DB      6       ; OVERWRITE
        DB      7       ; TERRITORY
        DB      2       ; ENEMYTERR
        DB      6       ; ENEMYOUT
        DB      8       ; MISS
        DB      8       ; CARHIT
        DB      6       ; ITEM
        DB      5       ; RAIN
        DB      7       ; THUNDER
        DB      5       ; KICKED
        DB      4       ; BARK
        DB      3       ; PEEDRIP
        DB      3       ; SELECT
        DB      9       ; START
        DB      9       ; EXTEND
        DB      9       ; ACHIEVE
        DB      9       ; NAMEOK

SFXTBL:
        DW      SFX_D_STEP, SFX_D_MARK, SFX_D_INVALID, SFX_D_OVERWRITE
        DW      SFX_D_TERRITORY, SFX_D_ENEMYTERR, SFX_D_ENEMYOUT, SFX_D_MISS
        DW      SFX_D_CARHIT, SFX_D_ITEM, SFX_D_RAIN, SFX_D_THUNDER
        DW      SFX_D_KICKED, SFX_D_BARK, SFX_D_PEEDRIP, SFX_D_SELECT
        DW      SFX_D_START, SFX_D_EXTEND, SFX_D_ACHIEVE, SFX_D_NAMEOK

; 周期上位, 周期下位 (ノイズのときはノイズ周期), 音量 (bit7 でノイズ), 長さ (ティック)
SFX_D_STEP:
        DB      0x00,0x71,0x08,1    ; 552Hz
        DB      0xFF
SFX_D_MARK:
        DB      0x00,0x2F,0x0C,2    ; e6 1328Hz
        DB      0x00,0x23,0x0C,4    ; a6 1783Hz
        DB      0xFF
SFX_D_INVALID:
        DB      0x02,0x08,0x0C,3    ; 120Hz
        DB      0x02,0x58,0x0B,3    ; 104Hz
        DB      0xFF
SFX_D_OVERWRITE:
        DB      0x00,0x47,0x0C,2    ; a5 879Hz
        DB      0x00,0x5F,0x0C,2    ; e5 657Hz
        DB      0x00,0x47,0x0C,2    ; a5 879Hz
        DB      0x00,0x2F,0x0C,2    ; e6 1328Hz
        DB      0xFF
SFX_D_TERRITORY:
        DB      0x00,0x77,0x0D,2    ; c5 524Hz
        DB      0x00,0x5F,0x0D,2    ; e5 657Hz
        DB      0x00,0x50,0x0D,2    ; g5 780Hz
        DB      0x00,0x3C,0x0D,2    ; c6 1040Hz
        DB      0x00,0x2F,0x0D,2    ; e6 1328Hz
        DB      0x00,0x28,0x0D,2    ; g6 1560Hz
        DB      0x00,0x1E,0x0D,6    ; c7 2080Hz
        DB      0xFF
SFX_D_ENEMYTERR:
        DB      0x01,0x3E,0x09,2    ; g3 196Hz
        DB      0x01,0x0C,0x09,2    ; a#3 233Hz
        DB      0x00,0xD4,0x09,2    ; d4 294Hz
        DB      0x00,0x9F,0x09,6    ; g4 392Hz
        DB      0xFF
SFX_D_ENEMYOUT:
        DB      0x00,0x59,0x0C,1    ; 701Hz
        DB      0x00,0x34,0x0C,1    ; 1200Hz
        DB      0x00,0x25,0x0C,1    ; 1686Hz
        DB      0x00,0x50,0x0C,2    ; g5 780Hz
        DB      0x00,0x3C,0x0C,2    ; c6 1040Hz
        DB      0x00,0x2F,0x0C,2    ; e6 1328Hz
        DB      0x00,0x28,0x0C,6    ; g6 1560Hz
        DB      0xFF
SFX_D_MISS:
        DB      0x00,0x45,0x0D,3    ; 904Hz
        DB      0x00,0x60,0x0C,3    ; 650Hz
        DB      0x00,0x8B,0x0B,3    ; 449Hz
        DB      0x00,0xC3,0x0A,3    ; 320Hz
        DB      0x01,0x0F,0x09,3    ; 230Hz
        DB      0x01,0x86,0x08,3    ; 160Hz
        DB      0x02,0x37,0x07,4    ; 110Hz
        DB      0xFF
SFX_D_CARHIT:
        DB      0x00,0x03,0x8F,2    ; ノイズ周期 3
        DB      0x00,0x08,0x8E,2    ; ノイズ周期 8
        DB      0x00,0x0E,0x8C,2    ; ノイズ周期 14
        DB      0x00,0x16,0x8A,2    ; ノイズ周期 22
        DB      0x00,0x1F,0x88,3    ; ノイズ周期 31
        DB      0xFF
SFX_D_ITEM:
        DB      0x00,0x2F,0x0C,2    ; e6 1328Hz
        DB      0x00,0x28,0x0C,2    ; g6 1560Hz
        DB      0x00,0x2F,0x0C,2    ; e6 1328Hz
        DB      0x00,0x1E,0x0C,6    ; c7 2080Hz
        DB      0xFF
SFX_D_RAIN:
        DB      0x00,0x01,0x89,6    ; ノイズ周期 1
        DB      0x00,0x02,0x87,6    ; ノイズ周期 2
        DB      0x00,0x03,0x85,8    ; ノイズ周期 3
        DB      0xFF
SFX_D_THUNDER:
        DB      0x00,0x06,0x8F,3    ; ノイズ周期 6
        DB      0x00,0x0C,0x8E,4    ; ノイズ周期 12
        DB      0x00,0x12,0x8C,5    ; ノイズ周期 18
        DB      0x00,0x18,0x8A,6    ; ノイズ周期 24
        DB      0x00,0x1F,0x88,8    ; ノイズ周期 31
        DB      0xFF
SFX_D_KICKED:
        DB      0x00,0x3C,0x0C,2    ; c6 1040Hz
        DB      0x00,0x50,0x0C,2    ; g5 780Hz
        DB      0x00,0x5F,0x0C,2    ; e5 657Hz
        DB      0x00,0x77,0x0C,2    ; c5 524Hz
        DB      0xFF
SFX_D_BARK:
        DB      0x00,0x78,0x0D,1    ; 520Hz
        DB      0x00,0x45,0x0D,2    ; 904Hz
        DB      0x00,0x00,0x00,2    ; 休み
        DB      0x00,0x74,0x0D,1    ; 538Hz
        DB      0x00,0x42,0x0D,2    ; 945Hz
        DB      0xFF
SFX_D_PEEDRIP:
        DB      0x00,0x21,0x0B,1    ; 1891Hz
        DB      0x00,0x32,0x09,1    ; 1248Hz
        DB      0xFF
SFX_D_SELECT:
        DB      0x00,0x47,0x0B,2    ; 879Hz
        DB      0xFF
SFX_D_START:
        DB      0x00,0x77,0x0D,2    ; c5 524Hz
        DB      0x00,0x5F,0x0D,2    ; e5 657Hz
        DB      0x00,0x50,0x0D,2    ; g5 780Hz
        DB      0x00,0x3C,0x0D,6    ; c6 1040Hz
        DB      0xFF
SFX_D_EXTEND:
        DB      0x00,0x2F,0x0D,2    ; e6 1328Hz
        DB      0x00,0x28,0x0D,2    ; g6 1560Hz
        DB      0x00,0x18,0x0D,2    ; e7 2600Hz
        DB      0x00,0x1E,0x0D,2    ; c7 2080Hz
        DB      0x00,0x1B,0x0D,2    ; d7 2311Hz
        DB      0x00,0x14,0x0D,8    ; g7 3120Hz
        DB      0xFF
SFX_D_ACHIEVE:
        DB      0x00,0x50,0x0D,2    ; g5 780Hz
        DB      0x00,0x3C,0x0D,2    ; c6 1040Hz
        DB      0x00,0x2F,0x0D,2    ; e6 1328Hz
        DB      0x00,0x28,0x0D,2    ; g6 1560Hz
        DB      0x00,0x2F,0x0D,2    ; e6 1328Hz
        DB      0x00,0x28,0x0D,2    ; g6 1560Hz
        DB      0x00,0x1E,0x0D,8    ; c7 2080Hz
        DB      0xFF
SFX_D_NAMEOK:
        DB      0x00,0x50,0x0D,2    ; g5 780Hz
        DB      0x00,0x3C,0x0D,2    ; c6 1040Hz
        DB      0x00,0x2F,0x0D,2    ; e6 1328Hz
        DB      0x00,0x3C,0x0D,2    ; c6 1040Hz
        DB      0x00,0x2F,0x0D,2    ; e6 1328Hz
        DB      0x00,0x28,0x0D,8    ; g6 1560Hz
        DB      0xFF
; ==== sfxgen.py ここまで (効果音) ====
