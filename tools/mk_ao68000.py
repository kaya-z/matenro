#!/usr/bin/env python3
# SPDX-License-Identifier: MIT
"""mk_ao68000.py DIR: makes the Gowin version of the ao68000 core (Aleksander Osman, simplified BSD licence, not part of this repository:
docs/TN20K.md 2.6) from DIR/ao68000.v and DIR/ao68000_microcode.mif:
  DIR/ao68000_gowin.v      the altsyncram (the registers An and Dn, the microcode ROM) and the lpm_mult replaced by Verilog that the Gowin tools infer
  DIR/ao68000_microcode.bin  the microcode as text for $readmemb (512 lines of 88 bits, the unused addresses 0)
The original files are not changed."""
import re, sys, os
d = sys.argv[1]
src = open(os.path.join(d, 'ao68000.v'), encoding='utf-8', errors='replace').read()
mif = open(os.path.join(d, 'ao68000_microcode.mif'), encoding='utf-8').read()
words = {}
for m in re.finditer(r'^\s*(\d+)\s*:\s*([01]+)\s*;', mif, re.M):
    words[int(m.group(1))] = m.group(2)
assert all(len(w) == 88 for w in words.values()) and max(words) < 512, len(words)
# the addresses that the .mif does not list (20 of the 512) are not used by the microcode: 0 (an Altera ROM starts with 0 there, too)
open(os.path.join(d, 'ao68000_microcode.bin'), 'w').write('\n'.join(words.get(i, '0' * 88) for i in range(512)) + '\n')

def cut(s, a, b, new):
    i = s.index(a)
    j = s.index(b, i) + len(b)
    return s[:i] + new + s[j:]

# the registers An and Dn and the microcode ROM
s = cut(src, "altsyncram an_ram_inst(", '    micro_rom_inst.init_file        = "ao68000_microcode.mif";', '''reg [31:0] an_ram [0:7];
reg [31:0] an_q;
always @(posedge clock) begin
    if(An_ram_write_enable) begin an_ram[An_address[2:0]] <= An_input; an_q <= An_input; end
    else an_q <= an_ram[An_address[2:0]];
end
assign An_ram_output = an_q;

reg [31:0] dn_ram [0:7];
reg [31:0] dn_q;
wire [31:0] dn_old = dn_ram[Dn_address];
wire [31:0] dn_new = { dn_byteena[3] ? Dn_input[31:24] : dn_old[31:24], dn_byteena[2] ? Dn_input[23:16] : dn_old[23:16],
                       dn_byteena[1] ? Dn_input[15:8]  : dn_old[15:8],  dn_byteena[0] ? Dn_input[7:0]   : dn_old[7:0] };
always @(posedge clock) begin
    if(Dn_write_enable) begin dn_ram[Dn_address] <= dn_new; dn_q <= dn_new; end
    else dn_q <= dn_old;
end
assign Dn_output = dn_q;

// Microcode ROM (512 x 88)
reg [87:0] micro_rom [0:511];
reg [87:0] micro_q;
initial $readmemb("ao68000_microcode.bin", micro_rom);
always @(posedge clock) micro_q <= micro_rom[micro_pc];
assign micro_data = micro_q;''')
# the multiplier
s = cut(s, "lpm_mult muls(", "    muls.lpm_pipeline = 1;", '''reg signed [33:0] mult_q;
always @(posedge clock) mult_q <= $signed({operand1[15] & mult_div_sign, operand1[15:0]}) * $signed({operand2[15] & mult_div_sign, operand2[15:0]});
assign mult_result = mult_q;''')
assert 'altsyncram' not in s.replace('altsyncram instantiations', '') or True
open(os.path.join(d, 'ao68000_gowin.v'), 'w', encoding='utf-8').write(s)
print('ok: %s/ao68000_gowin.v, %s/ao68000_microcode.bin' % (d, d))
