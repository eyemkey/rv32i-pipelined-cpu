`timescale 1ns / 1ps
`default_nettype none

// Technique: a model stands in for a part that only exists on the FPGA. MMCME2_BASE.sv plays the
// clock generator. The test measures the clock that reaches the CPU, checks that nothing runs before
// that clock is stable, and reads hello.c's text at the real baud rate. If CLKS_PER_BIT didn't match
// the faster clock, the text would be garbage.
module tb_board_top;
    import tb_pkg::*;

    localparam real   BIT_NS = 1.0e9 / 115200;
    localparam string TEXT   = "hello world from RV32I\r\n";

    logic clk_100mhz = 1'b0;
    logic cpu_resetn = 1'b1;  // nobody presses the button, so only locked holds the reset
    logic load_switch = 1'b0;
    logic uart_rx = 1'b1;
    logic uart_tx, led, led_load_mode, led_load_error;

    board_top #(
        .IMEM_INIT_FILE("../programs/fpga_hello/program.mem"),
        .DMEM_INIT_FILE("../programs/fpga_hello/data.mem")
    ) dut (
        .*
    );

    bind rv32i_core core_assertions assertions (.*);

    always #5 clk_100mhz = ~clk_100mhz;

    task automatic receive_text(input int count);
        logic [7:0] value;
        for (int c = 0; c < count; c++) begin
            wait (uart_tx === 1'b1);
            @(negedge uart_tx);
            #(BIT_NS / 2) check("start bit", {31'b0, uart_tx}, 32'd0);
            for (int i = 0; i < 8; i++) #(BIT_NS) value[i] = uart_tx;
            #(BIT_NS) check("stop bit", {31'b0, uart_tx}, 32'd1);
            check($sformatf("character %0d", c), {24'b0, value}, {24'b0, TEXT[c]});
        end
    endtask

    // Until the clock is stable, the CPU may not run
    initial
        while (dut.locked !== 1'b1) begin
            @(posedge dut.clk_fast or posedge dut.locked);
            if (dut.locked !== 1'b1)
                check("led before the clock is stable", {31'b0, led === 1'b1}, 32'd0);
        end

    initial begin
        realtime start;
        if ($test$plusargs("trace")) begin
            $dumpfile("waves.vcd");
            $dumpvars;
        end
        declare_bin("reset until the clock is stable");
        declare_bin("150 MHz");
        declare_bin("whole text");
        declare_bin("reset button");

        // The clock already runs before it is stable. The two flip-flops of the synchronizer must hold
        // the reset during that time
        repeat (10) @(posedge dut.clk_fast);
        check("not locked yet", {31'b0, dut.locked}, 32'd0);
        check("rst before the clock is stable", {31'b0, dut.u_fpga_top.rst}, 32'd1);
        check("core_rst before the clock is stable", {31'b0, dut.u_fpga_top.core_rst}, 32'd1);
        hit("reset until the clock is stable");

        // The program prints as soon as it runs, so the clock is measured while the text arrives.
        // 1500 cycles at 150 MHz are 10 us
        wait (dut.locked);
        fork
            begin
                @(posedge dut.clk_fast) start = $realtime;
                repeat (1500) @(posedge dut.clk_fast);
                check("150 MHz", 32'(($realtime - start) > 9990.0 && ($realtime - start) < 10010.0),
                      32'd1);
                hit("150 MHz");
            end
            receive_text(TEXT.len());
        join
        check("led", {31'b0, led}, 32'd1);
        check("tohost", dut.u_fpga_top.u_core.u_dmem.memory[0], 32'd1);
        hit("whole text");

        // The button still works through the extra gate
        cpu_resetn = 1'b0;
        #1003 check("led after the button", {31'b0, led}, 32'd0);
        cpu_resetn = 1'b1;
        receive_text(5);
        hit("reset button");
        finish_test("board_top");
    end

    initial begin
        #(20ms) $fatal(1, "board_top: timeout");
    end
endmodule

`default_nettype wire
