* SPDX-License-Identifier: MIT
* cc68.asm version 1.0 (2026-12-04)
********************************************************************
* cc68 - compile a C source to a CP/M-68K program with the Alcyon C of CP/M-68K 1.3
*
*   cc68 name           name.c  ->  name.68k   (in the current data directory, e.g. /d1/cpm68k)
*
* The steps are those of C.SUB of the distribution, each one run with `cpm` (the sub CPU
* must be the
* MC68008: subsel 68008):  cp68 (preprocessor)  c068 (parser)  c168 (code generator)  as68
* (assembler)
* lo68 (linker, with s.o and clib).  After a step, the file it makes must be there, else
* cc68 stops
* and says which step failed.  The temporary files are deleted when everything went well.
*
* Credits: the steps and the options are those of C.SUB and CLINK.SUB of CP/M-68K 1.3 (Digital
* Research).  The module layout (mod/emod, os9 calls) follows the sample commands of the
* NitrOS-9
* project (GPL v2), as in os9/xrun.asm.  The code is original.
********************************************************************

         nam   cc68
         ttl   Compile a C program for CP/M-68K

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

name     fcs   /cc68/
         fcb   edition

cpmname  fcs   /cpm/

msgnosub fcc   "cc68: the sub CPU is not the MC68008 (subsel 68008)"
         fcb   C$CR
msguse   fcc   "usage: cc68 name      (name.c -> name.68k)"
         fcb   C$CR
msgfail  fcc   "cc68: failed at the step "
msgfailn equ   *-msgfail
msgok    fcc   "cc68: done"
         fcb   C$CR
msgnocpm fcc   "cc68: cannot start cpm"
         fcb   C$CR

* the steps: the parameters of cpm (@ = the name), and the file that the step makes
t1       fcc   "cp68.rel -i 0: @.c @.i"
         fcb   0
o1       fcc   "@.i"
         fcb   0
t2       fcc   "c068.rel @.i @.1 @.2 @.3 -f"
         fcb   0
o2       fcc   "@.1"
         fcb   0
t3       fcc   "c168.rel @.1 @.2 @.s"
         fcb   0
o3       fcc   "@.s"
         fcb   0
t4       fcc   "as68.rel -l -u -s 0: @.s"
         fcb   0
o4       fcc   "@.o"
         fcb   0
t5       fcc   "lo68.rel -r -u_nofloat -o @.68k s.o @.o clib"
         fcb   0
o5       fcc   "@.68k"
         fcb   0
* the files to delete
d1       fcc   "@.i"
         fcb   0
d2       fcc   "@.1"
         fcb   0
d3       fcc   "@.2"
         fcb   0
d4       fcc   "@.3"
         fcb   0
d5       fcc   "@.s"
         fcb   0
d6       fcc   "A6XXXXA"
         fcb   0
d7       fcc   "A6XXXXB"
         fcb   0
d8       fcc   "A6XXXXC"
         fcb   0
d9       fcc   "A6XXXXD"
         fcb   0
d10      fcc   "LOXXXXXB"
         fcb   0
d11      fcc   "LOXXXXXC"
         fcb   0
d12      fcc   "LOXXXXXD"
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
         leax  t3,pcr
         leay  o3,pcr
         lbsr  dostep
         leax  t4,pcr
         leay  o4,pcr
         lbsr  dostep
         leax  t5,pcr
         leay  o5,pcr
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
