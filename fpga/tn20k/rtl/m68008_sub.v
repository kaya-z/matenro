// SPDX-License-Identifier: MIT
// m68008_sub.v - the MC68008 sub CPU of the Matenro machine without a memory: ao68000 (68000 core) + an 8 bit bus + XLINK + SMMU
//
// The same ports as z80_sub.v / i8088_sub.v (the SoC plugs in one of them): the 6809 side is the register port m_* of the XLINK and the window
// port win_*; the memory of the CPU goes out through a request / acknowledge port (mem_*, one byte per access), which the SoC connects to the
// arbiter, so that an access may take any number of clocks (the core waits for ACK_I).  Design: docs/TN20K.md 2.6.
//
// The core is ao68000 (Aleksander Osman, Simplified BSD; not part of this repository: private/ao68000, made for the Gowin by tools/mk_ao68000.py,
// see CREDITS.md).  It has a 32 bit Wishbone bus (big endian: SEL_O[3] is the byte at address 4n, SEL_O[0] the byte at 4n+3).  This wrapper does
// each beat of it as up to four byte accesses, one after the other, like the 8 bit bus of a 68008.  Differences to a real 68008: the address is 20
// bits (A0..A19, as the 68008 in the 48 pin package), the core does word and long accesses at even addresses only (an odd one is an address error,
// as on a 68000), and the core fetches up to 10 bytes in a row (prefetch of the 68000: no timing of the 68008).
//
// Address map of the CPU (20 bits, through the SMMU of the XLINK as for the 8088: 128 blocks of 8 KB):
//   $00000-$FFFEF  memory
//   $FFFF0-$FFFFF  the ports $0-$F of the XLINK (byte accesses; the same ports as of the Z80 and the 8088: console $E, power $F, vector $C, ...)
// Reset: the core reads the vectors 0 (stack pointer) and 1 (program counter) at address 0 (the 6809 loads them through the window, block 0).
// Interrupts: sub_int (level, from the 6809) is level 4 (autovector 28), sub_nmi (one clock) is level 7 (autovector 31), kept until it is taken.
//   The interrupt acknowledge cycle (FC = 7) is answered with the autovector (RTY_I) at once.
module m68008_sub #(
    parameter [16:0] CLK_KHZ = 17'd67500     // clk in kHz (the core runs on clk; waits for the memory slow it down)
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
    // ---- memory port of the CPU (physical addresses, one byte)
    output reg         mem_req,              // held until mem_ack
    output reg         mem_wr,
    output reg  [20:0] mem_addr,
    output wire [20:0] mem_lk,               // the physical address of the address in a_lat, in every clock
    output reg  [7:0]  mem_wdata,
    input  wire        mem_ack,              // one clock
    input  wire [7:0]  mem_rdata,
    // ---- debug / power
    output wire        con_we,
    output wire [7:0]  con_data,
    output wire        pwr_we,
    output wire [7:0]  pwr_data,
    output wire        z80_halted,           // (the name of z80_sub: the core is blocked: a bus error in the exception processing)
    output wire [39:0] dbg_z
);
    // ------------------------------------------------------------ the core
    wire        sub_rst_n, sub_hold, sub_int, sub_nmi;
    wire        cyc, stb, we, blocked;
    wire [31:2] adr;
    wire [31:0] dat_o;
    wire [3:0]  sel;
    wire [2:0]  fc;
    reg  [31:0] dat_i;
    reg         ack, rty;
    reg  [2:0]  ipl;
    reg         core_rst_n;                  // the reset of the core: a register (the core has an asynchronous reset)
    always @(posedge clk) core_rst_n <= ~rst & sub_rst_n;

    ao68000 cpu (
        .CLK_I(clk), .reset_n(core_rst_n),
        .CYC_O(cyc), .ADR_O(adr), .DAT_O(dat_o), .DAT_I(dat_i), .SEL_O(sel), .STB_O(stb), .WE_O(we),
        .ACK_I(ack), .ERR_I(1'b0), .RTY_I(rty),
        .SGL_O(), .BLK_O(), .RMW_O(), .CTI_O(), .BTE_O(), .fc_o(fc),
        .ipl_i(ipl), .reset_o(), .blocked_o(blocked));

    assign z80_halted = blocked;
    assign sub_on     = sub_rst_n & ~sub_hold;

    // ------------------------------------------------------------ interrupts
    reg  nmi_pend;
    reg  lvl7;                               // the interrupt acknowledge of level 7 is going on
    wire iack = cyc & stb & (fc == 3'd7);
    always @(posedge clk) begin
        if (sub_nmi) nmi_pend <= 1'b1;
        else if (rty && lvl7) nmi_pend <= 1'b0;
        ipl <= nmi_pend ? 3'd7 : (sub_int ? 3'd4 : 3'd0);
    end
    always @(posedge clk) if (iack) lvl7 <= (adr[4:2] == 3'd7);

    // ------------------------------------------------------------ one beat = up to four byte accesses
    localparam [2:0] S_IDLE = 3'd0, S_SET = 3'd1, S_REQ = 3'd2, S_WAIT = 3'd3, S_NEXT = 3'd4, S_ACK = 3'd5;
    reg  [2:0]  st;
    reg  [1:0]  lane;                        // the byte of the word: 0 = address 4n (SEL_O[3], DAT [31:24])
    reg  [3:0]  sel_l;
    reg         we_l;
    reg  [19:2] adr_l;
    reg  [31:0] wd_l;
    reg  [31:0] rbuf;
    reg  [19:0] a_lat;                       // the address of the byte (the SMMU of the XLINK looks it up)
    reg  [7:0]  wbyte;
    reg         s_we;                        // one clock: the write of an I/O port, with the byte wbyte
    wire [7:0]  s_rdata, s_vec;
    wire [20:0] sub_phys;
    assign mem_lk = sub_phys;
    wire        io_sel = (a_lat[19:4] == 16'hffff);
    wire [3:0]  s_port = a_lat[3:0];

    // the next selected lane after `lane` (4 = none)
    reg [2:0] nxt;
    always @* begin
        nxt = 3'd4;
        if      (lane < 2'd1 && sel_l[2]) nxt = 3'd1;
        else if (lane < 2'd2 && sel_l[1]) nxt = 3'd2;
        else if (lane < 2'd3 && sel_l[0]) nxt = 3'd3;
    end
    reg [1:0] first;                         // the first selected lane of a new beat
    always @* begin
        first = sel[3] ? 2'd0 : sel[2] ? 2'd1 : sel[1] ? 2'd2 : 2'd3;
    end
    reg [7:0] wsel;                          // the byte to write for `lane`
    always @* begin
        case (lane)
        2'd0: wsel = wd_l[31:24];
        2'd1: wsel = wd_l[23:16];
        2'd2: wsel = wd_l[15:8];
        default: wsel = wd_l[7:0];
        endcase
    end
    wire go = ~sub_hold;

    always @(posedge clk) begin
        s_we <= 1'b0;
        ack  <= 1'b0;
        rty  <= 1'b0;
        if (rst || !core_rst_n) begin
            st <= S_IDLE; mem_req <= 1'b0; mem_wr <= 1'b0; mem_addr <= 21'd0; mem_wdata <= 8'd0; rbuf <= 32'd0; dat_i <= 32'd0;
        end else case (st)
        S_IDLE: if (cyc & stb & go) begin
            if (fc == 3'd7) begin
                rty <= 1'b1; st <= S_ACK;            // interrupt acknowledge: autovector
            end else begin
                sel_l <= sel; we_l <= we; adr_l <= adr[19:2]; wd_l <= dat_o; lane <= first; rbuf <= 32'd0;
                st <= S_SET;
            end
        end
        S_SET: begin
            a_lat <= {adr_l, lane}; wbyte <= wsel; st <= S_REQ;
        end
        S_REQ: begin
            if (io_sel) begin
                if (we_l) s_we <= 1'b1;
                else case (lane)
                    2'd0: rbuf[31:24] <= s_rdata;
                    2'd1: rbuf[23:16] <= s_rdata;
                    2'd2: rbuf[15:8]  <= s_rdata;
                    default: rbuf[7:0] <= s_rdata;
                endcase
                st <= S_NEXT;
            end else begin
                mem_req <= 1'b1; mem_wr <= we_l; mem_addr <= sub_phys; mem_wdata <= wbyte; st <= S_WAIT;
            end
        end
        S_WAIT: if (mem_ack) begin
            mem_req <= 1'b0;
            if (!mem_wr) case (lane)
                2'd0: rbuf[31:24] <= mem_rdata;
                2'd1: rbuf[23:16] <= mem_rdata;
                2'd2: rbuf[15:8]  <= mem_rdata;
                default: rbuf[7:0] <= mem_rdata;
            endcase
            st <= S_NEXT;
        end
        S_NEXT: begin
            if (nxt == 3'd4) begin
                dat_i <= rbuf; ack <= 1'b1; st <= S_ACK;
            end else begin
                lane <= nxt[1:0]; st <= S_SET;
            end
        end
        S_ACK: st <= S_IDLE;                         // ACK_I / RTY_I were given in the clock before: the core moves on at the end of this one
        default: st <= S_IDLE;
        endcase
    end

    // ------------------------------------------------------------ XLINK
    wire [7:0]  xl_rdata;
    always @(posedge clk) m_rdata <= xl_rdata;

    xlink #(.SUB_ID(8'd3), .SUB_KHZ(CLK_KHZ), .CLK_KHZ(CLK_KHZ), .SMMU_WT(1)) xl (
        .clk(clk), .rst(rst),
        .m_addr(m_addr), .m_re(m_re), .m_we(m_we), .m_wdata(m_wdata), .m_rdata(xl_rdata), .m_wait(m_wait), .m_win(m_win),
        .irq_n_o(irq_o), .firq_o(firq_o), .shr_o(),
        .sub_rst_n(sub_rst_n), .sub_hold(sub_hold), .sub_int(sub_int), .sub_nmi(sub_nmi),
        .sub_halted(blocked), .sub_clk_en(1'b1),
        .s_port(s_port), .s_re(1'b0), .s_we(s_we), .s_wdata(wbyte),
        .s_rdata(s_rdata), .s_vec(s_vec),
        .con_we(con_we), .con_data(con_data), .pwr_we(pwr_we), .pwr_data(pwr_data),
        .sub_addr(a_lat), .sub_is_z80(1'b0), .sub_phys(sub_phys),
        .win_req(win_req), .win_wr(win_wr), .win_addr(win_addr), .win_wdata(win_wdata),
        .win_ack(win_ack), .win_rdata(win_rdata));

    assign dbg_z = {8'd0, adr[19:2], 2'b00, a_lat[19:0] == 20'd0 ? 1'b0 : 1'b1, blocked, st, mem_req, mem_wr, cyc, stb, we, 1'b0, ack};
endmodule
