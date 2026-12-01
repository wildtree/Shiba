; =====================================================================
; disk.asm - ハイスコアをディスクに保存する
; =====================================================================
; 論理トラック 78 (シリンダ 39 / 表) のセクタ 1 を使う。
; ドライブ 2 に柴犬陣取りの記録があるディスク (目印 HS_MAGIC2 か HS_MAGIC)
; が入っていれば、そちらを読み書きする。なければドライブ 1 (起動ディスク)。
; ほかのディスクを壊さないように、記録の目印がないディスクには書かない。
; 書き込み禁止のディスクでも落ちないように、書いた結果は見るだけ。
;   +0      目印 (HS_MAGIC2)
;   +1..80  ハイスコア 10 件 x 8 バイト (点 3 / 名前 3 / ステージ 1 / 予備)
;   +81..83 実績 24 個のビット
;   +84     途中経過 (3 色の柴犬でクリアしたか)
; 前の版の形 (目印 HS_MAGIC、1 位の点だけ) も読める。
; =====================================================================

HS_TRACK        EQU 78
HS_SECTOR       EQU 1
HS_MAGIC        EQU 0x8A        ; 前の版 (1 位の点だけ)
HS_MAGIC2       EQU 0x8B

; ---------------------------------------------------------------------
; LOADHISCORE - ディスクからハイスコアを読む
; ---------------------------------------------------------------------
LOADHISCORE:
        CALL    DPROBE2
        JR      Z,.got                  ; ドライブ 2 の記録を読んだ
        XOR     A
        LD      (HSDRIVE),A
        CALL    DREAD
.got:
        ; 目印を確かめる
        CALL    HSRESET                 ; まず最初の表に
        LD      A,(SECBUF)
        CP      HS_MAGIC2
        JR      Z,.new
        CP      HS_MAGIC
        RET     NZ
        ; 前の版: 1 位の点を "---" で載せる
        LD      HL,SECBUF+1
        LD      DE,HSNEW
        LD      BC,3
        LDIR
        LD      HL,S_OLDNAME
        LD      BC,3
        LDIR
        LD      A,1
        LD      (DE),A
        LD      HL,HISCORES+9*8
        LD      DE,HSNEW
        CALL    CMP24
        RET     NC
        CALL    HSINSERT
        LD      A,1
        LD      (ACHDIRTY),A            ; 新しい形で書きなおす
        RET
.new:
        LD      HL,SECBUF+1
        LD      DE,HISCORES
        LD      BC,10*8
        LDIR
        LD      DE,ACHBITS
        LD      BC,4
        LDIR
        JP      HSSETTOP

S_OLDNAME:      DB      "---"
HSDRIVE:        DB      0               ; 記録を読み書きするドライブ (0 / 1。変数の領域が満杯なのでここに)

; ---------------------------------------------------------------------
; DPROBE2 - ドライブ 2 に記録のあるディスクが入っているか
;   出力: Z = ある (SECBUF に読んである)。HSDRIVE = 1 になる
; ディスクのないドライブを読むとサブシステムが止まってしまうので、
; 先に Sense Device Status の bit3 (ROM がディスクありの印に使う) を見る。
; QUASI88 は入れ替え直後の 1 回目に 0 を返すので何回か聞く。
; ---------------------------------------------------------------------
DPROBE2:
        LD      A,0x17                  ; Set Surface Mode: 全ドライブ両面
        CALL    DPUTCMD                 ; (片面のままだとトラック 78 を読めない)
        LD      A,0x0F
        CALL    DPUTDAT
        LD      A,1
        LD      (HSDRIVE),A
        LD      B,4
.sense:
        LD      A,0x14                  ; Sense Device Status
        CALL    DPUTCMD
        LD      A,1
        CALL    DPUTDAT
        CALL    DGETDAT
        AND     0x08
        JR      NZ,.disk
        DJNZ    .sense
        INC     B                       ; NZ: ディスクがない
        RET
.disk:
        CALL    DREAD
        RET     NZ
        LD      A,(SECBUF)
        CP      HS_MAGIC2
        RET     Z
        CP      HS_MAGIC
        RET

; ---------------------------------------------------------------------
; DREAD - HSDRIVE の記録セクタを SECBUF に読む。Z = 読めた
;   読めなかったときは SECBUF をさわらない
; ---------------------------------------------------------------------
DREAD:
        LD      A,0x02                  ; Read Data
        CALL    DSECCMD
        LD      A,0x06                  ; Send Result Status
        CALL    DPUTCMD
        CALL    DGETDAT
        CP      0xC0                    ; 正常終了・データあり
        RET     NZ
        LD      A,0x03                  ; Send Data
        CALL    DPUTCMD
        LD      HL,SECBUF
        LD      B,0                     ; 256 バイト
.lp:
        CALL    DGETDAT
        LD      (HL),A
        INC     HL
        DJNZ    .lp
        XOR     A                       ; Z
        RET

; DSECCMD - コマンド A を記録セクタ 1 つ分のパラメータつきで送る
DSECCMD:
        CALL    DPUTCMD
        LD      A,1                     ; 1 セクタ
        CALL    DPUTDAT
        LD      A,(HSDRIVE)
        CALL    DPUTDAT
        LD      A,HS_TRACK
        CALL    DPUTDAT
        LD      A,HS_SECTOR
        JP      DPUTDAT

; ---------------------------------------------------------------------
; SAVEHISCORE - ハイスコアをディスクに書く
;   ドライブ 2 に書くときは、記録のディスクがまだ入っているか確かめる。
;   抜かれたり入れ替えられたりしていれば、ここからドライブ 1 に書く。
; ---------------------------------------------------------------------
SAVEHISCORE:
        LD      A,(HSDRIVE)
        OR      A
        JR      Z,.fill
        CALL    DPROBE2
        JR      Z,.fill
        XOR     A
        LD      (HSDRIVE),A
.fill:
        LD      HL,SECBUF
        LD      BC,256
        XOR     A
        CALL    MEMFILL
        LD      A,HS_MAGIC2
        LD      (SECBUF),A
        LD      HL,HISCORES
        LD      DE,SECBUF+1
        LD      BC,10*8
        LDIR
        LD      HL,ACHBITS
        LD      BC,4
        LDIR

        LD      A,0x01                  ; Write Data
        CALL    DSECCMD
        LD      HL,SECBUF
        LD      B,0
.lp:
        LD      A,(HL)
        CALL    DPUTDAT
        INC     HL
        DJNZ    .lp
        ; 結果ステータスを読み捨てる
        LD      A,0x06
        CALL    DPUTCMD
        JP      DGETDAT

; =====================================================================
; ディスクサブシステムとの 8255 ハンドシェイク (起動セクタと同じ手順)
; =====================================================================

DPUTCMD:
        EX      AF,AF'
        LD      A,FDC_ATN_SET
        OUT     (P_FDD_CTRL),A
.wrfd:
        CALL    VBPOLL
        IN      A,(P_FDD_C)
        AND     FDC_S_RFD
        JR      Z,.wrfd
        LD      A,FDC_ATN_CLR
        OUT     (P_FDD_CTRL),A
        JR      DPUTCOMMON

DPUTDAT:
        EX      AF,AF'
.wrfd:
        CALL    VBPOLL
        IN      A,(P_FDD_C)
        AND     FDC_S_RFD
        JR      Z,.wrfd
DPUTCOMMON:
        EX      AF,AF'
        OUT     (P_FDD_B),A
        LD      A,FDC_DAV_SET
        OUT     (P_FDD_CTRL),A
.wdac:
        IN      A,(P_FDD_C)
        AND     FDC_S_DAC
        JR      Z,.wdac
        LD      A,FDC_DAV_CLR
        OUT     (P_FDD_CTRL),A
        RET

DGETDAT:
        LD      A,FDC_RFD_SET
        OUT     (P_FDD_CTRL),A
.wdav:
        CALL    VBPOLL
        IN      A,(P_FDD_C)
        AND     FDC_S_DAV
        JR      Z,.wdav
        LD      A,FDC_RFD_CLR
        OUT     (P_FDD_CTRL),A
        IN      A,(P_FDD_A)
        EX      AF,AF'
        LD      A,FDC_DAC_SET
        OUT     (P_FDD_CTRL),A
.wdav0:
        IN      A,(P_FDD_C)
        AND     FDC_S_DAV
        JR      NZ,.wdav0
        LD      A,FDC_DAC_CLR
        OUT     (P_FDD_CTRL),A
        EX      AF,AF'
        RET
