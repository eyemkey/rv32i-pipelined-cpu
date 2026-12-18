`timescale 1ns / 1ps
`default_nettype none

// Technique: clocked assertions. Each rule in pc.txt is one property, checked on every cycle while
// random inputs run. |=> means "if the left side is true, the right side must be true one cycle later".
// $past(x) is the value x had one cycle earlier.
module tb_pc;
    import tb_pkg::*;

    logic clk = 1'b0;
    logic rst, en;
    logic [31:0] new_pc, pc;

    pc dut (.*);

    always #5 clk = ~clk;

    resets :
    assert property (@(posedge clk) rst |=> pc == 32'h8000_0000)
    else $fatal(1, "reset gave %h", pc);
    loads :
    assert property (@(posedge clk) (!rst && en) |=> pc == $past(new_pc))
    else $fatal(1, "pc is %h, not new_pc", pc);
    holds :
    assert property (@(posedge clk) (!rst && !en) |=> pc == $past(pc))
    else $fatal(1, "pc changed while en was low");

    initial begin
        logic [31:0] model;
        if ($test$plusargs("trace")) begin
            $dumpfile("waves.vcd");
            $dumpvars;
        end
        declare_bin("reset while en is low");
        declare_bin("reset while en is high");
        declare_bin("load");
        declare_bin("hold");
        {rst, en, new_pc} = {1'b1, 1'b0, 32'h1234_5678};
        @(posedge clk);
        model = 32'h8000_0000;
        repeat (5000) begin
            @(negedge clk);
            check("pc", pc, model);
            rst    = $urandom_range(9) == 0;
            en     = 1'($urandom);
            new_pc = $urandom;
            if (rst) hit(en ? "reset while en is high" : "reset while en is low");
            else hit(en ? "load" : "hold");
            if (rst) model = 32'h8000_0000;
            else if (en) model = new_pc;
        end
        finish_test("pc");
    end
endmodule

`default_nettype wire
