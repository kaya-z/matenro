/* SPDX-License-Identifier: MIT */
/* cyc68sim.c (v1.0) - the cycle benchmark tests/cyc68/cyc68.s on the simulator's MC68008 (src/m68000.c, Musashi): the CPU clocks that step() reports at
 * each console byte, in the format of the RTL test (fpga/tn20k/sim: make cyc68): "MARK n clocks".  Build and compare: tests/cyc68/run.sh */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "../../src/subcpu.h"

extern const sub_cpu_ops_t sub_cpu_m68k;
static uint8_t mem[1 << 20];
static uint64_t clocks;
static int done;

static uint8_t mrd(void *c, uint32_t a) { return mem[a & 0xfffff]; }
static void mwr(void *c, uint32_t a, uint8_t v) { mem[a & 0xfffff] = v; }
static uint8_t iord(void *c, uint16_t p) { return 0xff; }
static void iowr(void *c, uint16_t p, uint8_t v)
{
    if ((p & 0xf) == 0xe) { printf("MARK %u %llu\n", v, (unsigned long long)clocks); if (v == 0xff) done = 1; }
}
static uint8_t iack(void *c) { return 0; }

int main(int argc, char **argv)
{
    sub_bus_t bus = { 0, mrd, mwr, iord, iowr, iack };
    FILE *f = fopen(argc > 1 ? argv[1] : "cyc68.bin", "rb");
    if (!f) { perror("bin"); return 1; }
    size_t n = fread(mem + 0x100, 1, 0x10000, f);
    fclose(f);
    (void)n;
    mem[0] = 0; mem[1] = 0; mem[2] = 0x30; mem[3] = 0; mem[4] = 0; mem[5] = 0; mem[6] = 0x01; mem[7] = 0;
    void *cpu = sub_cpu_m68k.create(&bus);
    sub_cpu_m68k.reset(cpu);
    if (sub_cpu_m68k.set_timing) sub_cpu_m68k.set_timing(cpu, 1);
    while (!done && clocks < 400000000ull) clocks += (uint64_t)sub_cpu_m68k.step(cpu);
    printf("cyc68: %s\n", done ? "DONE" : "TIMEOUT");
    return 0;
}
