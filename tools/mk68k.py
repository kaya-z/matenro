#!/usr/bin/env python3
# SPDX-License-Identifier: MIT
"""mk68k - make a CP/M-68K command file (.68k, absolute: no relocation) from a flat binary.
    mk68k.py IN.bin OUT.68k [textstart] [bss]
Header (28 bytes, big endian, CP/M-68K Programmer's Guide): $601A, text size, data size (0), bss size, symbol size (0), 0, text start, relocation flag (1: none).
The binary must be linked at the text start (default $1100: the TPA of cpm68 starts at $1000 with the base page)."""
import struct, sys
b = open(sys.argv[1], "rb").read()
ts = int(sys.argv[3], 0) if len(sys.argv) > 3 else 0x1100
bss = int(sys.argv[4], 0) if len(sys.argv) > 4 else 0
open(sys.argv[2], "wb").write(struct.pack(">HLLLLLLH", 0x601A, len(b), 0, bss, 0, 0, ts, 1) + b)
