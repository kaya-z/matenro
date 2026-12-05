* SPDX-License-Identifier: MIT
* pc68.asm version 1.1 (2026-12-05)
********************************************************************
* pc68 - compile a Pascal program to a CP/M-68K program with Pascal/MT+ 3.3 of Digital Research
*
*   pc68 name           name.pas  ->  name.o  ->  name.68k   (in the current data directory)
*
* The directory must hold the files of Pascal/MT+ for CP/M-68K (MT68.68K, MT68.000,
* PASLIB.L68, FPREALS.L68, FULLHEAP.O) and LO68.REL of
* CP/M-68K (tools/cpm68k_d1.sh puts them into /d1/pascal).  The steps, each one run with
* `cpm` (the sub CPU must be the MC68008: subsel 68008):
* mt68 name            the compiler: the root and, by BDOS 47 (chain), its overlay
* MT68.000; makes name.o
*   lo68 -r -o name.68k name.o fullheap.o fpreals.l68 paslib.l68       the linker of CP/M-68K
* After a step the file it makes must be there, else pc68 stops and says which step failed.
*
* Credits: the steps are those of the release notes of Pascal/MT+ for CP/M-68K (the link
* of LO68 as the notes allow).  The module layout follows
* the sample commands of the NitrOS-9 project (GPL v2), as in os9/cc68/cc68.asm.  The code
* is original.
********************************************************************

         nam   pc68
         ttl   Compile a Pascal program for CP/M-68K

         ifp1
         use   defsfile
         endc

XID      equ   $FFCC

tylg     set   Prgrm+Objct
atrv     set   ReEnt+rev
rev      set   $00
edition  set   1

         mod   eom,name,tylg,atrv,start,size

         org   0
nm       rmb   40                the name (CR terminated)
pbuf     rmb   130               the parameter string of a step
step     rmb   1
         rmb   200               stack
size     equ   .

name     fcs   /pc68/
         fcb   edition

cpmname  fcs   /cpm/

msgnosub fcc   "pc68: the sub CPU is not the MC68008 (subsel 68008)"
         fcb   C$CR
msguse   fcc   "usage: pc68 name      (name.pas -> name.68k)"
         fcb   C$CR
msgfail  fcc   "pc68: failed at the step "
msgfailn equ   *-msgfail
msgok    fcc   "pc68: done"
         fcb   C$CR
msgnocpm fcc   "pc68: cannot start cpm"
         fcb   C$CR

* the steps: the parameters of cpm (@ = the name), and the file that the step makes
t1       fcc   "mt68.68k @"
         fcb   0
o1       fcc   "@.o"
         fcb   0
t2       fcc   "lo68.rel -r -o @.68k @.o fullheap.o fpreals.l68 paslib.l68"
         fcb   0
o2       fcc   "@.68k"
         fcb   0
* the files to delete
d1       fcc   "PASTEMP.TOK"
         fcb   0
d2       fcc   "COMNDATA.DAT"
         fcb   0
dend     fcb   0

* ------------------------------------------------------------------
start    lda   >XID
         cmpa  #3
         lbne  nosub
sk       lda   ,x+
         cmpa  #' '
         beq   sk
         cmpa  #C$CR
         lbeq  usage
         leax  -1,x
         leay  nm,u
cn       lda   ,x+
         cmpa  #' '
         beq   cn9
         cmpa  #C$CR
         beq   cn9
         sta   ,y+
         bra   cn
cn9      lda   #C$CR
         sta   ,y
         lda   #1
         sta   step,u
         leax  t1,pcr
         leay  o1,pcr
         lbsr  dostep
         leax  t2,pcr
         leay  o2,pcr
         lbsr  dostep
* all went well: delete the temporary files
         leax  d1,pcr
dl1      tst   ,x
         beq   dl9
         lbsr  delname
         bra   dl1
dl9      leax  msgok,pcr
         lda   #1
         ldy   #40
         os9   I$WritLn
         clrb
         os9   F$Exit

* run one step: X = the parameters of cpm (with @), Y = the file that the step makes (with @)
dostep   pshs  y
         leay  pbuf,u
         lbsr  subst
         leax  pbuf,u
         pshs  x
         tfr   y,d
         subd  ,s++
         tfr   d,y                the length of the parameters (with the CR)
         leax  cpmname,pcr
         lda   #Prgrm+Objct
         clrb
         pshs  u
         leau  pbuf,u
         os9   F$Fork
         puls  u
         bcs   nocpm
         os9   F$Wait
         puls  x
         leay  pbuf,u
         lbsr  subst              pbuf = the name of the file
         lda   #READ.
         leax  pbuf,u
         os9   I$Open
         bcs   fail
         os9   I$Close
         inc   step,u
         rts

* delete the file X names (with @); X moves to the next one
delname  leay  pbuf,u
         lbsr  subst
         pshs  x
         leax  pbuf,u
         os9   I$Delete
         puls  x
         rts

* copy the template at X (0 terminated) to Y, @ becomes the name; a CR is put behind it.  X
* is behind the 0, Y behind the CR
subst    lda   ,x+
         beq   su9
         cmpa  #'@'
         bne   su1
         pshs  x
         leax  nm,u
su2      lda   ,x+
         cmpa  #C$CR
         beq   su3
         sta   ,y+
         bra   su2
su3      puls  x
         bra   subst
su1      sta   ,y+
         bra   subst
su9      lda   #C$CR
         sta   ,y+
         rts

nocpm    leax  msgnocpm,pcr
         bra   say
nosub    leax  msgnosub,pcr
         bra   say
usage    leax  msguse,pcr
say      lda   #2
         ldy   #80
         os9   I$WritLn
         ldb   #1
         os9   F$Exit

fail     leax  msgfail,pcr
         lda   #2
         ldy   #msgfailn
         os9   I$Write
         lda   step,u
         adda  #'0'
         sta   pbuf,u
         lda   #C$CR
         sta   pbuf+1,u
         leax  pbuf,u
         lda   #2
         ldy   #2
         os9   I$Write
         ldb   #1
         os9   F$Exit

         emod
eom      equ   *
         end
