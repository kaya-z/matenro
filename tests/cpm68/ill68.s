| SPDX-License-Identifier: MIT
| ill68.s version 1.0 (2026-12-04) - an illegal instruction: the default handler must say "Exception 04 at user address ...  Aborted." (tools/mkcpm68.sh; cpm ill68r.68k)
        .text
start:  .word   0x4AFC                  | ILLEGAL
        moveq   #0,%d0
        trap    #2
