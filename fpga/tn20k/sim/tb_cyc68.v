`ifndef CDIVV
`define CDIVV 8
`endif
// SPDX-License-Identifier: MIT
// tb_cyc68.v (v1.0) - the cycle benchmark tests/cyc68/cyc68.s on m68008_fx_sub.v (FX68K): the CPU clocks (the clock enable of the core, enPhi2) at each
// console byte; the memory answers in 3 clocks (like a hit of the read cache), the words as a whole (mem_w32ok).  make -C sim cyc68
`timescale 1ns/1ps
module tb_cyc68;
    reg clk = 0, rst = 1;
    always #5 clk = ~clk;
    reg  [2:0] m_addr = 0; reg m_re = 0, m_we = 0; reg [7:0] m_wdata = 0;
    wire [7:0] m_rdata; wire m_wait, m_win, sub_on, irq_o, firq_o;
    wire win_req, win_wr; wire [20:0] win_addr; wire [7:0] win_wdata;
    wire mem_req, mem_wr; wire [20:0] mem_addr, mem_lk; wire [7:0] mem_wdata;
    reg  mem_ack = 0; reg [7:0] mem_rdata = 0; reg [31:0] mem_rdata32 = 0;
    wire con_we, pwr_we, halted; wire [7:0] con_data, pwr_data; wire [39:0] dbg;
    m68008_fx_sub #(.CLK_KHZ(17'd67500), .CDIV(`CDIVV)) dut (
        .clk(clk), .rst(rst), .m_addr(m_addr), .m_re(m_re), .m_we(m_we), .m_wdata(m_wdata), .m_rdata(m_rdata), .m_wait(m_wait), .m_win(m_win),
        .sub_on(sub_on), .irq_o(irq_o), .firq_o(firq_o),
        .win_req(win_req), .win_wr(win_wr), .win_addr(win_addr), .win_wdata(win_wdata), .win_ack(1'b0), .win_rdata(8'd0),
        .mem_req(mem_req), .mem_wr(mem_wr), .mem_addr(mem_addr), .mem_lk(mem_lk), .mem_wdata(mem_wdata), .mem_ack(mem_ack), .mem_rdata(mem_rdata),
        .mem_rdata32(mem_rdata32), .mem_w32ok(1'b1),
        .con_we(con_we), .con_data(con_data), .pwr_we(pwr_we), .pwr_data(pwr_data), .z80_halted(halted), .dbg_z(dbg));

    reg [7:0] mem [0:2097151];
    reg [1:0] dly = 0;
    always @(posedge clk) begin
        mem_ack <= 1'b0;
        if (mem_req && !mem_ack) begin
            if (dly == 2'd2) begin
                dly <= 0; mem_ack <= 1'b1;
                if (mem_wr) mem[mem_addr] <= mem_wdata;
                else begin mem_rdata <= mem[mem_addr]; mem_rdata32 <= {mem[{mem_addr[20:2],2'd3}], mem[{mem_addr[20:2],2'd2}], mem[{mem_addr[20:2],2'd1}], mem[{mem_addr[20:2],2'd0}]}; end
            end else dly <= dly + 1;
        end else dly <= 0;
    end

    integer ticks = 0;
    always @(posedge clk) if (dut.en2) ticks = ticks + 1;
    reg [7:0] prog [0:65535];
    integer i, n;
    always @(posedge clk) if (con_we) begin
        $display("MARK %0d %0d", con_data, ticks);
        if (con_data == 8'hFF) begin $display("cyc68: DONE"); $finish; end
    end
    task m6809(input [2:0] a, input [7:0] v); begin @(posedge clk); m_addr <= a; m_wdata <= v; m_we <= 1; @(posedge clk); m_we <= 0; end endtask
    initial begin
        for (i = 0; i < 2097152; i = i + 1) mem[i] = 8'h00;
        $readmemh("cyc68.hex", prog);
        for (i = 0; i < 65536; i = i + 1) mem[32'h100100 + i] = prog[i];
        mem[32'h100000] = 0; mem[32'h100001] = 0; mem[32'h100002] = 8'h30; mem[32'h100003] = 0;          // SSP $3000
        mem[32'h100004] = 0; mem[32'h100005] = 0; mem[32'h100006] = 8'h01; mem[32'h100007] = 0;          // PC $100
        repeat (10) @(posedge clk); rst <= 0; repeat (4) @(posedge clk);
        m6809(3'd0, 8'h01);
        repeat (400000000) @(posedge clk);
        $display("cyc68: TIMEOUT"); $finish;
    end
endmodule
