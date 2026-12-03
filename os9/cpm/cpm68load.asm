* SPDX-License-Identifier: MIT
* cpm68load.asm - CP/M-68K on the MC68008 sub CPU: the loader of an absolute .68k file, and
* the request / reply of the BDOS calls
* (part of cpm.asm; the guest side is os9/cpm68/m68kshim.s: the vectors, TRAP #2, the launch
* block at $620, the request block at $600)
*
* The memory map of the guest: $0000 vectors, $0400 TRAP #2 code, $0600 request block, $0620
* launch block, $1000 base page,
* the program at its text start ($1100 or higher), the stack top at $F0000.  The BDOS engine
* of cpm.asm (the FCB, the files, the
* console) serves the calls; the guest pointers are 20 bit addresses: the parameter of the
* call is cut into rds (bits 19-16, in the
* top nibble: rds * 16 + parh:parl is the address) as the engine of the 8088 wants it.  The
* base page has the offsets of the
* CP/M-68K base page (FCB 1 at $5C, FCB 2 at $6C, the command tail at $80), so `tailfcb` is
* used with the segment $0100.
*
* Header of the .68k file (28 bytes, big endian): $601A, text size, data size, bss size,
* symbol size, 0, text start, relocation flag.

RQ68     equ   $0600
LB68     equ   $0620
BP68     equ   $1000

load68   leax  iobuf,u
         ldy   #28
         lda   path,u
         os9   I$Read
         lbcs  nofile
         lda   iobuf,u
         cmpa  #$60
         lbne  bad68
         lda   iobuf+1,u
         cmpa  #$1A
         lbne  bad68
         ldd   iobuf+26,u
         std   rf68,u
         ldd   iobuf+2,u
         lbne  bad68                 a size of 64 KB or more
         ldd   iobuf+6,u
         lbne  bad68
         ldd   iobuf+10,u
         lbne  bad68
         ldd   iobuf+4,u
         std   lt68,u
         ldd   iobuf+8,u
         std   ld68,u
         ldd   iobuf+12,u
         std   lb68,u
         ldd   iobuf+14,u
         lbne  bad68                 a symbol table of 64 KB or more
         ldd   iobuf+16,u
         std   ls68,u
         lda   iobuf+23,u
         anda  #$0F
         sta   hts68,u
         ldd   iobuf+24,u
         std   hts68+1,u
         lda   hts68,u
         sta   ts68,u
         ldd   hts68+1,u
         std   ts68+1,u
         ldd   rf68,u
         bne   l68f                  absolute: loaded at its text start
         clr   ts68,u                relocatable: loaded at $1100 (behind the base page)
         ldd   #$1100
         std   ts68+1,u
         subd  hts68+1,u             bias = load address - text start
         std   bias68+1,u
         lda   ts68,u
         sbca  hts68,u
         sta   bias68,u
l68f
         ldd   lt68,u
         addd  ld68,u
         std   cn68,u
* the guest side at 0
         ldd   #0
         lbsr  setlin16
         leax  shim68,pcr
         ldy   #shim68e-shim68
         lbsr  wrsub
* text and data
         lda   ts68,u
         sta   lin,u
         ldd   ts68+1,u
         std   lin+1,u
l68a     ldd   cn68,u
         beq   l68z
         ldy   #256
         cmpd  #256
         bhs   l68b
         tfr   d,y
l68b     pshs  y
         lda   path,u
         leax  iobuf,u
         os9   I$Read
         puls  y
         lbcs  nofile
         leax  iobuf,u
         pshs  y
         lbsr  wrsub
         ldd   cn68,u
         subd  ,s++
         std   cn68,u
         bra   l68a
l68z     ldd   rf68,u
         lbne  l68r9                 absolute: no relocation words
* the symbol table is skipped, then one relocation word for each word of the text and the data
         ldd   ls68,u
         std   cn68,u
l68s     ldd   cn68,u
         beq   l68t
         ldy   #256
         cmpd  #256
         bhs   l68s2
         tfr   d,y
l68s2    pshs  y
         lda   path,u
         leax  iobuf,u
         os9   I$Read
         puls  y
         lbcs  nofile
         pshs  y
         ldd   cn68,u
         subd  ,s++
         std   cn68,u
         bra   l68s
l68t     ldd   lt68,u
         addd  ld68,u
         std   rc68,u
         lda   ts68,u
         sta   wa68,u
         ldd   ts68+1,u
         std   wa68+1,u
         clr   pend5,u
l68u     ldd   rc68,u
         beq   l68r9
         ldy   #256
         cmpd  #256
         bhs   l68u2
         tfr   d,y
l68u2    sty   rn68,u
         lda   path,u
         leax  iobuf,u
         os9   I$Read
         lbcs  nofile
         ldd   rc68,u
         subd  rn68,u
         std   rc68,u
         leax  iobuf,u
         stx   rp68,u
l68w     ldd   rn68,u
         beq   l68u
         subd  #2
         std   rn68,u
         ldx   rp68,u
         ldd   ,x++
         stx   rp68,u
         lbsr  relw
         bra   l68w
l68r9    lda   path,u
         os9   I$Close
* the bss: zeros, right behind the data (the relocation moved lin: set it again)
         lda   ts68,u
         sta   ad68,u
         ldd   ts68+1,u
         std   ad68+1,u
         ldd   lt68,u
         lbsr  ad68add
         ldd   ld68,u
         lbsr  ad68add
         lda   ad68,u
         sta   lin,u
         ldd   ad68+1,u
         std   lin+1,u
         lbsr  clriob
         ldd   lb68,u
         std   cn68,u
l68c     ldd   cn68,u
         beq   l68d
         ldy   #256
         cmpd  #256
         bhs   l68e
         tfr   d,y
l68e     leax  iobuf,u
         pshs  y
         lbsr  wrsub
         ldd   cn68,u
         subd  ,s++
         std   cn68,u
         bra   l68c
* the base page: the addresses of the segments
l68d     lbsr  clriob
         lda   #$10
         sta   iobuf+2,u             lowtpa $00001000
         lda   #$0E
         sta   iobuf+5,u             hightpa $000EF000
         lda   #$F0
         sta   iobuf+6,u
         lda   ts68,u
         sta   ad68,u
         ldd   ts68+1,u
         std   ad68+1,u
         lda   ad68,u
         sta   iobuf+9,u             start of the text
         ldd   ad68+1,u
         std   iobuf+10,u
         ldd   lt68,u
         std   iobuf+14,u            length of the text
         lbsr  ad68add
         lda   ad68,u
         sta   iobuf+17,u            start of the data
         ldd   ad68+1,u
         std   iobuf+18,u
         ldd   ld68,u
         std   iobuf+22,u
         lbsr  ad68add
         lda   ad68,u
         sta   iobuf+25,u            start of the bss
         ldd   ad68+1,u
         std   iobuf+26,u
         ldd   lb68,u
         std   iobuf+30,u
         ldd   #BP68
         lbsr  setlin16
         leax  iobuf,u
         ldy   #36
         lbsr  wrsub
* the command tail and the two FCBs: the base page is the segment $0100, the DMA address $80 of it
         ldd   #$0100
         std   dseg,u
         ldd   #$0080
         std   doff,u
         lbsr  tailfcb
* the launch block: entry, stack pointer, base page
         lbsr  clriob
         lda   ts68,u
         sta   iobuf+1,u
         ldd   ts68+1,u
         std   iobuf+2,u
         lda   #$0F
         sta   iobuf+5,u             stack top $000F0000
         lda   #$10
         sta   iobuf+10,u            base page $00001000
         ldd   #LB68
         lbsr  setlin16
         leax  iobuf,u
         ldy   #12
         lbsr  wrsub
         ldd   #RQ68
         lbsr  setrq
         lbsr  clrflag
         lda   >XSTAT                a doorbell left by the previous program would look like a request
         sta   >XSTAT
         lda   #1
         sta   >XCTL                 go
         lbra  serve

* one relocation word (B = its low byte): 1 data, 2 text, 3 bss: add the bias to the word; 5:
* the upper word of a long, the next word says
* if the long is to be relocated.  The program is contiguous (601A): text, data and bss move
* together.  0, 4, 6 and 7: nothing.
relw     andb  #7
         tst   pend5,u
         beq   r68a
         clr   pend5,u
         cmpb  #1
         blo   r68n
         cmpb  #3
         bhi   r68n
         lbsr  patchl
         bra   r68n
r68a      cmpb  #5
         bne   r68b
         inc   pend5,u
         bra   r68n
r68b      cmpb  #1
         blo   r68n
         cmpb  #3
         bhi   r68n
         lbsr  patchw
r68n      ldd   wa68+1,u
         addd  #2
         std   wa68+1,u
         bcc   r68n1
         inc   wa68,u
r68n1     rts

* lin = the guest address in wa68
setlinw  lda   wa68,u
         sta   lin,u
         ldd   wa68+1,u
         std   lin+1,u
         rts

patchw   lbsr  setlinw
         leax  rb68,u
         ldy   #2
         lbsr  rdsub
         ldd   rb68,u
         addd  bias68+1,u
         std   rb68,u
         lbsr  setlinw
         leax  rb68,u
         ldy   #2
         lbsr  wrsub
         rts

* the long that ends with the word at wa68: it starts two bytes before
patchl   bsr   setlinl
         leax  rb68,u
         ldy   #4
         lbsr  rdsub
         ldd   rb68+2,u
         addd  bias68+1,u
         std   rb68+2,u
         lda   rb68+1,u
         adca  bias68,u
         sta   rb68+1,u
         lda   rb68,u
         adca  #0
         sta   rb68,u
         bsr   setlinl
         leax  rb68,u
         ldy   #4
         lbsr  wrsub
         rts
setlinl  lda   wa68,u
         sta   lin,u
         ldd   wa68+1,u
         subd  #2
         std   lin+1,u
         bcc   r68c
         dec   lin,u
r68c      rts

clriob   leax  iobuf,u
         ldy   #256
c68i1    clr   ,x+
         leay  -1,y
         bne   c68i1
         rts

* ad68 += D
ad68add  addd  ad68+1,u
         std   ad68+1,u
         bcc   aa1
         inc   ad68,u
aa1      rts

bad68    leax  msgbad68,pcr
         lbra  say

* the request: function at +0, the parameter (long) at +2..+5; iobuf has been read by getrq.
* parl / parh = the low 16 bits, rds = bits 19-16 in the top nibble
gr68     lda   iobuf+5,u
         sta   parl,u
         lda   iobuf+4,u
         sta   parh,u
         lda   iobuf+3,u
         anda  #$0F
         lsla
         lsla
         lsla
         lsla
         sta   rds,u
         clr   rds+1,u
         lda   func,u
         cmpa  #$FE
         bne   gr68z
         leax  msgexc68,pcr          an exception of the program: the vector table of the guest sends it here
         lda   #2
         ldy   #80
         os9   I$WritLn
         clr   func,u                BDOS 0
gr68z    rts

* the reply: D0.L = BX (HL of CP/M-80) if there is one, else AL; the long at +8..+11, then the
* done flag at +12
putrq68  ldd   rqlin+1,u
         addd  #8
         std   lin+1,u
         lda   rqlin,u
         sta   lin,u
         clr   iobuf,u
         clr   iobuf+1,u
         lda   r_bh,u
         ldb   r_bl,u
         bne   pq1
         tsta
         bne   pq1
         ldb   r_al,u
pq1      std   iobuf+2,u
         lda   #1
         sta   iobuf+4,u
         leax  iobuf,u
         ldy   #5
         lbsr  wrsub
         rts

msgbad68 fcc   "cpm: not an absolute CP/M-68K command file (tools/mk68k.py)"
         fcb   C$CR
msgexc68 fcc   "cpm: exception in the program"
         fcb   C$CR
