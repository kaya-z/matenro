#!/bin/sh
# SPDX-License-Identifier: MIT
# run.sh (v1.0): compare the cycles of the MC68008 of the simulator (Musashi + the model of the 8 bit bus, src/m68000.c) with those of FX68K in the RTL
# (m68008_fx_sub.v, Verilator): tests/cyc68/run.sh.  THRESH=0.3: the sections that differ by more than that (percent) are listed; PARTS="0 1": only these parts.  Needs the simulator built once (make: build_musashi) and private/fx68k.
set -e
THRESH=${THRESH:-0.3}
ROOT=$(cd "$(dirname "$0")/../.." && pwd)
B=$ROOT/tests/cyc68/build; mkdir -p "$B"
make -C "$ROOT" -s build_musashi/m68kcpu.o build_musashi/m68kops.o build_musashi/m68kdasm.o build_musashi/softfloat.o >/dev/null
gcc -O2 -DHAVE_M68K -I"$ROOT/private/musashi_dl/src" -I"$ROOT/build_musashi" -o "$B/cyc68sim" "$ROOT/tests/cyc68/cyc68sim.c" "$ROOT/src/m68000.c" \
    "$ROOT"/build_musashi/m68kcpu.o "$ROOT"/build_musashi/m68kops.o "$ROOT"/build_musashi/m68kdasm.o "$ROOT"/build_musashi/softfloat.o -lm
make -C "$ROOT/fpga/tn20k/sim" -s cyc68 >/dev/null
RB=$ROOT/fpga/tn20k/sim/build_cyc68
(cd "$ROOT/tests/cyc68" && python3 mk_cyc68.py >/dev/null 2>&1) || true       # the generator writes cyc68_N.s into the directory it is run in
PARTS=${PARTS:-$(ls "$ROOT"/tests/cyc68/cyc68_*.s | sed 's/.*cyc68_\([0-9]*\)\.s/\1/' | sort -n)}
: > "$B/all.txt"
for n in $PARTS; do
    sh "$ROOT/tools/asm68k.sh" "$ROOT/tests/cyc68/cyc68_$n.s" "$B/cyc68_$n.bin" 0x100
    python3 -c "b=open('$B/cyc68_$n.bin','rb').read(); open('$RB/cyc68.hex','w').write('\n'.join('%02x'%x for x in b)+'\n')"
    (cd "$RB" && ./obj/Vtb | grep -E "MARK|cyc68" > "$B/rtl_$n.txt")
    "$B/cyc68sim" "$B/cyc68_$n.bin" > "$B/sim_$n.txt"
    python3 "$ROOT/tests/cyc68/cmp.py" "$B/rtl_$n.txt" "$B/sim_$n.txt" "$ROOT/tests/cyc68/cyc68_$n.s" | tee -a "$B/all.txt" | awk -v t="$THRESH" 'NR==1 || $NF+0>t || $NF+0<-t || /total/'
done
