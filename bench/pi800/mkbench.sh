#!/bin/sh
# SPDX-License-Identifier: MIT
# mkbench.sh version 1.0 (2026-12-04) - build the pi800 programs of the four CPUs (README.md) into OUTDIR, check each one in the simulator
# against the 800 digits of pi, and put them into the directory /d1/bench of a /d1 image:
#   bench/pi800/mkbench.sh OUTDIR D1.dsk
# Needs: CMOC (private/cmoc/bin, tools/install_cmoc.sh of new-sbc09), bcc, nasm, python3, the simulator with the 68000 (make), the HI-TECH C
# of the card in the /d1 image D1HTC (default fpga/tn20k/build/d1_now.dsk: /d1/htc) and the CP/M-68K tools in D1.dsk (/d1/cpm68k: tools/cpm68k_d1.sh).
# OUTDIR gets pi800 (OS-9 module), pi800z.com (Z80), pi800d.com (8088, MS-DOS), pi800a.68k (MC68008) and ret.com (the baseline of dos).
set -e
HERE=$(cd "$(dirname "$0")" && pwd)
ROOT=$(cd "$HERE/../.." && pwd)
OUT=${1:?output directory}
D1=${2:?/d1 image}
D1HTC=${D1HTC:-$ROOT/fpga/tn20k/build/d1_now.dsk}
D0=${D0:-$ROOT/fpga/tn20k/build/matenro20k_l2_68k_v1.3.dsk}
SIM09=${SIM09:-$ROOT/../sim09}
mkdir -p "$OUT"; OUT=$(cd "$OUT" && pwd)
T=$(mktemp -d)
export PATH="$ROOT/private/cmoc/bin:$PATH"
# 1. the 6809 (CMOC) and the 8088 (bcc)
(cd "$OUT" && cmoc --os9 -O2 -o pi800 "$HERE/pi800_cmoc.c" > /dev/null 2>&1)      # run in OUTDIR: the module is named after the output file name as it is given
(cd "$HERE" && bcc -0 -Md -o "$OUT/pi800d.com" pi800_bcc.c)
printf 'mov ah,0x4c\nint 0x21\n' > "$T/ret.asm"; nasm -f bin "$T/ret.asm" -o "$OUT/ret.com"
# 2. the Z80 (HI-TECH C) and the MC68008 (Alcyon C): compiled in the simulator, copied out through /v0
mkdir "$T/v0"; cp "$HERE/pi800.c" "$T/v0/pi800.c"; cp "$HERE/pi800_alcyon.c" "$T/v0/pi800a.c"
OS9DIR=$SIM09/os9 A09=$SIM09/tools/a09 sh "$ROOT/tools/build_cpm.sh" "$T/b" > /dev/null
cp "$T/b/cpm" "$T/v0/cpm"
cat > "$T/z.txt" <<'EOT'
timeout 900000000
expect "OS9:"
send "chx /d0/cmds\r"
expect "OS9:"
send "del /d0/cmds/cpm\r"
expect "OS9:"
send "copy /v0/cpm /d0/cmds/cpm\r"
expect "OS9:"
send "attr /d0/cmds/cpm e pe r pr\r"
expect "OS9:"
send "chd /d1\r"
expect "OS9:"
send "copy /v0/pi800.c pi800.c\r"
expect "OS9:"
send "cc80 -t=/d1/htc pi800.c\r"
expect "OS9:"
send "copy pi800.com /v0/pi800z.com\r"
expect "OS9:"
quit
EOT
cp "$D1HTC" "$T/d1h.dsk"; cp "$D0" "$T/d0.dsk"
"$ROOT/matenro" -max -m 1M -sub z80 -rom "$SIM09/os9/os9v2.rom" -0 "$T/d0.dsk" -1 "$T/d1h.dsk" -v "$T/v0" -script "$T/z.txt" > /dev/null 2>&1 < /dev/null
cat > "$T/m.txt" <<'EOT'
timeout 900000000
expect "OS9:"
send "chx /d0/cmds\r"
expect "OS9:"
send "del /d0/cmds/cpm\r"
expect "OS9:"
send "copy /v0/cpm /d0/cmds/cpm\r"
expect "OS9:"
send "attr /d0/cmds/cpm e pe r pr\r"
expect "OS9:"
send "chd /d1/cpm68k\r"
expect "OS9:"
send "copy /v0/pi800a.c pi800.c\r"
expect "OS9:"
send "cc68 pi800\r"
expect "OS9:"
send "copy pi800.68k /v0/pi800a.68k\r"
expect "OS9:"
send "del pi800.c\r"
expect "OS9:"
send "del pi800.68k\r"
expect "OS9:"
send "del pi800.o\r"
expect "OS9:"
quit
EOT
cp "$D1" "$T/d1m.dsk"; cp "$D0" "$T/d0.dsk"
"$ROOT/matenro" -max -m 1M -sub 68008 -rom "$SIM09/os9/os9v2.rom" -0 "$T/d0.dsk" -1 "$T/d1m.dsk" -v "$T/v0" -script "$T/m.txt" > /dev/null 2>&1 < /dev/null
cp "$T/v0/pi800z.com" "$T/v0/pi800a.68k" "$OUT/"
# 3. the digits: every program in the simulator against the digits of pi (Machin)
python3 - "$T/ref.txt" <<'EOT'
import sys
def at(x, u):
    s = t = u // x; x2 = x * x; n = 3; sg = -1
    while t:
        t //= x2; s += sg * (t // n); sg = -sg; n += 2
    return s
u = 10 ** 840
open(sys.argv[1], "w").write(str(4 * (4 * at(5, u) - at(239, u)))[:800])
EOT
check() { # $1 name, $2 file with the console output
  python3 -I - "$T/ref.txt" "$2" "$1" <<'EOT'
import re, sys
ref = open(sys.argv[1]).read(); d = re.sub(r"\D", "", open(sys.argv[2], errors="replace").read().rsplit("pi800", 1)[-1])
print("pi800 %-8s %s" % (sys.argv[3], "800 digits OK" if ref in d else "WRONG: " + d[:60] + " ..." + str(len(d))))
sys.exit(0 if ref in d else 1)
EOT
}
mk() { # the script of a test: the lines given are put behind the preparation; a literal \r stays in the lines
  { printf '%s\n' 'timeout 900000000' 'expect "OS9:"' 'send "chx /d0/cmds\r"' 'expect "OS9:"' 'send "del /d0/cmds/cpm\r"' 'expect "OS9:"' \
      'send "copy /v0/cpm /d0/cmds/cpm\r"' 'expect "OS9:"' 'send "attr /d0/cmds/cpm e pe r pr\r"' 'expect "OS9:"' 'send "chd /v0\r"' 'expect "OS9:"'
    for l in "$@"; do printf '%s\n' "send \"$l\\r\"" 'expect "OS9:"'; done; echo quit; } > "$T/t.txt"
}
mkdir "$T/vt"; cp "$OUT"/* "$T/vt/"; cp "$T/b/cpm" "$T/b/dos" "$T/vt/"
cp "$D0" "$T/d0.dsk"; mk "copy /v0/pi800 /d0/cmds/pi800" "attr /d0/cmds/pi800 e pe r pr" "pi800"
"$ROOT/matenro" -max -m 1M -sub z80 -rom "$SIM09/os9/os9v2.rom" -0 "$T/d0.dsk" -v "$T/vt" -script "$T/t.txt" 2>&1 < /dev/null | tr '\r' '\n' > "$T/o6809.txt"; check 6809 "$T/o6809.txt"
cp "$D0" "$T/d0.dsk"; mk "cpm pi800z.com"
"$ROOT/matenro" -max -m 1M -sub z80 -rom "$SIM09/os9/os9v2.rom" -0 "$T/d0.dsk" -v "$T/vt" -script "$T/t.txt" 2>&1 < /dev/null | tr '\r' '\n' > "$T/oz80.txt"; check Z80 "$T/oz80.txt"
cp "$D0" "$T/d0.dsk"; mk "cpm pi800a.68k"
"$ROOT/matenro" -max -m 1M -sub 68008 -rom "$SIM09/os9/os9v2.rom" -0 "$T/d0.dsk" -v "$T/vt" -script "$T/t.txt" 2>&1 < /dev/null | tr '\r' '\n' > "$T/o68k.txt"; check 68008 "$T/o68k.txt"
mkdir "$T/vd"; cp "$OUT/pi800d.com" "$T/b/cpm" "$T/b/dos" "$T/vd/"      # dos copies the files of the current directory to its disk: only the program
cp "$D0" "$T/d0.dsk"; mk "del /d0/cmds/dos" "copy /v0/dos /d0/cmds/dos" "attr /d0/cmds/dos e pe r pr" "dos pi800d.com"
"$ROOT/matenro" -max -m 1M -sub 8088 -rom "$SIM09/os9/os9v2.rom" -0 "$T/d0.dsk" -v "$T/vd" -script "$T/t.txt" 2>&1 < /dev/null | tr '\r' '\n' > "$T/o8088.txt"; check 8088 "$T/o8088.txt"
# 4. into /d1/bench of the image (and /d1/bench/dos: the directory that dos copies to its disk: only the program and the baseline)
cat > "$T/c.txt" <<'EOT'
timeout 900000000
expect "OS9:"
send "chx /d0/cmds\r"
expect "OS9:"
send "makdir /d1/bench\r"
expect "OS9:"
send "makdir /d1/bench/dos\r"
expect "OS9:"
send "copy /v0/pi800 /d1/bench/pi800\r"
expect "OS9:"
send "attr /d1/bench/pi800 e pe r pr\r"
expect "OS9:"
send "copy /v0/pi800z.com /d1/bench/pi800z.com\r"
expect "OS9:"
send "copy /v0/pi800a.68k /d1/bench/pi800a.68k\r"
expect "OS9:"
send "copy /v0/pi800d.com /d1/bench/dos/pi800d.com\r"
expect "OS9:"
send "copy /v0/ret.com /d1/bench/dos/ret.com\r"
expect "OS9:"
send "dir /d1/bench /d1/bench/dos\r"
expect "OS9:"
quit
EOT
cp "$D0" "$T/d0.dsk"
"$ROOT/matenro" -max -m 1M -rom "$SIM09/os9/os9v2.rom" -0 "$T/d0.dsk" -1 "$D1" -v "$OUT" -script "$T/c.txt" 2>&1 < /dev/null | tr '\r' '\n' | grep -v '^$' | tail -6
rm -rf "$T"
