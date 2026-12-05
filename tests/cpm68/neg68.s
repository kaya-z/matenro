| SPDX-License-Identifier: MIT
| neg68.s version 1.0 (2026-12-05) - a relocatable program linked above its load address (tools/mk68kr.py ... hi: the text start in the header is $10000, it is
| loaded at $500: the bias of the loader is negative).  The address of its own text, as a long, must be below 1 MB (the 4th byte of the relocated long must not
| get the carry: the DRI STAT.REL, linked at $1000, saw its pointers at $01xxxxxx and said TOO MANY FILES).  Prints "neg ok" or "FAIL neg".
        .text
start:  move.l  #msg,%d1
        cmp.l   #0x100000,%d1
        bhi     bad
        moveq   #9,%d0
        trap    #2
        moveq   #0,%d0
        trap    #2
bad:    move.l  #fail,%d1
        moveq   #9,%d0
        trap    #2
        moveq   #0,%d0
        trap    #2
msg:    .ascii  "neg ok\r\n$"
fail:   .ascii  "FAIL neg\r\n$"
