`timescale 1ns / 1ps
`default_nettype none

// Decides whether a branch, JAL or JALR jumps, and whether that was guessed right. See branch_unit.txt.
module branch_unit
    import rv32i_pkg::*;
(
    input  wire logic    [31:0] rs1_data,
    input  wire logic    [31:0] rs2_data,
    input  wire alu_op_e        alu_op,
    input  wire logic           is_branch_or_jump,
    input  wire logic           predicted_taken,
    output logic                is_target_taken,
    output logic                is_mispredicted
);

    logic comparison, is_signed, eq, lt;

    // One comparator for all four orders. Flipping both sign bits puts the negative numbers below the
    // positive ones, so an unsigned comparison gives the signed result
    assign is_signed = (alu_op == ALU_LT) || (alu_op == ALU_GE);
    assign lt = {rs1_data[31] ^ is_signed, rs1_data[30:0]} < {rs2_data[31] ^ is_signed, rs2_data[30:0]};
    assign eq = (rs1_data == rs2_data);

    always_comb begin
        case (alu_op)
            ALU_LT, ALU_LTU: comparison = lt;
            ALU_GE, ALU_GEU: comparison = !lt;
            ALU_EQ:          comparison = eq;
            ALU_NE:          comparison = !eq;
            default:         comparison = 1'b1;  // JAL and JALR
        endcase
    end

    assign is_target_taken = is_branch_or_jump & comparison;
    assign is_mispredicted = is_branch_or_jump & (comparison ^ predicted_taken);

endmodule

`default_nettype wire
