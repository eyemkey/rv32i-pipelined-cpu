`timescale 1ns / 1ps
`default_nettype none

// Shared names for the codes in docs/microarchitecture/module_descriptions.
package rv32i_pkg;

    // instruction[6:0]
    typedef enum logic [6:0] {
        OPCODE_LOAD   = 7'b0000011,
        OPCODE_FENCE  = 7'b0001111,
        OPCODE_OP_IMM = 7'b0010011,
        OPCODE_AUIPC  = 7'b0010111,
        OPCODE_STORE  = 7'b0100011,
        OPCODE_OP     = 7'b0110011,
        OPCODE_LUI    = 7'b0110111,
        OPCODE_BRANCH = 7'b1100011,
        OPCODE_JALR   = 7'b1100111,
        OPCODE_JAL    = 7'b1101111,
        OPCODE_SYSTEM = 7'b1110011
    } opcode_e;

    // alu.txt
    typedef enum logic [3:0] {
        ALU_BYPASS_B = 4'd0,
        ALU_ADD      = 4'd1,
        ALU_SUB      = 4'd2,
        ALU_AND      = 4'd3,
        ALU_OR       = 4'd4,
        ALU_XOR      = 4'd5,
        ALU_SLL      = 4'd6,
        ALU_SRL      = 4'd7,
        ALU_SRA      = 4'd8,
        ALU_LT       = 4'd9,
        ALU_LTU      = 4'd10,
        ALU_EQ       = 4'd11,
        ALU_NE       = 4'd12,
        ALU_GE       = 4'd13,
        ALU_GEU      = 4'd14,
        ALU_JALR_ADD = 4'd15
    } alu_op_e;

    // control_generator.txt
    typedef enum logic [1:0] {
        SRC2_RS2       = 2'd0,
        SRC2_IMMEDIATE = 2'd1,
        SRC2_FOUR      = 2'd2
    } alu_src2_sel_e;

    typedef enum logic [1:0] {
        WB_ALU_OUT   = 2'd0,
        WB_READ_DATA = 2'd1,
        WB_PC_PLUS_4 = 2'd2
    } wb_sel_e;

    // store_align.txt and load_align.txt, same as funct3[1:0] of the load or store
    typedef enum logic [1:0] {
        SIZE_BYTE = 2'b00,
        SIZE_HALF = 2'b01,
        SIZE_WORD = 2'b10
    } mem_size_e;

endpackage

`default_nettype wire
