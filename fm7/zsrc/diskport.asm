; =====================================================================
; diskport.asm - ハイスコアと実績の読み書きのうち機種によらない部分 (X1 版から)
; =====================================================================
; FDC を動かす DSTART / DREAD / DWRITE は FM-7 では src/disk7.asm (6809)。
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

; ---------------------------------------------------------------------
; DPROBE2 - ドライブ 2 に記録のあるディスクが入っているか
;   出力: Z = ある (SECBUF に読んである)。HSDRIVE = 1 になる
; ---------------------------------------------------------------------
DPROBE2:
        LD      A,1
        LD      (HSDRIVE),A
        CALL    DREAD
        RET     NZ
        LD      A,(SECBUF)
        CP      HS_MAGIC2
        RET     Z
        CP      HS_MAGIC
        RET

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
        JP      DWRITE
