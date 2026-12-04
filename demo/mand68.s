| SPDX-License-Identifier: MIT
| mand68.s (v1.0, 2026-12-05) - a bare MC68008 program, no CP/M-68K - the 68008 half of the Mandelbrot race (demo): the upper 120 rows of the picture of the
| HDMI screen, from the middle up.  It is demo/mand88.asm for the MC68008: the same picture, the same work, the same handshake.  The other half is drawn
| by the 6809 (mand09, os9/demo): the lower 120 rows, from the middle down.  Before this program starts, "mand09 s" has mapped the blocks $50-$54 of the
| memory of the sub CPU (the address $A0000) to the first five blocks of the frame buffer (the 68008 writes the picture itself).  The program waits until
| the 6809 writes 253 (go) into the pixel 0; the pixel 319 of the row 0 (the last thing that is drawn) shows the 6809 that it has finished (it was 255
| before).
|   subsel 68008 ; mand09 s ; xrun mand68.bin ; mand09 r        (the file race68 of /d0)
| Fixed point with 8 fraction bits like mand88: z = a + b i, c = ca + cb i, ca = -2.25 + 3/256 per column (-576 + 3 per column), cb = -(3 k + 1)/256
| for the row k from the middle (the row 119 - k).  The product of two numbers is the 32 bit product shifted right by 8 (the low 16 bits, as the 8088).
| Assemble: tools/asm68k.sh demo/mand68.s mand68.bin 0x100       (xrun puts the vectors SSP = $F0000, PC = $100 at the address 0)
        .text
        .equ    FB,0xA0000
        .equ    MAXIT,24
start:  lea     FB,%a0
wgo:    cmpi.b  #253,(%a0)              | go
        bne.s   wgo
        moveq   #0,%d7                  | k
rowlp:  move.w  %d7,%d4
        add.w   %d4,%d4
        add.w   %d7,%d4
        addq.w  #1,%d4
        neg.w   %d4                     | cb = -(3 k + 1)
        move.w  #119,%d0
        sub.w   %d7,%d0                 | the row y = 119 - k
        mulu.w  #320,%d0
        lea     FB,%a1
        adda.l  %d0,%a1                 | the first pixel of the row
        move.w  #-576,%d6               | ca
        move.w  #319,%d5                | the columns (dbra)
pixlp:  move.w  %d6,%d1                 | a = ca
        move.w  %d4,%d2                 | b = cb
        moveq   #0,%d3                  | the number of the iteration
iter:   move.w  %d1,%d0                 | a2 = a * a
        muls.w  %d0,%d0
        asr.l   #8,%d0
        movea.w %d0,%a2
        move.w  %d2,%d0                 | b2 = b * b
        muls.w  %d0,%d0
        asr.l   #8,%d0
        movea.w %d0,%a3
        move.w  %a2,%d0
        add.w   %a3,%d0
        cmpi.w  #1025,%d0               | a2 + b2 >= 4.0039
        bge.s   esc
        move.w  %d1,%d0                 | b = 2 a b + cb
        muls.w  %d2,%d0
        asr.l   #8,%d0
        add.w   %d0,%d0
        add.w   %d4,%d0
        move.w  %d0,%d2
        move.w  %a2,%d1                 | a = a2 - b2 + ca
        sub.w   %a3,%d1
        add.w   %d6,%d1
        addq.b  #1,%d3
        cmpi.b  #MAXIT,%d3
        blo.s   iter
        moveq   #0,%d0                  | inside: colour 0
        bra.s   put
esc:    move.b  %d3,%d0
        addq.b  #1,%d0
put:    move.b  %d0,(%a1)+
        addq.w  #3,%d6
        dbra    %d5,pixlp
        addq.w  #1,%d7
        cmpi.w  #120,%d7
        blo.w   rowlp
halt:   stop    #0x2700
        bra.s   halt
