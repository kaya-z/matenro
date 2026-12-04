// SPDX-License-Identifier: MIT
// m68008_fx_sub.v (v1.2) - the MC68008 sub CPU of the Matenro machine without a memory: FX68K (68000 core, cycle exact) + an 8 bit bus + XLINK + SMMU
//
// The same ports as m68008_sub.v (the ao68000 version) and z80_sub.v / i8088_sub.v: the 6809 side is the register port m_* of the XLINK and the window
// port win_*; the memory of the CPU goes out through a request / acknowledge port (mem_*, one byte per request), which the SoC connects to the
// arbiter.  Added for FX68K: mem_rdata32 / mem_w32ok, the 32 bit word of a wide read of the read cache (see below).  Design: docs/TN20K.md 2.6.3.
//
// The core is FX68K (Jorge Cwik, GPL v3; not part of this repository: private/fx68k, see CREDITS.md).  It is a 68000 with a 16 bit bus, and it runs
// at the clock of a real chip: one CPU clock = CDIV clocks of the system (54 MHz / 7 = 7.714 MHz; the core gets the two phase enables enPhi1 and
// enPhi2, CDIV / 2 clocks apart).  To get the cycles of a 68008 (8 bit bus: a word is two bus cycles of 4 clocks), every access with both strobes
// (UDS and LDS: a word, and each half of a long) is held for WWAIT more CPU clocks by DTACK.  A byte access is 4 clocks, as on the 68008.
//   (Differences to a real 68008: the address is 20 bits, as in the 48 pin package; the core does word and long accesses at even addresses only, an
//    odd one is an address error, as on a 68000; the prefetch is the one of the 68000: two words, not the one byte queue of the 68008.)
//
// The wide read.  The read cache of the SoC (rcache.v, 4 byte lines) gives the whole 32 bit word of a hit, and a miss reads the whole word from the SDRAM
// (a wide read); so a word read (UDS and LDS) of the core is ONE request of the memory port, not two: the SoC answers it with mem_w32ok = 1 and the word
// in mem_rdata32 (the byte of mem_rdata is the byte of the requested address).  A word (2 bytes at an even address) is always in one 32 bit word and in one
// block of the SMMU.  Where the SoC has no word (the shared RAM, the picture: mem_w32ok = 0) the second byte is read with a request of its own, as the
// ao68000 version does for all bytes.  The 68000 fetches a long as two words, so the second word of a line is a hit of the cache at once.
//
// Writes are posted: the data and the strobes of the core (valid from the third CPU clock of the cycle: so a byte write takes 5 CPU clocks, one
// more than on the real chip, which knows the size of a write by the instruction, not by UDS / LDS) are taken, DTACK is given at the time of a byte write of a
// 68008, and the request(s) to the memory go on in the background; the next bus cycle waits until they are done (the memory is never read before a
// write to it has been made).  So a write does not wait for the SDRAM (15 clocks a byte) as long as the CPU clock is slower than that.
//
// Address map of the CPU (20 bits, through the SMMU of the XLINK as for the 8088: 128 blocks of 8 KB):
//   $00000-$FFFEF  memory
//   $FFFF0-$FFFFF  the ports $0-$F of the XLINK (byte accesses; the same ports as of the Z80 and the 8088: console $E, power $F, vector $C, ...)
// Reset: the core reads the vectors 0 (stack pointer) and 1 (program counter) at address 0 (the 6809 loads them through the window, block 0).
// Interrupts: sub_int (level, from the 6809) is level 4 (autovector 28), sub_nmi (one clock) is level 7 (autovector 31), kept until it is taken.
//   The interrupt acknowledge cycle (FC = 7) is answered with VPA (autovector) as on the 68000 (the core waits for the E clock).
module m68008_fx_sub #(
    parameter [16:0] CLK_KHZ = 17'd67500,    // clk in kHz
    parameter        CDIV    = 8,            // system clocks per CPU clock (4 or more; odd: the two phases are CDIV/2 and CDIV-CDIV/2 clocks apart): 54 MHz / 7 = 7.714 MHz
    parameter        WWAIT   = 4             // extra CPU clocks of a word access (the second byte of the 8 bit bus: 4)
) (
    input  wire        clk,
    input  wire        rst,                  // synchronous, high
    // ---- 6809 side (XLINK registers)
    input  wire [2:0]  m_addr,
    input  wire        m_re,
    input  wire        m_we,
    input  wire [7:0]  m_wdata,
    output reg  [7:0]  m_rdata,              // one clock late
    output wire        m_wait,
    output wire        m_win,
    output wire        sub_on,               // the CPU is enabled: out of reset and not held
    output wire        irq_o,
    output wire        firq_o,
    // ---- window to the physical memory (served by the SoC)
    output wire        win_req,
    output wire        win_wr,
    output wire [20:0] win_addr,
    output wire [7:0]  win_wdata,
    input  wire        win_ack,
    input  wire [7:0]  win_rdata,
    // ---- memory port of the CPU (physical addresses, one byte; a read may come back as a whole 32 bit word)
    output reg         mem_req,              // held until mem_ack
    output reg         mem_wr,
    output reg  [20:0] mem_addr,
    output wire [20:0] mem_lk,               // the physical address of the address in a_lat, in every clock
    output reg  [7:0]  mem_wdata,
    input  wire        mem_ack,              // one clock
    input  wire [7:0]  mem_rdata,
    input  wire [31:0] mem_rdata32,          // with mem_ack of a read: the 32 bit word of mem_addr (byte 4n in [7:0]), if mem_w32ok
    input  wire        mem_w32ok,
    // ---- debug / power
    output wire        con_we,
    output wire [7:0]  con_data,
    output wire        pwr_we,
    output wire [7:0]  pwr_data,
    output wire        z80_halted,           // (the name of z80_sub: the core is halted: a double bus fault)
    output wire [39:0] dbg_z
);
    // ------------------------------------------------------------ the clock enables of the core
    wire sub_rst_n, sub_hold, sub_int, sub_nmi;
    reg  [3:0] dv;
    reg        go;                           // the core runs (changes at a CPU clock boundary only: enPhi1 and enPhi2 keep alternating)
    always @(posedge clk) begin
        dv <= (dv == CDIV - 1) ? 4'd0 : dv + 4'd1;
        if (dv == 4'd0) go <= ~sub_hold;
    end
    wire en1 = go && (dv == CDIV - 1);
    wire en2 = go && (dv == CDIV / 2 - 1);

    // ------------------------------------------------------------ the core
    wire        asn, rwn, udsn, ldsn, fc0, fc1, fc2, haltedn, e_out, vmasn;
    wire [15:0] edb_o;
    wire [23:1] eab;
    reg  [15:0] edb_i;
    reg         dtackn, vpan;
    reg  [2:0]  ipln;                        // the interrupt level, active low
    reg         core_rst;                    // the reset of the core: a register
    always @(posedge clk) core_rst <= rst | ~sub_rst_n;
    wire [2:0]  fc = {fc2, fc1, fc0};

    fx68k cpu (
        .clk(clk), .HALTn(1'b1), .extReset(core_rst), .pwrUp(core_rst), .enPhi1(en1), .enPhi2(en2),
        .eRWn(rwn), .ASn(asn), .LDSn(ldsn), .UDSn(udsn), .E(e_out), .VMAn(vmasn),
        .FC0(fc0), .FC1(fc1), .FC2(fc2), .BGn(), .oRESETn(), .oHALTEDn(haltedn),
        .DTACKn(dtackn), .VPAn(vpan), .BERRn(1'b1), .BRn(1'b1), .BGACKn(1'b1),
        .IPL0n(ipln[0]), .IPL1n(ipln[1]), .IPL2n(ipln[2]), .iEdb(edb_i), .oEdb(edb_o), .eab(eab));

    assign z80_halted = ~haltedn;
    assign sub_on     = sub_rst_n & ~sub_hold;

    // ------------------------------------------------------------ interrupts
    reg  nmi_pend;
    wire iack = ~asn & (fc == 3'd7);
    always @(posedge clk) begin
        if (!sub_rst_n) nmi_pend <= 1'b0;                       // an NMI from before the start of the program is not kept (the first run after the load took it: Exception 1F)
        else if (sub_nmi) nmi_pend <= 1'b1;
        else if (iack && eab[3:1] == 3'd7) nmi_pend <= 1'b0;
        ipln <= nmi_pend ? 3'b000 : (sub_int ? ~3'd4 : 3'b111);
        vpan <= ~iack;
    end

    // ------------------------------------------------------------ the bus cycle
    // tcnt: the CPU clocks since AS went low (the DTACK of a word access is held back by tcnt)
    reg  [3:0]  tcnt;
    always @(posedge clk) begin
        if (asn) tcnt <= 4'd0;
        else if (en2 && tcnt != 4'd15) tcnt <= tcnt + 4'd1;
    end

    localparam [2:0] S_IDLE = 3'd0, S_WD = 3'd1, S_SET = 3'd2, S_REQ = 3'd3, S_WAIT = 3'd4, S_NEXT = 3'd5;
    reg  [2:0]  st;
    reg         seen;                        // this bus cycle has been taken
    reg         as_used;                     // a cycle has been taken since AS went low (a read-modify-write keeps AS low: TAS: a read, then a write)
    reg         wr_c, u_c, l_c;              // the cycle: write, the even byte (UDS), the odd byte (LDS)
    reg  [19:1] adr_l;
    reg         lane;                        // the byte: 0 = even address (the high byte of the word)
    reg  [15:0] wd;
    reg  [15:0] rw;                          // the read word (even byte in [15:8])
    reg         got2;                        // the word came back whole: the second byte is in rw already
    reg         ready;                       // the data are there (a read) / the data are taken (a write)
    reg  [19:0] a_lat;
    reg  [7:0]  wbyte;
    reg         s_we;
    wire [7:0]  s_rdata, s_vec;
    wire [20:0] sub_phys;
    assign mem_lk = sub_phys;
    wire        io_sel = (adr_l[19:4] == 16'hffff);
    wire        wide   = !wr_c && u_c && l_c && !io_sel;
    wire        newcyc = !asn && !iack && !seen && (!as_used || !rwn);        // (after a read with AS still low: only the write of a TAS)
    wire        both   = u_c & l_c;
    localparam  WBASE  = 1;                  // the CPU clocks after AS, from where one more clock is one wait state (measured: tb_m68k_fx.v)

    wire [31:0] w32 = mem_rdata32;
    wire [15:0] w16 = adr_l[1] ? {w32[23:16], w32[31:24]} : {w32[7:0], w32[15:8]};   // {even byte, odd byte}

    always @(posedge clk) begin
        s_we <= 1'b0;
        if (asn) begin seen <= 1'b0; ready <= 1'b0; as_used <= 1'b0; end
        else if (as_used && !wr_c && ready && udsn && ldsn) begin seen <= 1'b0; ready <= 1'b0; end      // the read of a read-modify-write is over, AS is still low
        if (core_rst) begin
            st <= S_IDLE; mem_req <= 1'b0; mem_wr <= 1'b0; mem_addr <= 21'd0; mem_wdata <= 8'd0; seen <= 1'b0; ready <= 1'b0; as_used <= 1'b0;
        end else case (st)
        S_IDLE: if (newcyc) begin
            seen <= 1'b1; as_used <= 1'b1; wr_c <= ~rwn; u_c <= ~udsn; l_c <= ~ldsn; adr_l <= eab[19:1]; got2 <= 1'b0;
            lane <= udsn;                    // the first byte: the even one if UDS, else the odd one
            st <= rwn ? S_SET : S_WD;
        end
        S_WD: if (!udsn || !ldsn) begin       // the data and the strobes of a write are valid from the third CPU clock (a read has the strobes with AS)
            wd <= edb_o; u_c <= ~udsn; l_c <= ~ldsn; lane <= udsn; ready <= 1'b1; st <= S_SET;
        end
        S_SET: begin
            a_lat <= {adr_l, lane}; wbyte <= lane ? wd[7:0] : wd[15:8]; st <= S_REQ;
        end
        S_REQ: begin
            if (io_sel) begin
                if (wr_c) s_we <= 1'b1;
                else if (lane) rw[7:0] <= s_rdata; else rw[15:8] <= s_rdata;
                st <= S_NEXT;
            end else begin
                mem_req <= 1'b1; mem_wr <= wr_c; mem_addr <= sub_phys; mem_wdata <= wbyte; st <= S_WAIT;
            end
        end
        S_WAIT: if (mem_ack) begin
            mem_req <= 1'b0;
            if (!mem_wr) begin
                if (wide && mem_w32ok) begin rw <= w16; got2 <= 1'b1; end
                else if (lane) rw[7:0] <= mem_rdata; else rw[15:8] <= mem_rdata;
            end
            st <= S_NEXT;
        end
        S_NEXT: begin
            if (!lane && l_c && u_c && !got2) begin lane <= 1'b1; st <= S_SET; end   // the odd byte of the word
            else begin
                if (!wr_c) ready <= 1'b1;
                st <= S_IDLE;
            end
        end
        default: st <= S_IDLE;
        endcase
    end

    // DTACK: a byte access is answered as soon as the data are there, a word access WWAIT CPU clocks later (the 8 bit bus).  On a real chip DTACK is
    // sampled at the falling edge of S4 (the 3rd clock after AS); what the memory needs beyond that is a wait state.
    wire dt_ok = ready && !iack && (!both || tcnt >= WBASE + WWAIT);
    always @(posedge clk) begin
        dtackn <= ~(dt_ok && !asn);
        edb_i  <= (u_c && l_c) ? rw : u_c ? {rw[15:8], rw[15:8]} : {rw[7:0], rw[7:0]};
    end

    // ------------------------------------------------------------ XLINK
    wire [7:0]  xl_rdata;
    always @(posedge clk) m_rdata <= xl_rdata;

    xlink #(.SUB_ID(8'd3), .SUB_KHZ(CLK_KHZ / CDIV), .CLK_KHZ(CLK_KHZ), .SMMU_WT(1)) xl (
        .clk(clk), .rst(rst),
        .m_addr(m_addr), .m_re(m_re), .m_we(m_we), .m_wdata(m_wdata), .m_rdata(xl_rdata), .m_wait(m_wait), .m_win(m_win),
        .irq_n_o(irq_o), .firq_o(firq_o), .shr_o(),
        .sub_rst_n(sub_rst_n), .sub_hold(sub_hold), .sub_int(sub_int), .sub_nmi(sub_nmi),
        .sub_halted(z80_halted), .sub_clk_en(en2),
        .s_port(a_lat[3:0]), .s_re(1'b0), .s_we(s_we), .s_wdata(wbyte),
        .s_rdata(s_rdata), .s_vec(s_vec),
        .con_we(con_we), .con_data(con_data), .pwr_we(pwr_we), .pwr_data(pwr_data),
        .sub_addr(a_lat), .sub_is_z80(1'b0), .sub_phys(sub_phys),
        .win_req(win_req), .win_wr(win_wr), .win_addr(win_addr), .win_wdata(win_wdata),
        .win_ack(win_ack), .win_rdata(win_rdata));

    assign dbg_z = {8'd0, eab[19:2], 2'b00, 1'b0, z80_halted, st, mem_req, mem_wr, ~asn, ~udsn, ~ldsn, ~rwn, ~dtackn};
endmodule
