| SPDX-License-Identifier: MIT
| bench68.s version 1.0 (2026-12-04) - speed of the MC68008 of the Matenro machine (GNU as; assemble with --defsym VARIANT=1..4)
| The protocol of sum68k: ring the 6809 ("ready"), wait for its doorbell, n = mailbox byte 0; then n * 10000 times a loop of two instructions,
| and the reply (S2M[0] = 'B', S2M[1] = VARIANT); wait again.   etime xrun bench68_1.bin n    ->  the time of n * 10000 loops
|   VARIANT 1  subq.l #1,d3 ; bne        two register instructions (the loop of the compiler's own code)
|   VARIANT 2  add.l (a0)+,d1 ; dbra     a long read of RAM
|   VARIANT 3  move.l d1,(a0)+ ; dbra    a long write of RAM
|   VARIANT 4  nop ; dbra                the cost of the fetch alone
        .text
start:  move.b  #0,0xFFFF3
        move.b  #0,0xFFFF2              | ready
wait:   move.b  0xFFFF1,%d0
        btst    #0,%d0
        beq.s   wait
        move.b  0xFFFF4,%d0             | n
        andi.l  #0xFF,%d0
        beq.s   done
outer:  lea     0x20000,%a0
        move.w  #9999,%d2
        move.l  #10000,%d3
loop:
        .if VARIANT == 1
        subq.l  #1,%d3
        bne.s   loop
        .endif
        .if VARIANT == 2
        add.l   (%a0)+,%d1
        dbra    %d2,loop
        .endif
        .if VARIANT == 3
        move.l  %d1,(%a0)+
        dbra    %d2,loop
        .endif
        .if VARIANT == 4
        nop
        dbra    %d2,loop
        .endif
        subq.l  #1,%d0
        bne.s   outer
done:   move.b  #0x42,0xFFFF8
        move.b  #VARIANT,0xFFFF9
        move.b  #0,0xFFFF3              | ack
        move.b  #0,0xFFFF2              | ring
        bra.s   wait
