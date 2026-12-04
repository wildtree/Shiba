; z2m.py が sound.asm から作りました。直接編集しないこと。
; =====================================================================
; sound.asm - BGM と効果音 (FM-7。z2m.py で 6809 に翻訳する)
; =====================================================================
; FM 音源カード (MB22459, YM2203 = OPN) があれば BGM は FM 3 声
; (チャンネル 0,1,2 = 主旋律 / 和音 / ベース)。音色と曲は PC-8801 版と同じ。
; カードのクロックは 1.2288MHz なので、F-Number を 1.625 倍にしてブロックを
; 1 つ上げる (PC-8801 の 3.9936MHz と同じ高さになる)。
; カードがなければ PSG (AY-3-8910, 1.2288MHz) のチャンネル B = 主旋律、
; C = ベースで鳴らす (和音は鳴らさない)。効果音はどちらでも PSG のチャンネル A。
; レジスタに書く PSGW / OPNW と、カードを見分ける FMDETECT は 6809 で手書き
; (src/sound7.asm)。ここの処理は VBPOLL から 30Hz で呼ばれる。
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

PSG_VOL0        EQU 13          ; PSG の BGM: 鳴らしはじめの音量
PSG_VOLMIN      EQU 9           ; 下げていく下限
PSG_BASSDOWN    EQU 2           ; ベースは主旋律より少し小さく

; ---------------------------------------------------------------------
; SNDINIT - 音源の初期化
; ---------------------------------------------------------------------
SNDINIT:
        ; PSG: 全部切る (I/O ポートは使わない)
        LDA     #0x3F
        STA     MIXER
        STA     <ZE
        LDA     #0x07
        BSR     PSGW
        LDB     #3
        STB     <ZB
        LDB     #0x08
        STB     <ZC
.ssgvol:
        LDA     <ZC
        LDB     #0
        STB     <ZE
        BSR     PSGW
        INC     <ZC
        DEC     <ZB
        BNE     .ssgvol
        CLRA
        STA     PSGVOL
        STA     PSGVOL+1
        STA     PSGVOL+2
        BSR     FMDETECT
        LDA     FMBOARD
        TSTA
        BEQ     .nofm
        ; OPN の SSG 部: 音は出さず、I/O ポート A を入力 (ジョイスティック)、B を出力
        LDA     #0x07
        LDB     #0xBF
        STB     <ZE
        BSR     OPNW
        LDB     #3
        STB     <ZB
        LDB     #0x08
        STB     <ZC
.opnssg:
        LDA     <ZC
        LDB     #0
        STB     <ZE
        BSR     OPNW
        INC     <ZC
        DEC     <ZB
        BNE     .opnssg
        ; FM: 3 声ともキーオフ
        LDB     #3
        STB     <ZB
        LDB     #0
        STB     <ZC
.fmoff:
        LDA     #0x28
        LDB     <ZC
        STB     <ZE
        BSR     OPNW
        INC     <ZC
        DEC     <ZB
        BNE     .fmoff
        BSR     FMLOADALL
.nofm:
        CLRA
        PSHS    CC
        STA     SFXTIMER
        PULS    CC
        PSHS    CC
        STA     BGMWAIT
        PULS    CC
        PSHS    CC
        LDA     #BGM_NONE
        PULS    CC
        PSHS    CC
        STA     BGMTUNE
        PULS    CC
        PSHS    CC
        LDU     #0
        PULS    CC
        PSHS    CC
        STU     <ZH
        LDB     <ZL
        STB     SFXPTR
        LDB     <ZH
        STB     SFXPTR+1
        PULS    CC
        PSHS    CC
        STU     <ZH
        LDB     <ZL
        STB     BGMPTR
        LDB     <ZH
        STB     BGMPTR+1
        PULS    CC
        RTS

; ---------------------------------------------------------------------
; FMLOADALL - 3 つのチャンネルに音色を積む
; ---------------------------------------------------------------------
FMLOADALL:
        LDB     #0
        STB     <ZC
        LDU     #FMPATCH0
        BSR     FMLOAD
        LDB     #1
        STB     <ZC
        LDU     #FMPATCH1
        BSR     FMLOAD
        LDB     #2
        STB     <ZC
        LDU     #FMPATCH2
        BRA     FMLOAD

; ---------------------------------------------------------------------
; FMLOAD - チャンネル C に HL の音色を積む
;   音色は 4 オペレータ x 6 バイト (DT|MUL, TL, KS|AR, AM|D1R, D2R, D1L|RR)
;   のあとに FB|ALG が 1 バイト。
;   OPN のレジスタは op1,op3,op2,op4 の順に +0,+4,+8,+12 で並ぶ。
; ---------------------------------------------------------------------
FMLOAD:
        LDA     FMBOARD
        TSTA
        BNE     .zz1
        RTS
.zz1
        ; オペレータ 4 つ
        LDB     #4
        STB     <ZB
        ; スロットのオフセット (0,4,8,12)
        LDB     #0
        STB     <ZD
.op:
        LDD     <ZB
        PSHS    D
        ; 0x30 + slot + ch : DT|MUL
        LDA     #0x30
        ADDA    <ZD
        ADDA    <ZC
        LDB     ,U
        STB     <ZE
        LEAU    1,U
        PSHS    U
        BSR     OPNW
        PULS    U
        LDA     #0x40
        ADDA    <ZD
        ADDA    <ZC
        LDB     ,U
        STB     <ZE
        LEAU    1,U
        PSHS    U
        BSR     OPNW
        PULS    U
        LDA     #0x50
        ADDA    <ZD
        ADDA    <ZC
        LDB     ,U
        STB     <ZE
        LEAU    1,U
        PSHS    U
        BSR     OPNW
        PULS    U
        LDA     #0x60
        ADDA    <ZD
        ADDA    <ZC
        LDB     ,U
        STB     <ZE
        LEAU    1,U
        PSHS    U
        BSR     OPNW
        PULS    U
        LDA     #0x70
        ADDA    <ZD
        ADDA    <ZC
        LDB     ,U
        STB     <ZE
        LEAU    1,U
        PSHS    U
        BSR     OPNW
        PULS    U
        LDA     #0x80
        ADDA    <ZD
        ADDA    <ZC
        LDB     ,U
        STB     <ZE
        LEAU    1,U
        PSHS    U
        BSR     OPNW
        PULS    U
        LDA     <ZD
        ADDA    #4
        STA     <ZD
        PULS    D
        STD     <ZB
        DEC     <ZB
        BNE     .op
        ; フィードバックとアルゴリズム
        LDA     #0xB0
        ADDA    <ZC
        LDB     ,U
        STB     <ZE
        BRA     OPNW

; ---------------------------------------------------------------------
; FMKEY - チャンネル (SND_CH) を 音階 (SND_NOTE) で鳴らす
;   SND_NOTE = 0 ならキーオフ
; ---------------------------------------------------------------------
FMKEY:
        LDA     FMBOARD
        TSTA
        BEQ     PSGKEY
        LDA     SND_NOTE
        TSTA
        BNE     .on
        LDA     SND_CH
        STA     <ZE
        LDA     #0x28
        BRA     OPNW
.on:
        DECA
        LDB     #12
        STB     <ZC
        LDB     #0
        STB     <ZD
.div:
        CMPA    <ZC
        BLO     .divdone
        SUBA    <ZC
        INC     <ZD
        BRA     .div
.divdone:
        ; A = 音階 (0..11), D = オクターブ
        ASLA
        STA     <ZE
        LDU     #FNUMTBL
        LDB     #0
        STB     <ZB
        LDB     <ZE
        STB     <ZC
        LDD     <ZB
        LEAU    D,U
        LDA     ,U
        ; F-Num 下位
        STA     SND_FL
        LEAU    1,U
        ; F-Num 上位
        LDA     ,U
        STA     <ZC
        LDA     <ZD
        ; FM-7: 1.2288MHz なのでブロックを 1 つ上げる
        ADDA    #3
        ANDA    #7
        ASLA
        ASLA
        ; ブロック << 3
        ASLA
        ORA     <ZC
        STA     SND_FH
        ; キーオフ -> 周波数 -> キーオン
        LDA     SND_CH
        STA     <ZE
        LDA     #0x28
        BSR     OPNW
        ; 上位を先に書く決まり
        LDA     SND_FH
        STA     <ZE
        LDA     SND_CH
        ADDA    #0xA4
        BSR     OPNW
        LDA     SND_FL
        STA     <ZE
        LDA     SND_CH
        ADDA    #0xA0
        BSR     OPNW
        LDA     SND_CH
        ORA     #0xF0
        STA     <ZE
        LDA     #0x28
        BRA     OPNW

; ---------------------------------------------------------------------
; PSGKEY - FM 音源ボードがないとき: チャンネル 0 -> PSG B, 2 -> PSG C
;   (チャンネル 1 の和音は鳴らさない)
; ---------------------------------------------------------------------
PSGKEY:
        LDA     SND_CH
        CMPA    #1
        BNE     .zz2
        RTS
.zz2
        TSTA
        ; PSG のチャンネル B
        PSHS    CC
        LDB     #1
        STB     <ZC
        PULS    CC
        BEQ     .ch
        ; C
        LDB     #2
        STB     <ZC
.ch:
        LDA     SND_NOTE
        TSTA
        BNE     .on
        ; 休み: 音量 0
        LDB     #0
        STB     <ZB
        LDU     #PSGVOL
        LDD     <ZB
        LEAU    D,U
        LDB     #0
        STB     ,U
        LDA     #0x08
        ADDA    <ZC
        LDB     #0
        STB     <ZE
        BRA     PSGW
.on:
        ; 周期 = PSGTPTBL[半音] >> オクターブ
        DECA
        LDB     #0
        STB     <ZD
.div:
        CMPA    #12
        BLO     .divdone
        SUBA    #12
        INC     <ZD
        BRA     .div
.divdone:
        ASLA
        STU     <ZH
        STA     <ZL
        LDU     <ZH
        STU     <ZH
        LDB     #0
        STB     <ZH
        LDU     <ZH
        LDD     #PSGTPTBL
        STD     <ZD
        LDD     <ZD
        LEAU    D,U
        LDB     ,U
        STB     <ZE
        LEAU    1,U
        STU     <ZH
        LDB     ,U
        STB     <ZH
        LDU     <ZH
        ; HL = 周期 (いちばん低いオクターブ)
        STU     <ZH
        LDB     <ZE
        STB     <ZL
        LDU     <ZH
        LDA     SND_NOTE
        DECA
        LDB     #0
        STB     <ZB
.oct:
        SUBA    #12
        BLO     .octd
        STU     <ZH
        LSR     <ZH
        LDU     <ZH
        STU     <ZH
        ROR     <ZL
        LDU     <ZH
        BRA     .oct
.octd:
        ; 周期を書く (下位 = レジスタ C*2, 上位 = C*2+1)
        LDA     <ZC
        ASLA
        STU     <ZH
        LDB     <ZL
        STB     <ZE
        BSR     PSGW
        INCA
        STU     <ZH
        LDB     <ZH
        STB     <ZE
        BSR     PSGW
        ; 音量を鳴らしはじめに戻す
        LDA     #PSG_VOL0
        STA     <ZB
        LDA     <ZC
        CMPA    #2
        PSHS    CC
        LDA     <ZB
        PULS    CC
        BNE     .v
        SUBA    #PSG_BASSDOWN
.v:
        LDB     #0
        STB     <ZB
        LDU     #PSGVOL
        PSHS    A
        LDD     <ZB
        LEAU    D,U
        PULS    A
        STA     ,U
        STA     <ZE
        LDA     #0x08
        ADDA    <ZC
        BSR     PSGW
        ; ミキサ: このチャンネルのトーンを出す
        LDA     MIXER
        ; B: bit1
        LDB     #0xFD
        STB     <ZB
        DEC     <ZC
        BEQ     .mx
        ; C: bit2
        LDB     #0xFB
        STB     <ZB
.mx:
        ANDA    <ZB
        STA     MIXER
        STA     <ZE
        LDA     #0x07
        BRA     PSGW

; ---------------------------------------------------------------------
; PSGDECAY - PSG の BGM の音量を 1 ティックぶん下げる (下限 PSG_VOLMIN)
; ---------------------------------------------------------------------
PSGFADE:
        LDA     FMBOARD
        TSTA
        BEQ     .zz3
        RTS
.zz3
        LDU     #FRAMECNT
        LDA     ,U
        ; 4 ティックに 1 段
        ANDA    #3
        BEQ     .zz4
        RTS
.zz4
        LDB     #1
        STB     <ZC
.lp:
        LDB     #0
        STB     <ZB
        LDU     #PSGVOL
        LDD     <ZB
        LEAU    D,U
        LDA     ,U
        CMPA    #PSG_VOLMIN+1
        BLO     .next
        DECA
        STA     ,U
        STA     <ZE
        LDA     #0x08
        ADDA    <ZC
        BSR     PSGW
.next:
        INC     <ZC
        LDA     <ZC
        CMPA    #3
        BLO     .lp
        RTS

; ---------------------------------------------------------------------
; SNDTICK - 1 ティック分
; ---------------------------------------------------------------------
SNDTICK:
        BSR     SFXTICK
        BSR     PSGFADE
        BRA     BGMTICK

; ---------------------------------------------------------------------
; SNDPUMP - VBPOLL が数えておいたぶん音を進める
;   たまりすぎていたら (長く鳴らせなかったら) 3 ティックぶんだけにする
;   壊す: AF, BC, DE, HL
; ---------------------------------------------------------------------
SNDPUMP:
        LDA     SNDPEND
        TSTA
        ANDCC   #0xFE
        BNE     .zz5
        RTS
.zz5
        CMPA    #4
        BLO     .lp
        LDA     #3
.lp:
        DECA
        STA     SNDPEND
        BSR     SNDTICK
        LDA     SNDPEND
        TSTA
        ANDCC   #0xFE
        BNE     .lp
        RTS

; ---------------------------------------------------------------------
; SFXPLAY - 効果音 A を鳴らす (優先度が高いものだけ差し替える)
; ---------------------------------------------------------------------
SFXPLAY:
        CMPA    #SFX_NSFX
        BLO     .zz6
        RTS
.zz6
        STA     SFXREQ
        LDU     #SFXPRIO
        LDB     #0
        STB     <ZD
        STA     <ZE
        LDD     <ZD
        LEAU    D,U
        LDB     ,U
        STB     <ZC
        LDA     SFXTIMER
        TSTA
        BEQ     .go
        LDA     SFXCUR
        LDU     #SFXPRIO
        LDB     #0
        STB     <ZD
        STA     <ZE
        LDD     <ZD
        LEAU    D,U
        LDA     ,U
        CMPA    <ZC
        BLO     .zz7
        RTS
.zz7
.go:
        LDA     SFXREQ
        STA     SFXCUR
        ASLA
        STA     <ZE
        LDB     #0
        STB     <ZD
        LDU     #SFXTBL
        LDD     <ZD
        LEAU    D,U
        LDA     ,U
        LEAU    1,U
        STU     <ZH
        LDB     ,U
        STB     <ZH
        LDU     <ZH
        STU     <ZH
        STA     <ZL
        LDU     <ZH
        TFR     U,D
        EXG     A,B
        STD     SFXPTR
        BRA     SFXNEXT

SFXTICK:
        LDA     SFXTIMER
        TSTA
        BNE     .zz8
        RTS
.zz8
        DECA
        PSHS    CC
        STA     SFXTIMER
        PULS    CC
        BEQ     .zz9
        RTS
.zz9
        ; つづき
SFXNEXT:
        LDD     SFXPTR
        EXG     A,B
        TFR     D,U
        LDA     ,U
        CMPA    #0xFF
        BEQ     SFXSTOP
        LDB     ,U
        STB     <ZB
        LEAU    1,U
        LDB     ,U
        STB     <ZC
        LEAU    1,U
        LDA     ,U
        LEAU    1,U
        STA     SFXVOL
        LDA     ,U
        LEAU    1,U
        STA     SFXTIMER
        TFR     U,D
        EXG     A,B
        STD     SFXPTR
        ; ミキサ (bit7 が立っていたらノイズ)
        LDA     SFXVOL
        ANDA    #0x80
        BEQ     .tone
        ; ノイズの行は「周期下位」がノイズ周期 (sfxgen.py が FM-7 のクロックで作る)
        LDA     <ZC
        ANDA    #0x1F
        STA     <ZE
        LDA     #0x06
        BSR     PSGW
        LDA     MIXER
        ANDA    #0xF6
        ; ch A はノイズだけ
        ORA     #0x01
        BRA     .mix
.tone:
        ; 周期 (sfxgen.py が FM-7 のクロックで作る)
        LDA     #0x00
        LDB     <ZC
        STB     <ZE
        BSR     PSGW
        LDA     #0x01
        LDB     <ZB
        STB     <ZE
        BSR     PSGW
        LDA     MIXER
        ANDA    #0xF6
        ; ch A はトーンだけ
        ORA     #0x08
.mix:
        STA     MIXER
        STA     <ZE
        LDA     #0x07
        BSR     PSGW
        LDA     SFXVOL
        ANDA    #0x0F
        STA     <ZE
        LDA     #0x08
        BRA     PSGW

SFXSTOP:
        CLRA
        STA     SFXTIMER
        LDB     #0
        STB     <ZE
        LDA     #0x08
        BSR     PSGW
        LDA     MIXER
        ; ch A のトーンもノイズも止める
        ORA     #0x09
        STA     MIXER
        STA     <ZE
        LDA     #0x07
        BRA     PSGW

; ---------------------------------------------------------------------
; BGMSTART - 曲 A をかける (A = BGM_NONE なら止める)
;   同じ曲がまだ鳴っているなら、そのまま続ける (画面を切り替えても途切れない)
; ---------------------------------------------------------------------
BGMSTART:
        LDB     BGMPTR
        STB     <ZL
        LDB     BGMPTR+1
        STB     <ZH
        LDU     <ZH
        STA     <ZE
        TFR     U,D
        STU     <ZH
        ORA     <ZL
        PSHS    CC
        LDA     <ZE
        PULS    CC
        ; いまは何も鳴っていない
        BEQ     .new
        LDU     #BGMTUNE
        CMPA    ,U
        ; 同じ曲が鳴っている
        BNE     .zz10
        RTS
.zz10
.new:
        STA     BGMTUNE
        CMPA    #BGM_NONE
        BEQ     BGMSTOP
        STA     <ZC
        LDA     MUSICON
        TSTA
        BEQ     BGMSTOP
        ; テンポ (1 ステップのティック数)
        LDB     #0
        STB     <ZB
        LDU     #BGMTEMPOS
        LDD     <ZB
        LEAU    D,U
        LDA     ,U
        STA     BGMTEMPO
        ; 主旋律の音色 (変わったときだけ積みなおす)
        LDU     #BGMLEADS
        LDD     <ZB
        LEAU    D,U
        LDA     ,U
        LDU     #LEADNOW
        CMPA    ,U
        BEQ     .lead
        STA     ,U
        LDB     <ZC
        PSHS    B
        LDB     <ZB
        PSHS    B
        LDU     #FMPATCH0
        TSTA
        BEQ     .ld
        LDU     #FMPATCH3
.ld:
        PSHS    U
        CLRA
        STA     SND_NOTE
        STA     SND_CH
        ; 主旋律をキーオフしてから積む
        BSR     FMKEY
        PULS    U
        LDB     #0
        STB     <ZC
        BSR     FMLOAD
        PULS    D
        STD     <ZB
.lead:
        LDA     <ZC
        ASLA
        STA     <ZE
        LDB     #0
        STB     <ZD
        LDU     #BGMTBL
        LDD     <ZD
        LEAU    D,U
        LDA     ,U
        LEAU    1,U
        STU     <ZH
        LDB     ,U
        STB     <ZH
        LDU     <ZH
        STU     <ZH
        STA     <ZL
        LDU     <ZH
        TFR     U,D
        EXG     A,B
        STD     BGMHEAD
        TFR     U,D
        EXG     A,B
        STD     BGMPTR
        CLRA
        STA     BGMWAIT
        RTS

BGMSTOP:
        LDU     #0
        TFR     U,D
        EXG     A,B
        STD     BGMPTR
        CLRA
        STA     SND_NOTE
        LDB     #3
        STB     <ZB
        LDB     #0
        STB     <ZC
.off:
        LDD     <ZB
        PSHS    D
        LDA     <ZC
        STA     SND_CH
        BSR     FMKEY
        PULS    B
        STB     <ZB
        PULS    B
        STB     <ZC
        INC     <ZC
        DEC     <ZB
        BNE     .off
        RTS

; ---------------------------------------------------------------------
; BGMTICK - BGM を 1 ティック進める
;   データ: 主旋律, 和音, ベース, 長さ   (音階 0 = 休み / 0xFE = そのまま
;           / 先頭が 0xFF なら最初に戻る / 0xFD なら止める)
;   長さ L の行は (L + 1) x BGMTEMPO ティック鳴らす
; ---------------------------------------------------------------------
BGMTICK:
        LDD     BGMPTR
        EXG     A,B
        TFR     D,U
        TFR     U,D
        STU     <ZH
        ORA     <ZL
        BNE     .zz11
        RTS
.zz11
        LDA     BGMWAIT
        TSTA
        BEQ     .next
        DECA
        STA     BGMWAIT
        RTS
.next:
        LDD     BGMPTR
        EXG     A,B
        TFR     D,U
        LDA     ,U
        CMPA    #0xFD
        ; ジングルの終わり: 鳴らしっぱなしにしない
        BEQ     BGMSTOP
        CMPA    #0xFF
        BNE     .play
        LDD     BGMHEAD
        EXG     A,B
        TFR     D,U
        TFR     U,D
        EXG     A,B
        STD     BGMPTR
.play:
        LDD     BGMPTR
        EXG     A,B
        TFR     D,U
        LDB     #3
        STB     <ZB
        ; チャンネル
        LDB     #0
        STB     <ZC
.chlp:
        LDD     <ZB
        PSHS    D
        LDA     ,U
        LEAU    1,U
        CMPA    #0xFE
        BEQ     .hold
        PSHS    U
        STA     SND_NOTE
        LDA     <ZC
        STA     SND_CH
        BSR     FMKEY
        PULS    U
.hold:
        PULS    D
        STD     <ZB
        INC     <ZC
        DEC     <ZB
        BNE     .chlp
        ; 長さ: (L + 1) x テンポ ティック鳴らす
        LDB     ,U
        STB     <ZB
        LEAU    1,U
        TFR     U,D
        EXG     A,B
        STD     BGMPTR
        INC     <ZB
        LDA     BGMTEMPO
        STA     <ZC
        CLRA
.mul:
        ADDA    <ZC
        DEC     <ZB
        BNE     .mul
        DECA
        STA     BGMWAIT
        RTS

; =====================================================================
; データ
; =====================================================================

; --- FM の音色 -------------------------------------------------------
; 4 オペレータ x (DT|MUL, TL, KS|AR, AM|D1R, D2R, D1L|RR) + FB|ALG
; 並びは op1, op3, op2, op4 (OPN のレジスタの並びと同じ)

; 主旋律: 少し明るいリード
FMPATCH0:
        ; op1 (変調)
        DB      0x01, 0x20, 0x1F, 0x0A, 0x00, 0x27
        ; op3 (変調)
        DB      0x02, 0x2C, 0x1F, 0x0C, 0x00, 0x37
        ; op2 (出力)
        DB      0x01, 0x0E, 0x1F, 0x08, 0x02, 0x2A
        ; op4 (出力)
        DB      0x01, 0x10, 0x1F, 0x07, 0x02, 0x2A
        ; FB=3 ALG=4
        DB      0x1C

; 和音: やわらかい音
FMPATCH1:
        DB      0x01, 0x28, 0x1A, 0x08, 0x00, 0x18
        DB      0x02, 0x30, 0x1A, 0x08, 0x00, 0x18
        DB      0x01, 0x18, 0x1A, 0x06, 0x02, 0x1A
        DB      0x02, 0x1A, 0x1A, 0x06, 0x02, 0x1A
        ; FB=1 ALG=4
        DB      0x0C

; ベース: 太く短め
FMPATCH2:
        DB      0x01, 0x1C, 0x1F, 0x0E, 0x00, 0x3A
        DB      0x00, 0x30, 0x1F, 0x0E, 0x00, 0x3A
        DB      0x01, 0x0C, 0x1F, 0x0A, 0x04, 0x3A
        DB      0x00, 0x14, 0x1F, 0x0A, 0x04, 0x3A
        ; FB=2 ALG=4
        DB      0x14

; タイトルの主旋律: 元の版の三角波に近い、やわらかいサイン波
FMPATCH3:
        ; op1 (使わない)
        DB      0x01, 0x7F, 0x1F, 0x00, 0x00, 0x0F
        ; op3 (使わない)
        DB      0x01, 0x7F, 0x1F, 0x00, 0x00, 0x0F
        ; op2 (使わない)
        DB      0x01, 0x7F, 0x1F, 0x00, 0x00, 0x0F
        ; op4 (出力)
        DB      0x01, 0x0A, 0x1C, 0x06, 0x02, 0x28
        ; FB=0 ALG=7
        DB      0x07

; --- PSG の周期 (いちばん低いオクターブ C2..B2。オクターブごとに半分) ----
; クロック 1.2288MHz のとき f = 76800 / 周期
PSGTPTBL:
        DWL     1174, 1108, 1046, 987, 932, 880
        DWL     830, 784, 740, 698, 659, 622

; --- 音階の F-Number (1 オクターブ分、ブロックで上下させる) ----------
; クロック 1.2288MHz のとき f = fnum * 1228800 / (72 * 2^(21-block))。
; PC-8801 版 (3.9936MHz) の値の 1.625 倍で、ブロックを 1 つ上げて使う
FNUMTBL:
        DWL     1004, 1064, 1128, 1194, 1266, 1341
        DWL     1420, 1505, 1594, 1690, 1789, 1896

; 音階番号: 1 = C2 (65Hz) から半音ごとに 1。0 = 休み
HOLD    EQU 0xFE

; 曲ごとの データ / テンポ (1 ステップのティック数) / 主旋律の音色
; 元の版はタイトルと夜のボーナスが「ゆっくり・三角波」、
; ステージとボスが「速め・矩形波」の同じ曲 (Audio.RenderTune)
BGMTBL:
        DWL     BGM_D_MAIN, BGM_D_MAIN, BGM_D_MAIN
        DWL     BGM_D_MAIN, BGM_D_CLEAR, BGM_D_OVER, BGM_D_FAIL
BGMTEMPOS:  ; 元の版 0.21 秒 / 0.16 秒 -> 6 / 5 ティック。ジングルは 1 = ティック単位
        DB      6, 5, 6, 5, 1, 1, 1
BGMLEADS:  ; 0 = FMPATCH0 (明るいリード) / 1 = FMPATCH3 (やわらかい)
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
        ; STEP
        DB      1
        ; MARK
        DB      5
        ; INVALID
        DB      5
        ; OVERWRITE
        DB      6
        ; TERRITORY
        DB      7
        ; ENEMYTERR
        DB      2
        ; ENEMYOUT
        DB      6
        ; MISS
        DB      8
        ; CARHIT
        DB      8
        ; ITEM
        DB      6
        ; RAIN
        DB      5
        ; THUNDER
        DB      7
        ; KICKED
        DB      5
        ; BARK
        DB      4
        ; PEEDRIP
        DB      3
        ; SELECT
        DB      3
        ; START
        DB      9
        ; EXTEND
        DB      9
        ; ACHIEVE
        DB      9
        ; NAMEOK
        DB      9

SFXTBL:
        DWL     SFX_D_STEP, SFX_D_MARK, SFX_D_INVALID, SFX_D_OVERWRITE
        DWL     SFX_D_TERRITORY, SFX_D_ENEMYTERR, SFX_D_ENEMYOUT, SFX_D_MISS
        DWL     SFX_D_CARHIT, SFX_D_ITEM, SFX_D_RAIN, SFX_D_THUNDER
        DWL     SFX_D_KICKED, SFX_D_BARK, SFX_D_PEEDRIP, SFX_D_SELECT
        DWL     SFX_D_START, SFX_D_EXTEND, SFX_D_ACHIEVE, SFX_D_NAMEOK

; 周期上位, 周期下位 (ノイズのときはノイズ周期), 音量 (bit7 でノイズ), 長さ (ティック)
SFX_D_STEP:
        ; 549Hz
        DB      0x00,0x8C,0x08,1
        DB      0xFF
SFX_D_MARK:
        ; e6 1324Hz
        DB      0x00,0x3A,0x0C,2
        ; a6 1745Hz
        DB      0x00,0x2C,0x0C,4
        DB      0xFF
SFX_D_INVALID:
        ; 120Hz
        DB      0x02,0x80,0x0C,3
        ; 104Hz
        DB      0x02,0xE2,0x0B,3
        DB      0xFF
SFX_D_OVERWRITE:
        ; a5 883Hz
        DB      0x00,0x57,0x0C,2
        ; e5 662Hz
        DB      0x00,0x74,0x0C,2
        ; a5 883Hz
        DB      0x00,0x57,0x0C,2
        ; e6 1324Hz
        DB      0x00,0x3A,0x0C,2
        DB      0xFF
SFX_D_TERRITORY:
        ; c5 522Hz
        DB      0x00,0x93,0x0D,2
        ; e5 662Hz
        DB      0x00,0x74,0x0D,2
        ; g5 784Hz
        DB      0x00,0x62,0x0D,2
        ; c6 1052Hz
        DB      0x00,0x49,0x0D,2
        ; e6 1324Hz
        DB      0x00,0x3A,0x0D,2
        ; g6 1567Hz
        DB      0x00,0x31,0x0D,2
        ; c7 2076Hz
        DB      0x00,0x25,0x0D,6
        DB      0xFF
SFX_D_ENEMYTERR:
        ; g3 196Hz
        DB      0x01,0x88,0x09,2
        ; a#3 233Hz
        DB      0x01,0x49,0x09,2
        ; d4 293Hz
        DB      0x01,0x06,0x09,2
        ; g4 392Hz
        DB      0x00,0xC4,0x09,6
        DB      0xFF
SFX_D_ENEMYOUT:
        ; 698Hz
        DB      0x00,0x6E,0x0C,1
        ; 1200Hz
        DB      0x00,0x40,0x0C,1
        ; 1707Hz
        DB      0x00,0x2D,0x0C,1
        ; g5 784Hz
        DB      0x00,0x62,0x0C,2
        ; c6 1052Hz
        DB      0x00,0x49,0x0C,2
        ; e6 1324Hz
        DB      0x00,0x3A,0x0C,2
        ; g6 1567Hz
        DB      0x00,0x31,0x0C,6
        DB      0xFF
SFX_D_MISS:
        ; 904Hz
        DB      0x00,0x55,0x0D,3
        ; 651Hz
        DB      0x00,0x76,0x0C,3
        ; 449Hz
        DB      0x00,0xAB,0x0B,3
        ; 320Hz
        DB      0x00,0xF0,0x0A,3
        ; 230Hz
        DB      0x01,0x4E,0x09,3
        ; 160Hz
        DB      0x01,0xE0,0x08,3
        ; 110Hz
        DB      0x02,0xBA,0x07,4
        DB      0xFF
SFX_D_CARHIT:
        ; ノイズ周期 4
        DB      0x00,0x04,0x8F,2
        ; ノイズ周期 10
        DB      0x00,0x0A,0x8E,2
        ; ノイズ周期 17
        DB      0x00,0x11,0x8C,2
        ; ノイズ周期 27
        DB      0x00,0x1B,0x8A,2
        ; ノイズ周期 31
        DB      0x00,0x1F,0x88,3
        DB      0xFF
SFX_D_ITEM:
        ; e6 1324Hz
        DB      0x00,0x3A,0x0C,2
        ; g6 1567Hz
        DB      0x00,0x31,0x0C,2
        ; e6 1324Hz
        DB      0x00,0x3A,0x0C,2
        ; c7 2076Hz
        DB      0x00,0x25,0x0C,6
        DB      0xFF
SFX_D_RAIN:
        ; ノイズ周期 1
        DB      0x00,0x01,0x89,6
        ; ノイズ周期 2
        DB      0x00,0x02,0x87,6
        ; ノイズ周期 4
        DB      0x00,0x04,0x85,8
        DB      0xFF
SFX_D_THUNDER:
        ; ノイズ周期 7
        DB      0x00,0x07,0x8F,3
        ; ノイズ周期 15
        DB      0x00,0x0F,0x8E,4
        ; ノイズ周期 22
        DB      0x00,0x16,0x8C,5
        ; ノイズ周期 30
        DB      0x00,0x1E,0x8A,6
        ; ノイズ周期 31
        DB      0x00,0x1F,0x88,8
        DB      0xFF
SFX_D_KICKED:
        ; c6 1052Hz
        DB      0x00,0x49,0x0C,2
        ; g5 784Hz
        DB      0x00,0x62,0x0C,2
        ; e5 662Hz
        DB      0x00,0x74,0x0C,2
        ; c5 522Hz
        DB      0x00,0x93,0x0C,2
        DB      0xFF
SFX_D_BARK:
        ; 519Hz
        DB      0x00,0x94,0x0D,1
        ; 904Hz
        DB      0x00,0x55,0x0D,2
        ; 休み
        DB      0x00,0x00,0x00,2
        ; 541Hz
        DB      0x00,0x8E,0x0D,1
        ; 948Hz
        DB      0x00,0x51,0x0D,2
        DB      0xFF
SFX_D_PEEDRIP:
        ; 1920Hz
        DB      0x00,0x28,0x0B,1
        ; 1259Hz
        DB      0x00,0x3D,0x09,1
        DB      0xFF
SFX_D_SELECT:
        ; 883Hz
        DB      0x00,0x57,0x0B,2
        DB      0xFF
SFX_D_START:
        ; c5 522Hz
        DB      0x00,0x93,0x0D,2
        ; e5 662Hz
        DB      0x00,0x74,0x0D,2
        ; g5 784Hz
        DB      0x00,0x62,0x0D,2
        ; c6 1052Hz
        DB      0x00,0x49,0x0D,6
        DB      0xFF
SFX_D_EXTEND:
        ; e6 1324Hz
        DB      0x00,0x3A,0x0D,2
        ; g6 1567Hz
        DB      0x00,0x31,0x0D,2
        ; e7 2648Hz
        DB      0x00,0x1D,0x0D,2
        ; c7 2076Hz
        DB      0x00,0x25,0x0D,2
        ; d7 2327Hz
        DB      0x00,0x21,0x0D,2
        ; g7 3200Hz
        DB      0x00,0x18,0x0D,8
        DB      0xFF
SFX_D_ACHIEVE:
        ; g5 784Hz
        DB      0x00,0x62,0x0D,2
        ; c6 1052Hz
        DB      0x00,0x49,0x0D,2
        ; e6 1324Hz
        DB      0x00,0x3A,0x0D,2
        ; g6 1567Hz
        DB      0x00,0x31,0x0D,2
        ; e6 1324Hz
        DB      0x00,0x3A,0x0D,2
        ; g6 1567Hz
        DB      0x00,0x31,0x0D,2
        ; c7 2076Hz
        DB      0x00,0x25,0x0D,8
        DB      0xFF
SFX_D_NAMEOK:
        ; g5 784Hz
        DB      0x00,0x62,0x0D,2
        ; c6 1052Hz
        DB      0x00,0x49,0x0D,2
        ; e6 1324Hz
        DB      0x00,0x3A,0x0D,2
        ; c6 1052Hz
        DB      0x00,0x49,0x0D,2
        ; e6 1324Hz
        DB      0x00,0x3A,0x0D,2
        ; g6 1567Hz
        DB      0x00,0x31,0x0D,8
        DB      0xFF
; ==== sfxgen.py ここまで (効果音) ====
