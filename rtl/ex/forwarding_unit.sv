`timescale 1ns / 1ps
`default_nettype none

// Picks the newest value of every operand for the instruction in EX. See forwarding_unit.txt.
module forwarding_unit (
    input  wire logic [31:0] alu_src1,
    input  wire logic [31:0] alu_src2,
    input  wire logic [31:0] rs2_data,
    input  wire logic [31:0] mem_alu_out,
    input  wire logic [31:0] wb_data,
    input  wire logic [ 2:0] forward_mem,
    input  wire logic [ 2:0] forward_wb,
    output logic      [31:0] actual_alu_src1,
    output logic      [31:0] actual_alu_src2,
    output logic      [31:0] actual_rs2_data
);

    // Bit 2 is for alu_src1, bit 1 for alu_src2 and bit 0 for rs2_data. MEM is newer than WB, so it has
    // priority. Each output bit is one LUT: three data inputs and two selects
    assign actual_alu_src1 = forward_mem[2] ? mem_alu_out : forward_wb[2] ? wb_data : alu_src1;
    assign actual_alu_src2 = forward_mem[1] ? mem_alu_out : forward_wb[1] ? wb_data : alu_src2;
    assign actual_rs2_data = forward_mem[0] ? mem_alu_out : forward_wb[0] ? wb_data : rs2_data;

endmodule

`default_nettype wire
