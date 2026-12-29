`timescale 1ns / 1ps
`default_nettype none

// A model of Xilinx's clock buffer for simulation. Vivado uses the real one.
module BUFG (
    input  wire logic I,
    output logic      O
);

    assign O = I;

endmodule

`default_nettype wire
