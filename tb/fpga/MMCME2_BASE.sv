`timescale 1ns / 1ps
`default_nettype none

// A model of Xilinx's clock generator for simulation. Vivado uses the real one. It only has the ports
// and parameters that board_top uses. Like the real one, it sends no clock and keeps LOCKED at 0 at
// first. The real one needs up to 100 us for that, here it is 1 us.
module MMCME2_BASE #(
    parameter real CLKIN1_PERIOD    = 10.0,
    parameter real CLKFBOUT_MULT_F  = 5.0,
    parameter real CLKOUT0_DIVIDE_F = 1.0
) (
    input  wire logic CLKIN1,
    input  wire logic CLKFBIN,
    input  wire logic RST,
    input  wire logic PWRDWN,
    output logic      CLKFBOUT,
    output logic      CLKOUT0,
    output logic      LOCKED
);

    localparam real VCO_MHZ = 1000.0 / CLKIN1_PERIOD * CLKFBOUT_MULT_F;
    localparam real HALF_NS = CLKIN1_PERIOD * CLKOUT0_DIVIDE_F / CLKFBOUT_MULT_F / 2;

    assign CLKFBOUT = CLKIN1;

    initial begin
        CLKOUT0 = 1'b0;
        LOCKED  = 1'b0;
        if (VCO_MHZ < 600.0 || VCO_MHZ > 1200.0)
            $fatal(1, "MMCM: %.0f MHz is outside of 600 to 1200 MHz", VCO_MHZ);
        repeat (100) @(posedge CLKIN1);
        if (RST || PWRDWN || CLKFBIN === 1'bx) $fatal(1, "MMCM: it can't lock");
        fork
            forever #(HALF_NS) CLKOUT0 = ~CLKOUT0;
            #500 LOCKED = 1'b1;
        join
    end

endmodule

`default_nettype wire
