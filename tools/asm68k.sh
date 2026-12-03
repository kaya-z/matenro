#!/bin/sh
# SPDX-License-Identifier: MIT
# Assemble an MC68000 source (GNU as syntax) to a flat binary for xrun.   tools/asm68k.sh FILE.s OUT.bin [LOADADDR]
# AS68K_FLAGS: more options for the assembler (e.g. --defsym VARIANT=2).  Needs binutils-m68k-linux-gnu (apt install binutils-m68k-linux-gnu).  LOADADDR default 0x100 (the load address of xrun for the MC68008).
set -e
SRC=${1:?source}; OUT=${2:?output}; ADDR=${3:-0x100}
T=$(mktemp -d)
m68k-linux-gnu-as -m68000 $AS68K_FLAGS -o "$T/a.o" "$SRC"
m68k-linux-gnu-ld -Ttext=$ADDR -e 0 --oformat=elf32-m68k -o "$T/a.elf" "$T/a.o" 2>/dev/null || m68k-linux-gnu-ld -Ttext=$ADDR -o "$T/a.elf" "$T/a.o"
m68k-linux-gnu-objcopy -O binary -j .text "$T/a.elf" "$OUT"
rm -rf "$T"
