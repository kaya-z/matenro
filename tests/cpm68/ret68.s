| SPDX-License-Identifier: MIT
| ret68.s version 1.0 (2026-12-04) - a program that prints a line and ends with RTS (the way a CP/M-68K command may end): the child of misc68.s (BDOS 59)
        .text
start:  move.l  #msg,%d1
        moveq   #9,%d0
        trap    #2
        rts
msg:    .ascii  "the child (RTS)\r\n$"
        .align  2
