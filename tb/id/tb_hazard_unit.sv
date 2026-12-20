`timescale 1ns / 1ps
`default_nettype none

// Technique: ask the question instead of copying the equations. For each operand, the model finds
// the newest older instruction that writes it, and from that decides where the value comes from.
// Registers come from a small set, so matches are common.
module tb_hazard_unit;
    import rv32i_pkg::*;
    import tb_pkg::*;

    logic [4:0] rs1, rs2, idex_rd, exmem_rd;
    logic uses_rs1, uses_rs2, idex_is_load, idex_reg_write, exmem_reg_write, load_use;
    alu_src2_sel_e alu_src2_sel;
    logic [2:0] forward_mem, forward_wb;

    hazard_unit dut (.*);

    typedef enum {
        NONE,
        FROM_IDEX,
        FROM_EXMEM
    } source_e;

    function automatic source_e newest_writer(input logic uses, input logic [4:0] rs);
        if (!uses || rs == 5'd0) return NONE;
        if (idex_reg_write && idex_rd == rs) return FROM_IDEX;  // newer, so look here first
        if (exmem_reg_write && exmem_rd == rs) return FROM_EXMEM;
        return NONE;
    endfunction

    initial begin
        source_e s1, s2, s_alu2;
        if ($test$plusargs("trace")) begin
            $dumpfile("waves.vcd");
            $dumpvars;
        end
        declare_bin("store data forwarded, alu_src2 not");
        declare_bin("load_use on rs1");
        declare_bin("load_use on rs2");
        declare_bin("rs1 from mem");
        declare_bin("rs1 from wb");
        declare_bin("rs2 from mem");
        declare_bin("rs2 from wb");
        declare_bin("both stages write rs1");
        declare_bin("both stages write rs2");
        declare_bin("writer targets x0, rs1");
        declare_bin("writer targets x0, rs2");
        declare_bin("rs1 field not used");
        declare_bin("rs2 field not used");
        declare_bin("bubble with rd matching rs1");
        declare_bin("bubble with rd matching rs2");

        repeat (100000) begin
            rs1      = 5'($urandom_range(3));
            rs2      = 5'($urandom_range(3));
            idex_rd  = 5'($urandom_range(3));
            exmem_rd = 5'($urandom_range(3));
            if ($urandom_range(3) == 0) begin  // sometimes use the upper register bits too
                rs1      = 5'($urandom);
                rs2      = 5'($urandom);
                idex_rd  = 5'($urandom);
                exmem_rd = 5'($urandom);
            end
            {uses_rs1, uses_rs2, idex_is_load, idex_reg_write, exmem_reg_write} = 5'($urandom);
            alu_src2_sel = alu_src2_sel_e'($urandom_range(2));
            #1;
            s1 = newest_writer(uses_rs1, rs1);
            s2 = newest_writer(uses_rs2, rs2);

            check("load_use", 32'(load_use),
                  32'(idex_is_load && (s1 == FROM_IDEX || s2 == FROM_IDEX)));
            // The ALU's second operand only comes from rs2 when nothing else was picked for it
            s_alu2 = (alu_src2_sel == SRC2_RS2) ? s2 : NONE;
            check("forward_mem", 32'(forward_mem), 32'({
                  s1 == FROM_IDEX, s_alu2 == FROM_IDEX, s2 == FROM_IDEX}));
            check("forward_wb", 32'(forward_wb), 32'({
                  s1 == FROM_EXMEM, s_alu2 == FROM_EXMEM, s2 == FROM_EXMEM}));

            if (s2 != NONE && s_alu2 == NONE) hit("store data forwarded, alu_src2 not");
            if (load_use && s1 == FROM_IDEX) hit("load_use on rs1");
            if (load_use && s2 == FROM_IDEX) hit("load_use on rs2");
            if (s1 == FROM_IDEX) hit("rs1 from mem");
            if (s1 == FROM_EXMEM) hit("rs1 from wb");
            if (s2 == FROM_IDEX) hit("rs2 from mem");
            if (s2 == FROM_EXMEM) hit("rs2 from wb");
            if (s1 == FROM_IDEX && exmem_reg_write && exmem_rd == rs1) hit("both stages write rs1");
            if (s2 == FROM_IDEX && exmem_reg_write && exmem_rd == rs2) hit("both stages write rs2");
            if (uses_rs1 && rs1 == 0 && idex_reg_write && idex_rd == 0)
                hit("writer targets x0, rs1");
            if (uses_rs2 && rs2 == 0 && idex_reg_write && idex_rd == 0)
                hit("writer targets x0, rs2");
            if (!uses_rs1 && rs1 != 0 && idex_reg_write && idex_rd == rs1)
                hit("rs1 field not used");
            if (!uses_rs2 && rs2 != 0 && idex_reg_write && idex_rd == rs2)
                hit("rs2 field not used");
            if (uses_rs1 && rs1 != 0 && idex_is_load && !idex_reg_write && idex_rd == rs1)
                hit("bubble with rd matching rs1");
            if (uses_rs2 && rs2 != 0 && idex_is_load && !idex_reg_write && idex_rd == rs2)
                hit("bubble with rd matching rs2");
        end
        finish_test("hazard_unit");
    end
endmodule

`default_nettype wire
