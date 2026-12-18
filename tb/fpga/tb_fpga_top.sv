`timescale 1ns / 1ps
`default_nettype none

// Technique: end to end. It runs the compiled C program on the whole design and reads the text from
// the uart_tx pin, at the real baud rate, the way the laptop will. Then it presses the reset button
// in the middle of the text, at a time unrelated to the clock, and the text must start over.
module tb_fpga_top;
    import tb_pkg::*;

    localparam real   BIT_NS = 1.0e9 / 115200;
    localparam string TEXT   = "hello world from RV32I\r\n";

    logic clk_100mhz = 1'b0;
    logic cpu_resetn = 1'b0;
    logic uart_tx, led;

    fpga_top #(
        .IMEM_INIT_FILE("../programs/fpga_hello/program.mem"),
        .DMEM_INIT_FILE("../programs/fpga_hello/data.mem")
    ) dut (
        .*
    );

    bind rv32i_core core_assertions assertions (.*);

    always #5 clk_100mhz = ~clk_100mhz;

    task automatic receive(output logic [7:0] value);
        wait (uart_tx === 1'b1);
        @(negedge uart_tx);
        #(BIT_NS / 2) check("start bit", {31'b0, uart_tx}, 32'd0);
        for (int i = 0; i < 8; i++) #(BIT_NS) value[i] = uart_tx;
        #(BIT_NS) check("stop bit", {31'b0, uart_tx}, 32'd1);
    endtask

    task automatic receive_text(input int count);
        logic [7:0] value;
        for (int i = 0; i < count; i++) begin
            receive(value);
            check($sformatf("character %0d", i), {24'b0, value}, {24'b0, TEXT[i]});
        end
    endtask

    initial begin
        if ($test$plusargs("trace")) begin
            $dumpfile("waves.vcd");
            $dumpvars;
        end
        declare_bin("whole text");
        declare_bin("reset in the middle of the text");
        #203 check("led during reset", {31'b0, led}, 32'd0);
        cpu_resetn = 1'b1;
        receive_text(10);
        check("led while running", {31'b0, led}, 32'd1);
        #(3.3 * BIT_NS) cpu_resetn = 1'b0;
        #1003 check("led after the button", {31'b0, led}, 32'd0);
        check("the line is idle in reset", {31'b0, uart_tx}, 32'd1);
        hit("reset in the middle of the text");
        cpu_resetn = 1'b1;
        receive_text(TEXT.len());
        hit("whole text");
        // Nothing after the text, and main returned 0
        #(20 * BIT_NS) check("the line is idle after the text", {31'b0, uart_tx}, 32'd1);
        check("tohost", dut.u_core.u_dmem.memory[0], 32'd1);
        finish_test("fpga_top");
    end

    initial begin
        #(60ms) $fatal(1, "fpga_top: timeout");
    end
endmodule

`default_nettype wire
