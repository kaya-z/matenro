#!/bin/sh
# SPDX-License-Identifier: MIT
# Build the CP/M-68K pieces: OUTDIR/shim68.inc and shim68c.inc (the guest side for cpm.asm), OUTDIR/hello68.68k (the first program)
#   tools/mkcpm68.sh OUTDIR        needs binutils-m68k-linux-gnu
set -e
ROOT=$(cd "$(dirname "$0")/.." && pwd)
OUT=${1:?output directory}
mkdir -p "$OUT"
# the guest side in two pieces: the vector table (1 KB at 0) and the code at $F0000 (above the stack top; the base page is at $400, the TPA from $500)
AS68K_FLAGS="--defsym PART1=1" sh "$ROOT/tools/asm68k.sh" "$ROOT/os9/cpm68/m68kshim.s" "$OUT/shim68.bin" 0
sh "$ROOT/tools/asm68k.sh" "$ROOT/os9/cpm68/m68kshim.s" "$OUT/shim68c.bin" 0xF0000
SHIMVER=$(sed -n 's/^| version \([0-9.]*\).*/\1/p' "$ROOT/os9/cpm68/m68kshim.s" | head -1)
python3 "$ROOT/tools/bin2fcb.py" "$OUT/shim68.bin" "$OUT/shim68.inc" shim68 "$SHIMVER"
python3 "$ROOT/tools/bin2fcb.py" "$OUT/shim68c.bin" "$OUT/shim68c.inc" shim68c "$SHIMVER"
sh "$ROOT/tools/asm68k.sh" "$ROOT/tests/cpm68/hello68.s" "$OUT/hello68.bin" 0x500
python3 "$ROOT/tools/mk68k.py" "$OUT/hello68.bin" "$OUT/hello68.68k" 0x500
sh "$ROOT/tools/asm68k.sh" "$ROOT/tests/cpm68/cat68.s" "$OUT/cat68.bin" 0x500
python3 "$ROOT/tools/mk68k.py" "$OUT/cat68.bin" "$OUT/cat68.68k" 0x500
# the relocatable versions (linked at 0 and at $10000, the relocation words made from the difference)
for n in hello68 cat68 ret68 misc68 ill68; do
  sh "$ROOT/tools/asm68k.sh" "$ROOT/tests/cpm68/$n.s" "$OUT/${n}_0.bin" 0
  sh "$ROOT/tools/asm68k.sh" "$ROOT/tests/cpm68/$n.s" "$OUT/${n}_1.bin" 0x10000
  python3 "$ROOT/tools/mk68kr.py" "$OUT/${n}_0.bin" "$OUT/${n}_1.bin" "$OUT/${n}r.68k"
done
sh "$ROOT/tools/asm68k.sh" "$ROOT/tests/cpm68/neg68.s" "$OUT/neg68_0.bin" 0
sh "$ROOT/tools/asm68k.sh" "$ROOT/tests/cpm68/neg68.s" "$OUT/neg68_1.bin" 0x10000
python3 "$ROOT/tools/mk68kr.py" "$OUT/neg68_0.bin" "$OUT/neg68_1.bin" "$OUT/neg68h.68k" hi
