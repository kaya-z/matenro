| SPDX-License-Identifier: MIT
| version 1.2 (2026-12-04)
| m68kshim.s - guest side of the CP/M-68K service of Matenro (MC68008): the vectors and the BDOS entry TRAP #2 (GNU as; tools/asm68k.sh at address 0)
|
| TRAP #2 is the CP/M-68K BDOS entry (D0.W = function, D1.L = parameter, D0.L = result).  The handler copies the function and the parameter into the
| request block RQ, rings the 6809 (OS-9 command cpm68) and waits for the reply:
|   RQ+0 function  +2 parameter (long)  |  +8 result (long)  +12 done flag (written last by the 6809)
| The 6809 loads this image at address 0, the program at its text start, and fills the launch block LB: +0 entry, +4 stack pointer, +8 base page address.
| A program that ends with RTS (or BDOS function 0) arrives at exitstub.  Any exception ends in `fatal` (function $FE).
        .equ    RQ,0x600
        .equ    LB,0x620
        .text
        .long   0x000F0000              | 0: initial SSP (not used: start sets its own)
        .long   start                   | 1: initial PC
        .rept   32                      | 2..33
        .long   fatal
        .endr
        .long   trap2                   | 34: TRAP #2
        .rept   221                     | 35..255
        .long   fatal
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
fatal:  move.b  #0xFE,%d0
        trap    #2
        bra.s   fatal
trap2:  move.b  %d0,RQ
        move.l  %d1,RQ+2
        clr.b   RQ+12
        move.b  #0,0xFFFF2              | ring the 6809
wait:   tst.b   RQ+12
        beq.s   wait
        move.l  RQ+8,%d0
        rte
