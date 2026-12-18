`timescale 1ns / 1ps
`default_nettype none

// Only for make lint. Verilator can't lint pc as the top module, because its output port is also
// named pc. Inside another module, as in the core, the two names don't clash.
module lint_pc (
    input  wire logic        clk,
    input  wire logic        rst,
    input  wire logic        en,
    input  wire logic [31:0] new_pc,
    output logic      [31:0] if_pc
);

    pc u_pc (
        .clk   (clk),
        .rst   (rst),
        .en    (en),
        .new_pc(new_pc),
        .pc    (if_pc)
    );

endmodule

`default_nettype wire
