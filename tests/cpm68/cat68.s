| SPDX-License-Identifier: MIT
| cat68.s - a CP/M-68K program with files: type the file named on the command line (FCB 1 of the base page): open (15), set DMA (26),
| read sequential (20), console out (2), close (16).  Ends at the first ^Z or at the end of the file.   make: tools/mkcpm68.sh
        .text
start:  move.l  4(%sp),%a0              | the base page
        lea     0x5C(%a0),%a1           | FCB 1
        move.l  %a1,%d1
        moveq   #15,%d0                 | open
        trap    #2
        cmp.w   #255,%d0
        beq     err
        move.l  #buf,%d1
        moveq   #26,%d0                 | set DMA
        trap    #2
loop:   move.l  %a1,%d1
        moveq   #20,%d0                 | read sequential
        trap    #2
        tst.b   %d0
        bne     done
        lea     buf,%a2
        moveq   #127,%d2
pl:     moveq   #0,%d1
        move.b  (%a2)+,%d1
        cmp.b   #0x1A,%d1
        beq     done
        moveq   #2,%d0
        trap    #2
        dbra    %d2,pl
        bra     loop
done:   move.l  %a1,%d1
        moveq   #16,%d0                 | close
        trap    #2
        moveq   #0,%d0
        trap    #2
err:    move.l  #msg,%d1
        moveq   #9,%d0
        trap    #2
        moveq   #0,%d0
        trap    #2
msg:    .ascii  "cat68: cannot open the file\r\n$"
        .align  2
buf:    .space  128
