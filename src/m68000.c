/* SPDX-License-Identifier: MIT */
/*
 * m68000.c - MC68000 / MC68008 sub CPU backend of the Matenro machine (the Tang Nano 20K build SUBS=z80_68k has the MC68008)
 *
 * The CPU core is Musashi (Karl Stenerud, MIT license; not part of this repository: private/musashi_dl/src, see CREDITS.md); this file is the
 * glue to the sub CPU interface (subcpu.h).  The address space is the 1 MB of the 68008 (A0-A19); the bytes $FFFF0-$FFFFF are the ports $0-$F of the
 * cross link (as on the board: rtl/m68008_sub.v).  Interrupts: INT is level 4 (autovector 28), NMI is level 7 (autovector 31).
 * Musashi has global state: one 68000 at a time.
 */
#ifdef HAVE_M68K
#include <stdlib.h>
#include <string.h>
#include "subcpu.h"
#include "m68k.h"

typedef struct m68k_sub {
    sub_bus_t bus;
    int       int_line, nmi_line;
    uint64_t  insns;
} m68k_sub_t;

static m68k_sub_t *cur;

static void update_irq(void)
{
    m68k_set_irq(cur->nmi_line ? 7 : cur->int_line ? 4 : 0);
}

static int int_ack(int level)
{
    if (level == 7) cur->nmi_line = 0;
    update_irq();
    return M68K_INT_ACK_AUTOVECTOR;
}

static uint8_t rd8(uint32_t a)
{
    a &= 0xfffff;
    if (a >= 0xffff0) return cur->bus.io_read(cur->bus.ctx, (uint16_t)(a & 0xf));
    return cur->bus.mem_read(cur->bus.ctx, a);
}

static void wr8(uint32_t a, uint8_t v)
{
    a &= 0xfffff;
    if (a >= 0xffff0) { cur->bus.io_write(cur->bus.ctx, (uint16_t)(a & 0xf), v); return; }
    cur->bus.mem_write(cur->bus.ctx, a, v);
}

unsigned int m68k_read_memory_8(unsigned int a)  { return rd8(a); }
unsigned int m68k_read_memory_16(unsigned int a) { return (rd8(a) << 8) | rd8(a + 1); }
unsigned int m68k_read_memory_32(unsigned int a) { return ((unsigned)m68k_read_memory_16(a) << 16) | m68k_read_memory_16(a + 2); }
unsigned int m68k_read_immediate_16(unsigned int a) { return m68k_read_memory_16(a); }
unsigned int m68k_read_immediate_32(unsigned int a) { return m68k_read_memory_32(a); }
unsigned int m68k_read_pcrelative_8(unsigned int a)  { return m68k_read_memory_8(a); }
unsigned int m68k_read_pcrelative_16(unsigned int a) { return m68k_read_memory_16(a); }
unsigned int m68k_read_pcrelative_32(unsigned int a) { return m68k_read_memory_32(a); }
unsigned int m68k_read_disassembler_8(unsigned int a)  { return m68k_read_memory_8(a); }
unsigned int m68k_read_disassembler_16(unsigned int a) { return m68k_read_memory_16(a); }
unsigned int m68k_read_disassembler_32(unsigned int a) { return m68k_read_memory_32(a); }
void m68k_write_memory_8(unsigned int a, unsigned int v)  { wr8(a, (uint8_t)v); }
void m68k_write_memory_16(unsigned int a, unsigned int v) { wr8(a, (uint8_t)(v >> 8)); wr8(a + 1, (uint8_t)v); }
void m68k_write_memory_32(unsigned int a, unsigned int v) { m68k_write_memory_16(a, v >> 16); m68k_write_memory_16(a + 2, v & 0xffff); }
void m68k_write_memory_32_pd(unsigned int a, unsigned int v) { m68k_write_memory_16(a + 2, v & 0xffff); m68k_write_memory_16(a, v >> 16); }

static void *m68k_create(const sub_bus_t *bus)
{
    m68k_sub_t *c = calloc(1, sizeof *c);
    if (!c) return NULL;
    c->bus = *bus;
    cur = c;
    m68k_init();
    m68k_set_cpu_type(M68K_CPU_TYPE_68000);
    m68k_set_int_ack_callback(int_ack);
    m68k_pulse_reset();
    return c;
}

static void m68k_destroy(void *v) { if (cur == v) cur = NULL; free(v); }

static void m68k_reset(void *v)
{
    m68k_sub_t *c = v;
    cur = c;
    c->int_line = c->nmi_line = 0;
    m68k_pulse_reset();
}

static int m68k_step(void *v)
{
    m68k_sub_t *c = v;
    cur = c;
    c->insns++;
    int n = m68k_execute(1);
    return n > 0 ? n : 4;
}

static void m68k_setline(void *v, int line, int level)
{
    m68k_sub_t *c = v;
    cur = c;
    if (line == SUB_INT) c->int_line = level ? 1 : 0;
    else if (level) c->nmi_line = 1;
    update_irq();
}

static int m68k_halted(void *v) { return 0; }
static int m68k_intok(void *v) { cur = v; return (m68k_get_reg(NULL, M68K_REG_SR) & 0x700) < 0x400; }
static uint32_t m68k_pc(void *v) { cur = v; return m68k_get_reg(NULL, M68K_REG_PC) & 0xfffff; }
static uint64_t m68k_insns(void *v) { return ((m68k_sub_t *)v)->insns; }

static void m68k_dump(void *v, FILE *f)
{
    cur = v;
    fprintf(f, "PC=%06X SR=%04X SP=%08X D0=%08X D1=%08X A0=%08X A1=%08X A5=%08X A6=%08X\n", m68k_get_reg(NULL, M68K_REG_PC), m68k_get_reg(NULL, M68K_REG_SR),
            m68k_get_reg(NULL, M68K_REG_SP), m68k_get_reg(NULL, M68K_REG_D0), m68k_get_reg(NULL, M68K_REG_D1),
            m68k_get_reg(NULL, M68K_REG_A0), m68k_get_reg(NULL, M68K_REG_A1), m68k_get_reg(NULL, M68K_REG_A5), m68k_get_reg(NULL, M68K_REG_A6));
}

const sub_cpu_ops_t sub_cpu_m68k = {
    .name = "68008",
    .desc = "Motorola MC68008 (Musashi core), 54 MHz on the board, 1MB memory space",
    .id = 3,
    .addr_bits = 20,
    .max_hz = 54000000,
    .create = m68k_create,
    .destroy = m68k_destroy,
    .reset = m68k_reset,
    .step = m68k_step,
    .set_line = m68k_setline,
    .is_halted = m68k_halted,
    .int_pending_ok = m68k_intok,
    .pc = m68k_pc,
    .insn_count = m68k_insns,
    .dump = m68k_dump,
};
#endif
