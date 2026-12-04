#!/usr/bin/env python3
# SPDX-License-Identifier: MIT
# cmp.py (v1.0) RTL.txt SIM.txt cyc68.s: per section (1000 instructions) the CPU clocks of the RTL (FX68K) and of the simulator, and the difference
import sys, re
def marks(p):
    m = {}
    for l in open(p):
        t = l.split()
        if len(t) == 3 and t[0] == 'MARK': m[int(t[1])] = int(t[2])
    return m
r, s = marks(sys.argv[1]), marks(sys.argv[2])
names = {}
for l in open(sys.argv[3]):
    m = re.match(r'sec(\d+): \| (.*)', l)
    if m: names[int(m.group(1))] = m.group(2)
tr = ts = 0; worst = 0
print("%3s %-30s %8s %8s %7s %6s" % ("sec", "instruction", "RTL", "sim", "diff", "%"))
for i in sorted(names):
    if i in r and (i | 0x80) in r and i in s and (i | 0x80) in s:
        a = r[i | 0x80] - r[i]; b = s[i | 0x80] - s[i]
        tr += a; ts += b; e = 100.0 * (b - a) / a; worst = max(worst, abs(e))
        print("%3d %-30s %8d %8d %7d %6.1f" % (i, names[i], a, b, b - a, e))
print("total RTL %d sim %d  (%.2f%%), worst section %.1f%%" % (tr, ts, 100.0 * (ts - tr) / tr, worst))
