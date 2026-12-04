; =====================================================================
; main.asm - 柴犬陣取り FM-7 版  メイン CPU の本体
; =====================================================================
; 起動セクタ (boot.asm) が 0400h から読み込んで飛んでくる。
; F-BASIC ROM は外してあり、割り込みは禁止のまま。
;
; ゲームの中身 (x_*.asm) は PC-8801 版 / X1 版の Z80 のコードを tools/z2m.py で
; 6809 に置き換えたもの (元は zsrc/)。機種ごとの部分 (描画・キー・音・ディスク・
; 時間) は手書き (gfx7 / input7 / sound7 / disk7 / rt / subcomm)。
; 描画はサブ CPU に送り込んだ描画プログラム (sub.asm) がする。
;
; 本体は 0400h から 1 つながりに読み込む。9000h- は配列の場所なので、それより
; うしろに続けて置いた部分は起動直後に C000h- (HIGH) と F000h- (HIGH2) へ写す
; (PHASE: そこで動くようにアセンブルして、読み込む場所に置く)。
;   0000h-00FFh  ダイレクトページの変数     0100h-03FFh  スタック
;   0400h-8FFFh  本体                      9000h-BBFFh  配列と変数 (defs.asm)
;   C000h-E7FFh  HIGH (道さがし / 絵)       E800h-EF1Fh  夜の面の配列
;   F000h-FBFFh  HIGH2 (音)                FC00h-FC7Fh  サブ CPU へのコマンド
;   FC80h-FCFFh  サブ CPU との共有 RAM
; =====================================================================

        INCLUDE "zregs.asm"
        INCLUDE "fm7defs.asm"
        INCLUDE "x_defs.asm"
        INCLUDE "x_vars.asm"

HIGH_ORG        EQU 0xC000
HIGH2_ORG       EQU 0xF000

        SETDP   0
        ORG     BODY_ORG
ENTRY:
        ORCC    #0x50
        LDS     #STACK_TOP
        CLRA
        TFR     A,DP
        STA     IO_ROMSW            ; F-BASIC ROM を外す (念のため)
        ; サブ CPU に描画プログラムを載せる (本体のいちばんうしろに読み込んである。
        ; 写す前にやる: 写し先がそこにかかることがある)
        LBSR    SUBLOAD
        ; うしろに続けて読み込んだ部分を写す (HIGH2 が先: 写し先が HIGH の元にかかるため)
        LDX     #HIGH2_LOAD
        LDU     #HIGH2_START
.c2:
        CMPU    #HIGH2_END
        BHS     .c2e
        LDA     ,X+
        STA     ,U+
        BRA     .c2
.c2e:
        ; 写し先のほうがうしろなので、うしろから写す
        LDX     #HIGH_LOAD + HIGH_END - HIGH_START
        LDU     #HIGH_END
.c1:
        CMPU    #HIGH_START
        BLS     .c1e
        LDA     ,-X
        STA     ,-U
        BRA     .c1
.c1e:
        ; 割り込みベクタ (FFF2h-FFFDh は RAM)
        LDX     #NOINT
        STX     0xFFF2              ; SWI3
        STX     0xFFF4              ; SWI2
        STX     0xFFF6              ; FIRQ (ATTENTION / BREAK)
        STX     0xFFFA              ; SWI
        STX     0xFFFC              ; NMI
        LDX     #IRQ
        STX     0xFFF8
        ; 変数を 0 に
        LDX     #0
.z0:
        CLR     ,X+
        CMPX    #0x00F8
        BLO     .z0
        LDX     #VARS
.z1:
        CLR     ,X+
        CMPX    #VARS_END
        BLO     .z1
        LDX     #VARS2
.z2:
        CLR     ,X+
        CMPX    #VARS2+0x100
        BLO     .z2
        ; タイマーとキーの割り込み
        LDA     #0x05
        STA     IO_IRQMASK
        ANDCC   #0xEF
        ; 乱数の種など (Z80 版と同じ値。16 ビットの変数はリトルエンディアン)
        LDD     #0xE1AC
        STD     RNGSEED
        LDD     #0
        STD     FRAMECNT
        LDA     #0x3F
        STA     MIXER
        LBSR    GFX_INIT
        LBSR    TEXTINIT
        JSR     SNDINIT
        ; ハイスコアの初期値
        CLR     HISCORE
        CLR     HISCORE+1
        CLR     HISCORE+2
        LDA     #1
        STA     MUSICON
        CLR     SHIBACOLOR
        JSR     LOADHISCORE
        JMP     OUTERLOOP

        INCLUDE "rt.asm"
        INCLUDE "subcomm.asm"
        INCLUDE "gfx7.asm"
        INCLUDE "input7.asm"
        INCLUDE "sound7.asm"
        INCLUDE "disk7.asm"
        INCLUDE "fast7.asm"
        INCLUDE "x_game.asm"
        INCLUDE "x_render.asm"
        INCLUDE "x_world.asm"
        INCLUDE "x_stage.asm"
        INCLUDE "x_tick.asm"
        INCLUDE "x_events.asm"
        INCLUDE "x_ai.asm"
        INCLUDE "x_screens.asm"
        INCLUDE "x_title.asm"
        INCLUDE "x_records.asm"
        INCLUDE "x_data.asm"
        INCLUDE "x_gfxport.asm"
        INCLUDE "x_inputport.asm"
        INCLUDE "x_diskport.asm"
        INCLUDE "x_night.asm"
        INCLUDE "x_gen_icons.asm"
CODEA_END:
        ASSERT  CODEA_END <= 0x9000, "本体が配列の場所 (9000h-) にかかります"

; ---------------------------------------------------------------------
; C000h- で動く部分 (読み込んだ場所から起動直後に写す)
; ---------------------------------------------------------------------
HIGH_LOAD:
        PHASE   HIGH_ORG
HIGH_START:
        INCLUDE "x_path.asm"
        INCLUDE "x_gen_art.asm"
HIGH_END:
        DEPHASE
        ASSERT  HIGH_END <= NM_MASK, "C000h- の部分が夜の面の配列にかかります"

; ---------------------------------------------------------------------
; F000h- で動く部分 (同じく起動直後に写す)
; ---------------------------------------------------------------------
HIGH2_LOAD:
        PHASE   HIGH2_ORG
HIGH2_START:
        INCLUDE "x_sound.asm"
HIGH2_END:
        DEPHASE
        ASSERT  HIGH2_END <= CMDBUF, "F000h- の部分が大きすぎます"

; ---------------------------------------------------------------------
; サブ CPU の描画プログラム (起動時に送り込んだらもう使わない)
; ---------------------------------------------------------------------
SUBIMG:
        INCLUDE "gen_sub.asm"
SUBIMG_END:
BODY_END:
        ASSERT  BODY_END <= 0xFB00, "本体が起動セクタの置き場 (FB00h-) にかかります"
