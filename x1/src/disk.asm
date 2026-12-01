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

; =====================================================================
; MB8877 を直接動かす (割り込みは禁止のまま、ステータスを見て待つ)
;   0FF8h コマンド / ステータス, 0FF9h トラック, 0FFAh セクタ, 0FFBh データ
;   0FFCh bit7 モーター / bit4 面 / bit1-0 ドライブ
; ステータス: bit7 ノットレディ / bit4 セクタが見つからない / bit3 CRC /
;   bit2 データを取りこぼした / bit1 データ要求 / bit0 ビジー
; 記録のセクタは論理トラック 78 = シリンダ 39 の表 (面 0)。
; =====================================================================

FDC_CYL         EQU HS_TRACK / 2
FDC_RESTORE     EQU 0x0A        ; ヘッドを載せる / 20ms ステップ
FDC_SEEK        EQU 0x1A
FDC_READ        EQU 0x84        ; 1 セクタ読む (ヘッドが落ち着くのを待つ)
FDC_WRITE       EQU 0xA4
FDC_FORCE       EQU 0xD0        ; いまのコマンドをやめる

; ---------------------------------------------------------------------
; DSTART - HSDRIVE のモーターを回してレディを待ち、記録のシリンダへ動かす
;   出力: Z = 準備できた / NZ = ディスクがない (FDCERR = ステータス)
;   ディスクのないドライブはずっとノットレディのままなので、1 秒ほどで
;   あきらめる。
;   レディ待ちとシーク待ちのあいだは VBPOLL で音を進める。セクタを読み書き
;   するあいだ (長くても 1 回転 0.2 秒) は、1 バイト 32us のうちに受け渡さないと
;   データを取りこぼすので、音の処理をはさまない。
; ---------------------------------------------------------------------
DSTART:
        LD      A,(HSDRIVE)
        OR      0x80                    ; モーター / 面 0
        LD      BC,P_FDC_CTL
        OUT     (C),A
        LD      BC,P_FDC_CMD
        LD      A,FDC_FORCE
        OUT     (C),A
        CALL    DSHORT
        ; 待つあいだも帰線を数えて音を進める (止めると同じ音が鳴り続ける)
        LD      HL,20000                ; 1 回 170 サイクルほど = 0.85 秒
.rdy:
        IN      A,(C)
        RLA
        JR      NC,.ready
        CALL    VBPOLL
        DEC     HL
        LD      A,H
        OR      L
        JR      NZ,.rdy
        IN      A,(C)
        LD      (FDCERR),A
        OR      0x80                    ; NZ
        RET
.ready:
        ; 前にこのドライブを記録のシリンダへ動かしていれば、リストアは要らない
        ; (起動後にヘッドを動かすのはここだけ。ディスクを入れ替えても動かない)
        CALL    DHEADP
        LD      A,(HL)
        OR      A
        JR      NZ,.known
        LD      A,FDC_RESTORE
        CALL    DTYPE1
        JR      NZ,.fail
        JR      .seek
.known:
        LD      BC,P_FDC_TRK            ; トラックレジスタは全ドライブで 1 つなので入れなおす
        LD      A,FDC_CYL
        OUT     (C),A
.seek:
        LD      BC,P_FDC_DAT
        LD      A,FDC_CYL
        OUT     (C),A
        LD      A,FDC_SEEK
        CALL    DTYPE1
        JR      NZ,.fail
        CALL    DHEADP
        LD      (HL),1
        XOR     A
        RET
.fail:
        CALL    DHEADP
        LD      (HL),0
        OR      1                       ; NZ
        RET

; DHEADP - HL = DHEAD + HSDRIVE
DHEADP:
        LD      A,(HSDRIVE)
        LD      HL,DHEAD
        ADD     A,L
        LD      L,A
        RET     NC
        INC     H
        RET

; DTYPE1 - シークなどのコマンド A を出して終わるのを待つ。Z = 終わった
DTYPE1:
        LD      BC,P_FDC_CMD
        OUT     (C),A
        CALL    DSHORT
        ; リストアとシークは 1 秒近くかかるので、待つあいだも音を進める
        LD      HL,0
        LD      D,2                     ; 2 x 65536 回 (最大 5 秒ほど)
.w:
        IN      A,(C)
        RRA
        JR      NC,.done
        CALL    VBPOLL
        DEC     HL
        LD      A,H
        OR      L
        JR      NZ,.w
        DEC     D
        JR      NZ,.w
        LD      A,FDC_FORCE
        OUT     (C),A
        LD      A,0xFF
        LD      (FDCERR),A
        OR      A                       ; NZ
        RET
.done:
        XOR     A
        RET

; DSHORT - コマンドを書いてからステータスが変わるまでの少しの間
DSHORT:
        LD      A,20
.d:
        DEC     A
        JR      NZ,.d
        RET

; DSTOP - モーターを止める (ドライブは選んだまま。少しのあいだは回っている)
DSTOP:
        LD      A,(HSDRIVE)
        LD      BC,P_FDC_CTL
        OUT     (C),A
        RET

; ---------------------------------------------------------------------
; DREAD - HSDRIVE の記録セクタを SECBUF に読む。Z = 読めた
;   読めなかったときは SECBUF の中身はあてにならない
; ---------------------------------------------------------------------
DREAD:
        CALL    DSTART
        JR      NZ,.out
        LD      BC,P_FDC_SEC
        LD      A,HS_SECTOR
        OUT     (C),A
        DEC     C                       ; 0FF9h: トラック
        LD      A,FDC_CYL
        OUT     (C),A
        DEC     C                       ; 0FF8h
        LD      A,FDC_READ
        OUT     (C),A
        CALL    DSHORT
        LD      HL,SECBUF
        LD      DE,0                    ; データを待つ回数 (65536 回)
        ; 1 バイト 32us = 128 サイクルのうちに読む
.r:
        LD      C,P_FDC_CMD & 0xFF
        IN      A,(C)
        RRCA
        JR      NC,.end                 ; ビジーが下りた
        RRCA
        JR      C,.data
        DEC     DE
        LD      A,D
        OR      E
        JR      NZ,.r
        LD      A,FDC_FORCE
        OUT     (C),A
        JR      .bad
.data:
        LD      C,P_FDC_DAT & 0xFF
        IN      A,(C)
        LD      (HL),A
        INC     HL
        JR      .r
.end:
        LD      C,P_FDC_CMD & 0xFF
        IN      A,(C)
        LD      (FDCERR),A
        AND     0x9C                    ; ノットレディ / 見つからない / CRC / 取りこぼし
        JR      NZ,.bad
        LD      A,L
        OR      A
        JR      NZ,.bad                 ; 256 バイトそろわなかった
        LD      A,H
        CP      (SECBUF >> 8) + 1
        JR      NZ,.bad
        CALL    DSTOP
        XOR     A
        RET
.bad:
        XOR     A
        LD      (SECBUF),A              ; 途中まで読んだものを記録と間違えないように
        CALL    DSTOP
.out:
        OR      1                       ; NZ
        RET

; ---------------------------------------------------------------------
; DWRITE - SECBUF を HSDRIVE の記録セクタに書く。Z = 書けた
; ---------------------------------------------------------------------
DWRITE:
        CALL    DSTART
        JR      NZ,.out
        LD      BC,P_FDC_SEC
        LD      A,HS_SECTOR
        OUT     (C),A
        DEC     C
        LD      A,FDC_CYL
        OUT     (C),A
        DEC     C
        LD      A,FDC_WRITE
        OUT     (C),A
        CALL    DSHORT
        LD      HL,SECBUF
        LD      DE,0
.w:
        LD      C,P_FDC_CMD & 0xFF
        IN      A,(C)
        RRCA
        JR      NC,.end
        RRCA
        JR      C,.data
        DEC     DE
        LD      A,D
        OR      E
        JR      NZ,.w
        LD      A,FDC_FORCE
        OUT     (C),A
        JR      .bad
.data:
        LD      C,P_FDC_DAT & 0xFF
        LD      A,(HL)
        OUT     (C),A
        INC     HL
        JR      .w
.end:
        LD      C,P_FDC_CMD & 0xFF
        IN      A,(C)
        LD      (FDCERR),A
        AND     0xDC                    ; 書き込み禁止も失敗
        JR      NZ,.bad
        CALL    DSTOP
        XOR     A
        RET
.bad:
        CALL    DSTOP
.out:
        OR      1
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
