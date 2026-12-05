* SPDX-License-Identifier: MIT
* cpm68load.asm version 1.5 (2026-12-05)
*
* CP/M-68K on the MC68008 sub CPU: the loader of a .68k file, the request / reply of the BDOS calls
* and the BDOS functions that are only in CP/M-68K (47 50 59 61 62 63).
* (Part of cpm.asm.  The guest side is os9/cpm68/m68kshim.s: the vectors, TRAP #2, the request
* block at $F0800, the launch block at $F0820.)
*
* The memory map of the guest (the standard of CP/M-68K): $0000 vectors, $0400 base page, the
* program at its text start ($0500 or higher), the stack top at $F0000; above it the code of
* TRAP #2 and of the exception stubs ($F0000), the request block $F0800, the launch block $F0820.  The BDOS engine of cpm.asm (the FCB, the files, the
* console) serves the calls.  The guest pointers are 20 bit addresses: the parameter of the call
* is cut into rds (bits 19-16, in the top nibble) and parh:parl, so that rds * 16 + parh:parl is
* the address, as the engine of the 8088 wants it.  The base page has the offsets of the base
* page of CP/M-68K (FCB 1 at $5C, FCB 2 at $6C, the command tail at $80), so `tailfcb` is used
* with the segment $0040.
*
* Header of the .68k file (28 bytes, big endian): $601A, text size, data size, bss size, symbol
* size, 0, text start, relocation flag.  After the data: the symbol table, the relocation words.

RQA68     equ   $0800                 the low 16 bits (the bits 19-16 are $0F: the code is at $F0000)
LBA68     equ   $0820
HI68      equ   $0F
BPA68     equ   $0400

* ------------------------------------------------------------------ the first program
load68   lbsr  rdhdr68
         lbcs  bad68
         lda   hts68,u
         sta   ts68,u
         ldd   hts68+1,u
         std   ts68+1,u
         ldd   rf68,u
         bne   l68f                  absolute: loaded at its text start
         clr   ts68,u                relocatable: loaded at $0500 (behind the base page)
         ldd   #BPA68+$100
         std   ts68+1,u
l68f     clr   tpal68,u              the TPA: $0400 - $EF000
         ldd   #BPA68
         std   tpal68+1,u
         lda   #$0E                  ($0EF000)
         sta   tpah68,u
         ldd   #$F000
         std   tpah68+1,u
         lda   tpal68,u
         sta   bplo68,u
         ldd   tpal68+1,u
         std   bplo68+1,u
         lda   tpah68,u
         sta   bphi68,u
         ldd   tpah68+1,u
         std   bphi68+1,u
         clr   bp68,u
         ldd   #BPA68
         std   bp68+1,u
* the guest side at 0
         ldd   #0
         lbsr  setlin16
         leax  shim68,pcr            the vectors
         ldy   #shim68e-shim68
         lbsr  wrsub
         lda   #$0F                  the code of the shim above the stack: $F0000
         sta   lin,u
         ldd   #$0000
         std   lin+1,u
         leax  shim68c,pcr
         ldy   #shim68ce-shim68c
         lbsr  wrsub
         lbsr  ldprog
         lbcs  nofile
         lda   path,u
         os9   I$Close
* the command tail and the two FCBs: the base page is the segment $0040, the DMA address $80 of it
         ldd   #$0040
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
         lda   #$04
         sta   iobuf+10,u            base page $00000400
         ldd   #LBA68
         lbsr  setlin16
         lda   #HI68
         sta   lin,u
         leax  iobuf,u
         ldy   #12
         lbsr  wrsub
         ldd   #RQA68
         lbsr  setrq
         lda   #HI68
         sta   rqlin,u
         lbsr  clrflag
         lda   >XSTAT                a doorbell left by the previous program would look like a request
         sta   >XSTAT
         lda   #1
         sta   >XCTL                 go
         lbra  serve

* read the header (28 bytes) from the path: the sizes (24 bit), the relocation flag, the text start.
* Carry set if it is not a .68k file (or a size is 16 MB or more)
rdhdr68  leax  iobuf,u
         ldy   #28
         lda   path,u
         os9   I$Read
         bcs   rh_bad
         lda   iobuf,u
         cmpa  #$60
         bne   rh_bad
         lda   iobuf+1,u
         cmpa  #$1A
         bne   rh_bad
         ldd   iobuf+26,u
         std   rf68,u
         lda   iobuf+2,u
         ora   iobuf+6,u
         ora   iobuf+10,u
         ora   iobuf+14,u
         bne   rh_bad                a size of 16 MB or more
         lda   iobuf+3,u
         sta   lt68,u
         ldd   iobuf+4,u
         std   lt68+1,u
         lda   iobuf+7,u
         sta   ld68,u
         ldd   iobuf+8,u
         std   ld68+1,u
         lda   iobuf+11,u
         sta   lb68,u
         ldd   iobuf+12,u
         std   lb68+1,u
         lda   iobuf+15,u
         sta   ls68,u
         ldd   iobuf+16,u
         std   ls68+1,u
         lda   iobuf+23,u
         anda  #$0F
         sta   hts68,u
         ldd   iobuf+24,u
         std   hts68+1,u
         andcc #$FE
         rts
rh_bad   orcc  #1
         rts

* 24 bit counters (X points at one): Z if it is zero / Y = the smaller of 256 and the counter / the counter -= Y
c3z      lda   ,x
         ora   1,x
         ora   2,x
         rts
c3y      ldy   #256
         lda   ,x
         bne   c3y9
         lda   1,x
         bne   c3y9
         ldb   2,x
         clra
         tfr   d,y
c3y9     rts
c3sub    pshs  y
         ldd   1,x
         subd  ,s++
         std   1,x
         lda   ,x
         sbca  #0
         sta   ,x
         rts
* ad68 += the 24 bit number at X
ad68l    ldd   1,x
         addd  ad68+1,u
         std   ad68+1,u
         lda   ,x
         adca  ad68,u
         sta   ad68,u
         rts

* load the program that follows the header: the path is behind the header; ts68 = the load address,
* bp68 = the address of the base page, bplo68 / bphi68 = the limits for the base page.
* Carry set (B = 2) on a read error.  The path is not closed.
ldprog   ldd   rf68,u
         bne   lp0                   absolute: no bias
         ldd   ts68+1,u
         subd  hts68+1,u             bias = load address - text start
         std   bias68+1,u
         lda   ts68,u
         sbca  hts68,u
         sta   bias68,u
lp0      ldd   lt68+1,u              the bytes of the text and the data
         addd  ld68+1,u
         std   cn68+1,u
         lda   lt68,u
         adca  ld68,u
         sta   cn68,u
* text and data
         lda   ts68,u
         sta   lin,u
         ldd   ts68+1,u
         std   lin+1,u
l68a     leax  cn68,u
         lbsr  c3z
         beq   l68z
         lbsr  c3y
         pshs  y
         lda   path,u
         leax  iobuf,u
         os9   I$Read
         puls  y
         lbcs  lp_err
         leax  iobuf,u
         pshs  y
         lbsr  wrsub
         puls  y
         leax  cn68,u
         lbsr  c3sub
         bra   l68a
l68z     ldd   rf68,u
         lbne  l68r9                 absolute: no relocation words
* the symbol table is skipped, then one relocation word for each word of the text and the data
         lda   ls68,u
         sta   cn68,u
         ldd   ls68+1,u
         std   cn68+1,u
l68s     leax  cn68,u
         lbsr  c3z
         beq   l68t
         lbsr  c3y
         pshs  y
         lda   path,u
         leax  iobuf,u
         os9   I$Read
         puls  y
         lbcs  lp_err
         leax  cn68,u
         lbsr  c3sub
         bra   l68s
l68t     ldd   lt68+1,u
         addd  ld68+1,u
         std   rc68+1,u
         lda   lt68,u
         adca  ld68,u
         sta   rc68,u
         lda   ts68,u
         sta   wa68,u
         ldd   ts68+1,u
         std   wa68+1,u
         clr   pend5,u
l68u     leax  rc68,u
         lbsr  c3z
         beq   l68r9
         lbsr  c3y
         sty   rn68,u
         lda   path,u
         leax  iobuf,u
         os9   I$Read
         lbcs  lp_err
         leax  rc68,u
         ldy   rn68,u
         lbsr  c3sub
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
* the bss: zeros, right behind the data (the relocation moved lin: set it again)
l68r9    lda   ts68,u
         sta   ad68,u
         ldd   ts68+1,u
         std   ad68+1,u
         leax  lt68,u
         lbsr  ad68l
         leax  ld68,u
         lbsr  ad68l
         lda   ad68,u
         sta   lin,u
         ldd   ad68+1,u
         std   lin+1,u
         lbsr  clriob
         lda   lb68,u
         sta   cn68,u
         ldd   lb68+1,u
         std   cn68+1,u
l68c     leax  cn68,u
         lbsr  c3z
         beq   l68d
         lbsr  c3y
         leax  iobuf,u
         pshs  y
         lbsr  wrsub
         puls  y
         leax  cn68,u
         lbsr  c3sub
         bra   l68c
* the base page: the limits of the TPA and the addresses of the segments
l68d     lbsr  clriob
         lda   bplo68,u
         sta   iobuf+1,u             lowtpa
         ldd   bplo68+1,u
         std   iobuf+2,u
         lda   bphi68,u
         sta   iobuf+5,u             hightpa
         ldd   bphi68+1,u
         std   iobuf+6,u
         lda   ts68,u
         sta   ad68,u
         ldd   ts68+1,u
         std   ad68+1,u
         lda   ad68,u
         sta   iobuf+9,u             start of the text
         ldd   ad68+1,u
         std   iobuf+10,u
         lda   lt68,u
         sta   iobuf+13,u            length of the text
         ldd   lt68+1,u
         std   iobuf+14,u
         leax  lt68,u
         lbsr  ad68l
         lda   ad68,u
         sta   iobuf+17,u            start of the data
         ldd   ad68+1,u
         std   iobuf+18,u
         lda   ld68,u
         sta   iobuf+21,u            length of the data
         ldd   ld68+1,u
         std   iobuf+22,u
         leax  ld68,u
         lbsr  ad68l
         lda   ad68,u
         sta   iobuf+25,u            start of the bss
         ldd   ad68+1,u
         std   iobuf+26,u
         lda   lb68,u
         sta   iobuf+29,u            length of the bss
         ldd   lb68+1,u
         std   iobuf+30,u
         leax  lb68,u                the free memory behind the bss (the highest address of the TPA - the end of the bss):
         lbsr  ad68l                 the startup code of Pascal MT+ puts its stack and its heap there
         ldd   bphi68+1,u
         subd  ad68+1,u
         std   iobuf+34,u
         lda   bphi68,u
         sbca  ad68,u
         sta   iobuf+33,u
         lda   bp68,u
         sta   lin,u
         ldd   bp68+1,u
         std   lin+1,u
         leax  iobuf,u
         ldy   #36
         lbsr  wrsub
         andcc #$FE
         rts
lp_err   ldb   #2
         orcc  #1
         rts

* one relocation word (B = its low byte): 1 data, 2 text, 3 bss: add the bias to the word; 5:
* the upper word of a long, the next word says if the long is to be relocated.  The program is
* contiguous (601A): text, data and bss move together.  0, 4, 6 and 7: nothing.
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
r68a     cmpb  #5
         bne   r68b
         inc   pend5,u
         bra   r68n
r68b     cmpb  #1
         blo   r68n
         cmpb  #3
         bhi   r68n
         lbsr  patchw
r68n     ldd   wa68+1,u
         addd  #2
         std   wa68+1,u
         bcc   r68n1
         inc   wa68,u
r68n1    rts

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
         ldb   bias68,u              the bias is 24 bits, negative when the program is linked above where it is loaded (STAT
         sex                         at $1000, loaded at $500): the 4th byte gets the sign extension, not just the carry
         tfr   a,b
         lda   rb68,u
         stb   tmp8,u
         adca  tmp8,u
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
r68c     rts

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

* ------------------------------------------------------------------ the request and the reply
* the request: function at +0, the vector number of an exception at +1, the parameter (long) at
* +2..+5; iobuf has been read by getrq.  parl / parh = the low 16 bits, rds = bits 19-16 in the
* top nibble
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
* an exception of the program (the stubs of the guest): "Exception nn at user address aaaaaaaa. Aborted."
         leax  iobuf+64,u
         leay  msgexc1,pcr
gx1      lda   ,y+
         beq   gx2
         sta   ,x+
         bra   gx1
gx2      lda   iobuf+1,u
         lbsr  puthex
         leay  msgexc2,pcr
gx3      lda   ,y+
         beq   gx4
         sta   ,x+
         bra   gx3
gx4      lda   iobuf+2,u
         lbsr  puthex
         lda   iobuf+3,u
         lbsr  puthex
         lda   iobuf+4,u
         lbsr  puthex
         lda   iobuf+5,u
         lbsr  puthex
         leay  msgexc3,pcr
gx5      lda   ,y+
         sta   ,x+
         cmpa  #C$CR
         bne   gx5
         leax  iobuf+64,u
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
         lda   r_hi,u
         sta   iobuf+1,u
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

* ------------------------------------------------------------------ the functions of CP/M-68K
* called from the dispatcher of the engine when the sub CPU is the MC68008 (A = the function)
disp68   cmpa  #46
         lbeq  f68_free
         cmpa  #47
         lbeq  f68_chain
         cmpa  #48
         lbeq  f68_flush
         cmpa  #50
         lbeq  f68_bios
         cmpa  #59
         lbeq  f68_load
         cmpa  #61
         lbeq  f68_exc
         cmpa  #62
         lbeq  f68_super
         cmpa  #63
         lbeq  f68_tpa
         lbra  dsp2o

* 46 get disk free space: the number of free 128 byte records as a long (big endian) at the start of the DMA buffer.  D0 = 0.
* It is computed like the allocation vector (27): 2048 blocks of 2K minus the blocks of the files.
f68_free lbsr  f_alloc
         ldd   #2048
         subd  tmp16,u
         lslb
         rola
         lslb
         rola
         lslb
         rola
         lslb
         rola
         std   iobuf+2,u
         clr   iobuf,u
         clr   iobuf+1,u
         clr   r_hi,u
         clr   r_bh,u
         clr   r_bl,u
         clr   r_al,u
         lbsr  ptrdma
         leax  iobuf,u
         ldy   #4
         lbsr  wrsub
         rts

* 48 flush buffers: nothing to do, success.  62 set supervisor state: the sub CPU is always in it: success
f68_flush rts
f68_super rts

* 47 chain to program: the command line in the DMA buffer (count, text, 0) becomes `cpm text`
f68_chain clr   >XCTL                 stop the sub CPU
         lbsr  cleanup               (it uses the buffers: the command line is read after it)
         lbsr  ptrdma
         leax  iobuf,u
         ldy   #130
         lbsr  rdsub
         ldb   iobuf,u               the count (at most 126)
         cmpb  #126
         bls   ch68a
         ldb   #126
         stb   iobuf,u
ch68a      leax  iobuf+1,u
         leay  cbuf,u
         tstb
         beq   ch68c
ch68b      lda   ,x+
         sta   ,y+
         decb
         bne   ch68b
ch68c      lda   #C$CR
         sta   ,y
         ldb   iobuf,u
         clra
         incb
         tfr   d,y                   the length of the parameters, with the CR
         leax  cpmname,pcr
         lda   #Prgrm+Objct
         clrb
         leau  cbuf,u
         os9   F$Chain
         leax  msgnochain,pcr        (only when it did not work)
         lbra  say

* 50 direct BIOS call: the block (function word, P1 long, P2 long) is at the parameter
f68_bios lbsr  ptrparm
         leax  sect,u
         ldy   #10
         lbsr  rdsub
         lda   sect+1,u              the function (low byte)
         cmpa  #1
         beq   fb_boot
         cmpa  #2
         beq   fb_const
         cmpa  #3
         beq   fb_conin
         cmpa  #4
         beq   fb_conout
         cmpa  #19
         beq   fb_geti
         cmpa  #20
         beq   fb_seti
         clra
         clrb
         rts                         the others: 0
fb_boot  clr   func,u                warm boot: the program ends
         rts
fb_const lbsr  rawon                the terminal is raw from the first BIOS call: no echo (F83 echoes by itself)
         clr   r_al,u                $FF if a key is there (F83 waits for it before it reads)
         lbra  f_const
fb_conin lbsr  rawon
         lbra  f_conin
fb_conout lbsr  rawon
         lda   sect+5,u              P1: the character (the low byte of the long)
         sta   parl,u
         lbra  f_conout
fb_geti  lda   iobyte,u
         sta   r_al,u
         lbra  retA
fb_seti  lda   sect+5,u
         sta   iobyte,u
         rts

* 59 program load: the load parameter block (LPB) at the parameter: 0 FCB address (of the file opened
* with BDOS 15), 4 lowest address, 8 highest address + 1, $C the base page (returned), $10 the stack
* pointer (returned), $14 flags.  The code goes to r_al: 0 done, 1 not enough memory or a bad
* header, 2 read error.
f68_load lbsr  ptrparm
         lda   lin,u
         sta   lpb68,u
         ldd   lin+1,u
         std   lpb68+1,u
         leax  sect,u
         ldy   #22
         lbsr  rdsub
         lda   sect+1,u              the FCB
         anda  #$0F
         sta   lin,u
         ldd   sect+2,u
         std   lin+1,u
         leax  fcb,u
         ldy   #36
         lbsr  rdsub
         lda   fcb+F_PATH,u
         lbeq  lp_one
         sta   path,u
         lda   path,u                back to the start of the file
         pshs  u
         ldx   #0
         ldu   #0
         os9   I$Seek
         puls  u
         lbsr  rdhdr68
         lbcs  lp_one
         lda   sect+5,u              the lowest address
         anda  #$0F
         sta   bplo68,u
         ldd   sect+6,u
         std   bplo68+1,u
         lda   sect+9,u              the highest address + 1
         anda  #$0F
         sta   bphi68,u
         ldd   sect+10,u
         std   bphi68+1,u
         ldd   rf68,u
         bne   lp_abs
         lda   bplo68,u              relocatable: the base page at the lowest address, the text behind it
         sta   bp68,u
         ldd   bplo68+1,u
         std   bp68+1,u
         sta   ts68,u
         ldd   bplo68+1,u
         addd  #$100
         std   ts68+1,u
         bcc   lp_fit
         inc   ts68,u
         bra   lp_fit
lp_abs   lda   hts68,u               absolute: where it was linked, the base page below it
         sta   ts68,u
         ldd   hts68+1,u
         std   ts68+1,u
         subd  #$100
         std   bp68+1,u
         lda   ts68,u
         sbca  #0
         sta   bp68,u
         lda   bp68,u                the base page must be inside
         cmpa  bplo68,u
         lblo  lp_one
         bhi   lp_fit
         ldd   bp68+1,u
         cmpd  bplo68+1,u
         lblo  lp_one
* the end of the program + the stack ($200) must be below the highest address
lp_fit   lda   ts68,u
         sta   ad68,u
         ldd   ts68+1,u
         std   ad68+1,u
         leax  lt68,u
         lbsr  ad68l
         leax  ld68,u
         lbsr  ad68l
         leax  lb68,u
         lbsr  ad68l
         ldd   #$200
         lbsr  ad68add
         lda   ad68,u
         cmpa  bphi68,u
         lbhi  lp_one
         blo   lp_ok
         ldd   ad68+1,u
         cmpd  bphi68+1,u
         lbhi  lp_one
lp_ok    lbsr  ldprog
         bcs   lp_two
* the results: the base page and the stack pointer (the highest address) into the LPB
         lbsr  clriob
         lda   bp68,u
         sta   iobuf+1,u
         ldd   bp68+1,u
         std   iobuf+2,u
         lda   bphi68,u
         sta   iobuf+5,u
         ldd   bphi68+1,u
         std   iobuf+6,u
         lda   lpb68,u
         sta   lin,u
         ldd   lpb68+1,u
         addd  #$0C
         std   lin+1,u
         bcc   lp_w
         inc   lin,u
lp_w     leax  iobuf,u
         ldy   #8
         lbsr  wrsub
         clr   r_al,u
         rts
lp_one   lda   #1
         sta   r_al,u
         rts
lp_two   lda   #2
         sta   r_al,u
         rts

* 61 set exception vector: the block (vector number word, new vector long, old vector long) at the parameter.
* Only the vectors of table 4-21 (2-11, 32, 33, 36-39); the old vector is returned.  FFH on an error.
f68_exc  lbsr  ptrparm
         lda   lin,u
         sta   lpb68,u
         ldd   lin+1,u
         std   lpb68+1,u
         leax  sect,u
         ldy   #6
         lbsr  rdsub
         lda   sect,u
         bne   fx_bad
         ldb   sect+1,u
         cmpb  #2
         blo   fx_bad
         cmpb  #11
         bls   fx_ok
         cmpb  #32
         blo   fx_bad
         cmpb  #33
         bls   fx_ok
         cmpb  #36
         blo   fx_bad
         cmpb  #39
         bhi   fx_bad
fx_ok    clra                         the vector table: 4 * the number
         aslb
         rola
         aslb
         rola
         std   lin+1,u
         clr   lin,u
         leax  rb68,u                 the old vector
         ldy   #4
         lbsr  rdsub
         lda   lpb68,u                the old vector into the block (+6)
         sta   lin,u
         ldd   lpb68+1,u
         addd  #6
         std   lin+1,u
         bcc   fx1
         inc   lin,u
fx1      leax  rb68,u
         ldy   #4
         lbsr  wrsub
         ldb   sect+1,u               the new vector into the table
         clra
         aslb
         rola
         aslb
         rola
         std   lin+1,u
         clr   lin,u
         leax  sect+2,u
         ldy   #4
         lbsr  wrsub
         clr   r_al,u
         rts
fx_bad   lda   #$FF
         sta   r_al,u
         sta   r_bl,u
         rts

* 63 get / set the TPA limits: the block (parameters word: bit 0 = set, bit 1 = permanent, low long, high long + 1)
f68_tpa  lbsr  ptrparm
         lda   lin,u
         sta   lpb68,u
         ldd   lin+1,u
         std   lpb68+1,u
         leax  sect,u
         ldy   #10
         lbsr  rdsub
         lda   sect+1,u
         anda  #1
         beq   ft_get
         lda   sect+3,u               set: the new limits
         anda  #$0F
         sta   tpal68,u
         ldd   sect+4,u
         std   tpal68+1,u
         lda   sect+7,u
         anda  #$0F
         sta   tpah68,u
         ldd   sect+8,u
         std   tpah68+1,u
         clr   r_al,u
         rts
ft_get   lbsr  clriob
         lda   tpal68,u
         sta   iobuf+1,u
         ldd   tpal68+1,u
         std   iobuf+2,u
         lda   tpah68,u
         sta   iobuf+5,u
         ldd   tpah68+1,u
         std   iobuf+6,u
         lda   lpb68,u
         sta   lin,u
         ldd   lpb68+1,u
         addd  #2
         std   lin+1,u
         bcc   ft1
         inc   lin,u
ft1      leax  iobuf,u
         ldy   #8
         lbsr  wrsub
         clr   r_al,u
         rts

cpmname  fcs   /cpm/
msgbad68 fcc   "cpm: not a CP/M-68K command file (tools/mk68k.py)"
         fcb   C$CR
msgnochain fcc "cpm: cannot chain to the program"
         fcb   C$CR
msgexc1  fcc   "Exception "
         fcb   0
msgexc2  fcc   " at user address "
         fcb   0
msgexc3  fcc   ". Aborted."
         fcb   C$CR
