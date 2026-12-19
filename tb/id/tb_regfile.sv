`timescale 1ns / 1ps
`default_nettype none

// Technique: a scoreboard. An array in the testbench remembers what every register should hold, and
// both read ports are compared with it every cycle. Assertions state the rules directly.
module tb_regfile;
    import tb_pkg::*;

    logic clk = 1'b0;
    logic [4:0] rs1, rs2, rd;
    logic [31:0] wr_data, rs1_data, rs2_data;
    logic reg_write;

    regfile dut (.*);

    always #5 clk = ~clk;

    logic [31:0] model[32];

    // SVA: |-> means "if the left side is true, the right side must be true in the same cycle"
    x0_reads_zero_rs1 :
    assert property (@(posedge clk) (rs1 == 5'd0) |-> (rs1_data == 32'b0))
    else $fatal(1, "rs1: x0 read as %h", rs1_data);
    x0_reads_zero_rs2 :
    assert property (@(posedge clk) (rs2 == 5'd0) |-> (rs2_data == 32'b0))
    else $fatal(1, "rs2: x0 read as %h", rs2_data);
    bypass_rs1 :
    assert property (@(posedge clk)
        (reg_write && rd != 5'd0 && rd == rs1) |-> (rs1_data == wr_data))
    else $fatal(1, "rs1 bypass gave %h, not %h", rs1_data, wr_data);
    bypass_rs2 :
    assert property (@(posedge clk)
        (reg_write && rd != 5'd0 && rd == rs2) |-> (rs2_data == wr_data))
    else $fatal(1, "rs2 bypass gave %h, not %h", rs2_data, wr_data);

    function automatic logic [31:0] expected_read(input logic [4:0] rs);
        if (rs == 0) return 32'b0;
        if (reg_write && rd == rs) return wr_data;
        return model[rs];
    endfunction

    task automatic cycle(input logic [4:0] a, b, d, input logic [31:0] data, input logic we);
        @(negedge clk);  // drive away from the rising edge
        rs1       = a;
        rs2       = b;
        rd        = d;
        wr_data   = data;
        reg_write = we;
        #1;
        check($sformatf("rs1 x%0d", a), rs1_data, expected_read(a));
        check($sformatf("rs2 x%0d", b), rs2_data, expected_read(b));
        if (we && d != 0 && d == a) hit("bypass rs1");
        if (we && d != 0 && d == b) hit("bypass rs2");
        if (we && d == 0 && a == 0) hit("write x0 while reading it");
        if (!we && d != 0 && d == a && data != model[a]) hit("match without reg_write");
        @(posedge clk);
        if (we && d != 0) model[d] = data;
    endtask

    initial begin
        if ($test$plusargs("trace")) begin
            $dumpfile("waves.vcd");
            $dumpvars;
        end
        declare_bin("bypass rs1");
        declare_bin("bypass rs2");
        declare_bin("write x0 while reading it");
        declare_bin("match without reg_write");
        foreach (model[i]) model[i] = 32'b0;
        {rs1, rs2, rd, wr_data, reg_write} = '0;

        for (int i = 0; i < 32; i++) cycle(5'(i), 5'(31 - i), 0, 0, 0);  // all start at 0
        for (int i = 0; i < 32; i++) cycle(0, 0, 5'(i), 32'hA500_0000 + i, 1);  // write each
        for (int i = 0; i < 32; i++) cycle(5'(i), 5'(31 - i), 0, 0, 0);  // read each back
        repeat (20000) cycle(5'($urandom), 5'($urandom), 5'($urandom), $urandom, 1'($urandom));
        // Few registers, so same-cycle matches are common
        repeat (5000)
        cycle(5'($urandom_range(3)), 5'($urandom_range(3)), 5'($urandom_range(3)), $urandom,
              1'($urandom));
        finish_test("regfile");
    end
endmodule

`default_nettype wire
