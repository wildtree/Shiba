; =====================================================================
; boot.asm - 起動セクタ (トラック 0 / セクタ 1 の 256 バイト)
; =====================================================================
; FM-7 のブート ROM は、このセクタを BASIC モードなら 0100h、DOS モード
; なら 0300h に読み込んで飛んでくる (S = FC7Fh / DP = 0 / 割り込みは禁止)。
; どちらの番地でも動くように、PCR 相対で自分を FB00h に写してから続ける。
;   1. F-BASIC ROM を外す (FD0Fh に書く) -> 8000h-FBFFh も RAM
;   2. 本体を トラック 0 / セクタ 2 から BODY_SECTORS 枚、0400h に読み込む
;      (論理トラックは シリンダ * 2 + 面。1 トラック 16 セクタ)
;   3. 0400h へ飛ぶ
; FDC (MB8877) はステータスを見て 1 バイトずつ読む。ROM のルーチンは使わない。
; =====================================================================

        INCLUDE "gen_size.asm"          ; BODY_SECTORS (build.py が作る)

FDC_CMD         EQU 0xFD18
FDC_TRK         EQU 0xFD19
FDC_SEC         EQU 0xFD1A
FDC_DAT         EQU 0xFD1B
FDC_SIDE        EQU 0xFD1C
FDC_DRV         EQU 0xFD1D
FDC_FLAG        EQU 0xFD1F          ; bit7 = DRQ / bit6 = IRQ (終わり)
BOOTHI          EQU 0xFB00
BODY            EQU 0x0400

        ORG     0
IPL:
        STA     0xFD0F              ; F-BASIC ROM を外す (書けば何でもよい)
        ORCC    #0x50
        LEAX    IPL,PCR
        LDU     #BOOTHI
        CLRB
.copy:
        LDA     ,X+
        STA     ,U+
        DECB
        BNE     .copy
        JMP     BOOTHI + (HIGH - IPL)

; ここから FB00h で動く
HIGH:
        LDS     #BOOTHI
        LDA     #0x80               ; ドライブ 0 / モーター
        STA     FDC_DRV
        LDA     FDC_CMD             ; 前のコマンドの終わりの印を下ろしておく
        LDX     #BODY               ; 読み込み先
        LDY     #BODY_SECTORS       ; 残り
        CLR     BOOTHI + (TRK - IPL)
        LDA     #2
        STA     BOOTHI + (SEC - IPL)
.next:
        ; 論理トラック -> シリンダ / 面
        LDA     BOOTHI + (TRK - IPL)
        ANDA    #1
        STA     FDC_SIDE
        LDA     BOOTHI + (TRK - IPL)
        LSRA
        CMPA    FDC_TRK
        BEQ     .ontrk
        STA     FDC_DAT             ; シーク (20ms ステップ / ヘッドを載せる)
        LDA     #0x1A
        BSR     CMDWAIT
.ontrk:
        LDA     BOOTHI + (SEC - IPL)
        STA     FDC_SEC
        LDA     #0x80               ; 1 セクタ読む
        STA     FDC_CMD
.w:
        LDA     FDC_FLAG
        BMI     .drq
        BITA    #0x40
        BEQ     .w
        BRA     .end
.drq:
        LDA     FDC_DAT
        STA     ,X+
        BRA     .w
.end:
        LDA     FDC_CMD             ; 結果 (エラーでもそのまま進む)
        LEAY    -1,Y
        BEQ     .done
        LDA     BOOTHI + (SEC - IPL)
        INCA
        CMPA    #17
        BLO     .samet
        INC     BOOTHI + (TRK - IPL)
        LDA     #1
.samet:
        STA     BOOTHI + (SEC - IPL)
        BRA     .next
.done:
        JMP     BODY

; CMDWAIT - コマンド A を出して終わり (IRQ) を待つ
CMDWAIT:
        STA     FDC_CMD
.w:
        LDA     FDC_FLAG
        BITA    #0x40
        BEQ     .w
        LDA     FDC_CMD             ; 読むとフラグが下りる
        RTS

TRK:    DB      0
SEC:    DB      0
BOOTEND:
        ASSERT  BOOTEND <= 0xF0, "起動セクタが目印 (F0h-) にかかります"
