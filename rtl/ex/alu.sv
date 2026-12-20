`timescale 1ns / 1ps
`default_nettype none

// Arithmetic, shifts and the comparisons for SLT and SLTU. See alu.txt.
module alu
    import rv32i_pkg::*;
(
    input  wire logic    [31:0] alu_src1,
    input  wire logic    [31:0] alu_src2,
    input  wire alu_op_e        alu_op,
    output logic         [31:0] sum,
    output logic         [31:0] alu_out
);

    logic comparison_true, eq, lt, ltu;
    logic [ 4:0] shamt;
    logic [32:0] difference;

    assign sum   = alu_src1 + alu_src2;
    assign shamt = alu_src2[4:0];

    // One subtractor for SUB and the comparisons. Its extra bit is the borrow: 1 when src1 < src2
    assign difference = {1'b0, alu_src1} - {1'b0, alu_src2};
    assign ltu        = difference[32];
    assign lt         = (alu_src1[31] != alu_src2[31]) ? alu_src1[31] : ltu;
    assign eq         = (alu_src1 == alu_src2);

    always_comb begin
        case (alu_op)
            ALU_LT:  comparison_true = lt;
            ALU_LTU: comparison_true = ltu;
            ALU_EQ:  comparison_true = eq;
            ALU_NE:  comparison_true = !eq;
            ALU_GE:  comparison_true = !lt;
            ALU_GEU: comparison_true = !ltu;
            default: comparison_true = 1'b0;
        endcase
    end

    always_comb begin
        case (alu_op)
            ALU_BYPASS_B: alu_out = alu_src2;
            ALU_ADD:      alu_out = sum;
            ALU_SUB:      alu_out = difference[31:0];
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
