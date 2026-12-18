`timescale 1ns / 1ps
`default_nettype none

// Technique: a receiver that works like the one in a real serial port. It waits for the start bit,
// then samples the middle of each bit, so it checks what the laptop would see and not how the
// module works inside. A second check measures the exact length of every bit.
module tb_uart_tx;
    import tb_pkg::*;

    localparam int CLKS_PER_BIT = 7;

    logic clk = 1'b0;
    logic rst, start, ready, tx;
    logic [7:0] data;

    uart_tx #(.CLKS_PER_BIT(CLKS_PER_BIT)) dut (.*);

    always #5 clk = ~clk;

    logic [7:0] sent         [$];
    int         received = 0;

    // A byte counts as sent only if start meets ready
    always @(posedge clk) if (!rst && start && ready) sent.push_back(data);

    idle_line_is_high :
    assert property (@(posedge clk) disable iff (rst) ready |-> tx)
    else $fatal(1, "tx is low while nothing is being sent");
    reset_stops :
    assert property (@(posedge clk) rst |=> (tx && ready))
    else $fatal(1, "reset didn't stop the byte");
    start_bit_comes_next :
    assert property (@(posedge clk) (!rst && start && ready) |=> (!tx && !ready))
    else $fatal(1, "no start bit after start");
    // The simulator has no ##N delays inside an assertion, so a counter measures how long ready is low
    int busy_cycles = 0;
    always @(posedge clk) busy_cycles <= (rst || ready) ? 0 : busy_cycles + 1;

    exactly_ten_bits :
    assert property (@(posedge clk) disable iff (rst)
        (ready && busy_cycles != 0) |-> busy_cycles == 10 * CLKS_PER_BIT)
    else $fatal(1, "a byte took %0d cycles", busy_cycles);
    never_stuck :
    assert property (@(posedge clk) disable iff (rst) busy_cycles <= 10 * CLKS_PER_BIT)
    else $fatal(1, "ready never came back");

    initial begin : receiver
        logic [7:0] value;
        bit         broken;
        forever begin
            @(negedge clk);
            if (!rst && !tx) begin  // the first cycle of a start bit
                broken = 1'b0;
                for (int i = 0; i < 10 * CLKS_PER_BIT && !broken; i++) begin
                    int b;
                    b = i / CLKS_PER_BIT;
                    if (b == 0) check("start bit", {31'b0, tx}, 32'd0);
                    else if (b == 9) check("stop bit", {31'b0, tx}, 32'd1);
                    else if (i % CLKS_PER_BIT == 0) value[b-1] = tx;
                    else
                        check("a data bit changed in the middle", {31'b0, tx}, {31'b0, value[b-1]});
                    if (i != 10 * CLKS_PER_BIT - 1) @(negedge clk);
                    broken = rst;
                end
                if (broken) hit("reset in the middle of a byte");
                else begin
                    check("byte", {24'b0, value}, {24'b0, sent.pop_front()});
                    received++;
                end
            end
        end
    end

    initial begin
        if ($test$plusargs("trace")) begin
            $dumpfile("waves.vcd");
            $dumpvars;
        end
        declare_bin("start while busy");
        declare_bin("start in the first ready cycle");
        declare_bin("start after a pause");
        declare_bin("reset in the middle of a byte");
        {rst, start, data} = {1'b1, 1'b0, 8'h00};
        repeat (3) @(negedge clk);
        rst = 1'b0;
        // All 256 values, then random ones. start is random, so it often comes while busy
        for (int n = 0; n < 600; n++) begin
            bit was_busy;
            was_busy = 1'b0;
            do begin
                @(negedge clk);
                data  = ready && n < 256 ? n[7:0] : 8'($urandom);
                start = $urandom_range(3) != 0;
                if (start && !ready) hit("start while busy");
                if (start && ready)
                    hit(was_busy ? "start in the first ready cycle" : "start after a pause");
                was_busy = !ready;
            end while (!(start && ready));
            if (n % 100 == 99) begin  // pull reset in the middle of this byte
                repeat ($urandom_range(60, 5)) @(negedge clk);
                start = 1'b0;
                rst   = 1'b1;
                @(negedge clk);
                rst = 1'b0;
                sent.delete();
            end
        end
        @(negedge clk);
        start = 1'b0;
        repeat (12 * CLKS_PER_BIT) @(negedge clk);
        check("bytes received", received, 594);  // 600 minus the 6 cut by a reset
        check("bytes left over", sent.size(), 0);
        finish_test("uart_tx");
    end
endmodule

`default_nettype wire
