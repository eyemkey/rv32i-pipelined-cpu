`timescale 1ns / 1ps
`default_nettype none

// Technique: a switch that bounces at random times, and a model that only knows when the input
// last moved. out may change only after the input has been quiet long enough, and then it must.
module tb_debounce;
    import tb_pkg::*;

    localparam int STABLE_CLKS = 20;
    localparam int SLACK = 4;  // the synchronizer and the output flip-flop

    logic clk = 1'b0;
    logic in = 1'b0;
    logic out;

    debounce #(.STABLE_CLKS(STABLE_CLKS)) dut (.*);

    always #5 clk = ~clk;

    int quiet = 1000;  // cycles since in last changed
    logic last_in = 1'b0, last_out = 1'b0;

    always @(negedge clk) begin
        if (in !== last_in) quiet = 0;
        else quiet++;
        if (out !== last_out) begin
            check("out changed to the value of in", {31'b0, out}, {31'b0, in});
            check("out waited long enough", 32'(quiet >= STABLE_CLKS), 32'd1);
        end
        if (quiet > STABLE_CLKS + SLACK) check("out follows in", {31'b0, out}, {31'b0, in});
        last_in  = in;
        last_out = out;
    end

    initial begin
        if ($test$plusargs("trace")) begin
            $dumpfile("waves.vcd");
            $dumpvars;
        end
        declare_bin("0 to 1");
        declare_bin("1 to 0");
        declare_bin("short pulse");
        #1 check("out at power-up", {31'b0, out}, 32'd0);
        #500;
        repeat (200) begin
            logic old;
            old = in;
            repeat ($urandom_range(9) * 2) #($urandom_range(100, 11)) in = ~in;  // bounces
            in = ~old;
            hit(old ? "1 to 0" : "0 to 1");
            #((STABLE_CLKS + SLACK) * 10 + $urandom_range(300, 20));
            check("out settled", {31'b0, out}, {31'b0, in});
            // A pulse that is too short must not show
            in = ~in;
            #((STABLE_CLKS - 3) * 10) in = ~in;
            #((STABLE_CLKS + SLACK) * 10);
            check("out ignored the pulse", {31'b0, out}, {31'b0, in});
            hit("short pulse");
        end
        finish_test("debounce");
    end
endmodule

`default_nettype wire
