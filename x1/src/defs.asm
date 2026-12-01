; =====================================================================
; defs.asm - 柴犬陣取り X1 版 共通定義
; =====================================================================
; 画面: 640x200 8色 (X1 のデジタル 8 色。パレットで色番号を割り当てる)
;       1 マス = 16x8 ドット。フィールド 30x25 マス = 480x200 ドット。
;       右の 160 ドット (x=480..639) は HUD。
; I/O はすべて 16 ビットのアドレスなので、OUT (C),r / IN r,(C) で BC を使う。
; =====================================================================

; ---------------------------------------------------------------- I/O ポート

P_OPM_A         EQU 0x0700      ; YM2151 (FM 音源ボード CZ-8BS1) アドレス
P_OPM_D         EQU 0x0701      ; データ書き込み / ステータス読み出し
P_CTC           EQU 0x0704      ; Z80 CTC (FM 音源ボード) 0704h-0707h
P_FDC_CMD       EQU 0x0FF8      ; MB8877 コマンド / ステータス
P_FDC_TRK       EQU 0x0FF9
P_FDC_SEC       EQU 0x0FFA
P_FDC_DAT       EQU 0x0FFB
P_FDC_CTL       EQU 0x0FFC      ; bit7 モーター / bit4 面 / bit1-0 ドライブ
P_PALB          EQU 0x1000      ; パレット 青 (bit n = 色 n)
P_PALR          EQU 0x1100      ; 赤
P_PALG          EQU 0x1200      ; 緑
P_PRI           EQU 0x1300      ; プライオリティ (bit n = 1 で色 n をテキストより前に)
P_CRTC_A        EQU 0x1800      ; HD46505 レジスタ番号
P_CRTC_D        EQU 0x1801
P_SUB           EQU 0x1900      ; サブ CPU (キーボード)
P_PPI_A         EQU 0x1A00      ; 8255
P_PPI_B         EQU 0x1A01      ; 読み: bit7 V-DISP (0 = 帰線) / bit6 サブ CPU が受け取っていない /
                                ;       bit5 サブ CPU から読むものがない / bit2 V-SYNC
P_PPI_C         EQU 0x1A02
P_PPI_CTL       EQU 0x1A03
P_PSG_D         EQU 0x1B00      ; AY-3-8910 データ
P_PSG_A         EQU 0x1C00      ; レジスタ番号
P_IPLOFF        EQU 0x1E00      ; 書くと IPL ROM が外れて 0000h-7FFFh も RAM
P_ATTR          EQU 0x2000      ; 属性 (2000h-27FFh)
P_TEXT          EQU 0x3000      ; テキスト (3000h-37FFh)
GV_B            EQU 0x4000      ; グラフィック VRAM 青 / 赤 8000h / 緑 C000h

; CRTC (80 桁 x 25 行, 1 行 8 ラスタ。15kHz の標準の値)
CRTC_R0         EQU 0x6F
CRTC_R2         EQU 0x59
CRTC_R3         EQU 0x38
CRTC_R4         EQU 0x1F
CRTC_R5         EQU 0x02
CRTC_R7         EQU 0x1C

; 画面は (0x6F+1) x 8 / 14.318MHz = 62.6us の 258 ライン = 61.9Hz。
; 帰線を数えるたびに VBFRAC に足し、桁があふれたときだけ 1 回と数える
; (248/256 x 61.9 = 59.97Hz)。
VBFRAC_STEP     EQU 248

; ---------------------------------------------------------------- 色 (パレット番号)

; 色番号はプレーンのビットそのもの (bit0=青プレーン, bit1=赤, bit2=緑)。
; スプライトの輪郭はプレーン0だけ = 1 番、白は 3 プレーン全部 = 7 番になるので、
; 1 を輪郭色、7 を白に固定してある。
C_GRASS         EQU 0           ; 草 (GVRAM が 0 のところ)
C_DARK          EQU 1           ; 輪郭・アスファルト
C_RED           EQU 2
C_ORANGE        EQU 3           ; 柴犬
C_BLUE          EQU 4
C_GRASS2        EQU 5           ; 濃い草 (地面の模様)
C_YELLOW        EQU 6
C_WHITE         EQU 7           ; 文字・白線・電柱
; 旧名
C_GROUND        EQU C_GRASS
C_BLACK         EQU C_DARK
C_GREEN         EQU C_GRASS2

; ---------------------------------------------------------------- フィールド

FW              EQU 30          ; 横のマス数
FH              EQU 25          ; 縦のマス数
CSTRIDE         EQU 32          ; 配列の 1 行の間隔 (シフトで計算できるよう 32)
NCELL           EQU FH * CSTRIDE        ; 800
CELLW           EQU 16          ; 1 マスの幅 (ドット)
CELLH           EQU 8           ; 1 マスの高さ (ドット)
VSTRIDE         EQU 80          ; 1 ライン = 80 バイト
VROW            EQU VSTRIDE * CELLH     ; 1 マス行 = 640 バイト
HUD_X           EQU 60          ; HUD の左端 (バイト単位 = 480 ドット)

NPOLE           EQU 30          ; 電柱の本数 (5x6 ブロック)
NDOG            EQU 9           ; 柴犬 + 敵 8 匹
NCAR            EQU 6
NITEM           EQU 2
NPOPUP          EQU 4

GOALCELL        EQU 563         ; FW*FH*3/4 = 562.5 -> 563
; ゲームの進行は 30Hz (垂直帰線 2 回で 1 ティック)。
; 時間の定数はすべて「ティック数」で持つ。
TICKHZ          EQU 30
VSYNCPERTICK    EQU 2
STAGETIME       EQU 240         ; 秒
BONUSTIME       EQU 60
PEEFRAMES       EQU 3*TICKHZ    ; 3 秒
BOSSPEEFRAMES   EQU 5*TICKHZ    ; 5 秒
ITEMLIFE        EQU 12*TICKHZ
BONETIME        EQU 12*TICKHZ
PASSTIME        EQU 10*TICKHZ
ITEMFROMSTAGE   EQU 5
RAINFROMSTAGE   EQU 8
BOSSEVERY       EQU 8
FIRSTEXTEND     EQU 20000       ; 最初の 1UP
EXTENDEVERY     EQU 40000       ; そのあとの 1UP の間隔
AIBUDGET        EQU 1           ; 1 ティックに考え直す敵の数
AI_EXMAX        EQU 3           ; 3 本目の候補を正確に判定する数
FLUSHBUDGET     EQU 64          ; 1 ティックに描き直すマスの上限
EVALQUICK       EQU 260         ; AI の下見でこれより広い箱は概算にする
WAKEWALK        EQU 2
WAKEPEE         EQU 3

; ---------------------------------------------------------------- メモリ配置
;   0000-00FF  使わない (0066h に NMI 用の RETN を置く)
;   0100-8FFF  コード + データ
;   9000-B4FF  配列
;   B500-B6FF  スカラ変数 (vars.asm) / B700-B7FF ディスクのセクタ 1 個分
;   B800-B9FF  道さがしの待ち行列
;   BA00-BA11  夜の面: 犬ごとの zZ / 目の位置 (NIGHTPOS)
;   BB00-BBFF  X1 版で足した変数 (vars.asm の VARS2)
;   BD00-BFFF  スタック
;   C000-      night.asm と path.asm (起動時に本体のうしろから写す)
;   D800-DB1F  夜の面の暗さ (NM_MASK, 800)
;   DC00-DF1F  夜の面の印のマス (NM_IND, 800)
;   E000-      色ごとのスプライト (gen_sprc.asm。これも起動時に写す)
; X1 の VRAM は I/O 空間にあるので、メモリはすべてふつうの RAM。
; IPL は FE00h- をワークに使うので、読み込む範囲はそれより下に収める。

GAME_ORG        EQU 0x0100
STACK_TOP       EQU 0xC000
HIGH_ORG        EQU 0xC000      ; 本体のうしろから写すコード
HIGH2_ORG       EQU 0xE000      ; 同じく (色ごとのスプライト)
NM_MASK         EQU 0xD800
NM_IND          EQU 0xDC00
NM_PGX          EQU 0x04        ; NM_MASK と NM_IND の上位バイトの違い
VARS2           EQU 0xBB00
NIGHTPOS        EQU 0xBA00      ; NDOG * 2 (ドット行, バイト列)。FFh = なし

ARR_TERR        EQU 0x9000      ; 800: なわばりの持ち主 (0xFF = なし)
ARR_POLEAT      EQU 0x9320      ; 800: 電柱番号 (0xFF = なし)
ARR_DIRTY       EQU 0x9640      ; 800: 背景の再描画フラグ (0/1)
ARR_INTRI       EQU 0x9960      ; 800: 三角形の内側 (bit0) / 今回取った (bit3)
ARR_SPRCELL     EQU 0x9C80      ; 512: スプライトを描いたマス (ワード)
ARR_DIRTYQ      EQU 0x9E80      ; 1600: 描き直すマスの待ち行列 (ワード)
ARR_FILLQ       EQU 0xA4C0      ; 1600: なわばりにしたマス (ワード)

DISTB           EQU 0xAB00      ; 864: 道さがしの歩数 (上下に番兵の 1 行)
DIST0           EQU DISTB + CSTRIDE     ; マス (0,0)
DOGS            EQU 0xAF40      ; NDOG * 32
POLES           EQU 0xB060      ; NPOLE * 4
CARS            EQU 0xB0E0      ; NCAR * 8
ITEMS           EQU 0xB140      ; NITEM * IT_SIZE
POPUPS          EQU 0xB150      ; NPOPUP * 16
LANEOF          EQU 0xB1A0      ; FH バイト: 0 なし / 1 左行き / 2 右行き
LANESPAWN       EQU 0xB1C0      ; FH バイト: 次の車までのフレーム
LANESPEED       EQU 0xB1E0      ; FH バイト: 車の速さ (フレームあたりのドット)
HISCORES        EQU 0xB200      ; 10 件 x 8 バイト (スコア 3 + 名前 4 + ステージ 1)
ROUTES          EQU 0xB260      ; NDOG * 48 = 432: AI の経路 (方向の列)
CELLBUF         EQU 0xB410      ; 48: マス 1 個分のビットマップ (プレーン順)
SPRBUF          EQU 0xB440      ; 64: スプライト合成用
TMPBUF          EQU 0xB480      ; 64: 汎用
STRBUF          EQU 0xB4C0      ; 32: 文字列組み立て
VARS            EQU 0xB500      ; スカラ変数 (vars.asm で定義)
SECBUF          EQU 0xB700      ; 256: ディスクのセクタ 1 個分
QLOP            EQU 0xB8        ; 道さがしの待ち行列 (下位バイト) B800-B8FF
QHIP            EQU 0xB9        ; 同 (上位バイト) B900-B9FF

; ---------------------------------------------------------------- 犬の構造体 (32 バイト)

D_X             EQU 0
D_Y             EQU 1
D_FROMX         EQU 2
D_FROMY         EQU 3
D_DIR           EQU 4           ; 0 下 / 1 左 / 2 右 / 3 上
D_FLAGS         EQU 5
D_MOVET         EQU 6
D_STEPTIME      EQU 7
D_PEET          EQU 8           ; 16bit
D_PEETOTAL      EQU 10          ; 16bit
D_PEEPOLE       EQU 12
D_CHAIN         EQU 13          ; 3 バイト
D_CHAINN        EQU 16
D_BREED         EQU 17
D_INVULN        EQU 18
D_AREA          EQU 19          ; 16bit
D_THINK         EQU 21
D_TARGET        EQU 22
D_STEPS         EQU 23
D_BONET         EQU 24          ; 16bit
D_PASST         EQU 26          ; 16bit
D_STUCK         EQU 28          ; 進めなかった回数
D_SPARE1        EQU 29
D_AWAKE         EQU 30          ; ボーナス面: 起きている残りフレーム (8bit)
D_TERRID        EQU 31          ; なわばり ID (= 犬 ID)
D_SIZE          EQU 32

; D_FLAGS のビット
DF_ALIVE        EQU 0x01
DF_MOVING       EQU 0x02
DF_PLAYER       EQU 0x04
DF_BOSS         EQU 0x08
DF_ASLEEP       EQU 0x10
DF_STEPFLIP     EQU 0x20
DF_DRAWN        EQU 0x40        ; 画面に描いてある
DF_WANTPATH     EQU 0x80        ; 道さがしの順番待ち (path.asm)

; 道さがし (path.asm)
FL_DBASE        EQU 16          ; 歩数は 16 + d で入れる (0..8 はなわばり)
FL_WALL         EQU 0xFE
RT_MAX          EQU 46          ; 覚えておく歩数

; ---------------------------------------------------------------- 電柱 (4 バイト)

PL_X            EQU 0
PL_Y            EQU 1
PL_OWNER        EQU 2           ; 0xFF = なし
PL_LOCKED       EQU 3
PL_SIZE         EQU 4

; ---------------------------------------------------------------- 車 (8 バイト)

CR_ACTIVE       EQU 0
CR_XLO          EQU 1           ; ドット単位の x (16bit)
CR_XHI          EQU 2
CR_ROW          EQU 3
CR_SIGN         EQU 4           ; 0 = 右へ / 1 = 左へ
CR_SPEED        EQU 5
CR_COLOR        EQU 6
CR_FRAC         EQU 7           ; 端数 (1/16 ドット)
CR_SIZE         EQU 8

; ---------------------------------------------------------------- アイテム (4 バイト)

IT_ACTIVE       EQU 0
IT_X            EQU 1
IT_Y            EQU 2
IT_KIND         EQU 3           ; 0 = 骨 / 1 = 巻物
IT_T            EQU 4           ; 消えるまでの残りフレーム (16bit)
IT_SIZE         EQU 6
