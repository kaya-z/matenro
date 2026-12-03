// SPDX-License-Identifier: MIT
// top.v - ao68000 alone on the GW2AR-18 (docs/TN20K.md 2.6): the core, a 4 KB Wishbone RAM (32 bit, byte lanes) and 6 LEDs that show the bus, so that the core is
// not optimised away.  For the resources and the Fmax of the core only; the clock is the 27 MHz crystal through a PLL (the clock of the SoC is made like this).
module top (
    input  wire       sys_clk,
    input  wire       s1,
    output wire [5:0] led
);
    wire clk;
    wire locked;
    // 27 MHz -> CLK_MHZ (the PLL of the SoC: 27 * 2 = 54 MHz)
    rPLL #(.FCLKIN("27"), .IDIV_SEL(0), .FBDIV_SEL(1), .ODIV_SEL(16), .DEVICE("GW2AR-18C")) pll (
        .CLKIN(sys_clk), .CLKOUT(clk), .LOCK(locked), .CLKOUTP(), .CLKOUTD(), .CLKOUTD3(), .RESET(1'b0), .RESET_P(1'b0),
        .CLKFB(1'b0), .FBDSEL(6'd0), .IDSEL(6'd0), .ODSEL(6'd0), .PSDA(4'd0), .DUTYDA(4'd0), .FDLY(4'd0));
    reg [3:0] rs = 4'd0;
    always @(posedge clk) rs <= {rs[2:0], locked & ~s1};
    wire reset_n = rs[3];

    wire        cyc, stb, we, ack;
    wire [31:2] adr;
    wire [31:0] dato, dati;
    wire [3:0]  sel;
    wire [2:0]  fc;
    wire        rst_o, blocked;
    ao68000 cpu (.CLK_I(clk), .reset_n(reset_n), .CYC_O(cyc), .ADR_O(adr), .DAT_O(dato), .DAT_I(dati), .SEL_O(sel), .STB_O(stb), .WE_O(we),
                 .ACK_I(ack), .ERR_I(1'b0), .RTY_I(1'b0), .SGL_O(), .BLK_O(), .RMW_O(), .CTI_O(), .BTE_O(), .fc_o(fc),
                 .ipl_i(3'd0), .reset_o(rst_o), .blocked_o(blocked));

    // the memory: 1 K words of 32 bit, the data of the bus read from a registered port (an answer one clock after the request)
    reg [7:0] m0 [0:1023], m1 [0:1023], m2 [0:1023], m3 [0:1023];
    reg [31:0] q;
    reg        ackr;
    wire [9:0] a = adr[11:2];
    always @(posedge clk) begin
        ackr <= cyc & stb & ~ackr;
        if (cyc & stb & we) begin
            if (sel[3]) m0[a] <= dato[31:24];
            if (sel[2]) m1[a] <= dato[23:16];
            if (sel[1]) m2[a] <= dato[15:8];
            if (sel[0]) m3[a] <= dato[7:0];
        end
        q <= {m0[a], m1[a], m2[a], m3[a]};
    end
    assign dati = q;
    assign ack  = ackr;
    reg [5:0] l;
    always @(posedge clk) l <= {^dato, ^adr, blocked, rst_o, fc[0], q[0]};
    assign led = ~l;
endmodule
