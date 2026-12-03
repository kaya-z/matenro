* SPDX-License-Identifier: MIT
*   xltest68.asm - test ROM for the Matenro SoC of the Tang Nano 20K built with SUBS=z80_68k
*   (the MC68008 on the cross link)
* (Level 1 mode, ROM at $F000, 4 KB): the 6809 plays the part of xrun for the 68008.
*   Load the vectors (SSP $00000800, PC $00000100) to the 68008 address 0 and a small program
*   to $0100 through the window of the XLINK
*   (68008 address 0 = physical $100000 with the default SMMU), release the 68008 and wait for
*   its doorbell.  The program does a long
*   write and read, an add and a rotate, and hands the four bytes of D0 (12 34 56 7D) over in
*   S2M[0..3] (ports $8-$B).
*   Print S2M[0..3] in hex, the XLINK id (3 = MC68008), XE_KHZ, power off.
*   Expected output:  S L R 12 34 56 7D 03 D2F0   (54000 kHz = $D2F0: the 68008 runs on the
*   system clock)
* Registers: XCTL=$E04A XSTAT=$E04B XID/BELL=$E04C XIDX=$E04D XDAT=$E04E

ACIA     equ   $E001
POWER    equ   $E00F
XCTL     equ   $E04A
XSTAT    equ   $E04B
XBELL    equ   $E04C
XIDX     equ   $E04D
XDAT     equ   $E04E

         org   $F000
start    lds   #$0F00
         lda   #'S
         sta   ACIA
* window address = physical $100000: the vectors
         ldb   #$0A
         stb   XIDX
         lda   #$10
         sta   XDAT
         ldb   #$0B
         stb   XIDX
         clr   XDAT
         ldb   #$0C
         stb   XIDX
         clr   XDAT
         ldb   #$0D
         stb   XIDX
         ldx   #vec
ld0      lda   ,x+
         sta   XDAT
         cmpx  #vecend
         bne   ld0
* window address = physical $100100: the program
         ldb   #$0B
         stb   XIDX
         lda   #$01
         sta   XDAT
         ldb   #$0C
         stb   XIDX
         clr   XDAT
         ldb   #$0D
         stb   XIDX
         ldx   #image
ld1      lda   ,x+
         sta   XDAT
         cmpx  #imgend
         bne   ld1
         lda   #'L
         sta   ACIA
* run
         lda   #$01
         sta   XCTL
         bsr   waitbell
         lda   #'R
         sta   ACIA
         lda   #' 
         sta   ACIA
         ldb   #$84              S2M[0..3], auto increment
         stb   XIDX
         lda   XDAT              S2M[0]
         bsr   hex2
         lda   #' 
         sta   ACIA
         lda   XDAT
         bsr   hex2
         lda   #' 
         sta   ACIA
         lda   XDAT
         bsr   hex2
         lda   #' 
         sta   ACIA
         lda   XDAT
         bsr   hex2
         lda   #' 
         sta   ACIA
         lda   XBELL             the id of the sub CPU (3)
         bsr   hex2
         lda   #' 
         sta   ACIA
         ldb   #$8E              XE_KHZ, auto increment
         stb   XIDX
         lda   XDAT
         bsr   hex2
         lda   XDAT
         bsr   hex2
         lda   #13
         sta   ACIA
         lda   #10
         sta   ACIA
         lda   #$A5
         sta   POWER
halt     bra   halt

waitbell ldb   XSTAT
         bitb  #$01
         beq   waitbell
         rts

hex2     pshs  a
         lsra
         lsra
         lsra
         lsra
         bsr   hex1
         puls  a
         anda  #$0F
hex1     cmpa  #10
         blo   h1
         adda  #7
h1       adda  #'0
         sta   ACIA
         rts

vec
         fcb   $00,$00,$08,$00,$00,$00,$01,$00
vecend
image
         fcb   $23,$FC,$12,$34,$56,$78,$00,$00
         fcb   $20,$00,$20,$39,$00,$00,$20,$00
         fcb   $78,$05,$D0,$84,$E1,$98,$13,$C0
         fcb   $00,$0F,$FF,$F8,$E1,$98,$13,$C0
         fcb   $00,$0F,$FF,$F9,$E1,$98,$13,$C0
         fcb   $00,$0F,$FF,$FA,$E1,$98,$13,$C0
         fcb   $00,$0F,$FF,$FB,$13,$FC,$00,$00
         fcb   $00,$0F,$FF,$F2,$60,$FE
imgend   equ   *

         org   $FFFE
         fdb   start
