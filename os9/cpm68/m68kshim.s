| SPDX-License-Identifier: MIT
| version 1.3 (2026-12-04)
| m68kshim.s - guest side of the CP/M-68K service of Matenro (MC68008): the vectors and the BDOS entry TRAP #2 (GNU as; tools/asm68k.sh at address 0)
|
| TRAP #2 is the CP/M-68K BDOS entry (D0.W = function, D1.L = parameter, D0.L = result).  The handler copies the function and the parameter into the
| request block RQ, rings the 6809 (OS-9 command cpm) and waits for the reply:
|   RQ+0 function  +1 (an exception: the vector number)  +2 parameter (long)  |  +8 result (long)  +12 done flag (written last by the 6809)
| The 6809 loads this image at address 0, the program at its text start, and fills the launch block LB: +0 entry, +4 stack pointer, +8 base page address.
| A program that ends with RTS (or BDOS function 0) arrives at exitstub.
| An exception (vectors 2-63 except TRAP #2) goes to a small stub that tells the vector number, and `exccommon` asks the 6809 to print
| "Exception nn at user address aaaaaaaa. Aborted." (function $FE) as the BDOS of CP/M-68K does, and to end the program.  A program changes
| a vector with BDOS 61 (the 6809 writes the vector table).
        .equ    RQ,0x800
        .equ    LB,0x820
        .equ    STUBS,0x480
        .text
        .long   0x000F0000              | 0: initial SSP (not used: start sets its own)
        .long   start                   | 1: initial PC
        .set    vn,2
        .rept   32                      | 2..33
        .long   STUBS+8*(vn-2)
        .set    vn,vn+1
        .endr
        .long   trap2                   | 34: TRAP #2
        .set    vn,35
        .rept   29                      | 35..63
        .long   STUBS+8*(vn-2)
        .set    vn,vn+1
        .endr
        .rept   192                     | 64..255
        .long   stubx
        .endr
        .org    0x400
start:  move.l  LB+4,%sp
        move.l  LB+8,-(%sp)             | the argument of the program: the base page
        pea     exitstub                | return address
        move.l  LB,%a0
        jmp     (%a0)
exitstub:
        moveq   #0,%d0
        trap    #2
        bra.s   exitstub
trap2:  move.b  %d0,RQ
        move.l  %d1,RQ+2
        clr.b   RQ+12
        move.b  #0,0xFFFF2              | ring the 6809
wait:   tst.b   RQ+12
        beq.s   wait
        move.l  RQ+8,%d0
        rte
| the exceptions: d1 = the vector number; the frame is SR.w PC.l (bus and address error: 8 bytes more in front of it)
exccommon:
        move.b  %d1,RQ+1
        cmp.b   #3,%d1
        bhi.s   exc1
        move.l  10(%sp),%d1
        bra.s   exc2
exc1:   move.l  2(%sp),%d1
exc2:   move.b  #0xFE,%d0
        trap    #2
        bra.s   exc2
        .org    STUBS
        .set    vn,2
        .rept   62                      | the stubs of the vectors 2..63 (8 bytes each)
        moveq   #vn,%d1
        jmp     exccommon
        .balign 8
        .set    vn,vn+1
        .endr
stubx:  moveq   #-1,%d1                 | any other vector
        jmp     exccommon
