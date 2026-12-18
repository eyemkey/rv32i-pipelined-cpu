`timescale 1ns / 1ps
`default_nettype none

// Picks the newest value of rs1 and rs2 for the instruction in EX. See forwarding_unit.txt.
module forwarding_unit (
    input  wire logic [31:0] rs1_data,
    input  wire logic [31:0] rs2_data,
    input  wire logic [31:0] mem_alu_out,
    input  wire logic [31:0] wb_data,
    input  wire logic [ 1:0] forward_mem,
    input  wire logic [ 1:0] forward_wb,
    output logic      [31:0] actual_rs1_data,
    output logic      [31:0] actual_rs2_data
);

    // Bit 1 is for rs1, bit 0 for rs2. MEM is newer than WB, so it has priority.
    assign actual_rs1_data = forward_mem[1] ? mem_alu_out : forward_wb[1] ? wb_data : rs1_data;
    assign actual_rs2_data = forward_mem[0] ? mem_alu_out : forward_wb[0] ? wb_data : rs2_data;

endmodule

`default_nettype wire
