#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""mk_fx68k.py DIR (v1.1): makes DIR/fx68k_vl.sv from DIR/fx68k.sv (FX68K, Jorge Cwik, GPL v3: not part of this repository, docs/TN20K.md 2.6.3), a copy
that Verilator 5.006 can build (the Gowin tools and the original need no change).  One change, not of the logic (see below), for Verilator 5.006.
The original file is not changed."""
import sys, os, re
d = sys.argv[1]
s = open(os.path.join(d, 'fx68k.sv'), encoding='utf-8', errors='replace').read()
# 0. the three structs are packed (an unpacked struct in a combinational loop gets a change detector that the C++ of Verilator 5.006 cannot compile)
s = s.replace('typedef struct {', 'typedef struct packed {')
# a member of a struct as a clock (Clks.clk): a wire of the module (clk_w) in the modules that have Clks as a port, `clk` in fx68k itself
i = s.index('module fx68k(')
j = s.index('endmodule', i)
s = s[:i] + s[i:j].replace('posedge Clks.clk', 'posedge clk') + s[j:]
def addwire(m):
    return m.group(0) + '\n\twire clk_w = Clks.clk;'
parts = re.split(r'(?m)^(?=module )', s)
out = []
for part in parts:
    if part.startswith('module ') and not part.startswith('module fx68k(') and 'posedge Clks.clk' in part:
        part = re.sub(r'\);', lambda m: ');\n\twire clk_w = Clks.clk;', part, count=1)
        part = part.replace('posedge Clks.clk', 'posedge clk_w')
    out.append(part)
s = ''.join(out)
open(os.path.join(d, 'fx68k_vl.sv'), 'w', encoding='utf-8').write(s)

# fx68kAlu_nl.sv: the same ALU without the latch that the Gowin tools infer from `unique case` in ccrTable (ccrMask is not assigned for a row that
# the case does not list: the original value is held, a latch whose enable is a derived clock, and the timing tool cannot give it a multicycle path).
# The mask is 0 for such a row now; the rows that are not listed never occur (the comments of the original: "not used").  Used by the Gowin build and
# by the simulation (so that both are the same logic).
a = open(os.path.join(d, 'fx68kAlu.sv'), encoding='utf-8', errors='replace').read()
key = "always_comb begin\n\t\tunique case( col)"
assert a.count(key) == 1
a = a.replace(key, "always_comb begin\n\t\tccrMask = 5'b0;\t// (mk_fx68k.py: no latch)\n\t\tunique case( col)")
open(os.path.join(d, 'fx68kAlu_nl.sv'), 'w', encoding='utf-8').write(a)
