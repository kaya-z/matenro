#!/usr/bin/env python3
# SPDX-License-Identifier: MIT
"""mk68kr - make a relocatable CP/M-68K command file (.68k, header $601A, relocation flag 0) from two links of the same program.
    mk68kr.py A.bin B.bin OUT.68k [hi]
A.bin is linked at 0, B.bin at $10000 (tools/asm68k.sh FILE.s OUT.bin 0x10000).  A long that has a text address in it differs in its upper
word by exactly 1: its relocation words are 5 (the upper word of a long) and 2 (text); the rest is 0.  The program is one segment (text);
there is no data, no bss and no symbol table.  "hi": the file holds B and says "text start $10000" (a program linked above where it is loaded: the bias of the loader is negative, as with the
DRI STAT.REL, linked at $1000).  Format: CP/M-68K Programmer's Guide, section 3."""
import struct, sys
a = open(sys.argv[1], "rb").read()
b = open(sys.argv[2], "rb").read()
assert len(a) == len(b) and len(a) % 2 == 0
w = len(a) // 2
rel = [0] * w
i = 0
while i < w:
    wa, wb = struct.unpack(">H", a[2*i:2*i+2])[0], struct.unpack(">H", b[2*i:2*i+2])[0]
    if wa != wb:
        assert wb == wa + 1 and i + 1 < w and a[2*i+2:2*i+4] == b[2*i+2:2*i+4], "word %d: not a long with a text address" % i
        rel[i] = 5
        rel[i+1] = 2
        i += 2
    else:
        i += 1
hi = len(sys.argv) > 4 and sys.argv[4] == "hi"
out = struct.pack(">HLLLLLLH", 0x601A, len(a), 0, 0, 0, 0, 0x10000 if hi else 0, 0) + (b if hi else a) + b"".join(struct.pack(">H", r) for r in rel)
open(sys.argv[3], "wb").write(out)
