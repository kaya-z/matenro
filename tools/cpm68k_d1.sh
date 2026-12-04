#!/bin/sh
# SPDX-License-Identifier: MIT
# Put the CP/M-68K 1.3 tools (Alcyon C: cp68 c068 c168 as68 lo68, the library, the headers) into the directory /d1/cpm68k of a /d1 disk image, make the
# symbol table of the assembler (as68 -i as68init) and compile, link and run hello.c in the simulator (the simulator needs Musashi: see the Makefile).
#   tools/cpm68k_d1.sh D1.dsk [OS9_D0.dsk]
# The files are the CP/M-68K 1.3 distribution (private/CPM68K/x/DISKn/, unpacked from 68kv1_3.zip of the Unofficial CP/M Web site: license by
# Lineo, Inc.; not part of this repository).  Names stay in upper case: cpm turns the names of the FCBs into upper case.
set -e
ROOT=$(cd "$(dirname "$0")/.." && pwd)
D1=${1:?/d1 image}
SIM09=${SIM09:-$ROOT/../sim09}
X=${CPM68K:-$ROOT/private/CPM68K/x}
T=$(mktemp -d)
D0=$T/d0.dsk
cp "${2:-$ROOT/fpga/tn20k/build/matenro20k_l2_68k.dsk}" "$D0"
OS9DIR=$SIM09/os9 A09=$SIM09/tools/a09 sh "$ROOT/tools/build_cpm.sh" "$T/b" > /dev/null
FILES="DISK4/CP68.REL DISK5/C068.REL DISK5/C168.REL DISK2/AS68.REL DISK3/LO68.REL DISK6/LINK68.REL DISK3/CLIB DISK3/LIBE.A DISK3/LIBF.A DISK3/S.O \
 DISK4/STDIO.H DISK4/CTYPE.H DISK4/ERRNO.H DISK4/PORTAB.H DISK4/OPTION.H DISK4/OSIF.H DISK4/OSATTR.H DISK4/OSIFERR.H DISK4/SETJMP.H DISK4/SIGNAL.H DISK4/ASSERT.H \
 DISK4/NM68.REL DISK4/AR68.REL DISK2/DUMP.REL DISK2/AS68INIT"
mkdir "$T/v0"
for f in $FILES; do cp "$X/$f" "$T/v0/$(basename $f)"; done
# a text file of CP/M ends at the first ^Z (the headers of the distribution have what follows it: the text of the file ends there)
for h in "$T"/v0/*.H; do python3 -I -c "import sys; d=open(sys.argv[1],'rb').read(); i=d.find(b'\\x1a'); open(sys.argv[1],'wb').write(d if i<0 else d[:i])" "$h"; done
cp "$ROOT/tests/cpm68/hello.c" "$T/v0/HELLO.C"
PAS=${PASCAL68K:-$ROOT/private/CPM68K/pas}       # Pascal/MT+ 3.3 for CP/M-68K (mtplus68.zip of the Unofficial CP/M Web site), if it is there
PASFILES=
if [ -f "$PAS/MT68.68K" ]; then
  PASFILES="MT68.68K MT68.000 PASLIB.L68 FPREALS.L68 FULLHEAP.O TEST1.PAS PPRIME.PAS"
  for f in $PASFILES; do cp "$PAS/$f" "$T/v0/$f"; done
  cp "$X/DISK3/LO68.REL" "$T/v0/LO68.REL"
fi
cp "$T/b/pc68" "$T/v0/pc68"
cp "$T/b/cpm" "$T/v0/cpm"
{
  echo 'timeout 900000000'; echo 'expect "OS9:"'; echo 'send "chx /d0/cmds\r"'; echo 'expect "OS9:"'
  echo 'send "del /d0/cmds/cpm\r"'; echo 'expect "OS9:"'; echo 'send "copy /v0/cpm /d0/cmds/cpm\r"'; echo 'expect "OS9:"'
  echo 'send "attr /d0/cmds/cpm e pe r pr\r"'; echo 'expect "OS9:"'
  echo 'send "makdir /d1/cpm68k\r"'; echo 'expect "OS9:"'
  for f in $FILES HELLO.C; do
    n=$(basename $f)
    echo "send \"copy /v0/$n /d1/cpm68k/$n\\r\""; echo 'expect "OS9:"'
  done
  echo 'send "chd /d1/cpm68k\r"'; echo 'expect "OS9:"'
  echo 'send "cpm as68.rel -i as68init\r"'; echo 'expect "OS9:"'
  # the self test: C source -> hello.68k, run
  for c in "cpm cp68.rel -i 0: hello.c hello.i" "cpm c068.rel hello.i hello.1 hello.2 hello.3 -f" "cpm c168.rel hello.1 hello.2 hello.s" \
           "cpm as68.rel -l -u -s 0: hello.s" "cpm lo68.rel -r -u_nofloat -o hello.68k s.o hello.o clib" "cpm hello.68k" \
           "del hello.i" "del hello.1" "del hello.2" "del hello.3" "del hello.s" "del hello.o" "del AS68INIT" "del AS68INIT.O"; do
    echo "send \"$c\\r\""; echo 'expect "OS9:"'
  done
  if [ -n "$PASFILES" ]; then
    echo 'send "copy /v0/pc68 /d0/cmds/pc68\r"'; echo 'expect "OS9:"'; echo 'send "attr /d0/cmds/pc68 e pe r pr\r"'; echo 'expect "OS9:"'
    echo 'send "makdir /d1/pascal\r"'; echo 'expect "OS9:"'
    for f in $PASFILES LO68.REL; do echo "send \"copy /v0/$f /d1/pascal/$f\\r\""; echo 'expect "OS9:"'; done
    echo 'send "chd /d1/pascal\r"'; echo 'expect "OS9:"'
    echo 'send "pc68 test1\r"'; echo 'expect "OS9:"'
    echo 'send "cpm test1.68k\r"'; echo 'expect "OS9:"'
    for c in "del TEST1.ERR" "del COMNDATA.DAT" "del PASTEMP.TOK"; do echo "send \"$c\\r\""; echo 'expect "OS9:"'; done
    echo 'send "dir /d1/pascal\r"'; echo 'expect "OS9:"'
  fi
  echo 'send "dir /d1/cpm68k\r"'; echo 'expect "OS9:"'; echo 'quit'
} > "$T/s.txt"
"$ROOT/matenro" -max -m 1M -sub 68008 -rom "$SIM09/os9/os9v2.rom" -0 "$D0" -1 "$D1" -v "$T/v0" -script "$T/s.txt" 2>&1 | tr '\r' '\n' | grep -v '^$' | tee "$T/log.txt" | sed -n '/cpm hello.68k/,/del hello.i/p'
if [ -n "$PASFILES" ]; then
  grep -q "All Done" "$T/log.txt" && echo "cpm68k_d1: Pascal/MT+ compiles and runs test1.pas on the simulator: OK" || { echo "cpm68k_d1: the Pascal self test FAILED"; sed -n '/pc68 test1/,$p' "$T/log.txt" | head -20; rm -rf "$T"; exit 1; }
fi
grep -q "Hello from C on the MC68008" "$T/log.txt" && echo "cpm68k_d1: the C compiler runs on the simulator: OK" || { echo "cpm68k_d1: the self test FAILED"; sed -n '/cpm cp68/,$p' "$T/log.txt" | head -30; rm -rf "$T"; exit 1; }
rm -rf "$T"
