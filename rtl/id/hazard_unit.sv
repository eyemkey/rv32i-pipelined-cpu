`timescale 1ns / 1ps
`default_nettype none

// Decides forwarding and the load-use stall for the instruction in ID. See hazard_unit.txt.
module hazard_unit
    import rv32i_pkg::*;
(
    input  wire logic          [4:0] rs1,
    input  wire logic          [4:0] rs2,
    input  wire logic                uses_rs1,
    input  wire logic                uses_rs2,
    input  wire alu_src2_sel_e       alu_src2_sel,
    input  wire logic                idex_is_load,
    input  wire logic                idex_reg_write,
    input  wire logic          [4:0] idex_rd,
    input  wire logic                exmem_reg_write,
    input  wire logic          [4:0] exmem_rd,
    output logic                     stall,
    output logic               [2:0] forward_mem,
    output logic               [2:0] forward_wb
);

    logic idex_writes, exmem_writes;
    logic mem_rs1, mem_rs2, wb_rs1, wb_rs2, rs2_in_alu;

    // A write to x0 never counts
    assign idex_writes  = idex_reg_write && (idex_rd != 5'd0);
    assign exmem_writes = exmem_reg_write && (exmem_rd != 5'd0);

    // Named after where the producer will be once this instruction reaches EX
    assign mem_rs1 = uses_rs1 && idex_writes && (rs1 == idex_rd);
    assign mem_rs2 = uses_rs2 && idex_writes && (rs2 == idex_rd);
    assign wb_rs1  = uses_rs1 && exmem_writes && (rs1 == exmem_rd);
    assign wb_rs2  = uses_rs2 && exmem_writes && (rs2 == exmem_rd);

    assign stall       = idex_is_load && (mem_rs1 || mem_rs2);
    // Bit 2 is for alu_src1, bit 1 for alu_src2 and bit 0 for the store data
    assign rs2_in_alu  = (alu_src2_sel == SRC2_RS2);
    assign forward_mem = {mem_rs1, mem_rs2 && rs2_in_alu, mem_rs2};
    // The instruction in ID/EX is newer, so it wins when both match
    assign forward_wb  = {wb_rs1 && !mem_rs1, wb_rs2 && !mem_rs2 && rs2_in_alu, wb_rs2 && !mem_rs2};

endmodule

`default_nettype wire
