`ifndef CDIVV
`define CDIVV 8
`endif
// SPDX-License-Identifier: MIT
// tb_m68k_fx.v - the MC68008 sub CPU (m68008_fx_sub.v: FX68K + 8 bit bus + XLINK) with a byte memory and a small test program (no assembler needed)
// Expected console output: 41 78 78 7D AA DD (then the program enables interrupts and loops); then the 6809 side raises sub_int (level 4: handler writes 44)
// and sub_nmi (level 7: handler writes 77)
`timescale 1ns/1ps
module tb_m68k_fx;
    reg clk = 0, rst = 1;
    always #5 clk = ~clk;
    reg  [2:0] m_addr = 0; reg m_re = 0, m_we = 0; reg [7:0] m_wdata = 0;
    wire [7:0] m_rdata; wire m_wait, m_win, sub_on, irq_o, firq_o;
    wire win_req, win_wr; wire [20:0] win_addr; wire [7:0] win_wdata;
    wire mem_req, mem_wr; wire [20:0] mem_addr, mem_lk; wire [7:0] mem_wdata;
    reg  mem_ack = 0; reg [7:0] mem_rdata = 0; reg [31:0] mem_rdata32 = 0;
    parameter W32OK = 1;
    wire con_we, pwr_we, halted; wire [7:0] con_data, pwr_data; wire [39:0] dbg;
    m68008_fx_sub #(.CLK_KHZ(17'd67500), .CDIV(`CDIVV)) dut (
        .clk(clk), .rst(rst), .m_addr(m_addr), .m_re(m_re), .m_we(m_we), .m_wdata(m_wdata), .m_rdata(m_rdata), .m_wait(m_wait), .m_win(m_win),
        .sub_on(sub_on), .irq_o(irq_o), .firq_o(firq_o),
        .win_req(win_req), .win_wr(win_wr), .win_addr(win_addr), .win_wdata(win_wdata), .win_ack(1'b0), .win_rdata(8'd0),
        .mem_req(mem_req), .mem_wr(mem_wr), .mem_addr(mem_addr), .mem_lk(mem_lk), .mem_wdata(mem_wdata), .mem_ack(mem_ack), .mem_rdata(mem_rdata), .mem_rdata32(mem_rdata32), .mem_w32ok(W32OK),
        .con_we(con_we), .con_data(con_data), .pwr_we(pwr_we), .pwr_data(pwr_data), .z80_halted(halted), .dbg_z(dbg));

    // memory: 2 MB, a read or write takes 3 clocks
    reg [7:0] mem [0:2097151];
    integer nwr = 0, nrd = 0;
    reg [1:0] dly = 0;
    always @(posedge clk) begin
        mem_ack <= 1'b0;
        if (mem_req && !mem_ack) begin
            if (dly == 2'd2) begin
                dly <= 0; mem_ack <= 1'b1;
                if (mem_wr) begin mem[mem_addr] <= mem_wdata; nwr = nwr + 1; end
                else begin mem_rdata <= mem[mem_addr]; mem_rdata32 <= {mem[{mem_addr[20:2],2'd3}], mem[{mem_addr[20:2],2'd2}], mem[{mem_addr[20:2],2'd1}], mem[{mem_addr[20:2],2'd0}]}; nrd = nrd + 1; end
            end else dly <= dly + 1;
        end else dly <= 0;
    end

    // bus cycle statistics: the length of the cycles in system clocks (AS low to the next AS low)
    integer tlast = 0, tnow = 0, nas = 0; reg asq = 1;
    always @(posedge clk) begin
        tnow <= tnow + 1; asq <= dut.asn;
        if (asq && !dut.asn) begin
            if (nas < 60 && nas > 4) $display("AS %0d: dt=%0d  rw=%b uds=%b lds=%b addr=%h", nas, tnow - tlast, dut.rwn, dut.udsn, dut.ldsn, {dut.eab, 1'b0});
            tlast <= tnow; nas = nas + 1;
        end
    end

    // the console
    integer ncon = 0; reg [7:0] con [0:15];
    always @(posedge clk) if (con_we) begin con[ncon] <= con_data; ncon = ncon + 1; $display("con: %02X", con_data); end

    integer i; reg [15:0] prog [0:63]; integer np;
    task w16(input integer a, input [15:0] v); begin mem[a] = v[15:8]; mem[a+1] = v[7:0]; end endtask
    task w32(input integer a, input [31:0] v); begin w16(a, v[31:16]); w16(a+2, v[15:0]); end endtask
    task m6809(input [2:0] a, input [7:0] v); begin
        @(posedge clk); m_addr <= a; m_wdata <= v; m_we <= 1; @(posedge clk); m_we <= 0; end endtask

    initial begin
        for (i = 0; i < 2097152; i = i + 1) mem[i] = 8'h00;
        // physical block i -> $80 + i: 68k address 0 is physical $100000
        w32(32'h100000, 32'h00000800);       // initial SSP
        w32(32'h100004, 32'h00000100);       // initial PC
        np = 0;
        prog[np]=16'h13FC; np=np+1; prog[np]=16'h0041; np=np+1; prog[np]=16'h000F; np=np+1; prog[np]=16'hFFFE; np=np+1;    // move.b #$41,$FFFFE
        prog[np]=16'h23FC; np=np+1; prog[np]=16'h1234; np=np+1; prog[np]=16'h5678; np=np+1; prog[np]=16'h0000; np=np+1; prog[np]=16'h2000; np=np+1; // move.l #$12345678,$2000
        prog[np]=16'h2039; np=np+1; prog[np]=16'h0000; np=np+1; prog[np]=16'h2000; np=np+1;                                  // move.l $2000,d0
        prog[np]=16'h13C0; np=np+1; prog[np]=16'h000F; np=np+1; prog[np]=16'hFFFE; np=np+1;                                  // move.b d0,$FFFFE
        prog[np]=16'h3239; np=np+1; prog[np]=16'h0000; np=np+1; prog[np]=16'h2002; np=np+1;                                  // move.w $2002,d1
        prog[np]=16'h13C1; np=np+1; prog[np]=16'h000F; np=np+1; prog[np]=16'hFFFE; np=np+1;                                  // move.b d1,$FFFFE
        prog[np]=16'h7805; np=np+1;                                                                                          // moveq #5,d4
        prog[np]=16'hD084; np=np+1;                                                                                          // add.l d4,d0
        prog[np]=16'h13C0; np=np+1; prog[np]=16'h000F; np=np+1; prog[np]=16'hFFFE; np=np+1;                                  // move.b d0,$FFFFE
        prog[np]=16'h23FC; np=np+1; prog[np]=16'hAABB; np=np+1; prog[np]=16'hCCDD; np=np+1; prog[np]=16'h0000; np=np+1; prog[np]=16'h2002; np=np+1; // move.l #$AABBCCDD,$2002
        prog[np]=16'h1439; np=np+1; prog[np]=16'h0000; np=np+1; prog[np]=16'h2002; np=np+1;                                  // move.b $2002,d2
        prog[np]=16'h13C2; np=np+1; prog[np]=16'h000F; np=np+1; prog[np]=16'hFFFE; np=np+1;                                  // move.b d2,$FFFFE
        prog[np]=16'h1439; np=np+1; prog[np]=16'h0000; np=np+1; prog[np]=16'h2005; np=np+1;                                  // move.b $2005,d2
        prog[np]=16'h13C2; np=np+1; prog[np]=16'h000F; np=np+1; prog[np]=16'hFFFE; np=np+1;                                  // move.b d2,$FFFFE
        prog[np]=16'h46FC; np=np+1; prog[np]=16'h2000; np=np+1;                                                              // move #$2000,sr (mask 0)
        prog[np]=16'h60FE; np=np+1;                                                                                          // bra.s *
        for (i = 0; i < np; i = i + 1) w16(32'h100100 + 2*i, prog[i]);
        w32(32'h100070, 32'h00000300);       // vector 28 (level 4 autovector)
        w32(32'h10007C, 32'h00000400);       // vector 31 (level 7 autovector)
        w16(32'h100300, 16'h13FC); w16(32'h100302, 16'h0044); w16(32'h100304, 16'h000F); w16(32'h100306, 16'hFFFE);   // move.b #$44,$FFFFE
        w16(32'h100308, 16'h13FC); w16(32'h10030A, 16'h0000); w16(32'h10030C, 16'h000F); w16(32'h10030E, 16'hFFF3);   // move.b #0,$FFFF3 (port 3: clears the request)
        w16(32'h100310, 16'h4E73);                                                                                    // rte
        w16(32'h100400, 16'h13FC); w16(32'h100402, 16'h0077); w16(32'h100404, 16'h000F); w16(32'h100406, 16'hFFFE);   // move.b #$77,$FFFFE
        w16(32'h100408, 16'h4E73);                                                                                    // rte
        repeat (10) @(posedge clk); rst <= 0; repeat (4) @(posedge clk);
        m6809(3'd0, 8'h01);                  // XLINK control: run
        repeat (200000) @(posedge clk);
        m6809(3'd0, 8'h11);                  // run + interrupt enable
        m6809(3'd2, 8'h00);                  // request an interrupt of the sub CPU
        repeat (20000) @(posedge clk);
        m6809(3'd2, 8'h80);                  // NMI
        repeat (20000) @(posedge clk);
        $display("console bytes: %0d; mem writes %0d reads %0d; halted=%b", ncon, nwr, nrd, halted);
        if (ncon >= 8 && con[0]==8'h41 && con[1]==8'h78 && con[2]==8'h78 && con[3]==8'h7D && con[4]==8'hAA && con[5]==8'hDD && ncon == 8 && con[6]==8'h44 && con[7]==8'h77) $display("m68k: OK");
        else $display("m68k: FAILED");
        $finish;
    end
endmodule
