`timescale 1ns / 1ps
`default_nettype none

// Technique: drive the line in real time, not in clock cycles. The sender has its own idea of how
// long a bit is, up to 4% off, like a laptop whose clock isn't the board's. A scoreboard holds what
// was sent, and every valid pulse must match its oldest entry.
module tb_uart_rx;
    import tb_pkg::*;

    localparam int CLKS_PER_BIT = 16;
    localparam real BIT_NS = CLKS_PER_BIT * 10.0;

    logic       clk = 1'b0;
    logic       rst = 1'b1;
    logic       rx = 1'b1;
    logic       valid;
    logic [7:0] data;

    uart_rx #(.CLKS_PER_BIT(CLKS_PER_BIT)) dut (.*);

    always #5 clk = ~clk;

    logic [7:0] sent         [$];
    int         received = 0;

    one_cycle_pulse :
    assert property (@(posedge clk) disable iff (rst) valid |=> !valid)
    else $fatal(1, "valid lasted more than one cycle");

    always @(negedge clk)
        if (!rst && valid !== 1'b0) begin
            check("a byte was expected", 32'(sent.size() != 0), 32'd1);
            if (sent.size() != 0) check("byte", {24'b0, data}, {24'b0, sent.pop_front()});
            received++;
        end

    // scale is the sender's bit length compared with the receiver's
    task automatic send(input logic [7:0] value, input real scale, input bit good_stop);
        if (good_stop) sent.push_back(value);
        rx = 1'b0;
        #(BIT_NS * scale);
        for (int i = 0; i < 8; i++) begin
            rx = value[i];
            #(BIT_NS * scale);
        end
        rx = good_stop;
        #(BIT_NS * scale);
    endtask

    task automatic settle();
        rx = 1'b1;
        #(2 * BIT_NS);
        check("bytes still missing", 32'(sent.size()), 32'd0);
    endtask

    initial begin
        real scale;
        int  before_count;
        if ($test$plusargs("trace")) begin
            $dumpfile("waves.vcd");
            $dumpvars;
        end
        declare_bin("back to back");
        declare_bin("after a pause");
        declare_bin("fast sender");
        declare_bin("slow sender");
        declare_bin("glitch shorter than half a bit");
        declare_bin("broken stop bit");
        declare_bin("break");
        declare_bin("reset in the middle of a byte");
        #52 rst = 1'b0;
        #(BIT_NS);

        // All 256 values back to back, then random ones from senders that are too fast or too slow
        for (int i = 0; i < 256; i++) send(i[7:0], 1.0, 1'b1);
        hit("back to back");
        settle();
        repeat (40) begin
            scale = 0.96 + $urandom_range(80) / 1000.0;
            if (scale < 0.97) hit("fast sender");
            if (scale > 1.03) hit("slow sender");
            repeat (20) begin
                send(8'($urandom), scale, 1'b1);
                if ($urandom_range(3) == 0) begin
                    #($urandom_range(500));  // not a multiple of the clock
                    hit("after a pause");
                end
            end
            settle();
        end

        // None of these may produce a byte, and the next good byte must still arrive
        repeat (20) begin
            before_count = received;
            rx           = 1'b0;
            #(BIT_NS * 0.3) rx = 1'b1;
            #(BIT_NS * 12) check("bytes after a glitch", received, before_count);
            hit("glitch shorter than half a bit");
            send(8'($urandom), 1.0, 1'b1);
            settle();

            before_count = received;
            send(8'($urandom), 1.0, 1'b0);
            rx = 1'b1;
            #(BIT_NS * 12) check("bytes after a broken stop bit", received, before_count);
            hit("broken stop bit");
            send(8'($urandom), 1.0, 1'b1);
            settle();

            before_count = received;
            rx           = 1'b0;
            #(BIT_NS * 35) rx = 1'b1;
            #(BIT_NS * 12) check("bytes after a break", received, before_count);
            hit("break");
            send(8'($urandom), 1.0, 1'b1);
            settle();

            // rst during the last data bits: 1s follow, so the rest can't look like a start bit
            before_count = received;
            rx           = 1'b0;
            #(BIT_NS * 5) rx = 1'b1;
            @(negedge clk) rst = 1'b1;
            @(negedge clk) rst = 1'b0;
            #(BIT_NS * 12) check("bytes after a reset", received, before_count);
            hit("reset in the middle of a byte");
            send(8'($urandom), 1.0, 1'b1);
            settle();
        end
        finish_test("uart_rx");
    end
endmodule

`default_nettype wire
