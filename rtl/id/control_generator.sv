`timescale 1ns / 1ps
`default_nettype none

// Decodes the instruction in ID into control signals. See the table in control_generator.txt.
module control_generator
    import rv32i_pkg::*;
(
    input  wire logic     [31:0] instruction,
    output logic                 is_branch_or_jump,
    output logic                 is_jalr,
    output logic                 alu_src1_sel,
    output alu_src2_sel_e        alu_src2_sel,
    output alu_op_e              alu_op,
    output logic                 is_mem_write,
    output logic          [ 1:0] mem_access_size,
    output logic                 is_read_unsigned,
    output wb_sel_e              wb_sel,
    output logic                 reg_write,
    output logic                 is_load,
    output logic                 uses_rs1,
    output logic                 uses_rs2
);

    logic [2:0] funct3;
    logic       bit30;
    logic       unused_bits;

    assign funct3      = instruction[14:12];
    assign bit30       = instruction[30];
    // Registers and immediates are decoded elsewhere. Illegal funct7 values are caught by an
    // assertion in the core, not here.
    assign unused_bits = &{1'b0, instruction[31], instruction[29:15], instruction[11:7]};

    always_comb begin
        // All zeros is a NOP. Each instruction below sets only what differs.
        is_branch_or_jump = 1'b0;
        is_jalr           = 1'b0;
        alu_src1_sel      = 1'b0;
        alu_src2_sel      = SRC2_RS2;
        alu_op            = ALU_BYPASS_B;
        is_mem_write      = 1'b0;
        mem_access_size   = 2'b00;
        is_read_unsigned  = 1'b0;
        wb_sel            = WB_ALU_OUT;
        reg_write         = 1'b0;
        is_load           = 1'b0;
        uses_rs1          = 1'b0;
        uses_rs2          = 1'b0;

        case (instruction[6:0])
            OPCODE_LUI: begin
                alu_src2_sel = SRC2_IMMEDIATE;
                reg_write    = 1'b1;
            end

            OPCODE_AUIPC: begin
                alu_src1_sel = 1'b1;
                alu_src2_sel = SRC2_IMMEDIATE;
                alu_op       = ALU_ADD;
                reg_write    = 1'b1;
            end

            // The ALU makes the link, pc + 4
            OPCODE_JAL: begin
                is_branch_or_jump = 1'b1;
                alu_src1_sel      = 1'b1;
                alu_src2_sel      = SRC2_FOUR;
                alu_op            = ALU_ADD;
                reg_write         = 1'b1;
            end

            OPCODE_JALR:
            if (funct3 == 3'b000) begin
                is_branch_or_jump = 1'b1;
                is_jalr           = 1'b1;
                alu_src2_sel      = SRC2_IMMEDIATE;
                alu_op            = ALU_JALR_ADD;
                wb_sel            = WB_PC_PLUS_4;
                reg_write         = 1'b1;
                uses_rs1          = 1'b1;
            end

            OPCODE_BRANCH:
            if (funct3 != 3'b010 && funct3 != 3'b011) begin
                is_branch_or_jump = 1'b1;
                uses_rs1          = 1'b1;
                uses_rs2          = 1'b1;
                case (funct3)
                    3'b000:  alu_op = ALU_EQ;
                    3'b001:  alu_op = ALU_NE;
                    3'b100:  alu_op = ALU_LT;
                    3'b101:  alu_op = ALU_GE;
                    3'b110:  alu_op = ALU_LTU;
                    default: alu_op = ALU_GEU;
                endcase
            end

            OPCODE_LOAD:
            if (funct3 != 3'b011 && funct3 != 3'b110 && funct3 != 3'b111) begin
                alu_src2_sel     = SRC2_IMMEDIATE;
                alu_op           = ALU_ADD;
                mem_access_size  = funct3[1:0];
                is_read_unsigned = funct3[2];
                wb_sel           = WB_READ_DATA;
                reg_write        = 1'b1;
                is_load          = 1'b1;
                uses_rs1         = 1'b1;
            end

            OPCODE_STORE:
            if (funct3 == 3'b000 || funct3 == 3'b001 || funct3 == 3'b010) begin
                alu_src2_sel    = SRC2_IMMEDIATE;
                alu_op          = ALU_ADD;
                is_mem_write    = 1'b1;
                mem_access_size = funct3[1:0];
                uses_rs1        = 1'b1;
                uses_rs2        = 1'b1;
            end

            OPCODE_OP_IMM, OPCODE_OP: begin
                alu_src2_sel = (instruction[6:0] == OPCODE_OP_IMM) ? SRC2_IMMEDIATE : SRC2_RS2;
                reg_write    = 1'b1;
                uses_rs1     = 1'b1;
                uses_rs2     = (instruction[6:0] == OPCODE_OP);
                case (funct3)
                    // In ADDI, bit 30 is part of the immediate, so only OP can subtract
                    3'b000:  alu_op = (instruction[6:0] == OPCODE_OP && bit30) ? ALU_SUB : ALU_ADD;
                    3'b001:  alu_op = ALU_SLL;
                    3'b010:  alu_op = ALU_LT;
                    3'b011:  alu_op = ALU_LTU;
                    3'b100:  alu_op = ALU_XOR;
                    3'b101:  alu_op = bit30 ? ALU_SRA : ALU_SRL;
                    3'b110:  alu_op = ALU_OR;
                    default: alu_op = ALU_AND;
                endcase
            end

            default: ;  // FENCE, ECALL, EBREAK and unknown opcodes are NOPs
        endcase
    end

endmodule

`default_nettype wire
