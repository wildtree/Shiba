; =====================================================================
; fm7defs.asm - FM-7 の I/O と、手書きの部分の変数
; =====================================================================
; メモリ (メイン CPU):
;   0000-00EF  ダイレクトページ: 手書きの部分の変数 (DP = 0)
;   00F0-00F7  翻訳したコードのレジスタ (zregs.asm)
;   0100-03FF  スタック
;   0400-      本体 (起動セクタが読み込む)
;   9000-BBFF  配列と変数 (PC-8801 版と同じ場所。zsrc/defs.asm)
;   E800-EF1F  夜の面の配列 (EB20-EBE7 は NM_OUT: 出した暗さ、1 マス 2 ビット)
;   FC00-FC7F  サブ CPU に送るコマンドをためる場所
;   FC80-FCFF  共有 RAM (サブを止めているときだけ)
;   FD00-FDFF  I/O / FE00- ブート ROM (FFF2h-FFFDh の割り込みベクタは RAM)
; =====================================================================

BODY_ORG        EQU 0x0400
NM_OUT          EQU 0xEB20          ; 夜の面: マスに出した暗さ (行 * 8 + 列 / 4、2 ビットずつ)
NM_OUTSZ        EQU 25 * 8
STACK_TOP       EQU 0x0400

; --- I/O ---------------------------------------------------------------
IO_KEYHI        EQU 0xFD00          ; 読み: bit7 = キーコードの bit8
IO_KEY          EQU 0xFD01          ; 読み: キーコード (読むとキーの割り込みが下りる)
IO_IRQMASK      EQU 0xFD02          ; 書き: 1 = 許す (bit0 キー / bit2 タイマー)
IO_IRQSTAT      EQU 0xFD03          ; 読み: 0 = 起きた (bit0 キー / bit2 タイマー)。読むとタイマーが下りる
IO_SUBCTL       EQU 0xFD05          ; 書き: bit7 サブを止める / 読み: bit7 BUSY
IO_PSGCMD       EQU 0xFD0D          ; PSG: 0 休み / 1 読む / 2 書く / 3 アドレス
IO_PSGDAT       EQU 0xFD0E
IO_ROMSW        EQU 0xFD0F          ; 読むと F-BASIC ROM が出る / 書くと外れる
IO_OPNCMD       EQU 0xFD15          ; FM 音源カード: 0 休み / 1 読む / 2 書く / 3 アドレス / 4 ステータス / 9 ジョイスティック
IO_OPNDAT       EQU 0xFD16
IO_FDCCMD       EQU 0xFD18          ; MB8877 コマンド / ステータス
IO_FDCTRK       EQU 0xFD19
IO_FDCSEC       EQU 0xFD1A
IO_FDCDAT       EQU 0xFD1B
IO_FDCSIDE      EQU 0xFD1C          ; bit0 = 面
IO_FDCDRV       EQU 0xFD1D          ; bit7 = モーター / bit1-0 = ドライブ
IO_FDCFLAG      EQU 0xFD1F          ; bit7 = DRQ / bit6 = IRQ (コマンドの終わり)
IO_PAL          EQU 0xFD38          ; 色 0..7 (bit0 青 / bit1 赤 / bit2 緑)

; --- 時間 --------------------------------------------------------------
; タイマー割り込みは 2.0345ms ごと。60Hz の 1 フレーム = 8.192 回なので、
; 1 回ごとに 256 を足して 2097 (8.192 x 256) をこえたら 1 フレームと数える。
FRAME_ACC_STEP  EQU 256
FRAME_ACC_ONE   EQU 2097
KEY_REPEAT_TK   EQU 50              ; キーのリピート (70ms) とみなす間隔: 50 回 = 100ms
KEY_HOLD_TK     EQU 60              ; リピートのあいだは 120ms 押されていることにする

; --- ダイレクトページの変数 ----------------------------------------------
_D              EQU 0x0000
CMDLEN          EQU _D              ; CMDBUF にたまっているバイト数
_D              EQU _D + 1
TICKS           EQU _D              ; タイマー割り込みの回数 (2 バイト)
_D              EQU _D + 2
FRAMEACC        EQU _D              ; 2 バイト
_D              EQU _D + 2
FRAMES60        EQU _D              ; 60Hz のフレームの数 (割り込みが数える)
_D              EQU _D + 1
VBSEEN          EQU _D              ; VBPOLL が数え終わったフレーム
_D              EQU _D + 1
KEYCODE         EQU _D              ; 最後に来たキーのコード
_D              EQU _D + 1
KEYPRESS        EQU _D              ; 1: まだ読んでいない押下がある
_D              EQU _D + 1
KEYLAST         EQU _D              ; 前に来た時刻 (TICKS, 2 バイト)
_D              EQU _D + 2
KEYHOLDEND      EQU _D              ; この時刻まで押されていることにする (2 バイト)
_D              EQU _D + 2
SAVEZ           EQU _D              ; VBPOLL がレジスタ (ZB..ZT) を取っておく 8 バイト
_D              EQU _D + 8
CMDPTR          EQU _D              ; 2 バイト
_D              EQU _D + 2
GTMP            EQU _D              ; 手書きの描画の作業用 (8 バイト)
_D              EQU _D + 8
INFLUSH         EQU _D              ; SUBFLUSH の中 (VBPOLL から入れ子で送らない)
_D              EQU _D + 1
DPVARS_END      EQU _D
        ASSERT  DPVARS_END <= 0xF0, "ダイレクトページの変数が多すぎます"

CMDBUF          EQU 0xFC00          ; 125 バイト
SHM             EQU 0xFC80
SHM_LEN         EQU 0xFC82
SHM_DATA        EQU 0xFC83
SHM_MAX         EQU 124             ; 2 バイトずつ写すので FCFFh をこえないように
