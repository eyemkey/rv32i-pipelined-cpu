`timescale 1ns / 1ps
`default_nettype none

// Arithmetic, shifts and branch comparisons. See alu.txt.
module alu
    import rv32i_pkg::*;
(
    input  wire logic    [31:0] alu_src1,
    input  wire logic    [31:0] alu_src2,
    input  wire alu_op_e        alu_op,
    output logic                comparison_true,
    output logic         [31:0] alu_out
);

    logic [31:0] sum;
    logic [ 4:0] shamt;

    assign sum   = alu_src1 + alu_src2;
    assign shamt = alu_src2[4:0];

    always_comb begin
        comparison_true = 1'b0;
        case (alu_op)
            ALU_BYPASS_B: comparison_true = 1'b1;
            ALU_LT:       comparison_true = $signed(alu_src1) < $signed(alu_src2);
            ALU_LTU:      comparison_true = alu_src1 < alu_src2;
            ALU_EQ:       comparison_true = alu_src1 == alu_src2;
            ALU_NE:       comparison_true = alu_src1 != alu_src2;
            ALU_GE:       comparison_true = $signed(alu_src1) >= $signed(alu_src2);
            ALU_GEU:      comparison_true = alu_src1 >= alu_src2;
            ALU_JALR_ADD: comparison_true = 1'b1;
            default:      comparison_true = 1'b0;
        endcase
    end

    always_comb begin
        case (alu_op)
            ALU_BYPASS_B: alu_out = alu_src2;
            ALU_ADD:      alu_out = sum;
            ALU_SUB:      alu_out = alu_src1 - alu_src2;
            ALU_AND:      alu_out = alu_src1 & alu_src2;
            ALU_OR:       alu_out = alu_src1 | alu_src2;
            ALU_XOR:      alu_out = alu_src1 ^ alu_src2;
            ALU_SLL:      alu_out = alu_src1 << shamt;
            ALU_SRL:      alu_out = alu_src1 >> shamt;
            ALU_SRA:      alu_out = $signed(alu_src1) >>> shamt;
            ALU_JALR_ADD: alu_out = {sum[31:1], 1'b0};
            default:      alu_out = {31'b0, comparison_true};  // the six comparisons
        endcase
    end

endmodule

`default_nettype wire
