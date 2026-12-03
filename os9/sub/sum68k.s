| SPDX-License-Identifier: MIT
| sum68k.s - MC68008 demo program of the Matenro machine (GNU as, m68k-linux-gnu-binutils)
| The protocol of sum8088.asm, by polling: ring the 6809 ("ready"), wait for its doorbell (port 1 bit 0), take n from mailbox byte 0
| (port 4), add 1+2+..+n, put the 16 bit result into S2M[0..1] (ports 8, 9), acknowledge (port 3) and ring (port 2), wait again.
| The ports of the XLINK are the bytes at $FFFF0-$FFFFF.  Load address $0100 (xrun puts the vectors at 0):  xrun sum68k.bin 10
| Build: tools/asm68k.sh sum68k.s sum68k.bin
        .text
start:  move.b  #0,0xFFFF3
        move.b  #0,0xFFFF2          | ready
wait:   move.b  0xFFFF1,%d0
        btst    #0,%d0
        beq.s   wait
        move.b  0xFFFF4,%d0         | n
        andi.l  #0xFF,%d0
        moveq   #0,%d1
        tst.l   %d0
        beq.s   out
sum:    add.l   %d0,%d1
        subq.l  #1,%d0
        bne.s   sum
out:    move.b  %d1,0xFFFF8
        lsr.l   #8,%d1
        move.b  %d1,0xFFFF9
        move.b  #0,0xFFFF3          | ack
        move.b  #0,0xFFFF2          | ring
        bra.s   wait
