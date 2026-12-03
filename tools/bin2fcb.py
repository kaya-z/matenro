#!/usr/bin/env python3
# SPDX-License-Identifier: MIT
"""bin2fcb - a binary as `fcb` lines for a09:  bin2fcb.py IN.bin OUT.inc LABEL [VERSION]   (the labels LABEL and LABELe at the start and the end;
the first line of OUT.inc says which program made it, and its version)"""
import sys
b = open(sys.argv[1], "rb").read()
L = sys.argv[3]
ver = sys.argv[4] if len(sys.argv) > 4 else "?"
o = ["* %s version %s (made by tools/bin2fcb.py from %s: do not edit)" % (L, ver, sys.argv[1]), L]
for k in range(0, len(b), 16):
    o.append("         fcb   " + ",".join("$%02X" % x for x in b[k:k + 16]))
o.append(L + "e       equ   *")
open(sys.argv[2], "w").write("\n".join(o) + "\n")
