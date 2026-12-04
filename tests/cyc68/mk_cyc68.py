#!/usr/bin/env python3
# SPDX-License-Identifier: MIT
# mk_cyc68.py (v1.1): writes cyc68.s, the cycle benchmark of the MC68008 (README: tests/cyc68/run.sh).  One section per instruction group: the console
# byte n, 100 x (10 x the instruction), the console byte n|0x80.  The registers: a0 = $2000, a1 = $2100, a2 = $2200, d1 = 4, d2 = $00100001, d5 = $00123456,
# d6 = $0123; the sections that change them put them back.
secs = [
 ("nop","nop"),("move.w d1,d2","move.w %d1,%d2"),("move.l d1,d2","move.l %d1,%d2"),("moveq","moveq #5,%d3"),
 ("add.w d1,d2","add.w %d1,%d2"),("add.l (a0),d2","add.l (%a0),%d2"),("add.w d2,(a0)","add.w %d2,(%a0)"),
 ("move.w (a0),d2","move.w (%a0),%d2"),("move.w (a0)+,d2 + lea","move.w (%a0)+,%d2\n lea -2(%a0),%a0"),
 ("move.w d2,(a1)","move.w %d2,(%a1)"),("move.l (a0),(a1)","move.l (%a0),(%a1)"),("move.b (a0),d2","move.b (%a0),%d2"),
 ("move.b d2,(a1)","move.b %d2,(%a1)"),("move.w 4(a0),d2","move.w 4(%a0),%d2"),("move.w 2(a0,d1.w),d2","move.w 2(%a0,%d1.w),%d2"),
 ("move.w abs.w,d2","move.w 0x2000:w,%d2"),("move.w abs.l,d2","move.w 0x2000:l,%d2"),("move.l #imm,d2","move.l #0x12345678,%d2"),
 ("move.w #imm,(a1)","move.w #0x1234,(%a1)"),("lea 4(a0),a2","lea 4(%a0),%a2"),
 ("mulu.w d1,d3","move.w %d6,%d3\n mulu.w %d1,%d3"),("divu.w d6,d3","move.l %d5,%d3\n divu.w %d6,%d3"),
 ("lsl.w #3,d2","lsl.w #3,%d2"),("lsl.l #8,d2","lsl.l #8,%d2"),("asl.w d1,d2","asl.w %d1,%d2"),
 ("jsr/rts","jsr sub1(%pc)"),("bsr/rts","bsr.w sub1"),("bra.s","bra.s 1f\n nop\n1:"),("bne.s taken","bne.s 1f\n nop\n1:"),
 ("beq.s not taken","beq.s 1f\n nop\n1:"),("bne.w taken","bne.w 1f\n1:"),("beq.w not taken","beq.w 1f\n1:"),
 ("jmp (a3)","lea 1f(%pc),%a3\n jmp (%a3)\n1:"),("dbra x10","move.w #9,%d5\n1: dbra %d5,1b"),
 ("movem.l d0-d3,-(sp);(sp)+","movem.l %d0-%d3,-(%sp)\n movem.l (%sp)+,%d0-%d3"),("movem.w (a0),d2-d4","movem.w (%a0),%d2-%d4"),
 ("clr.w (a0)","clr.w (%a0)"),("clr.l d2","clr.l %d2"),("tst.w (a0)","tst.w (%a0)"),("cmp.w (a0),d2","cmp.w (%a0),%d2"),
 ("btst #3,d2","btst #3,%d2"),("bset #3,(a0)","bset #3,(%a0)"),("move.w d1,-(sp);(sp)+","move.w %d1,-(%sp)\n move.w (%sp)+,%d1"),
 ("pea;addq sp","pea (%a0)\n addq.l #4,%sp"),("link/unlk","link %a6,#-8\n unlk %a6"),("exg;swap;ext","exg %d1,%d2\n swap %d2\n ext.l %d2"),
 ("cmpm.w","cmpm.w (%a0)+,(%a1)+\n lea -2(%a0),%a0\n lea -2(%a1),%a1"),("addq.w #1,(a0)","addq.w #1,(%a0)"),
 ("neg.l d2;not.w d2","neg.l %d2\n not.w %d2"),("scc d2","scc %d2"),("trap #0 / rte","trap #0"),
 ("movep.w d1,0(a1)","movep.w %d1,0(%a1)"),("asl.w (a0)","asl.w (%a0)"),("move sr,d2;d2,sr","move.w %sr,%d2\n move.w %d2,%sr"),
 ("chk","chk.w %d6,%d1"),("tas (a0)","tas (%a0)"),
 # --- v1.1
 ("move d2,ccr","move.w %d2,%ccr"),("move sr,d2","move.w %sr,%d2"),("ori #0,ccr","ori.b #0,%ccr"),("andi #0xff,sr","andi.w #0xffff,%sr"),
 ("eori #0,sr","eori.w #0,%sr"),("nbcd d2","nbcd %d4"),("abcd d1,d2","abcd %d1,%d4"),("addx.l d1,d2","addx.l %d1,%d4"),
 ("addx.w -(a0),-(a1)","addx.w -(%a0),-(%a1)\n lea 2(%a0),%a0\n lea 2(%a1),%a1"),("neg.w (a0)","neg.w (%a0)"),("not.b (a0)","not.b (%a0)"),
 ("roxl.w d1,d2","roxl.w %d1,%d2"),("ror.l d1,d2","ror.l %d1,%d2"),("lsr.b #1,d2","lsr.b #1,%d2"),
 ("muls.w d1,d3","move.w %d6,%d3\n muls.w %d1,%d3"),("mulu.w (a0),d3","move.w %d6,%d3\n mulu.w (%a0),%d3"),
 ("divs.w d6,d3","move.l %d5,%d3\n divs.w %d6,%d3"),("divu.w (a0),d3","move.l %d5,%d3\n divu.w (%a0),%d3"),
 ("divu.w d1,d3 (overflow)","move.l %d4,%d3\n move.w #1,%d4\n divu.w %d4,%d3\n move.l #0x0000ffff,%d4"),
 ("movem.l (a0)+,d0-d3","movem.l (%a0)+,%d0-%d3\n lea -16(%a0),%a0"),("movem.l d0-d3,(a1)","movem.l %d0-%d3,(%a1)"),
 ("movem.l d0-d3,4(a1)","movem.l %d0-%d3,4(%a1)"),("movem.l 4(a0),d0-d3","movem.l 4(%a0),%d0-%d3"),("movem.w d0-d7,-(sp)","movem.w %d0-%d7,-(%sp)\n lea 16(%sp),%sp"),
 ("lea 2(a0,d1.w),a1","lea 2(%a0,%d1.w),%a3"),("lea abs.l,a3","lea 0x2000:l,%a3"),("lea d(pc),a3","lea sub1(%pc),%a3"),
 ("pea 4(a0)","pea 4(%a0)\n addq.l #4,%sp"),("jsr (a3)","lea sub1(%pc),%a3\n jsr (%a3)"),("jmp abs.l","jmp 1f:l\n1:"),("jmp d(pc)","jmp 1f(%pc)\n1:"),
 ("rtr","pea 1f(%pc)\n move.w %sr,-(%sp)\n rtr\n1:"),("tst.b d2","tst.b %d2"),("bchg #3,d2","bchg #3,%d2"),("bclr d1,(a0)","bclr %d1,(%a0)"),
 ("cmpi.w #1,(a0)","cmpi.w #1,(%a0)"),("subi.l #1,d2","subi.l #1,%d4"),("addi.l #1,(a0)","addi.l #1,(%a0)"),("adda.w d1,a2","adda.w %d1,%a3"),
 ("suba.l (a0),a2","suba.l (%a0),%a3"),("cmpa.w d1,a2","cmpa.w %d1,%a3"),("movea.l d1,a3","movea.l %d1,%a3"),
 ("eori.w #1,(a0)","eori.w #1,(%a0)"),("ori.b #1,d2","ori.b #1,%d4"),("move usp,a3","move %usp,%a3"),("move.l d1,-(a1)","move.l %d1,-(%a1)\n addq.l #4,%a1"),
 ("move.w -(a0),d2","move.w -(%a0),%d2\n addq.l #2,%a0"),("move.w (a0)+,(a1)+","move.w (%a0)+,(%a1)+\n subq.l #2,%a0\n subq.l #2,%a1"),
 ("move.b (a0)+,d2","move.b (%a0)+,%d2\n subq.l #1,%a0"),("move.w d(pc),d2","move.w sub1(%pc),%d2"),("move.w d(pc,d1),d2","move.w -8(%pc,%d1.w),%d2"),
 ("move.l abs.l,abs.l","move.l 0x2000:l,0x2100:l"),("add.l d2,(a0)","add.l %d2,(%a0)"),("sub.b (a0),d2","sub.b (%a0),%d2"),
 ("and.w #imm,d2","and.w #0xff,%d2"),("or.l d1,d2","or.l %d1,%d2"),("eor.w d1,(a0)","eor.w %d1,(%a0)"),("exg a0,a1","exg %a0,%a1"),
 ("ext.w d2","ext.w %d2"),("swap d2","swap %d2"),("unlk a6","link %a6,#0\n unlk %a6"),("stop-free: reset-free trapv","trapv"),
 ("illegal instr (trap)","dc.w 0x4afc"),("trap #15","trap #15"),("divu.w #0 (trap)","move.l %d5,%d3\n moveq #0,%d4\n divu.w %d4,%d3\n move.l #0x0000ffff,%d4"),
]
EA_SRC = {  # name: (operand text, valid sizes)
 "Dn": "%d1", "An": "%a2", "(An)": "(%a0)", "(An)+": "(%a0)+", "-(An)": "-(%a0)", "d16(An)": "4(%a0)", "d8(An,Xn)": "2(%a0,%d1.w)",
 "abs.w": "0x2000:w", "abs.l": "0x2000:l", "d16(PC)": "-8(%pc)", "d8(PC,Xn)": "-8(%pc,%d1.w)", "#imm": "#0x12",
}
EA_DST = {"Dn": "%d2", "(An)": "(%a1)", "(An)+": "(%a1)+", "-(An)": "-(%a1)", "d16(An)": "4(%a1)", "d8(An,Xn)": "2(%a1,%d1.w)", "abs.w": "0x2100:w", "abs.l": "0x2100:l"}
def fix(ea, sz):   # keep the pointers where they are: (An)+ and -(An) are undone by the next instruction of the template
    n = {'b': 1, 'w': 2, 'l': 4}[sz]
    return n
gen = []
# A. MOVE: every source, some destinations
for sz in 'bwl':
    for sn, st in EA_SRC.items():
        if sn == 'An' and sz == 'b': continue
        for dn in ("Dn", "(An)", "-(An)", "abs.l", "d8(An,Xn)", "(An)+"):
            n = fix(0, sz)
            extra = ""
            if sn == "(An)+": extra += "\n lea -%d(%%a0),%%a0" % n
            if sn == "-(An)": extra += "\n lea %d(%%a0),%%a0" % n
            if dn == "(An)+": extra += "\n lea -%d(%%a1),%%a1" % n
            if dn == "-(An)": extra += "\n lea %d(%%a1),%%a1" % n
            gen.append(("move.%s %s,%s" % (sz, sn, dn), "move.%s %s,%s%s" % (sz, st, EA_DST[dn], extra)))
# B. ALU, <ea>,Dn
for op in ("add", "sub", "and", "or", "cmp"):
    for sz in 'bwl':
        for sn, st in EA_SRC.items():
            if sn == 'An' and sz == 'b': continue
            if sn == 'An' and op in ("and", "or"): continue
            n = fix(0, sz); extra = ""
            if sn == "(An)+": extra = "\n lea -%d(%%a0),%%a0" % n
            if sn == "-(An)": extra = "\n lea %d(%%a0),%%a0" % n
            gen.append(("%s.%s %s,Dn" % (op, sz, sn), "%s.%s %s,%%d2%s" % (op, sz, st, extra)))
# C. ALU, Dn,<ea>
for op in ("add", "sub", "and", "or", "eor"):
    for sz in 'bwl':
        for dn in ("(An)", "(An)+", "-(An)", "d16(An)", "d8(An,Xn)", "abs.w", "abs.l"):
            n = fix(0, sz); extra = ""
            if dn == "(An)+": extra = "\n lea -%d(%%a1),%%a1" % n
            if dn == "-(An)": extra = "\n lea %d(%%a1),%%a1" % n
            gen.append(("%s.%s Dn,%s" % (op, sz, dn), "%s.%s %%d1,%s%s" % (op, sz, EA_DST[dn], extra)))
# D. shifts and rotates
for op in ("asl", "asr", "lsl", "lsr", "rol", "ror", "roxl", "roxr"):
    for sz in 'bwl':
        for cn, ct in (("#1", "#1"), ("#8", "#8"), ("d1=4", "%d1"), ("d6=0x123", "%d6")):
            gen.append(("%s.%s %s,Dn" % (op, sz, cn), "%s.%s %s,%%d2" % (op, sz, ct)))
    for dn in ("(An)", "d16(An)", "abs.l"):
        gen.append(("%s.w %s" % (op, dn), "%s.w %s" % (op, EA_DST[dn].replace("%a1", "%a0").replace("0x2100", "0x2000"))))
# E. immediate ALU and misc with every size
for op in ("addi", "subi", "andi", "ori", "eori", "cmpi"):
    for sz in 'bwl':
        for dn in ("Dn", "(An)", "d16(An)", "abs.l"):
            gen.append(("%s.%s #,%s" % (op, sz, dn), "%s.%s #0x12,%s" % (op, sz, EA_DST[dn].replace("%a1", "%a0"))))
for sz in 'bwl':
    for dn in ("Dn", "(An)", "abs.l"):
        gen.append(("clr.%s %s" % (sz, dn), "clr.%s %s" % (sz, EA_DST[dn].replace("%a1", "%a0"))))
        gen.append(("neg.%s %s" % (sz, dn), "neg.%s %s" % (sz, EA_DST[dn].replace("%a1", "%a0"))))
        gen.append(("not.%s %s" % (sz, dn), "not.%s %s" % (sz, EA_DST[dn].replace("%a1", "%a0"))))
        gen.append(("tst.%s %s" % (sz, dn), "tst.%s %s" % (sz, EA_DST[dn].replace("%a1", "%a0"))))
        gen.append(("addq.%s #3,%s" % (sz, dn), "addq.%s #3,%s" % (sz, EA_DST[dn].replace("%a1", "%a0"))))
for op in ("btst", "bchg", "bclr", "bset"):
    for bn, bt in (("#3", "#3"), ("#20", "#20"), ("d1=4", "%d1"), ("d5=bit 22", "%d5")):
        for dn in ("Dn", "(An)"):
            if dn == "(An)" and bn in ("#20", "d5=bit 22"): continue
            gen.append(("%s %s,%s" % (op, bn, dn), "%s %s,%s" % (op, bt, "%d2" if dn == "Dn" else "(%a0)")))
for ea in ("(An)", "d16(An)", "d8(An,Xn)", "abs.w", "abs.l", "d16(PC)", "d8(PC,Xn)"):
    src = EA_SRC[ea]
    gen.append(("lea %s,a3" % ea, "lea %s,%%a3" % src))
    gen.append(("pea %s" % ea, "pea %s\n addq.l #4,%%sp" % src))
    if ea not in ("d16(PC)", "d8(PC,Xn)"): pass
for ea in ("(An)", "d16(An)", "d8(An,Xn)", "abs.w", "abs.l", "d16(PC)", "d8(PC,Xn)"):
    tgt = {"(An)": "(%a3)", "d16(An)": "0(%a3)", "d8(An,Xn)": "0(%a3,%d7.w)", "abs.w": "sub1:w", "abs.l": "sub1:l", "d16(PC)": "sub1(%pc)", "d8(PC,Xn)": "-2(%pc,%d7.w)"}[ea]
    if ea == "d8(PC,Xn)": continue
    pre = "lea sub1(%pc),%a3\n move.w #0,%d7\n " if ea in ("(An)", "d16(An)", "d8(An,Xn)") else ""
    gen.append(("jsr %s" % ea, "%sjsr %s" % (pre, tgt)))
for ea in ("(An)", "d16(An)", "abs.l"):
    for sz in 'wl':
        gen.append(("movem.%s %s,d0-d3" % (sz, ea), "movem.%s %s,%%d0-%%d3" % (sz, EA_DST[ea].replace("%a1", "%a0"))))
        gen.append(("movem.%s d0-d3,%s" % (sz, ea), "movem.%s %%d0-%%d3,%s" % (sz, EA_DST[ea].replace("%a1", "%a0"))))
for sz in 'wl':
    gen.append(("movem.%s d0-d7,-(sp)" % sz, "movem.%s %%d0-%%d7,-(%%sp)\n lea %d(%%sp),%%sp" % (sz, 16 if sz == 'w' else 32)))
    gen.append(("movem.%s (sp)+,d0-d7" % sz, "movem.%s (%%sp)+,%%d0-%%d7\n lea -%d(%%sp),%%sp" % (sz, 16 if sz == 'w' else 32)))
for op in ("mulu", "muls", "divu", "divs"):
    for dn, vals in (("0x00000003", "d1"), ):
        pass
# muls/mulu with several operands: the source word is loaded each time
for op in ("mulu", "muls"):
    for v in ("0x0000", "0x0001", "0x00ff", "0x5555", "0xaaaa", "0xffff", "0x8000", "0x7fff"):
        gen.append(("%s.w #%s,d3" % (op, v), "move.w #0x1234,%%d3\n %s.w #%s,%%d3" % (op, v)))
for op in ("divu", "divs"):
    for dv, ds in (("0x00123456", "0x0123"), ("0x7fffffff", "0x0001"), ("0x0000ffff", "0x0003"), ("0xfffffff0", "0x0007"), ("0x80000000", "0xffff"), ("0x0001ffff", "0x0100"), ("0x12345678", "0x7fff"), ("0x00000000", "0x0005")):
        gen.append(("%s.w #%s: %s" % (op, ds, dv), "move.l #%s,%%d3\n %s.w #%s,%%d3" % (dv, op, ds)))
for ea in ("d8(An,Xn)", "abs.l"):
    for op in ("add", "sub", "or", "and", "cmp"):
        pass
for cc in ("eq", "ne", "cs", "cc", "mi", "pl", "vs", "vc", "hi", "ls", "ge", "lt", "gt", "le", "t", "f"):
    gen.append(("s%s d2" % cc, "s%s %%d4" % cc))
    gen.append(("db%s d5" % cc, "move.w #1,%%d5\n db%s %%d5,1f\n1:" % cc if cc not in ("t","f") else "move.w #1,%%d5\n db%s %%d5,1f\n1:" % cc))
import os
def write(name, sl, title):
    out = ["# %s: the cycle benchmark of the MC68008 (tests/cyc68/run.sh; generated by mk_cyc68.py, do not edit): sections of 1000 instructions (100 x 10)" % name,
           ".text\n.globl _start\n_start:",
           " lea 0x2000,%a0\n lea 0x2100,%a1\n lea 0x2200,%a2\n move.l #0x12345678,%d0\n moveq #4,%d1\n move.l #0x00100001,%d2\n move.w #0x0123,%d6\n move.l #0x00123456,%d5",
           " move.l #0x0000ffff,%d4\n lea trap0(%pc),%a3\n move.l %a3,0x80\n move.l %a3,0xbc\n move.l %a3,0x10\n move.l %a3,0x1c\n move.l %a3,0x14\n move.l %a3,0x34\n move.l %a3,0x3c\n move.l %a3,0x3c",
           " move.l #0x2f00,%sp\n"]
    for i,(nm,ins) in enumerate(sl,1):
        out.append("sec%d: | %s" % (i,nm))
        out.append(" move.b #%d,0xFFFFE:l" % i)
        out.append(" move.w #99,%d7")
        out.append("lp%d:" % i)
        for k in range(10):
            out.append(" "+ins.replace("\n","\n "))
        out.append(" dbra %%d7,lp%d" % i)
        out.append(" move.b #%d,0xFFFFE:l" % (i | 0x80))
        out.append(" lea 0x2000,%a0\n lea 0x2100,%a1\n move.l #0x00100001,%d2\n moveq #4,%d1\n move.l #0x2f00,%sp\n move.l #0x0000ffff,%d4\n move.l #0x00123456,%d5\n move.w #0x0123,%d6")
    out.append(" move.b #0xFF,0xFFFFE:l\nhalt: bra.s halt")
    out.append("sub1: rts")
    out.append("trap0: rte")
    open(name,'w').write("\n".join(out)+"\n")
parts = [secs] + [gen[k:k+120] for k in range(0, len(gen), 120)]
for n, p in enumerate(parts):
    write("cyc68_%d.s" % n, p, n)
print(len(secs), len(gen), len(parts))
