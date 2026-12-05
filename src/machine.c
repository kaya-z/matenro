/* SPDX-License-Identifier: MIT */
/*
 * machine.c - bus, MMU, I/O dispatch, timer, RTC, raw disk, scheduler
 *
 * Matenro machine: this file is a modified copy of sim09's (sim09, MIT).  Changes: 2MB physical RAM with a
 * shared pool above `memsize`, `mainlimit`, IRQ/FIRQ as the OR of timer and cross link (machine_update_irq),
 * XLINK register decode ($FFCA-$FFCE), scheduler hook for the sub CPU, power register $A6.  See docs/DESIGN.md.
 *
 * Credits:
 *   Memory map, I/O register protocol, MMU / "CoCo like" task maps, disk
 *   command protocol and VRBF hook: sbc09 src/engine.c, src/io.c, src/v09.c
 *   (L.C. Benschop, Shinji Kono et al., GPL v2).
 *   Clock driven scheduling (a run loop that hands out cycle budgets to the
 *   CPU and advances the peripherals by the cycles actually consumed, idle
 *   skipping while the CPU is in SYNC/CWAI): modelled after MAME's device
 *   scheduler / m6809_base_device::execute_run().
 */
#define _POSIX_C_SOURCE 200809L
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <unistd.h>
#include <sys/stat.h>
#include <errno.h>

#include "machine.h"
#include "console.h"
#include "net.h"
#include "dbg.h"

static uint8_t bitbucket[8192];
static void disk_poll(machine_t *m);
static int acia_debug = -1;         /* ACIADEBUG=1: log serial port traffic to stderr */
#define ACIA_DEBUG() (acia_debug < 0 ? (acia_debug = getenv("ACIADEBUG") != NULL) : acia_debug)

/* ------------------------------------------------------------------ */
/* creation                                                            */
/* ------------------------------------------------------------------ */
machine_t *machine_create(int level2, size_t memsize)
{
    machine_t *m = calloc(1, sizeof *m);
    if (!m) return NULL;
    m->level2 = level2;
    m->clock_hz = 2000000;          /* MC68B09E: 2 MHz bus (sim09 uses 1.8432 MHz) */
    m->start_time = (long)time(NULL);
    m->timer_hz = 50;
    m->timer_irq_line = M6809_FIRQ_LINE;
    m->timer_mode = 0;
    m->realtime = 1;
    m->idle_skip = 1;
    if (level2) {
        if (memsize < 512 * 1024) memsize = 512 * 1024;
        if (memsize > 2048 * 1024) memsize = 2048 * 1024;
        m->memsize = memsize;
        m->physsize = 2048 * 1024;                /* the shared pool lives above `memsize` */
        m->mainlimit = (uint32_t)memsize;
        m->phymem = calloc(1, m->physsize + 0x2000);
        if (!m->phymem) { free(m); return NULL; }
        m->mem = m->phymem + 0x38 * 0x2000;       /* 64K window ending at block 3F */
        m->iopage = 0xff80;
        m->romstart = (uint32_t)m->physsize;      /* everything is RAM */
        m->rommemsize = (uint32_t)memsize;
    } else {
        m->mem = m->mem1;
        m->iopage = 0xe000;
        m->romstart = 0x10000;
    }
    m6809_init(&m->cpu, m, (m6809_read_fn)machine_read, (m6809_write_fn)machine_write);
    m->cpu.on_irq_ack = machine_irq_ack;
    return m;
}

static uint8_t *iomem(machine_t *m) { return m->level2 ? m->mem + 0xfe00 : m->mem1 + 0xe000; }

int machine_load_rom(machine_t *m, const char *file, long romstart)
{
    FILE *f = fopen(file, "rb");
    long len;
    if (!f) return -1;
    if (m->rom_file != file) { free(m->rom_file); m->rom_file = strdup(file); }
    m->rom_arg = romstart;
    fseek(f, 0, SEEK_END);
    len = ftell(f);
    fseek(f, 0, SEEK_SET);
    if (m->level2) {
        /* discless boot image: placed at physical $7E000, boot reads the
         * rest via the "extended ROM" blocks starting at $80000.       */
        size_t off = 0x38 * 0x2000 + 0xe000;
        if (off + len > m->memsize) {
            fprintf(stderr, "ROM image too large for %zu bytes of memory\n", m->memsize);
            fclose(f);
            return -1;
        }
        if (fread(m->mem + 0xe000, 1, len, f) != (size_t)len) { fclose(f); return -1; }
        if (romstart != 0x8000) m->romstart = (uint32_t)romstart;
        m->mem[0xff90] = 0;
        m->mem[0xffa7] = 0x3f;
    } else {
        if (romstart == 0x8000) romstart = 0x10000 - len;
        m->romstart = (uint32_t)romstart;
        if (fread(m->mem + (romstart & 0xffff), 1, len, f) != (size_t)len) { fclose(f); return -1; }
    }
    fclose(f);
    return 0;
}

/* $A7 in the power register: the same as the reset button of the board (a power cycle) */
void machine_reboot(machine_t *m)
{
    if (m->level2) memset(m->phymem, 0, m->physsize + 0x2000);
    else memset(m->mem1, 0, sizeof m->mem1);
    if (m->rom_file) machine_load_rom(m, m->rom_file, m->rom_arg);
    m->disk_async = m->disk_ien = m->disk_busy = m->disk_done = 0;
    machine_reset(m);
}

void machine_set_timer(machine_t *m, long hz, int irq_line, int mode)
{
    m->timer_hz = hz > 0 ? hz : 50;
    m->timer_irq_line = irq_line;
    m->timer_mode = mode;
    m->timer_period = (uint64_t)m->clock_hz / (uint64_t)m->timer_hz;
}

/* The time of the timer and of the clock, in cycles of the 6809: the executed cycles plus the time that the CPU was held (stall_ps, the -hw model).
 * The board's timer runs on the system clock, not on the E cycles, so that a CPU that waits for the PSRAM does not lose time (-nohw: no stall). */
static uint64_t timer_now(const machine_t *m)
{
    return m->cpu.total_cycles + (m->p6809_ps ? m->stall_ps / m->p6809_ps : 0);
}

void machine_reset(machine_t *m)
{
    uint8_t *io = iomem(m);
    (void)io;
    m->timer_period = (uint64_t)m->clock_hz / (uint64_t)m->timer_hz;
    m->p6809_ps = 1000000000000ull / (uint64_t)m->clock_hz;
    if (m->level2) m->mmu = m->mem + 0xffa0;
    m6809_reset(&m->cpu);
    if (m->xl) xlink_reset(m->xl);
    if (!(m->timer_mode & 3)) {     /* default (monitor ROM): free running timer */
        m->timer_running = 1;
        m->timer_next = timer_now(m) + m->timer_period;
    }
}

/* ------------------------------------------------------------------ */
/* address translation                                                 */
/* ------------------------------------------------------------------ */
static inline uint32_t phys_l2(machine_t *m, uint16_t a, const uint8_t *map)
{
    if ((a & 0xfe00) == 0xfe00) return 0x38u * 0x2000u + a;
    return ((uint32_t)map[a >> 13] << 13) + (a & 0x1fff);
}

uint8_t *machine_ptr(machine_t *m, uint16_t addr, const uint8_t *map)
{
    if (!m->level2) return &m->mem1[addr];
    uint32_t p = phys_l2(m, addr, map ? map : m->mmu);
    if (p >= m->mainlimit) return &bitbucket[addr & 0x1fff];
    return m->phymem + p;
}

uint8_t machine_peek_phys(machine_t *m, uint32_t p)
{
    return (m->level2 && p < m->physsize) ? m->phymem[p] : 0xff;
}

uint8_t machine_peek(machine_t *m, uint16_t a)
{
    if (!m->level2) return m->mem1[a];
    uint32_t p = phys_l2(m, a, m->mmu);
    return p < m->mainlimit ? m->phymem[p] : 0xff;
}

/* ------------------------------------------------------------------ */
/* I/O                                                                 */
/* ------------------------------------------------------------------ */
static int acia_index(int off)
{
    if (off >= 0 && off < 2) return 0;
    if (off >= 4 && off < 10) return 1 + (off - 4) / 2;
    return -1;
}

static uint8_t io_read(machine_t *m, uint16_t addr)
{
    uint8_t *io = iomem(m);
    int off = (int)addr - (int)m->iopage;
    m->io_reads++;
    if (off >= 0 && off < 0x80) {
        int ai = acia_index(off);
        if (ai >= 0 && (ai == 0 || m->acia[ai].kind)) return acia_read(m, ai, off & 1);
        /* an unconfigured network port is not there: plain memory like on the reference machine */
        if (m->xl && off >= XL_BASE && off < XL_END) return xlink_main_read(m->xl, off);
        if (off == 0x40) {                       /* the result of the disk command: reading it takes the 'done' flag */
            disk_poll(m);
            if (m->disk_done) { m->disk_done = 0; machine_update_irq(m); }
            return io[addr & 0x1ff];
        }
        if (off == 0x49) {                       /* the disk status: done, interrupt enabled, asynchronous, busy */
            disk_poll(m);
            return (uint8_t)((m->disk_done << 7) | (m->disk_ien << 6) | (m->disk_async << 1) | m->disk_busy);
        }
    }
    return io[addr & 0x1ff];
}

void do_timer_write(machine_t *m, int off, uint8_t v)
{
    uint8_t *io = iomem(m);
    uint8_t *r = io + (m->iopage & 0x1ff) + 0x30;
    if (off == 0) {
        if (v == 0x8f) {
            if (!(m->timer_mode & 2)) return;
            m->timer_running = 1;
            m->timer_next = timer_now(m) + m->timer_period;
            m->timer_pending = 0;
            machine_update_irq(m);
            r[0] = v;
        } else if (v == 0x80) {
            m->timer_running = 0;
            m->timer_pending = 0;
            machine_update_irq(m);
            r[0] = v;
        } else if (v == 0x04) {
            /* the RTC runs with the emulated time (start time of the host + cycles / clock), so that the OS-9 time agrees with
             * its ticks and sleeps also at full speed (-max); a fixed time for cross check runs */
            time_t t = m->det_icount ? (time_t)1790000000 : (time_t)(m->start_time + (long)(timer_now(m) / (uint64_t)m->clock_hz));
            struct tm tmv;
            localtime_r(&t, &tmv);
            r[1] = (uint8_t)tmv.tm_year;
            r[2] = (uint8_t)(tmv.tm_mon + 1);
            r[3] = (uint8_t)tmv.tm_mday;
            r[4] = (uint8_t)tmv.tm_hour;
            r[5] = (uint8_t)tmv.tm_min;
            r[6] = (uint8_t)tmv.tm_sec;
        } else {
            r[0] = v;
        }
    } else {
        r[off] = v;
    }
}

static void io_write(machine_t *m, uint16_t addr, uint8_t v)
{
    uint8_t *io = iomem(m);
    int off = (int)addr - (int)m->iopage;
    m->io_writes++;
    if (off >= 0 && off < 0x80) {
        int ai = acia_index(off);
        if (ai >= 0 && (ai == 0 || m->acia[ai].kind)) {
            acia_write(m, ai, off & 1, v);
            return;
        }
        if (m->xl && off >= XL_BASE && off < XL_END) { xlink_main_write(m->xl, off, v); return; }
        if (off >= 0x40 && off < 0x50) {
            if (off == 0x40) do_disk_write(m, 0, v);
            else if (off == 0x49) {
                /* (with a virtual drive (-v) the VRBF commands use the same registers: the raw disk stays synchronous) */
                m->disk_async = vdisk_in_use() ? 0 : (v & 1);
                m->disk_ien = v >> 7;
                machine_update_irq(m);
            }
            else io[addr & 0x1ff] = v;
            return;
        }
        if (off == 0x0f) {                       /* power control: $A5 = power off, $A6 (sim09 and its reboot command) or $A7 = reboot */
            if (v == 0xa5) { m->stop = 1; m->quit = 1; m->exit_code = 0; }
            if (v == 0xa6 || v == 0xa7)  m->reboot_req = 1;        /* reboot: done between two slices (machine_run) */
            return;
        }
        if (off >= 0x30 && off < 0x40) { do_timer_write(m, off - 0x30, v); return; }
        if (m->level2 && off >= 0x10 && off < 0x30) {
            if (off == 0x11) m->mmu = (v & 1) ? io + 0x1a8 : io + 0x1a0;
            io[addr & 0x1ff] = v;
            return;
        }
        if (!m->level2 && off >= 0x10 && off < 0x30) return;   /* no MMU on L1 */
        if (!m->level2) return;                                 /* L1: ignore */
    }
    io[addr & 0x1ff] = v;
}

/* FPGA wait states of the 6809 (measured on the RTL of the board, fpga/tn9k/test/timing.asm): a bus cycle that reads the
 * PSRAM takes about 10 system clocks (67.5 MHz) longer than the 36 of an E cycle, one that writes it 5; an instruction that
 * is fetched from the PSRAM costs 29 more (the fetch of the opcode stalls twice), its operand bytes nothing; the ROM and the
 * I/O page are not waited for.  The clock counts are those of the RTL; hw_clk_ps is the period of the system clock. */

/* The boards.  9k: Tang Nano 9K, the PSRAM at 67.5 MHz (measured, docs 17.4, 17.5).  20k: Tang Nano 20K as built (the read cache rcache.v
 * and the posted writes, 54 MHz): 99.5% of the reads hit, so the 6809 is almost never held (duo -1 on the RTL: 5.856 s, the machine without
 * waits: 5.852 s); the table of the bus cycles x0.002.  20k-nocache: the 20K without the cache (CACHE=0): an isolated read or write takes 12.5
 * system clocks over the 28 of an E cycle, the table x0.91 (duo -1: RTL 7.689 s, sim 7.688 s; docs 17.9).  The sub CPU's waits and the
 * contention are those of the 9K until they are measured on the 20K. */
typedef struct {
    const char *name;
    uint64_t clk_ps;                 /* period of the system clock */
    double rd, wr;                   /* isolated read / write: system clocks over the E cycle */
    double fs, rs, ws;               /* scale of the fetch / read / write of the table of bus cycles */
    uint64_t busy_clk;               /* clocks one access of the other CPU holds the memory */
    uint64_t z80_rd, z80_wr;         /* clocks the Z80 is held for a read / write */
    uint32_t e_hz;                   /* the E clock */
    uint64_t sd_rd_ps, sd_wr_ps;     /* the time of one sector read / write of the SD card (-hw): the difference between the board and the simulator, per operation */
} hw_board_t;
static const hw_board_t hw_boards[] = {
    { "9k",  14815ull, 10.4,  5.4, 1.0,  1.0,  1.0, 9ull, 27ull, 18ull, 1875000, 0ull, 0ull },
    { "20k", 18519ull, 0.1, 0.1, 0.002, 0.002, 0.002, 9ull, 27ull, 18ull, 1928571, 1300000000ull, 500000000ull },
    { "20k-nocache", 18519ull, 12.5, 12.5, 0.91, 0.91, 0.91, 9ull, 27ull, 18ull, 1928571, 1300000000ull, 500000000ull },
};
static const hw_board_t *hwb = &hw_boards[0];
int machine_set_board(const char *name)
{
    size_t i;
    for (i = 0; i < sizeof hw_boards / sizeof hw_boards[0]; i++)
        if (!strcmp(hw_boards[i].name, name)) { hwb = &hw_boards[i]; return 0; }
    return -1;
}
uint32_t machine_board_e_hz(void) { return hwb->e_hz; }
/* the 8088 clock of the board: the 20K divides 54 MHz by 7 (7.714 MHz, as the 68008); the 9K runs the part at its maximum */
uint32_t machine_board_8088_hz(uint32_t part_hz) { return !strncmp(hwb->name, "20k", 3) ? 7714285 : part_hz; }
#define HW_CLK_PS   (hwb->clk_ps)
#define HW_RD_CLK   (hwb->rd)
#define HW_WR_CLK   (hwb->wr)

/* The PSRAM does one access at a time (about 19 system clocks): an access that starts while the other CPU is in the middle
 * of one waits for it.  The accesses are remembered (the CPUs run one after the other in slices, so the other CPU's accesses
 * are in the "future" of this one's catch-up). */
#define HW_PSRAM_CLK (hwb->busy_clk)
uint64_t machine_psram_wait(machine_t *m, int who, uint64_t t)
{
    const uint64_t busy = HW_PSRAM_CLK * HW_CLK_PS;
    uint64_t t0 = t;
    int other = 1 - who, again = 1, rounds = 0;
    while (again && rounds++ < 8) {
        unsigned k, n = m->psram_n[other] < 32 ? m->psram_n[other] : 32;
        again = 0;
        for (k = 0; k < n; k++) {
            uint64_t s = m->psram_start[other][k];
            if (t < s + busy && t + busy > s) { t = s + busy; again = 1; }
        }
    }
    m->psram_start[who][m->psram_n[who]++ & 31] = t;
    return t - t0;
}

/* The Z80 (measured on the RTL, fpga/tn9k/test/timing6809.asm + zbench.asm): the clock of the Z80 is held 27 system clocks
 * (3 Z80 clocks) for each memory read, the fetch of an opcode too, and 18 (2 Z80 clocks) for each write; I/O is not waited for. */
#define HW_Z80_RD_CLK (hwb->z80_rd)
#define HW_Z80_WR_CLK (hwb->z80_wr)
uint64_t machine_hw_sub_extra(machine_t *m, uint64_t t_ps, unsigned reads, unsigned writes)
{
    uint64_t acc = 0;
    while (reads--)  acc += machine_psram_wait(m, 1, t_ps + acc) + HW_Z80_RD_CLK * HW_CLK_PS;
    while (writes--) acc += machine_psram_wait(m, 1, t_ps + acc) + HW_Z80_WR_CLK * HW_CLK_PS;
    return acc;
}

static int hw_ram(const machine_t *m, uint16_t addr)
{
    if (m->level2) return (addr & 0xfe00) != 0xfe00;            /* the ROM image is in the PSRAM too */
    return (addr & 0xfe00) != (m->iopage & 0xfe00) && addr < m->romstart;
}

/* The bus cycles of the instructions (from the RTL: src/m6809hw.h) and what they cost.  Extra system clocks over the 36 of an E
 * cycle, by kind of cycle and by whether the cycle before was a PSRAM access too (measured on the RTL for `duo -1`,
 * fpga/tn9k/test/m6809_patterns.txt and the class table in docs/DESIGN.md 17.8):
 *     fetch of the opcode   12.2 / 15.2     read 11.3 / 17.2     write 6.0 / 6.9     I/O read 11.5     no access 0 */
#include "m6809hw.h"

static const char *hw_pattern(uint16_t op, int n)
{
    size_t lo = 0, hi = M6809_NPAT;
    while (lo < hi) {
        size_t mid = (lo + hi) / 2;
        if (m6809_pat[mid].op < op || (m6809_pat[mid].op == op && m6809_pat[mid].n < n)) lo = mid + 1; else hi = mid;
    }
    if (lo < M6809_NPAT && m6809_pat[lo].op == op && m6809_pat[lo].n == n) return m6809_pat[lo].pat;
    return NULL;
}

/* the instruction before has ended: charge it for its bus cycles (called at the fetch of the next opcode) */
static void hw_settle(machine_t *m)
{
    char fb[48];
    const char *p;
    int n = (int)(m->cpu.total_cycles - m->hw_start), prev = m->hw_prevram;
    double acc = 0;
    uint64_t cont = 0, t = machine_time_ps(m);
    if (!m->hw_have || !m->hw_code_ram || n <= 0 || n > 40) { m->hw_prevram = 0; return; }
    p = hw_pattern(m->hw_op, n);
    if (!p) {                                       /* an instruction that the RTL trace did not show: F, one read, no access */
        int i;
        fb[0] = 'F';
        for (i = 1; i < n && i < 47; i++) fb[i] = (i == 1) ? 'r' : 'd';
        fb[i] = 0;
        p = fb;
    }
    for (; *p; p++) {
        double e = 0;
        int ram = 0;
        switch (*p) {
        case 'F': e = (prev ? 15.2 : 12.2) * hwb->fs; ram = 1; break;
        case 'r': e = (prev ? 17.2 : 11.3) * hwb->rs; ram = 1; break;
        case 'w': e = (prev ? 6.9 : 6.0) * hwb->ws; ram = 1; break;
        case 'i': e = 11.5; break;
        case 'j': e = 6.0; break;
        default: break;
        }
        if (ram) cont += machine_psram_wait(m, 0, t + cont + (uint64_t)(acc * (double)HW_CLK_PS));
        acc += e;
        prev = ram;
    }
    m->hw_prevram = prev;
    m->stall_ps += (uint64_t)(acc * (double)HW_CLK_PS) + cont;
}

/* code in the ROM (Level 1 test programs): the accesses to the PSRAM one by one (the microbenchmarks of docs 17.4) */
static void hw_wait(machine_t *m, int is_write)
{
    m->stall_ps += (uint64_t)((is_write ? HW_WR_CLK : HW_RD_CLK) * (double)HW_CLK_PS);
    m->stall_ps += machine_psram_wait(m, 0, machine_time_ps(m));
}

static void hw_read_hook(machine_t *m, uint16_t addr, uint8_t v)
{
    if (addr == m->cpu.insn_pc && m->cpu.insn_count != m->hw_insn) {              /* the opcode of a new instruction */
        hw_settle(m);
        m->hw_insn = m->cpu.insn_count;
        m->hw_start = m->cpu.total_cycles;
        m->hw_op = v;
        m->hw_code_ram = hw_ram(m, addr);
        m->hw_have = 1;
        return;
    }
    if (m->hw_have && m->hw_insn == m->cpu.insn_count && m->hw_op < 0x100 && (m->hw_op == 0x10 || m->hw_op == 0x11)
        && addr == (uint16_t)(m->cpu.insn_pc + 1)) {
        m->hw_op = (uint16_t)((m->hw_op << 8) | v);                                  /* the second opcode */
        return;
    }
    if (!m->hw_code_ram && hw_ram(m, addr)) hw_wait(m, 0);
}

static uint8_t machine_read_raw(machine_t *m, uint16_t addr)
{
    if (!m->level2) {
        if ((addr & 0xfe00) == (m->iopage & 0xfe00)) return io_read(m, addr);
        return m->mem1[addr];
    }
    if ((addr & 0xfe00) == 0xfe00) return io_read(m, addr);
    {
        uint32_t p = ((uint32_t)m->mmu[addr >> 13] << 13) + (addr & 0x1fff);
        return p < m->mainlimit ? m->phymem[p] : 0xff;
    }
}

uint8_t machine_read(machine_t *m, uint16_t addr)
{
    uint8_t v = machine_read_raw(m, addr);
    if (m->hw_waits) hw_read_hook(m, addr, v);
    return v;
}

void machine_write(machine_t *m, uint16_t addr, uint8_t v)
{
    if (m->hw_waits && !m->hw_code_ram && hw_ram(m, addr)) hw_wait(m, 1);
    if (m->watch_hi && addr >= m->watch_lo && addr <= m->watch_hi)
        fprintf(stderr, "WATCH write [%04X]=%02X by pc=%04X (opcode %02X) S=%04X\n", addr, v,
                m->cpu.insn_pc, m->cpu.opcode, m->cpu.s);
    if (!m->level2) {
        if ((addr & 0xfe00) == (m->iopage & 0xfe00)) { io_write(m, addr, v); return; }
        if (addr < m->romstart) m->mem1[addr] = v;
        return;
    }
    if ((addr & 0xfe00) == 0xfe00) { io_write(m, addr, v); return; }
    {
        uint32_t p = ((uint32_t)m->mmu[addr >> 13] << 13) + (addr & 0x1fff);
        if (p < m->romstart && p < m->mainlimit) m->phymem[p] = v;
    }
}

/* ------------------------------------------------------------------ */
/* raw disk + VRBF command port                                        */
/* ------------------------------------------------------------------ */
void do_disk_write(machine_t *m, int off, uint8_t cmd)
{
    uint8_t *io = iomem(m);
    uint8_t *r = io + (m->iopage & 0x1ff) + 0x40;
    int drv, ok = 0;
    long lsn;
    uint16_t buf;
    uint8_t sect[SECSIZE];
    (void)off;

    if (m->disk_busy) {                     /* a command that is under way is not disturbed */
        disk_poll(m);
        if (m->disk_busy) { if (getenv("DISKDEBUG")) fprintf(stderr, "disk command %02x ignored: busy\n", cmd); return; }
    }
    if (cmd != 0x81 && cmd != 0x55) {      /* VRBF command (0xd1..0xdd) */
        r[0] = cmd;
        do_vdisk(m, cmd);
        return;
    }
    if (m->hw_waits) m->stall_ps += (cmd == 0x81) ? hwb->sd_rd_ps : hwb->sd_wr_ps;       /* 20K at 54 MHz: a sector read 1.3 ms, a write 0.5 ms more than the simulator (copy of a file, the start of a program: measured on the board, 2026-12-05) */
    drv = r[1];
    lsn = ((long)r[2] << 16) | (r[3] << 8) | r[4];
    buf = (uint16_t)((r[5] << 8) | r[6]);
    if (getenv("DISKDEBUG")) fprintf(stderr, "disk %s drv=%d lsn=%ld buf=%04x\n", cmd == 0x81 ? "read " : "write", drv, lsn, buf);
    if (drv > 1 || !m->disk[drv]) goto error;
    if (fseek(m->disk[drv], lsn * SECSIZE, SEEK_SET) != 0) goto error;
    if (cmd == 0x81) {
        size_t n = fread(sect, 1, SECSIZE, m->disk[drv]);
        if (n < SECSIZE) memset(sect + n, 0, SECSIZE - n);
        for (int i = 0; i < SECSIZE; i++)
            *machine_ptr(m, (uint16_t)(buf + i), NULL) = sect[i];
        ok = 1;
    } else {
        for (int i = 0; i < SECSIZE; i++)
            sect[i] = *machine_ptr(m, (uint16_t)(buf + i), NULL);
        if (fwrite(sect, 1, SECSIZE, m->disk[drv]) != SECSIZE) goto error;
        fflush(m->disk[drv]);
        ok = 1;
    }
error:
    r[0] = ok ? 0 : 0xff;
    if (m->disk_async) {
        /* the data has been moved (the guest must not touch the buffer meanwhile); the command ends after the time that the board needs
         * (about 0.4 ms for a read; a write waits for the card: about 4 ms) */
        m->disk_res = r[0];
        r[0] = 0xfe;
        m->disk_busy = 1;
        m->disk_done = 0;
        m->disk_end = m->cpu.total_cycles + (cmd == 0x81 ? 800 : 7500);
        machine_update_irq(m);
    }
}

/* the end of an asynchronous command */
static void disk_poll(machine_t *m)
{
    if (m->disk_busy && m->cpu.total_cycles >= m->disk_end) {
        uint8_t *io = iomem(m);
        io[(m->iopage & 0x1ff) + 0x40] = m->disk_res;
        m->disk_busy = 0;
        m->disk_done = 1;
        machine_update_irq(m);
    }
}

/* ------------------------------------------------------------------ */
/* devices advance                                                     */
/* ------------------------------------------------------------------ */
static int acia_irq_pending(machine_t *m);

/* the IRQ / FIRQ inputs are the OR of all interrupt sources: the timer, the console ACIA and the sub CPU doorbell */
void machine_update_irq(machine_t *m)
{
    int irq = 0, firq = 0, xl;
    if (acia_irq_pending(m) || (m->disk_ien && m->disk_done)) irq = 1;
    if (m->timer_pending) { if (m->timer_irq_line == M6809_FIRQ_LINE) firq = 1; else irq = 1; }
    xl = m->xl ? xlink_main_irq(m->xl) : -1;
    if (xl == 0) irq = 1; else if (xl == 1) firq = 1;
    m6809_set_line(&m->cpu, M6809_IRQ_LINE, irq);
    m6809_set_line(&m->cpu, M6809_FIRQ_LINE, firq);
}

uint64_t machine_time_ps(const machine_t *m)
{
    return m->cpu.total_cycles * m->p6809_ps + m->stall_ps;
}

void machine_irq_ack(m6809_t *c, int line)
{
    machine_t *m = c->ctx;
    if (line == m->timer_irq_line && m->timer_pending) {
        m->timer_pending = 0;
        machine_update_irq(m);
    }
}

static void timer_fire(machine_t *m)
{
    uint8_t *io = iomem(m);
    if (ACIA_DEBUG()) fprintf(stderr, "TIMER fire at cycle %llu pc=%04x\n", (unsigned long long)m->cpu.total_cycles, m->cpu.pc);
    io[(m->iopage & 0x1ff) + 0x30] |= 0x10;
    m->timer_pending = 1;
    machine_update_irq(m);
}

static int dev_timer(machine_t *m)
{
    int changed = 0;
    uint64_t now = timer_now(m);

    if (m->det_icount) {
        /* -icount: the timer ticks every N executed instructions (idle steps count
         * too), an IRQ that finds I set is lost - this mirrors the instruction
         * counted timer of the cross check build of the reference simulator */
        uint64_t k = m->cpu.insn_count + m->cpu.idle_count + 1;
        if (m->dettype_text && m->dettype_text[m->dettype_pos] &&
            k >= m->dettype_start + m->dettype_pos * m->dettype_gap) {
            int ch = (uint8_t)m->dettype_text[m->dettype_pos++];
            if (ch == '\\' && m->dettype_text[m->dettype_pos] == 'r') { ch = '\r'; m->dettype_pos++; }
            console_rx_push(&m->acia[0], (uint8_t)ch);
        }
        if (m->timer_running && k % (uint64_t)m->det_icount == 0 && k != m->det_next) {
            m->det_next = k;
            m->timer_fire_count++;
            uint8_t *io = iomem(m);
            io[(m->iopage & 0x1ff) + 0x30] |= 0x10;
            if (!(m->cpu.cc & CC_I) || m->timer_irq_line == M6809_FIRQ_LINE) {
                m->timer_pending = 1;
                machine_update_irq(m);
            }
            changed = 1;
        }
    } else if (m->timer_running && now >= m->timer_next) {
        m->timer_next += m->timer_period;
        if (m->timer_next <= now) m->timer_next = now + m->timer_period;  /* we were stalled */
        timer_fire(m);
        changed = 1;
    }
    return changed;
}

static void dev_io(machine_t *m)
{
    if (console_script_active()) console_script_step(m);
    for (int i = 0; i < MAX_ACIA; i++)
        if (m->acia[i].kind) console_poll(m, i);
    net_poll(m);
}

int dev_tick(machine_t *m)
{
    int changed = dev_timer(m);
    dev_io(m);
    disk_poll(m);
    machine_update_irq(m);                       /* a character that came in, or whose pacing time is over */
    return changed;
}

/* ------------------------------------------------------------------ */
/* ACIA register access                                                */
/* ------------------------------------------------------------------ */
static int rx_avail(acia_t *a) { return a->rxhead != a->rxtail; }

/* RDRF: a character is there and the baud rate pacing lets the guest see it */
static int rx_ready(machine_t *m, acia_t *a)
{
    return rx_avail(a) && m->cpu.total_cycles >= a->next_rx_cycle;
}

/* the interrupt request of the console ACIA (6850): receive (RIE and RDRF) or transmit (TIE and TDRE; the transmitter of the
 * simulator is always empty).  The network ports raise none. */
static int acia_irq_pending(machine_t *m)
{
    acia_t *a = &m->acia[0];
    if (a->kind != ACIA_STDIO) return 0;
    if ((a->cr & 3) == 3) return 0;              /* master reset */
    if ((a->cr & 0x80) && rx_ready(m, a)) return 1;
    if ((a->cr & 0x60) == 0x20) return 1;
    return 0;
}

/* the cycles until the receiver of the console may raise an interrupt: 0 = none to wait for */
static uint64_t acia_irq_wait(machine_t *m)
{
    acia_t *a = &m->acia[0];
    if (a->kind != ACIA_STDIO || (a->cr & 0x83) == 0x03 || !(a->cr & 0x80) || !rx_avail(a)) return 0;
    return m->cpu.total_cycles >= a->next_rx_cycle ? 0 : a->next_rx_cycle - m->cpu.total_cycles;
}

uint8_t acia_read(machine_t *m, int idx, int reg)
{
    acia_t *a = &m->acia[idx];
    if (!a->kind) return reg ? 0 : 0x02;
    if (!rx_avail(a)) console_poll(m, idx);
    if (reg == 0) {
        /* status: RDRF only once the baud rate pacing allows the next character */
        uint8_t st = 0x02;                       /* TDRE always set     */
        if (rx_ready(m, a)) st |= 0x01;          /* RDRF                */
        if (a->kind == ACIA_STDIO && acia_irq_pending(m)) st |= 0x80;   /* IRQ */
        if (a->kind == ACIA_NET) st |= net_status_bits(m, idx);
        if (a->kind == ACIA_STDIO) a->last_rx = st & 3;   /* like the reference: an empty data register returns the last status */
        return st;
    }
    /* data: a waiting character is always delivered - what the status register
     * announced must still be there when the guest reads the data register */
    if (rx_avail(a)) {
        a->last_rx = a->rxq[a->rxtail];
        if (ACIA_DEBUG()) fprintf(stderr, "acia%d rx %02x at cycle %llu pc=%04x\n", idx, a->last_rx,
                                         (unsigned long long)m->cpu.total_cycles, m->cpu.insn_pc);
        a->rxtail = (a->rxtail + 1) % sizeof a->rxq;
        a->next_rx_cycle = m->cpu.total_cycles + a->baud_cycles;
        if (idx == 0) machine_update_irq(m);
    } else if (a->kind == ACIA_NET) {
        net_hup_ack(m, idx);                  /* reading an empty data register acks HUP */
    }
    return (uint8_t)a->last_rx;
}

void acia_write(machine_t *m, int idx, int reg, uint8_t v)
{
    acia_t *a = &m->acia[idx];
    if (!a->kind) return;
    if (reg == 0) {                              /* control register: the interrupts of the console */
        if (ACIA_DEBUG()) fprintf(stderr, "acia%d ctl %02x at cycle %llu pc=%04x\n", idx, v, (unsigned long long)m->cpu.total_cycles, m->cpu.insn_pc);
        if (idx == 0 && a->kind == ACIA_STDIO) {
            a->cr = (v & 3) == 3 ? 3 : v;        /* master reset: the interrupts are off until the next write */
            machine_update_irq(m);
        }
        return;
    }
    if (ACIA_DEBUG()) {
        uint16_t sp = m->cpu.s;
        fprintf(stderr, "acia%d tx %02x at cycle %llu pc=%04x s=%04x stack:", idx, v,
                (unsigned long long)m->cpu.total_cycles, m->cpu.insn_pc, sp);
        for (int i = 0; i < 12; i += 2)
            fprintf(stderr, " %02x%02x", machine_peek(m, (uint16_t)(sp + i)), machine_peek(m, (uint16_t)(sp + i + 1)));
        fprintf(stderr, " D.Proc=%02x%02x\n", machine_peek(m, 0x4b), machine_peek(m, 0x4c));
    }
    console_tx(m, idx, v);
}

/* ------------------------------------------------------------------ */
/* run loop                                                            */
/* ------------------------------------------------------------------ */
static uint64_t host_ns(void)
{
    struct timespec ts;
    clock_gettime(CLOCK_MONOTONIC, &ts);
    return (uint64_t)ts.tv_sec * 1000000000ull + (uint64_t)ts.tv_nsec;
}

static int needs_hooks(machine_t *m)
{
    return m->trace || m->step_mode || m->nbrk || m->det_icount || dbg_os9trace;
}

/* number of cycles until the next device event (or 'slice' if none) */
static uint64_t cycles_to_event(machine_t *m, uint64_t slice)
{
    uint64_t now = m->cpu.total_cycles;
    uint64_t lim = slice;
    if (m->timer_running && !m->det_icount) {
        uint64_t tn = timer_now(m);
        uint64_t d = m->timer_next > tn ? m->timer_next - tn : 1;
        if (d < lim) lim = d;
    }
    uint64_t w = acia_irq_wait(m);
    if (w && w < lim) lim = w;
    if (m->disk_busy) {                          /* the end of the asynchronous disk command */
        uint64_t d = m->disk_end > now ? m->disk_end - now : 1;
        if (d < lim) lim = d;
    }
    return lim ? lim : 1;
}

int machine_run(machine_t *m, uint64_t max_cycles)
{
    static uint64_t host_t0;
    static uint64_t cyc_t0;
    uint64_t start = m->cpu.total_cycles;
    uint64_t stop_at = max_cycles ? start + max_cycles : 0;

    if (!host_t0) { host_t0 = host_ns(); cyc_t0 = m->cpu.total_cycles; }
    m->stop = 0;

    while (!m->stop) {
        uint64_t budget = cycles_to_event(m, 1000);
        if (m->xl && xlink_active(m->xl) && budget > (uint64_t)m->xl->quantum) budget = (uint64_t)m->xl->quantum;
        if (stop_at && m->cpu.total_cycles + budget > stop_at)
            budget = stop_at > m->cpu.total_cycles ? stop_at - m->cpu.total_cycles : 1;

        if (m6809_is_waiting(&m->cpu) && !m->cpu.line[M6809_RESET_LINE]) {
            /* idle: nothing can happen before the next timer tick or a
             * host event; skip time instead of spinning */
            int irq = m->cpu.nmi_pending || m->cpu.line[M6809_IRQ_LINE] || m->cpu.line[M6809_FIRQ_LINE];
            if (!irq && m->idle_skip && !m->det_icount) {
                uint64_t skip = cycles_to_event(m, 20000);
                if (m->xl && xlink_active(m->xl) && skip > (uint64_t)m->xl->quantum) skip = (uint64_t)m->xl->quantum;
                if (m->net_active && !m->realtime) {   /* peers answer in host time: do not run ahead */
                    uint64_t ms = (uint64_t)m->clock_hz / 1000;
                    if (skip > ms) skip = ms;
                    console_wait(m, 1000);
                }
                m->cpu.total_cycles += skip;
                dev_tick(m);
                if (m->xl) xlink_catch_up(m->xl);
                if (m->realtime) {
                    uint64_t target = host_t0 + (m->cpu.total_cycles - cyc_t0) * 1000000000ull / (uint64_t)m->clock_hz;
                    uint64_t now = host_ns();
                    if (target > now) console_wait(m, (long)((target - now) / 1000));
                }
                if (console_escape) { dbg_escape(m); }
                if (stop_at && m->cpu.total_cycles >= stop_at) break;
                continue;
            }
        }

        if (needs_hooks(m)) {
            uint64_t n = 0;
            while (n < budget && !m->stop) {
                if (dbg_before_insn(m)) { m->stop = 1; break; }
                if (m->max_count && m->cpu.insn_count + m->cpu.idle_count >= m->max_count) { m->stop = 1; if (getenv("MAXMON")) m->want_monitor = 1; else m->quit = 1; break; }
                n += (uint64_t)m6809_step(&m->cpu);
                if (m->det_icount) dev_timer(m);
            }
        } else {
            m6809_run(&m->cpu, (int)budget);
        }
        dev_tick(m);
        if (m->xl) xlink_catch_up(m->xl);
        if (m->reboot_req) { m->reboot_req = 0; machine_reboot(m); }

        if (m->realtime && m->cpu.state == M6809_RUN) {
            uint64_t target = host_t0 + (m->cpu.total_cycles - cyc_t0) * 1000000000ull / (uint64_t)m->clock_hz;
            uint64_t now = host_ns();
            if (target > now + 200000) console_wait(m, (long)((target - now) / 1000));
            else if (now > target + 500000000ull) { host_t0 = now; cyc_t0 = m->cpu.total_cycles; }
        }
        if (console_escape) dbg_escape(m);
        if (console_script_active() && console_script_status() != 0) break;
        if (stop_at && m->cpu.total_cycles >= stop_at) break;
    }
    return m->exit_code;
}
