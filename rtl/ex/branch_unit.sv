`timescale 1ns / 1ps
`default_nettype none

// Decides whether a branch or JALR jumps, and whether that was guessed right. See branch_unit.txt.
module branch_unit
    import rv32i_pkg::*;
(
    input  wire logic    [31:0] rs1_data,
    input  wire logic    [31:0] rs2_data,
    input  wire alu_op_e        alu_op,
    input  wire logic           is_branch_or_jalr,
    input  wire logic           predicted_taken,
    output logic                is_target_taken,
    output logic                is_mispredicted
);

    logic comparison;

    always_comb begin
        case (alu_op)
            ALU_LT:  comparison = $signed(rs1_data) < $signed(rs2_data);
            ALU_LTU: comparison = rs1_data < rs2_data;
            ALU_EQ:  comparison = rs1_data == rs2_data;
            ALU_NE:  comparison = rs1_data != rs2_data;
            ALU_GE:  comparison = $signed(rs1_data) >= $signed(rs2_data);
            ALU_GEU: comparison = rs1_data >= rs2_data;
            default: comparison = 1'b1;  // JALR
        endcase
    end

    assign is_target_taken = is_branch_or_jalr & comparison;
    assign is_mispredicted = is_branch_or_jalr & (comparison ^ predicted_taken);

endmodule

`default_nettype wire
