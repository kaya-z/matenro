| SPDX-License-Identifier: MIT
| hello68.s - the first CP/M-68K program: print a line with BDOS 9, end with BDOS 0.   make: tools/mkcpm68.sh
        .text
start:  move.l  #msg,%d1
        moveq   #9,%d0
        trap    #2
        moveq   #2,%d0                  | BDOS 2: one character
        moveq   #'!',%d1
        trap    #2
        moveq   #13,%d1
        trap    #2
        moveq   #0,%d0
        trap    #2
msg:    .ascii  "Hello, CP/M-68K!\r\n$"
        .align  2
