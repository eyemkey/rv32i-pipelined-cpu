`timescale 1ns / 1ps
`default_nettype none

// Technique: exhaustive over all 16 select values, with random data. The two operands must pick
// independently, and forward_mem must win if both bits are ever set.
module tb_forwarding_unit;
    import tb_pkg::*;

    logic [31:0] rs1_data, rs2_data, mem_alu_out, wb_data, actual_rs1_data, actual_rs2_data;
    logic [1:0] forward_mem, forward_wb;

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
        for (int s = 0; s < 16; s++) declare_bin($sformatf("select %b", 4'(s)));
        repeat (500)
        for (int s = 0; s < 16; s++) begin
            {forward_mem, forward_wb} = 4'(s);
            rs1_data                  = $urandom;
            rs2_data                  = $urandom;
            mem_alu_out               = $urandom;
            wb_data                   = $urandom;
            #1;
            check($sformatf("rs1 select %b", 4'(s)), actual_rs1_data, newest(
                  forward_mem[1], forward_wb[1], rs1_data));
            check($sformatf("rs2 select %b", 4'(s)), actual_rs2_data, newest(
                  forward_mem[0], forward_wb[0], rs2_data));
            hit($sformatf("select %b", 4'(s)));
        end
        finish_test("forwarding_unit");
    end
endmodule

`default_nettype wire
