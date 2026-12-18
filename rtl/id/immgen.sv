`timescale 1ns / 1ps
`default_nettype none

// Builds the sign-extended immediate of the instruction in ID. See immgen.txt.
module immgen
    import rv32i_pkg::*;
(
    input  wire logic [31:0] instruction,
    output logic      [31:0] immediate
);

    logic sign;
    assign sign = instruction[31];

    always_comb begin
        case (instruction[6:0])
            OPCODE_OP_IMM, OPCODE_LOAD, OPCODE_JALR: immediate = {{20{sign}}, instruction[31:20]};
            OPCODE_STORE: immediate = {{20{sign}}, instruction[31:25], instruction[11:7]};
            OPCODE_BRANCH:
            immediate = {{20{sign}}, instruction[7], instruction[30:25], instruction[11:8], 1'b0};
            OPCODE_LUI, OPCODE_AUIPC: immediate = {instruction[31:12], 12'b0};
            OPCODE_JAL:
            immediate = {{12{sign}}, instruction[19:12], instruction[20], instruction[30:21], 1'b0};
            default: immediate = 32'b0;
        endcase
    end

endmodule

`default_nettype wire
