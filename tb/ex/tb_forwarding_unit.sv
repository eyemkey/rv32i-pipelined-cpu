`timescale 1ns / 1ps
`default_nettype none

// Technique: exhaustive over all 64 select values, with random data. The three operands must pick
// independently, and forward_mem must win if both bits are ever set.
module tb_forwarding_unit;
    import tb_pkg::*;

    logic [31:0] alu_src1, alu_src2, rs2_data, mem_alu_out, wb_data;
    logic [31:0] actual_alu_src1, actual_alu_src2, actual_rs2_data;
    logic [2:0] forward_mem, forward_wb;

    forwarding_unit dut (.*);

    function automatic logic [31:0] newest(input logic from_mem, from_wb,
                                           input logic [31:0] stored);
        if (from_mem) return mem_alu_out;
        if (from_wb) return wb_data;
        return stored;
    endfunction

    initial begin
        if ($test$plusargs("trace")) begin
            $dumpfile("waves.vcd");
            $dumpvars;
        end
        for (int s = 0; s < 64; s++) declare_bin($sformatf("select %b", 6'(s)));
        repeat (500)
        for (int s = 0; s < 64; s++) begin
            {forward_mem, forward_wb} = 6'(s);
            alu_src1                  = $urandom;
            alu_src2                  = $urandom;
            rs2_data                  = $urandom;
            mem_alu_out               = $urandom;
            wb_data                   = $urandom;
            #1;
            check($sformatf("alu_src1 select %b", 6'(s)), actual_alu_src1, newest(
                  forward_mem[2], forward_wb[2], alu_src1));
            check($sformatf("alu_src2 select %b", 6'(s)), actual_alu_src2, newest(
                  forward_mem[1], forward_wb[1], alu_src2));
            check($sformatf("rs2 select %b", 6'(s)), actual_rs2_data, newest(
                  forward_mem[0], forward_wb[0], rs2_data));
            hit($sformatf("select %b", 6'(s)));
        end
        finish_test("forwarding_unit");
    end
endmodule

`default_nettype wire
