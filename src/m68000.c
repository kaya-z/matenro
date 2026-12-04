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
    unsigned  words;                 /* 16 bit bus accesses of the data (reads and writes) in the last step */
    uint32_t  inext;                 /* the address of the next word of the instruction stream (a read of it is not a data access) */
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
unsigned int m68k_read_memory_16(unsigned int a) { if ((a & 0xfffff) == cur->inext) cur->inext += 2; else cur->words++; return (rd8(a) << 8) | rd8(a + 1); }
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
void m68k_write_memory_16(unsigned int a, unsigned int v) { cur->words++; wr8(a, (uint8_t)(v >> 8)); wr8(a + 1, (uint8_t)v); }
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

/* The cycles of the MC68008.  Musashi counts the clocks of a 68000, whose bus is 16 bit: a bus cycle (a word) is 4 clocks.  The 68008 (and the board: FX68K
 * with the wait states of m68008_fx_sub.v) has an 8 bit bus: a word is two bus cycles, 4 clocks more.  So the clocks of an instruction are those of Musashi
 * plus 4 for every word that the 68000 moves on its bus: the data (counted by the callbacks) and the prefetch of the instruction stream.  The words that
 * the 68000 fetches: the words of the instruction when the program goes on in line (the PC); 2 after a jump (the pipeline of two words is filled again; the
 * table of the 68000 says 2 reads for BRA, Bcc taken, JMP, JSR, RTS, RTE, BSR; DBcc: 2 taken or cc true, 3 when the count is over).  Musashi's own
 * count of the words is not used: it does not read the words that an instruction skips (a Bcc.W not taken).  Checked against FX68K: tests/cyc68. */
#define DIV_BASE 0          /* clocks that come with the divide besides Cwik's count: the fetch of the opcode (checked against FX68K: tests/cyc68) */
static unsigned rd16_nc(uint32_t a) { return (rd8(a) << 8) | rd8(a + 1); }

/* the register values and the source operand of MULU / MULS / DIVU / DIVS (their time depends on the data: Musashi has a table value for DIVU / DIVS
 * and counts the steps of MULS a little differently); the source is read before the instruction runs (an I/O port as the source would be read twice) */
static unsigned reg_d(int n) { return m68k_get_reg(NULL, (m68k_register_t)(M68K_REG_D0 + n)); }
static unsigned reg_a(int n) { return m68k_get_reg(NULL, (m68k_register_t)(M68K_REG_A0 + n)); }
static unsigned src16(unsigned op, uint32_t pc0)
{
    unsigned m = (op >> 3) & 7, r = op & 7, ext;
    uint32_t ea, xn;
    switch (m) {
    case 0: return reg_d(r) & 0xffff;
    case 2: case 3: ea = reg_a(r); break;
    case 4: ea = reg_a(r) - 2; break;
    case 5: ea = reg_a(r) + (int16_t)rd16_nc(pc0 + 2); break;
    case 6:
        ext = rd16_nc(pc0 + 2);
        xn = (ext & 0x8000) ? reg_a((ext >> 12) & 7) : reg_d((ext >> 12) & 7);
        if (!(ext & 0x800)) xn = (uint32_t)(int16_t)xn;
        ea = reg_a(r) + (int8_t)ext + xn;
        break;
    default:
        if (r == 0) ea = (uint32_t)(int16_t)rd16_nc(pc0 + 2);
        else if (r == 1) ea = (rd16_nc(pc0 + 2) << 16) | rd16_nc(pc0 + 4);
        else if (r == 2) ea = pc0 + 2 + (int16_t)rd16_nc(pc0 + 2);
        else if (r == 3) {
            ext = rd16_nc(pc0 + 2);
            xn = (ext & 0x8000) ? reg_a((ext >> 12) & 7) : reg_d((ext >> 12) & 7);
            if (!(ext & 0x800)) xn = (uint32_t)(int16_t)xn;
            ea = pc0 + 2 + (int8_t)ext + xn;
        }
        else return rd16_nc(pc0 + 2);                               /* #imm */
    }
    return rd16_nc(ea);
}
static int popcount32(uint32_t x) { int c = 0; while (x) { c += x & 1; x >>= 1; } return c; }

/* DIVU / DIVS: the clocks of the divide (without the fetch of the opcode and the operand) after Jorge Cwik's analysis of the 68000 (the same as the FX68K core) */
static unsigned divu_clocks(uint32_t dividend, uint16_t divisor)
{
    unsigned mcycles = 38;
    uint32_t hdivisor = (uint32_t)divisor << 16;
    int i;
    if ((dividend >> 16) >= divisor) return 10;                      /* overflow */
    for (i = 0; i < 15; i++) {
        if ((int32_t)dividend < 0) { dividend <<= 1; dividend -= hdivisor; }
        else { dividend <<= 1; mcycles += 2; if (dividend >= hdivisor) { dividend -= hdivisor; mcycles--; } }
    }
    return mcycles * 2;
}
static unsigned divs_clocks(int32_t dividend, int16_t divisor)
{
    unsigned mcycles = 6, i;
    uint32_t adiv = dividend < 0 ? -(uint32_t)dividend : (uint32_t)dividend, adsr = divisor < 0 ? -(uint32_t)(int32_t)divisor : (uint32_t)divisor, aquot;
    if (dividend < 0) mcycles++;
    if ((adiv >> 16) >= (adsr & 0xffff)) return (mcycles + 2) * 2;   /* overflow */
    aquot = adiv / (adsr & 0xffff);
    mcycles += 55;
    if (divisor >= 0) { if (dividend >= 0) mcycles--; else mcycles++; }
    for (i = 0; i < 15; i++) { if ((int16_t)aquot >= 0) mcycles++; aquot <<= 1; }
    return mcycles * 2;
}

/* The words that the 68000 fetches for the instruction stream (the prefetch), and the clocks that Musashi and the real chip do not agree on.  The tables
 * of the 68000 (reads / writes): BRA, Bcc taken, BSR 2 reads, Bcc not taken 1 (.B) or 2 (.W), DBcc 2 (taken or cc true) or 3 (count over), JMP / JSR 2
 * (3 for xxx.L, JMP also for d8(An,Xn) and d8(PC,Xn)), RTS / RTE / RTR 2 after the pops; a jump fills the pipeline of two words again.  Musashi's own count
 * of the words is not used: it does not read the words that an instruction skips (a Bcc.W not taken).  Checked against FX68K: tests/cyc68. */
static unsigned prefetch_words(unsigned op, uint32_t pc0, uint32_t pc1, int n)
{
    if ((op & 0xf000) == 0x6000) {                                  /* BRA, BSR, Bcc */
        unsigned cc = (op >> 8) & 0xf;
        int taken = (cc <= 1) || n == 10;
        if (taken) return 2;
        return (op & 0xff) == 0 ? 2 : 1;
    }
    if ((op & 0xf0f8) == 0x50c8) return n == 14 ? 3 : 2;           /* DBcc */
    if ((op & 0xff80) == 0x4e80) {                                  /* JSR, JMP */
        unsigned m = (op >> 3) & 7, r = op & 7;
        if (m == 7 && r == 1) return 3;
        if ((op & 0xffc0) == 0x4ec0 && (m == 6 || (m == 7 && r == 3))) return 3;
        return 2;
    }
    if (op == 0x4e75 || op == 0x4e73 || op == 0x4e77) return 2;     /* RTS, RTE, RTR */
    if (pc1 > pc0 && pc1 - pc0 <= 12) return (pc1 - pc0) / 2;       /* in line */
    return 2;                                                       /* an exception (TRAP, an interrupt, ...): the vector, then the pipeline */
}

/* the clocks of the real chip over what Musashi + the words give (FX68K, tests/cyc68): reads that the 68000 does and Musashi does not (the read of a CLR,
 * the extra word of MOVEM to the registers, the second prefetch after a write to the SR / CCR and after RTR), a TAS that Musashi makes 4 clocks too long,
 * and the divide / multiply that depend on the data */
static int adjust_clocks(unsigned op, uint32_t pc0, int n)
{
    int add = 0;
    unsigned m = (op >> 3) & 7;
    if ((op & 0xff00) == 0x4200 && (op & 0xc0) != 0xc0 && m != 0) add += 4 * (int)((op >> 6) & 3);   /* CLR <ea> (not Dn): the read before the write (.B none, .W 1, .L 2 bus cycles) */
    else if ((op & 0xfb80) == 0x4880 && (op & 0x0400)) add += 4;                                     /* MOVEM <ea>,list: one more word is read */
    else if ((op & 0xffc0) == 0x4ac0 && m != 0) add -= 4;                                           /* TAS <ea> */
    else if ((op & 0xffc0) == 0x46c0 || (op & 0xffc0) == 0x44c0) add += 4;                           /* MOVE <ea>,SR / CCR */
    else if (op == 0x027c || op == 0x007c || op == 0x0a7c || op == 0x023c || op == 0x003c || op == 0x0a3c) add += 4;   /* ANDI, ORI, EORI to SR / CCR */
    else if (op == 0x4e77) add += 4;                                                                /* RTR */
    else if ((op & 0xf1f8) == 0x0140 || (op & 0xf1f8) == 0x0180 || (op & 0xf1f8) == 0x01c0) { if ((reg_d((op >> 9) & 7) & 31) < 16) add -= 2; }   /* BCHG BCLR BSET Dn,Dm */
    else if ((op & 0xfff8) == 0x0840 || (op & 0xfff8) == 0x0880 || (op & 0xfff8) == 0x08c0) { if ((rd16_nc(pc0 + 2) & 31) < 16) add -= 2; }       /* BCHG BCLR BSET #n,Dm */
    else if ((op & 0xf1c0) == 0x9080 || (op & 0xf1c0) == 0xc080 || (op & 0xf1c0) == 0x8080) { if (m <= 1 || (m == 7 && (op & 7) == 4)) add += 2; }  /* SUB.L / AND.L / OR.L to Dn from Dn, An, #imm */
    else if ((op & 0xfff8) == 0x0280) add += 2;                                                     /* ANDI.L #,Dn */
    else if ((op & 0xf1c0) == 0x80c0) {                                                             /* DIVU */
        uint32_t dvd = reg_d((op >> 9) & 7); unsigned dvs = src16(op, pc0);
        if (dvs) add += (int)divu_clocks(dvd, (uint16_t)dvs) + DIV_BASE - 140;
    }
    else if ((op & 0xf1c0) == 0x81c0) {                                                             /* DIVS */
        uint32_t dvd = reg_d((op >> 9) & 7); unsigned dvs = src16(op, pc0);
        if (dvs) add += (int)divs_clocks((int32_t)dvd, (int16_t)dvs) + DIV_BASE - 158;
    }
    else if ((op & 0xf1c0) == 0xc1c0) {                                                             /* MULS: all the transitions of the 17 bit pattern */
        unsigned x = src16(op, pc0), mus = 0, y, f = 0;
        int16_t sx = (int16_t)x;
        for (y = (uint32_t)(int32_t)sx; y; y >>= 1) if ((y & 1) != f) { mus += 2; f = 1 - f; }      /* what Musashi counted */
        add += 2 * popcount32((x ^ (x << 1)) & 0xffff) - (int)mus;
    }
    return add;
}

static int m68k_step(void *v)
{
    m68k_sub_t *c = v;
    cur = c;
    c->insns++;
    c->words = 0;
    uint32_t pc0 = m68k_get_reg(NULL, M68K_REG_PC) & 0xfffff;
    unsigned op = rd16_nc(pc0);
    int adj = adjust_clocks(op, pc0, 0);
    c->inext = pc0;
    int n = m68k_execute(1);
    if (n <= 0) n = 4;
    uint32_t pc1 = m68k_get_reg(NULL, M68K_REG_PC) & 0xfffff;
    if ((op & 0xf0f8) == 0x50c8 || (op & 0xf000) == 0x6000) adj = 0;
    return n + adj + 4 * (int)(c->words + prefetch_words(op, pc0, pc1, n));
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
    .desc = "Motorola MC68008 (Musashi core), 8.4375 MHz (FX68K on the board, 67.5 MHz / 8; the 8 bit bus of the MC68008), 1MB memory space",
    .id = 3,
    .addr_bits = 20,
    .max_hz = 8437500,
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
