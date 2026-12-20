`timescale 1ns / 1ps
`default_nettype none

// Technique: table-driven. Each row of the table in control_generator.txt is written out by hand as
// one expected bundle of controls. Then every opcode, funct3 and bit 30 combination is tried, and
// any combination without a row must give all zeros.
module tb_control_generator;
    import rv32i_pkg::*;
    import tb_pkg::*;

    typedef struct packed {
        logic       is_branch_or_jump;
        logic       is_jalr;
        logic       alu_src1_sel;
        logic [1:0] alu_src2_sel;
        logic [3:0] alu_op;
        logic       is_mem_write;
        logic [1:0] mem_access_size;
        logic       is_read_unsigned;
        logic [1:0] wb_sel;
        logic       reg_write;
        logic       is_load;
        logic       uses_rs1;
        logic       uses_rs2;
    } controls_t;

    logic          [31:0] instruction;
    controls_t            got;
    alu_op_e              alu_op;
    wb_sel_e              wb_sel;
    alu_src2_sel_e        alu_src2_sel;

    control_generator dut (
        .instruction      (instruction),
        .is_branch_or_jump(got.is_branch_or_jump),
        .is_jalr          (got.is_jalr),
        .alu_src1_sel     (got.alu_src1_sel),
        .alu_src2_sel     (alu_src2_sel),
        .alu_op           (alu_op),
        .is_mem_write     (got.is_mem_write),
        .mem_access_size  (got.mem_access_size),
        .is_read_unsigned (got.is_read_unsigned),
        .wb_sel           (wb_sel),
        .reg_write        (got.reg_write),
        .is_load          (got.is_load),
        .uses_rs1         (got.uses_rs1),
        .uses_rs2         (got.uses_rs2)
    );
    assign got.alu_op       = alu_op;
    assign got.wb_sel       = wb_sel;
    assign got.alu_src2_sel = alu_src2_sel;

    //                          b/j jalr s1 s2 alu     mw size  uns wb    rw ld r1 r2
    localparam controls_t LUI   = {5'b0_0_0_01, 4'd0, 1'b0, 2'd0, 1'b0, 2'd0, 4'b1_0_0_0};
    localparam controls_t AUIPC = {5'b0_0_1_01, 4'd1, 1'b0, 2'd0, 1'b0, 2'd0, 4'b1_0_0_0};
    localparam controls_t JAL   = {5'b1_0_1_10, 4'd1, 1'b0, 2'd0, 1'b0, 2'd0, 4'b1_0_0_0};
    localparam controls_t JALR  = {5'b1_1_0_01, 4'd15, 1'b0, 2'd0, 1'b0, 2'd2, 4'b1_0_1_0};

    function automatic controls_t branch(input int op);
        return {5'b1_0_0_00, 4'(op), 1'b0, 2'd0, 1'b0, 2'd0, 4'b0_0_1_1};
    endfunction
    function automatic controls_t load(input logic [1:0] size, input logic is_unsigned);
        return {5'b0_0_0_01, 4'd1, 1'b0, size, is_unsigned, 2'd1, 4'b1_1_1_0};
    endfunction
    function automatic controls_t store(input logic [1:0] size);
        return {5'b0_0_0_01, 4'd1, 1'b1, size, 1'b0, 2'd0, 4'b0_0_1_1};
    endfunction
    function automatic controls_t op_imm(input int op);
        return {5'b0_0_0_01, 4'(op), 1'b0, 2'd0, 1'b0, 2'd0, 4'b1_0_1_0};
    endfunction
    function automatic controls_t op_reg(input int op);
        return {5'b0_0_0_00, 4'(op), 1'b0, 2'd0, 1'b0, 2'd0, 4'b1_0_1_1};
    endfunction

    // Returns the row name, or "illegal"
    function automatic string lookup(input logic [6:0] opcode, input logic [2:0] funct3,
                                     input logic bit30, output controls_t expected);
        expected = '0;
        casez ({
            opcode, funct3, bit30
        })
            {
                7'h37, 4'b???_?
            } : begin
                expected = LUI;
                return "LUI";
            end
            {
                7'h17, 4'b???_?
            } : begin
                expected = AUIPC;
                return "AUIPC";
            end
            {
                7'h6F, 4'b???_?
            } : begin
                expected = JAL;
                return "JAL";
            end
            {
                7'h67, 4'b000_?
            } : begin
                expected = JALR;
                return "JALR";
            end
            {
                7'h63, 4'b000_?
            } : begin
                expected = branch(11);
                return "BEQ";
            end
            {
                7'h63, 4'b001_?
            } : begin
                expected = branch(12);
                return "BNE";
            end
            {
                7'h63, 4'b100_?
            } : begin
                expected = branch(9);
                return "BLT";
            end
            {
                7'h63, 4'b101_?
            } : begin
                expected = branch(13);
                return "BGE";
            end
            {
                7'h63, 4'b110_?
            } : begin
                expected = branch(10);
                return "BLTU";
            end
            {
                7'h63, 4'b111_?
            } : begin
                expected = branch(14);
                return "BGEU";
            end
            {
                7'h03, 4'b000_?
            } : begin
                expected = load(2'd0, 0);
                return "LB";
            end
            {
                7'h03, 4'b001_?
            } : begin
                expected = load(2'd1, 0);
                return "LH";
            end
            {
                7'h03, 4'b010_?
            } : begin
                expected = load(2'd2, 0);
                return "LW";
            end
            {
                7'h03, 4'b100_?
            } : begin
                expected = load(2'd0, 1);
                return "LBU";
            end
            {
                7'h03, 4'b101_?
            } : begin
                expected = load(2'd1, 1);
                return "LHU";
            end
            {
                7'h23, 4'b000_?
            } : begin
                expected = store(2'd0);
                return "SB";
            end
            {
                7'h23, 4'b001_?
            } : begin
                expected = store(2'd1);
                return "SH";
            end
            {
                7'h23, 4'b010_?
            } : begin
                expected = store(2'd2);
                return "SW";
            end
            {
                7'h13, 4'b000_?
            } : begin
                expected = op_imm(1);
                return "ADDI";
            end
            {
                7'h13, 4'b010_?
            } : begin
                expected = op_imm(9);
                return "SLTI";
            end
            {
                7'h13, 4'b011_?
            } : begin
                expected = op_imm(10);
                return "SLTIU";
            end
            {
                7'h13, 4'b100_?
            } : begin
                expected = op_imm(5);
                return "XORI";
            end
            {
                7'h13, 4'b110_?
            } : begin
                expected = op_imm(4);
                return "ORI";
            end
            {
                7'h13, 4'b111_?
            } : begin
                expected = op_imm(3);
                return "ANDI";
            end
            {
                7'h13, 4'b001_?
            } : begin
                expected = op_imm(6);
                return "SLLI";
            end
            {
                7'h13, 4'b101_0
            } : begin
                expected = op_imm(7);
                return "SRLI";
            end
            {
                7'h13, 4'b101_1
            } : begin
                expected = op_imm(8);
                return "SRAI";
            end
            {
                7'h33, 4'b000_0
            } : begin
                expected = op_reg(1);
                return "ADD";
            end
            {
                7'h33, 4'b000_1
            } : begin
                expected = op_reg(2);
                return "SUB";
            end
            {
                7'h33, 4'b001_?
            } : begin
                expected = op_reg(6);
                return "SLL";
            end
            {
                7'h33, 4'b010_?
            } : begin
                expected = op_reg(9);
                return "SLT";
            end
            {
                7'h33, 4'b011_?
            } : begin
                expected = op_reg(10);
                return "SLTU";
            end
            {
                7'h33, 4'b100_?
            } : begin
                expected = op_reg(5);
                return "XOR";
            end
            {
                7'h33, 4'b101_0
            } : begin
                expected = op_reg(7);
                return "SRL";
            end
            {
                7'h33, 4'b101_1
            } : begin
                expected = op_reg(8);
                return "SRA";
            end
            {
                7'h33, 4'b110_?
            } : begin
                expected = op_reg(4);
                return "OR";
            end
            {
                7'h33, 4'b111_?
            } : begin
                expected = op_reg(3);
                return "AND";
            end
            {7'h0F, 4'b???_?} : return "FENCE";
            {7'h73, 4'b???_?} : return "SYSTEM";
            default:            return "illegal";
        endcase
    endfunction

    string rows[40] = '{
        "LUI",
        "AUIPC",
        "JAL",
        "JALR",
        "BEQ",
        "BNE",
        "BLT",
        "BGE",
        "BLTU",
        "BGEU",
        "LB",
        "LH",
        "LW",
        "LBU",
        "LHU",
        "SB",
        "SH",
        "SW",
        "ADDI",
        "SLTI",
        "SLTIU",
        "XORI",
        "ORI",
        "ANDI",
        "SLLI",
        "SRLI",
        "SRAI",
        "ADD",
        "SUB",
        "SLL",
        "SLT",
        "SLTU",
        "XOR",
        "SRL",
        "SRA",
        "OR",
        "AND",
        "FENCE",
        "SYSTEM",
        "illegal"
    };

    initial begin
        controls_t expected;
        string     row;
        if ($test$plusargs("trace")) begin
            $dumpfile("waves.vcd");
            $dumpvars;
        end
        foreach (rows[i]) declare_bin(rows[i]);

        for (int op = 0; op < 128; op++)
        for (int f = 0; f < 16; f++)
        repeat (20) begin
            instruction                                             = $urandom;
            {instruction[6:0], instruction[14:12], instruction[30]} = {7'(op), 4'(f)};
            #1;
            row = lookup(7'(op), 3'(f >> 1), 1'(f), expected);
            hit(row);
            check($sformatf("%s %h", row, instruction), 32'(got), 32'(expected));
        end
        finish_test("control_generator");
    end
endmodule

`default_nettype wire
