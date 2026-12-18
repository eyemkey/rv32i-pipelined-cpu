`timescale 1ns / 1ps
`default_nettype none

// The program counter register. See pc.txt.
module pc #(
    parameter logic [31:0] RESET_PC = 32'h8000_0000
) (
    input  wire logic        clk,
    input  wire logic        rst,
    input  wire logic        en,
    input  wire logic [31:0] new_pc,
    output logic      [31:0] pc
);

    always_ff @(posedge clk) begin
        if (rst) pc <= RESET_PC;
        else if (en) pc <= new_pc;
    end

endmodule

`default_nettype wire
