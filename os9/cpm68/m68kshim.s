| SPDX-License-Identifier: MIT
| version 2.1 (2026-12-05)
| m68kshim.s - guest side of the CP/M-68K service of Matenro (MC68008): the vectors and the BDOS entry TRAP #2 (GNU as; tools/asm68k.sh, two parts: --defsym PART1=1 at address 0, the rest at CODE = $F0000)
|
| TRAP #2 is the CP/M-68K BDOS entry (D0.W = function, D1.L = parameter, D0.L = result).  The handler copies the function and the parameter into the
| request block RQ, rings the 6809 (OS-9 command cpm) and waits for the reply:
|   RQ+0 function  +1 (an exception: the vector number)  +2 parameter (long)  |  +8 result (long)  +12 done flag (written last by the 6809)
| The 6809 loads this image at address 0, the program at its text start, and fills the launch block LB: +0 entry, +4 stack pointer, +8 base page address.
| TRAP #3 is the BIOS entry of CP/M-68K (D0.W = function, D1.L and D2.L = parameters, D0.L = result): the handler makes the parameter block of
| BDOS 50 (function word, P1, P2) at BPB and asks the 6809 the same way (function 50).
| A program that ends with RTS (or BDOS function 0) arrives at exitstub.
| An exception (vectors 2-63 except TRAP #2) goes to a small stub that tells the vector number, and `exccommon` asks the 6809 to print
| "Exception nn at user address aaaaaaaa. Aborted." (function $FE) as the BDOS of CP/M-68K does, and to end the program.  A program changes
| a vector with BDOS 61 (the 6809 writes the vector table).
|
| Memory map of the guest (the standard of CP/M-68K): the vectors $000-$3FF, the base page at $400, the TPA from $500 (the program), the stack top
| at $F0000; above it, the code of this file (at CODE: start, TRAP #2, the exception stubs), the request block RQ and the launch block LB.
| --defsym PART1=1 gives the vector table (1 KB, at 0): the 6809 writes it first, then the code at CODE.  The entries of the code have fixed offsets (.org), so
| that the vector table knows them: start +0, trap2 +0x40, exccommon +0x80, trap3 +0xC0, the stubs +0x140, stubx +0x330.
        .equ    CODE,0xF0000
        .equ    RQ,CODE+0x800
        .equ    LB,CODE+0x820
        .equ    BPB,CODE+0x840
        .equ    STUBS,CODE+0x140
        .text
        .ifdef  PART1
        .long   0x000F0000              | 0: initial SSP (not used: start sets its own)
        .long   CODE                    | 1: initial PC (start)
        .set    vn,2
        .rept   32                      | 2..33
        .long   STUBS+8*(vn-2)
        .set    vn,vn+1
        .endr
        .long   CODE+0x40               | 34: TRAP #2
        .long   CODE+0xC0               | 35: TRAP #3 (the BIOS)
        .set    vn,36
        .rept   28                      | 36..63
        .long   STUBS+8*(vn-2)
        .set    vn,vn+1
        .endr
        .rept   192                     | 64..255
        .long   CODE+0x330              | stubx
        .endr
        .else
start:  move.l  LB+4,%sp
        move.l  LB+8,-(%sp)             | the argument of the program: the base page
        pea     exitstub                | return address
        move.l  LB,%a0
        jmp     (%a0)
exitstub:
        moveq   #0,%d0
        trap    #2
        bra.s   exitstub
        .org    0x40
trap2:  move.b  %d0,RQ
        move.l  %d1,RQ+2
        clr.b   RQ+12
        move.b  #0,0xFFFF2              | ring the 6809
wait:   tst.b   RQ+12
        beq.s   wait
        move.l  RQ+8,%d0
        rte
        .org    0x80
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
        .org    0xC0
trap3:  move.w  %d0,BPB                 | the block of BDOS 50: function word, P1 long, P2 long
        move.l  %d1,BPB+2
        move.l  %d2,BPB+6
        move.b  #50,RQ
        move.l  #BPB,RQ+2
        clr.b   RQ+12
        move.b  #0,0xFFFF2              | ring the 6809
wait3:  tst.b   RQ+12
        beq.s   wait3
        move.l  RQ+8,%d0
        rte
        .org    0x140
        .set    vn,2
        .rept   62                      | the stubs of the vectors 2..63 (8 bytes each)
        moveq   #vn,%d1
        jmp     exccommon
        .balign 8
        .set    vn,vn+1
        .endr
        .org    0x330
stubx:  moveq   #-1,%d1                 | any other vector
        jmp     exccommon
        .endif
