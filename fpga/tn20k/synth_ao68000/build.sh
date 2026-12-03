#!/bin/sh
# SPDX-License-Identifier: MIT
# Synthesise the ao68000 core alone for the Tang Nano 20K (resources and Fmax: docs/TN20K.md 2.6).  Needs private/ao68000 (tools/mk_ao68000.py).
#   fpga/tn20k/synth_ao68000/build.sh      (the tools are told that the clock is 27 * 15 / 7 = 57.9 MHz; the PLL makes 54 MHz)
set -e
HERE=$(cd "$(dirname "$0")" && pwd)
ROOT=$(cd "$HERE/../../.." && pwd)
IDE=${GOWIN_IDE:-/usr/local/IDE}
A=$ROOT/private/ao68000
[ -f "$A/ao68000_gowin.v" ] || python3 "$ROOT/tools/mk_ao68000.py" "$A"
B=$HERE/build
rm -rf "$B"; mkdir -p "$B"
cp "$A/ao68000_microcode.bin" "$B/"
cp "$HERE/top.cst" "$B/pins.cst"
cat > "$B/timing.sdc" <<EOT
create_clock -name sys_clk -period 37.037 -waveform {0 18.518} [get_ports {sys_clk}]
create_generated_clock -name clk -source [get_ports {sys_clk}] -master_clock sys_clk -multiply_by 15 -divide_by 7 [get_pins {pll/CLKOUT}]
EOT
cat > "$B/build.tcl" <<EOT
set_device -name GW2AR-18C GW2AR-LV18QN88C8/I7
add_file -type verilog $HERE/top.v
add_file -type verilog $A/ao68000_gowin.v
add_file -type cst $B/pins.cst
add_file -type sdc $B/timing.sdc
set_option -top_module top
set_option -verilog_std sysv2017
set_option -output_base_name ao68k
set_option -use_sspi_as_gpio 1
set_option -use_mspi_as_gpio 1
set_option -use_ready_as_gpio 1
set_option -use_done_as_gpio 1
set_option -use_cpu_as_gpio 1
set_option -place_option 1
run all
exit
EOT
cd "$B"
env -u DISPLAY QT_QPA_PLATFORM=offscreen "$IDE/bin/gw_sh" build.tcl 2>&1 | tee build.log | grep -v "^qt\."
grep -E "^ERROR" build.log && exit 1
grep -E "Logic  |CLS |BSRAM|LUT" "$B/impl/pnr/ao68k.rpt.txt" | head -8
