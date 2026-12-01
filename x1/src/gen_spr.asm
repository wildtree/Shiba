; build.py (tools/gfxgen.py) が生成しています。直接編集しないこと。
; 16x8 スプライトの 1 プレーンぶん (展開済み)。説明は tools/gfxgen.py

SPRB0:
        LD      C,(IY+0)
        LD      A,(IY+1)
        ADD     A,H
        LD      B,A
        LD      A,(IX+0)
        OR      A
        JR      Z,.s0
        CPL
        LD      L,A
        IN      A,(C)
        AND     L
        OR      (IX+1)
        OR      (IX+3)
        OUT     (C),A
.s0:
        INC     BC
        LD      A,(IX+4)
        OR      A
        JR      Z,.s1
        CPL
        LD      L,A
        IN      A,(C)
        AND     L
        OR      (IX+5)
        OR      (IX+7)
        OUT     (C),A
.s1:
        LD      C,(IY+2)
        LD      A,(IY+3)
        ADD     A,H
        LD      B,A
        LD      A,(IX+8)
        OR      A
        JR      Z,.s2
        CPL
        LD      L,A
        IN      A,(C)
        AND     L
        OR      (IX+9)
        OR      (IX+11)
        OUT     (C),A
.s2:
        INC     BC
        LD      A,(IX+12)
        OR      A
        JR      Z,.s3
        CPL
        LD      L,A
        IN      A,(C)
        AND     L
        OR      (IX+13)
        OR      (IX+15)
        OUT     (C),A
.s3:
        LD      C,(IY+4)
        LD      A,(IY+5)
        ADD     A,H
        LD      B,A
        LD      A,(IX+16)
        OR      A
        JR      Z,.s4
        CPL
        LD      L,A
        IN      A,(C)
        AND     L
        OR      (IX+17)
        OR      (IX+19)
        OUT     (C),A
.s4:
        INC     BC
        LD      A,(IX+20)
        OR      A
        JR      Z,.s5
        CPL
        LD      L,A
        IN      A,(C)
        AND     L
        OR      (IX+21)
        OR      (IX+23)
        OUT     (C),A
.s5:
        LD      C,(IY+6)
        LD      A,(IY+7)
        ADD     A,H
        LD      B,A
        LD      A,(IX+24)
        OR      A
        JR      Z,.s6
        CPL
        LD      L,A
        IN      A,(C)
        AND     L
        OR      (IX+25)
        OR      (IX+27)
        OUT     (C),A
.s6:
        INC     BC
        LD      A,(IX+28)
        OR      A
        JR      Z,.s7
        CPL
        LD      L,A
        IN      A,(C)
        AND     L
        OR      (IX+29)
        OR      (IX+31)
        OUT     (C),A
.s7:
        LD      C,(IY+8)
        LD      A,(IY+9)
        ADD     A,H
        LD      B,A
        LD      A,(IX+32)
        OR      A
        JR      Z,.s8
        CPL
        LD      L,A
        IN      A,(C)
        AND     L
        OR      (IX+33)
        OR      (IX+35)
        OUT     (C),A
.s8:
        INC     BC
        LD      A,(IX+36)
        OR      A
        JR      Z,.s9
        CPL
        LD      L,A
        IN      A,(C)
        AND     L
        OR      (IX+37)
        OR      (IX+39)
        OUT     (C),A
.s9:
        LD      C,(IY+10)
        LD      A,(IY+11)
        ADD     A,H
        LD      B,A
        LD      A,(IX+40)
        OR      A
        JR      Z,.s10
        CPL
        LD      L,A
        IN      A,(C)
        AND     L
        OR      (IX+41)
        OR      (IX+43)
        OUT     (C),A
.s10:
        INC     BC
        LD      A,(IX+44)
        OR      A
        JR      Z,.s11
        CPL
        LD      L,A
        IN      A,(C)
        AND     L
        OR      (IX+45)
        OR      (IX+47)
        OUT     (C),A
.s11:
        LD      C,(IY+12)
        LD      A,(IY+13)
        ADD     A,H
        LD      B,A
        LD      A,(IX+48)
        OR      A
        JR      Z,.s12
        CPL
        LD      L,A
        IN      A,(C)
        AND     L
        OR      (IX+49)
        OR      (IX+51)
        OUT     (C),A
.s12:
        INC     BC
        LD      A,(IX+52)
        OR      A
        JR      Z,.s13
        CPL
        LD      L,A
        IN      A,(C)
        AND     L
        OR      (IX+53)
        OR      (IX+55)
        OUT     (C),A
.s13:
        LD      C,(IY+14)
        LD      A,(IY+15)
        ADD     A,H
        LD      B,A
        LD      A,(IX+56)
        OR      A
        JR      Z,.s14
        CPL
        LD      L,A
        IN      A,(C)
        AND     L
        OR      (IX+57)
        OR      (IX+59)
        OUT     (C),A
.s14:
        INC     BC
        LD      A,(IX+60)
        OR      A
        JR      Z,.s15
        CPL
        LD      L,A
        IN      A,(C)
        AND     L
        OR      (IX+61)
        OR      (IX+63)
        OUT     (C),A
.s15:
        RET

SPRN0:
        LD      C,(IY+0)
        LD      A,(IY+1)
        ADD     A,H
        LD      B,A
        LD      A,(IX+0)
        OR      A
        JR      Z,.s0
        CPL
        LD      L,A
        IN      A,(C)
        AND     L
        OR      (IX+1)
        OUT     (C),A
.s0:
        INC     BC
        LD      A,(IX+4)
        OR      A
        JR      Z,.s1
        CPL
        LD      L,A
        IN      A,(C)
        AND     L
        OR      (IX+5)
        OUT     (C),A
.s1:
        LD      C,(IY+2)
        LD      A,(IY+3)
        ADD     A,H
        LD      B,A
        LD      A,(IX+8)
        OR      A
        JR      Z,.s2
        CPL
        LD      L,A
        IN      A,(C)
        AND     L
        OR      (IX+9)
        OUT     (C),A
.s2:
        INC     BC
        LD      A,(IX+12)
        OR      A
        JR      Z,.s3
        CPL
        LD      L,A
        IN      A,(C)
        AND     L
        OR      (IX+13)
        OUT     (C),A
.s3:
        LD      C,(IY+4)
        LD      A,(IY+5)
        ADD     A,H
        LD      B,A
        LD      A,(IX+16)
        OR      A
        JR      Z,.s4
        CPL
        LD      L,A
        IN      A,(C)
        AND     L
        OR      (IX+17)
        OUT     (C),A
.s4:
        INC     BC
        LD      A,(IX+20)
        OR      A
        JR      Z,.s5
        CPL
        LD      L,A
        IN      A,(C)
        AND     L
        OR      (IX+21)
        OUT     (C),A
.s5:
        LD      C,(IY+6)
        LD      A,(IY+7)
        ADD     A,H
        LD      B,A
        LD      A,(IX+24)
        OR      A
        JR      Z,.s6
        CPL
        LD      L,A
        IN      A,(C)
        AND     L
        OR      (IX+25)
        OUT     (C),A
.s6:
        INC     BC
        LD      A,(IX+28)
        OR      A
        JR      Z,.s7
        CPL
        LD      L,A
        IN      A,(C)
        AND     L
        OR      (IX+29)
        OUT     (C),A
.s7:
        LD      C,(IY+8)
        LD      A,(IY+9)
        ADD     A,H
        LD      B,A
        LD      A,(IX+32)
        OR      A
        JR      Z,.s8
        CPL
        LD      L,A
        IN      A,(C)
        AND     L
        OR      (IX+33)
        OUT     (C),A
.s8:
        INC     BC
        LD      A,(IX+36)
        OR      A
        JR      Z,.s9
        CPL
        LD      L,A
        IN      A,(C)
        AND     L
        OR      (IX+37)
        OUT     (C),A
.s9:
        LD      C,(IY+10)
        LD      A,(IY+11)
        ADD     A,H
        LD      B,A
        LD      A,(IX+40)
        OR      A
        JR      Z,.s10
        CPL
        LD      L,A
        IN      A,(C)
        AND     L
        OR      (IX+41)
        OUT     (C),A
.s10:
        INC     BC
        LD      A,(IX+44)
        OR      A
        JR      Z,.s11
        CPL
        LD      L,A
        IN      A,(C)
        AND     L
        OR      (IX+45)
        OUT     (C),A
.s11:
        LD      C,(IY+12)
        LD      A,(IY+13)
        ADD     A,H
        LD      B,A
        LD      A,(IX+48)
        OR      A
        JR      Z,.s12
        CPL
        LD      L,A
        IN      A,(C)
        AND     L
        OR      (IX+49)
        OUT     (C),A
.s12:
        INC     BC
        LD      A,(IX+52)
        OR      A
        JR      Z,.s13
        CPL
        LD      L,A
        IN      A,(C)
        AND     L
        OR      (IX+53)
        OUT     (C),A
.s13:
        LD      C,(IY+14)
        LD      A,(IY+15)
        ADD     A,H
        LD      B,A
        LD      A,(IX+56)
        OR      A
        JR      Z,.s14
        CPL
        LD      L,A
        IN      A,(C)
        AND     L
        OR      (IX+57)
        OUT     (C),A
.s14:
        INC     BC
        LD      A,(IX+60)
        OR      A
        JR      Z,.s15
        CPL
        LD      L,A
        IN      A,(C)
        AND     L
        OR      (IX+61)
        OUT     (C),A
.s15:
        RET

SPRB1:
        LD      C,(IY+0)
        LD      A,(IY+1)
        ADD     A,H
        LD      B,A
        LD      A,(IX+0)
        OR      A
        JR      Z,.s0
        CPL
        LD      L,A
        IN      A,(C)
        AND     L
        OR      (IX+2)
        OR      (IX+3)
        OUT     (C),A
.s0:
        INC     BC
        LD      A,(IX+4)
        OR      A
        JR      Z,.s1
        CPL
        LD      L,A
        IN      A,(C)
        AND     L
        OR      (IX+6)
        OR      (IX+7)
        OUT     (C),A
.s1:
        LD      C,(IY+2)
        LD      A,(IY+3)
        ADD     A,H
        LD      B,A
        LD      A,(IX+8)
        OR      A
        JR      Z,.s2
        CPL
        LD      L,A
        IN      A,(C)
        AND     L
        OR      (IX+10)
        OR      (IX+11)
        OUT     (C),A
.s2:
        INC     BC
        LD      A,(IX+12)
        OR      A
        JR      Z,.s3
        CPL
        LD      L,A
        IN      A,(C)
        AND     L
        OR      (IX+14)
        OR      (IX+15)
        OUT     (C),A
.s3:
        LD      C,(IY+4)
        LD      A,(IY+5)
        ADD     A,H
        LD      B,A
        LD      A,(IX+16)
        OR      A
        JR      Z,.s4
        CPL
        LD      L,A
        IN      A,(C)
        AND     L
        OR      (IX+18)
        OR      (IX+19)
        OUT     (C),A
.s4:
        INC     BC
        LD      A,(IX+20)
        OR      A
        JR      Z,.s5
        CPL
        LD      L,A
        IN      A,(C)
        AND     L
        OR      (IX+22)
        OR      (IX+23)
        OUT     (C),A
.s5:
        LD      C,(IY+6)
        LD      A,(IY+7)
        ADD     A,H
        LD      B,A
        LD      A,(IX+24)
        OR      A
        JR      Z,.s6
        CPL
        LD      L,A
        IN      A,(C)
        AND     L
        OR      (IX+26)
        OR      (IX+27)
        OUT     (C),A
.s6:
        INC     BC
        LD      A,(IX+28)
        OR      A
        JR      Z,.s7
        CPL
        LD      L,A
        IN      A,(C)
        AND     L
        OR      (IX+30)
        OR      (IX+31)
        OUT     (C),A
.s7:
        LD      C,(IY+8)
        LD      A,(IY+9)
        ADD     A,H
        LD      B,A
        LD      A,(IX+32)
        OR      A
        JR      Z,.s8
        CPL
        LD      L,A
        IN      A,(C)
        AND     L
        OR      (IX+34)
        OR      (IX+35)
        OUT     (C),A
.s8:
        INC     BC
        LD      A,(IX+36)
        OR      A
        JR      Z,.s9
        CPL
        LD      L,A
        IN      A,(C)
        AND     L
        OR      (IX+38)
        OR      (IX+39)
        OUT     (C),A
.s9:
        LD      C,(IY+10)
        LD      A,(IY+11)
        ADD     A,H
        LD      B,A
        LD      A,(IX+40)
        OR      A
        JR      Z,.s10
        CPL
        LD      L,A
        IN      A,(C)
        AND     L
        OR      (IX+42)
        OR      (IX+43)
        OUT     (C),A
.s10:
        INC     BC
        LD      A,(IX+44)
        OR      A
        JR      Z,.s11
        CPL
        LD      L,A
        IN      A,(C)
        AND     L
        OR      (IX+46)
        OR      (IX+47)
        OUT     (C),A
.s11:
        LD      C,(IY+12)
        LD      A,(IY+13)
        ADD     A,H
        LD      B,A
        LD      A,(IX+48)
        OR      A
        JR      Z,.s12
        CPL
        LD      L,A
        IN      A,(C)
        AND     L
        OR      (IX+50)
        OR      (IX+51)
        OUT     (C),A
.s12:
        INC     BC
        LD      A,(IX+52)
        OR      A
        JR      Z,.s13
        CPL
        LD      L,A
        IN      A,(C)
        AND     L
        OR      (IX+54)
        OR      (IX+55)
        OUT     (C),A
.s13:
        LD      C,(IY+14)
        LD      A,(IY+15)
        ADD     A,H
        LD      B,A
        LD      A,(IX+56)
        OR      A
        JR      Z,.s14
        CPL
        LD      L,A
        IN      A,(C)
        AND     L
        OR      (IX+58)
        OR      (IX+59)
        OUT     (C),A
.s14:
        INC     BC
        LD      A,(IX+60)
        OR      A
        JR      Z,.s15
        CPL
        LD      L,A
        IN      A,(C)
        AND     L
        OR      (IX+62)
        OR      (IX+63)
        OUT     (C),A
.s15:
        RET

SPRN1:
        LD      C,(IY+0)
        LD      A,(IY+1)
        ADD     A,H
        LD      B,A
        LD      A,(IX+0)
        OR      A
        JR      Z,.s0
        CPL
        LD      L,A
        IN      A,(C)
        AND     L
        OR      (IX+2)
        OUT     (C),A
.s0:
        INC     BC
        LD      A,(IX+4)
        OR      A
        JR      Z,.s1
        CPL
        LD      L,A
        IN      A,(C)
        AND     L
        OR      (IX+6)
        OUT     (C),A
.s1:
        LD      C,(IY+2)
        LD      A,(IY+3)
        ADD     A,H
        LD      B,A
        LD      A,(IX+8)
        OR      A
        JR      Z,.s2
        CPL
        LD      L,A
        IN      A,(C)
        AND     L
        OR      (IX+10)
        OUT     (C),A
.s2:
        INC     BC
        LD      A,(IX+12)
        OR      A
        JR      Z,.s3
        CPL
        LD      L,A
        IN      A,(C)
        AND     L
        OR      (IX+14)
        OUT     (C),A
.s3:
        LD      C,(IY+4)
        LD      A,(IY+5)
        ADD     A,H
        LD      B,A
        LD      A,(IX+16)
        OR      A
        JR      Z,.s4
        CPL
        LD      L,A
        IN      A,(C)
        AND     L
        OR      (IX+18)
        OUT     (C),A
.s4:
        INC     BC
        LD      A,(IX+20)
        OR      A
        JR      Z,.s5
        CPL
        LD      L,A
        IN      A,(C)
        AND     L
        OR      (IX+22)
        OUT     (C),A
.s5:
        LD      C,(IY+6)
        LD      A,(IY+7)
        ADD     A,H
        LD      B,A
        LD      A,(IX+24)
        OR      A
        JR      Z,.s6
        CPL
        LD      L,A
        IN      A,(C)
        AND     L
        OR      (IX+26)
        OUT     (C),A
.s6:
        INC     BC
        LD      A,(IX+28)
        OR      A
        JR      Z,.s7
        CPL
        LD      L,A
        IN      A,(C)
        AND     L
        OR      (IX+30)
        OUT     (C),A
.s7:
        LD      C,(IY+8)
        LD      A,(IY+9)
        ADD     A,H
        LD      B,A
        LD      A,(IX+32)
        OR      A
        JR      Z,.s8
        CPL
        LD      L,A
        IN      A,(C)
        AND     L
        OR      (IX+34)
        OUT     (C),A
.s8:
        INC     BC
        LD      A,(IX+36)
        OR      A
        JR      Z,.s9
        CPL
        LD      L,A
        IN      A,(C)
        AND     L
        OR      (IX+38)
        OUT     (C),A
.s9:
        LD      C,(IY+10)
        LD      A,(IY+11)
        ADD     A,H
        LD      B,A
        LD      A,(IX+40)
        OR      A
        JR      Z,.s10
        CPL
        LD      L,A
        IN      A,(C)
        AND     L
        OR      (IX+42)
        OUT     (C),A
.s10:
        INC     BC
        LD      A,(IX+44)
        OR      A
        JR      Z,.s11
        CPL
        LD      L,A
        IN      A,(C)
        AND     L
        OR      (IX+46)
        OUT     (C),A
.s11:
        LD      C,(IY+12)
        LD      A,(IY+13)
        ADD     A,H
        LD      B,A
        LD      A,(IX+48)
        OR      A
        JR      Z,.s12
        CPL
        LD      L,A
        IN      A,(C)
        AND     L
        OR      (IX+50)
        OUT     (C),A
.s12:
        INC     BC
        LD      A,(IX+52)
        OR      A
        JR      Z,.s13
        CPL
        LD      L,A
        IN      A,(C)
        AND     L
        OR      (IX+54)
        OUT     (C),A
.s13:
        LD      C,(IY+14)
        LD      A,(IY+15)
        ADD     A,H
        LD      B,A
        LD      A,(IX+56)
        OR      A
        JR      Z,.s14
        CPL
        LD      L,A
        IN      A,(C)
        AND     L
        OR      (IX+58)
        OUT     (C),A
.s14:
        INC     BC
        LD      A,(IX+60)
        OR      A
        JR      Z,.s15
        CPL
        LD      L,A
        IN      A,(C)
        AND     L
        OR      (IX+62)
        OUT     (C),A
.s15:
        RET

; 不透明な絵の 1 プレーンぶん (車 = 4 バイト幅、道路のマス = 2 バイト幅)
OPQPL2:
        LD      B,D
        LD      C,E
        LD      A,(HL)
        OUT     (C),A
        INC     HL
        INC     BC
        LD      A,(HL)
        OUT     (C),A
        INC     HL
        LD      A,D
        ADD     A,8
        LD      D,A
        LD      B,D
        LD      C,E
        LD      A,(HL)
        OUT     (C),A
        INC     HL
        INC     BC
        LD      A,(HL)
        OUT     (C),A
        INC     HL
        LD      A,D
        ADD     A,8
        LD      D,A
        LD      B,D
        LD      C,E
        LD      A,(HL)
        OUT     (C),A
        INC     HL
        INC     BC
        LD      A,(HL)
        OUT     (C),A
        INC     HL
        LD      A,D
        ADD     A,8
        LD      D,A
        LD      B,D
        LD      C,E
        LD      A,(HL)
        OUT     (C),A
        INC     HL
        INC     BC
        LD      A,(HL)
        OUT     (C),A
        INC     HL
        LD      A,D
        ADD     A,8
        LD      D,A
        LD      B,D
        LD      C,E
        LD      A,(HL)
        OUT     (C),A
        INC     HL
        INC     BC
        LD      A,(HL)
        OUT     (C),A
        INC     HL
        LD      A,D
        ADD     A,8
        LD      D,A
        LD      B,D
        LD      C,E
        LD      A,(HL)
        OUT     (C),A
        INC     HL
        INC     BC
        LD      A,(HL)
        OUT     (C),A
        INC     HL
        LD      A,D
        ADD     A,8
        LD      D,A
        LD      B,D
        LD      C,E
        LD      A,(HL)
        OUT     (C),A
        INC     HL
        INC     BC
        LD      A,(HL)
        OUT     (C),A
        INC     HL
        LD      A,D
        ADD     A,8
        LD      D,A
        LD      B,D
        LD      C,E
        LD      A,(HL)
        OUT     (C),A
        INC     HL
        INC     BC
        LD      A,(HL)
        OUT     (C),A
        INC     HL
        RET

OPQPL4:
        LD      B,D
        LD      C,E
        LD      A,(HL)
        OUT     (C),A
        INC     HL
        INC     BC
        LD      A,(HL)
        OUT     (C),A
        INC     HL
        INC     BC
        LD      A,(HL)
        OUT     (C),A
        INC     HL
        INC     BC
        LD      A,(HL)
        OUT     (C),A
        INC     HL
        LD      A,D
        ADD     A,8
        LD      D,A
        LD      B,D
        LD      C,E
        LD      A,(HL)
        OUT     (C),A
        INC     HL
        INC     BC
        LD      A,(HL)
        OUT     (C),A
        INC     HL
        INC     BC
        LD      A,(HL)
        OUT     (C),A
        INC     HL
        INC     BC
        LD      A,(HL)
        OUT     (C),A
        INC     HL
        LD      A,D
        ADD     A,8
        LD      D,A
        LD      B,D
        LD      C,E
        LD      A,(HL)
        OUT     (C),A
        INC     HL
        INC     BC
        LD      A,(HL)
        OUT     (C),A
        INC     HL
        INC     BC
        LD      A,(HL)
        OUT     (C),A
        INC     HL
        INC     BC
        LD      A,(HL)
        OUT     (C),A
        INC     HL
        LD      A,D
        ADD     A,8
        LD      D,A
        LD      B,D
        LD      C,E
        LD      A,(HL)
        OUT     (C),A
        INC     HL
        INC     BC
        LD      A,(HL)
        OUT     (C),A
        INC     HL
        INC     BC
        LD      A,(HL)
        OUT     (C),A
        INC     HL
        INC     BC
        LD      A,(HL)
        OUT     (C),A
        INC     HL
        LD      A,D
        ADD     A,8
        LD      D,A
        LD      B,D
        LD      C,E
        LD      A,(HL)
        OUT     (C),A
        INC     HL
        INC     BC
        LD      A,(HL)
        OUT     (C),A
        INC     HL
        INC     BC
        LD      A,(HL)
        OUT     (C),A
        INC     HL
        INC     BC
        LD      A,(HL)
        OUT     (C),A
        INC     HL
        LD      A,D
        ADD     A,8
        LD      D,A
        LD      B,D
        LD      C,E
        LD      A,(HL)
        OUT     (C),A
        INC     HL
        INC     BC
        LD      A,(HL)
        OUT     (C),A
        INC     HL
        INC     BC
        LD      A,(HL)
        OUT     (C),A
        INC     HL
        INC     BC
        LD      A,(HL)
        OUT     (C),A
        INC     HL
        LD      A,D
        ADD     A,8
        LD      D,A
        LD      B,D
        LD      C,E
        LD      A,(HL)
        OUT     (C),A
        INC     HL
        INC     BC
        LD      A,(HL)
        OUT     (C),A
        INC     HL
        INC     BC
        LD      A,(HL)
        OUT     (C),A
        INC     HL
        INC     BC
        LD      A,(HL)
        OUT     (C),A
        INC     HL
        LD      A,D
        ADD     A,8
        LD      D,A
        LD      B,D
        LD      C,E
        LD      A,(HL)
        OUT     (C),A
        INC     HL
        INC     BC
        LD      A,(HL)
        OUT     (C),A
        INC     HL
        INC     BC
        LD      A,(HL)
        OUT     (C),A
        INC     HL
        INC     BC
        LD      A,(HL)
        OUT     (C),A
        INC     HL
        RET

