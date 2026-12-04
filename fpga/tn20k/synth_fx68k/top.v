// SPDX-License-Identifier: MIT
// top.v (v1.0) - fx68k alone on the GW2AR-18 (docs/TN20K.md 2.6.3): the core, a 4 KB 16 bit RAM and 6 LEDs that show the bus, so that the core is not
// optimised away.  For the resources and the Fmax of the core only; the clock is the 27 MHz crystal through a PLL (54 MHz here), the CPU clock is clk / 8.
module top (
    input  wire       sys_clk,
    input  wire       s1,
    output wire [5:0] led
);
    wire clk, locked;
    rPLL #(.FCLKIN("27"), .IDIV_SEL(0), .FBDIV_SEL(1), .ODIV_SEL(16), .DEVICE("GW2AR-18C")) pll (
        .CLKIN(sys_clk), .CLKOUT(clk), .LOCK(locked), .CLKOUTP(), .CLKOUTD(), .CLKOUTD3(), .RESET(1'b0), .RESET_P(1'b0),
        .CLKFB(1'b0), .FBDSEL(6'd0), .IDSEL(6'd0), .ODSEL(6'd0), .PSDA(4'd0), .DUTYDA(4'd0), .FDLY(4'd0));
    reg [3:0] rs = 4'd0;
    always @(posedge clk) rs <= {rs[2:0], locked & ~s1};
    wire rst = ~rs[3];

    reg [2:0] dv = 3'd0;
    always @(posedge clk) dv <= dv + 3'd1;
    wire enPhi1 = (dv == 3'd7);
    wire enPhi2 = (dv == 3'd3);

    wire        rwn, asn, ldsn, udsn, fc0, fc1, fc2, haltedn, resetn;
    wire [15:0] edb_o;
    wire [23:1] eab;
    reg  [15:0] edb_i;
    reg         dtackn;
    fx68k cpu (.clk(clk), .HALTn(1'b1), .extReset(rst), .pwrUp(rst), .enPhi1(enPhi1), .enPhi2(enPhi2),
        .eRWn(rwn), .ASn(asn), .LDSn(ldsn), .UDSn(udsn), .E(), .VMAn(), .FC0(fc0), .FC1(fc1), .FC2(fc2), .BGn(),
        .oRESETn(resetn), .oHALTEDn(haltedn), .DTACKn(dtackn), .VPAn(1'b1), .BERRn(1'b1), .BRn(1'b1), .BGACKn(1'b1),
        .IPL0n(1'b1), .IPL1n(1'b1), .IPL2n(1'b1), .iEdb(edb_i), .oEdb(edb_o), .eab(eab));

    reg [7:0] m0 [0:2047], m1 [0:2047];
    wire [10:0] a = eab[11:1];
    always @(posedge clk) begin
        if (!asn && !rwn) begin
            if (!udsn) m0[a] <= edb_o[15:8];
            if (!ldsn) m1[a] <= edb_o[7:0];
        end
        edb_i  <= {m0[a], m1[a]};
        dtackn <= asn;
    end
    reg [5:0] l;
    always @(posedge clk) l <= {^edb_o, ^eab, haltedn, resetn, fc0, edb_i[0]};
    assign led = ~l;
endmodule
