| SPDX-License-Identifier: MIT
| misc68.s version 1.2 (2026-12-05) - the BDOS functions 63, 61, 62, 50, 59, 31, 27, 46 and 47 of CP/M-68K (tools/mkcpm68.sh; run: cpm misc68r.68k)
| It prints one line for each test that passed, and a "FAIL ..." line (and ends) for the one that did not.  Expected output:
|   63 ok / 61 ok (the handler: zero divide) / 62 ok / 50 ok: B / 59 ok (the child: ret68r.68k) / then the chain: Hello, CP/M-68K!
        .macro  PR msg
        move.l  #\msg,%d1
        moveq   #9,%d0
        trap    #2
        .endm
        .text
start:  | 63: the TPA limits
        lea     tpab,%a0
        clr.w   (%a0)
        move.l  %a0,%d1
        moveq   #63,%d0
        trap    #2
        cmpi.l  #0x400,2(%a0)
        bne     fail63
        cmpi.l  #0xEF000,6(%a0)
        bne     fail63
        PR      ok63
        | 61: set the vector of the zero divide; the old one is the stub of the vector 5
        lea     epb,%a0
        move.l  %a0,%d1
        moveq   #61,%d0
        trap    #2
        tst.w   %d0
        bne     fail61
        cmpi.l  #0xF0158,6(%a0)
        bne     fail61
        moveq   #0,%d1
        divu    %d1,%d0                 | the handler runs, RTR comes back here
        PR      ok61
        | 61: a vector that is not allowed (TRAP #2 = 34) gives FFH
        lea     epbbad,%a0
        move.l  %a0,%d1
        moveq   #61,%d0
        trap    #2
        cmp.w   #0xFF,%d0
        bne     fail61
        | 62: the supervisor state
        moveq   #62,%d0
        trap    #2
        tst.w   %d0
        bne     fail62
        PR      ok62
        | 50: the BIOS conout
        lea     bpb,%a0
        move.l  %a0,%d1
        moveq   #50,%d0
        trap    #2
        PR      ok50
        | 59: load ret68r.68k (relocatable) into $20000-$30000 and call it
        lea     fcb,%a1
        move.l  %a1,%d1
        moveq   #15,%d0
        trap    #2
        cmp.w   #255,%d0
        beq     fail59
        lea     lpb,%a2
        move.l  %a2,%d1
        moveq   #59,%d0
        trap    #2
        tst.w   %d0
        bne     fail59
        move.l  %sp,savesp
        move.l  0x10(%a2),%a0           | the stack pointer of the child
        move.l  0xC(%a2),%a1            | its base page
        move.l  %a1,-(%a0)
        move.l  #back,-(%a0)
        move.l  8(%a1),%a1              | its text
        move.l  %a0,%sp
        jmp     (%a1)
back:   move.l  savesp,%sp
        PR      ok59
        | 31: the disk parameter block, copied to the buffer of D1.L (as the DRI STAT wants it) and at the address in D0.L (DSM at +6 = 2047, DRM at +8 = 511)
        clr.l   dmab
        clr.l   dmab+6
        move.l  #dmab,%d1
        moveq   #31,%d0
        trap    #2
        move.l  %d0,%a0
        cmpi.w  #2047,6(%a0)
        bne     fail31
        cmpi.w  #511,8(%a0)
        bne     fail31
        cmpi.w  #2047,dmab+6
        bne     fail31
        PR      ok31
        | 27: the allocation vector (a pointer above 64K; the first 8 blocks, the directory, are allocated)
        moveq   #27,%d0
        trap    #2
        cmpi.l  #0x10000,%d0
        bcs     fail27
        move.l  %d0,%a0
        cmpi.b  #0xFF,(%a0)
        bne     fail27
        PR      ok27
        | 46: the free space: the number of free records, a long, at the start of the DMA buffer
        move.l  #dmab,%d1
        moveq   #26,%d0
        trap    #2
        clr.l   dmab
        moveq   #0,%d1
        moveq   #46,%d0
        trap    #2
        tst.w   %d0
        bne     fail46
        tst.l   dmab
        beq     fail46
        PR      ok46
        | 47: chain to hello68r
        move.l  #cmdbuf,%d1
        moveq   #26,%d0
        trap    #2
        moveq   #47,%d0
        trap    #2
        PR      fail47
        moveq   #0,%d0
        trap    #2
fail63: PR      f63
        bra.s   stop
fail61: PR      f61
        bra.s   stop
fail62: PR      f62
        bra.s   stop
fail31: PR      f31
        bra.s   stop
fail27: PR      f27
        bra.s   stop
fail46: PR      f46
        bra.s   stop
fail59: PR      f59
stop:   moveq   #0,%d0
        trap    #2
handler:
        PR      okh
        rtr
ok63:   .ascii  "63 ok\r\n$"
ok61:   .ascii  "61 ok\r\n$"
okh:    .ascii  "61: the handler\r\n$"
ok62:   .ascii  "62 ok\r\n$"
ok50:   .ascii  "\r\n50 ok\r\n$"
ok59:   .ascii  "59 ok\r\n$"
f63:    .ascii  "FAIL 63\r\n$"
f61:    .ascii  "FAIL 61\r\n$"
f62:    .ascii  "FAIL 62\r\n$"
f59:    .ascii  "FAIL 59\r\n$"
f31:    .ascii  "FAIL 31\r\n$"
f27:    .ascii  "FAIL 27\r\n$"
f46:    .ascii  "FAIL 46\r\n$"
ok31:   .ascii  "31 ok\r\n$"
ok27:   .ascii  "27 ok\r\n$"
ok46:   .ascii  "46 ok\r\n$"
fail47: .ascii  "FAIL 47\r\n$"
        .align  2
tpab:   .space  10
epb:    .word   5
        .long   handler
        .long   0
epbbad: .word   34
        .long   handler
        .long   0
bpb:    .word   4
        .long   0x42
        .long   0
fcb:    .byte   0
        .ascii  "RET68R  68K"
        .space  24
lpb:    .long   fcb
        .long   0x20000
        .long   0x30000
        .long   0
        .long   0
        .word   0
savesp: .long   0
dmab:   .space  16
cmdbuf: .byte   8
        .ascii  "hello68r"
        .byte   0
