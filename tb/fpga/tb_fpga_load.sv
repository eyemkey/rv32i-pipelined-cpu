`timescale 1ns / 1ps
`default_nettype none

// Technique: the whole evening at the board, played by the testbench. It flips SW0 with bouncing
// contacts, sends the exact bytes that scripts/load_program.py would send into the uart_rx pin at
// the real baud rate, and reads the uart_tx pin like the laptop does. Only the debounce time is
// shorter than on the board, 0.1 ms instead of 10 ms.
module tb_fpga_load;
    import tb_pkg::*;

    localparam real   BIT_NS = 1.0e9 / 115200;
    localparam int    DEBOUNCE_CLKS = 10000;
    localparam string HELLO = "hello world from RV32I\r\n";

    logic clk_100mhz = 1'b0;
    logic cpu_resetn = 1'b0;
    logic load_switch = 1'b0;
    logic uart_rx = 1'b1;
    logic uart_tx, led, led_load_mode, led_load_error;

    fpga_top #(
        .IMEM_INIT_FILE("../programs/fpga_hello/program.mem"),
        .DMEM_INIT_FILE("../programs/fpga_hello/data.mem"),
        .DEBOUNCE_CLKS (DEBOUNCE_CLKS)
    ) dut (
        .*
    );

    bind rv32i_core core_assertions assertions (.*);

    always #5 clk_100mhz = ~clk_100mhz;

    // ---- The laptop's receiver ----

    string text = "";

    initial
        forever begin
            logic [7:0] value;
            @(negedge uart_tx);
            #(BIT_NS / 2) check("start bit", {31'b0, uart_tx}, 32'd0);
            for (int i = 0; i < 8; i++) #(BIT_NS) value[i] = uart_tx;
            #(BIT_NS) check("stop bit", {31'b0, uart_tx}, 32'd1);
            text = {text, string'(value)};
        end

    task automatic expect_text(input string what, input string expected);
        #(15 * BIT_NS);  // a reply that starts now takes 10 bits
        check({what, ": number of characters"}, text.len(), expected.len());
        for (int i = 0; i < expected.len() && i < text.len(); i++)
            check($sformatf("%s: character %0d", what, i), {24'b0, text[i]}, {24'b0, expected[i]});
        text = "";
    endtask

    // ---- The laptop's sender and the switch ----

    logic [7:0] packet      [16384];
    int         packet_size;

    task automatic read_packet(input string name);
        int file, value;
        packet_size = 0;
        file        = $fopen({"../programs/fpga_", name, "/packet.mem"}, "r");
        if (file == 0) $fatal(1, "can't open the packet of %s", name);
        while ($fscanf(file, "%h", value) == 1) packet[packet_size++] = value[7:0];
        $fclose(file);
    endtask

    task automatic send_packet(input int count);
        for (int n = 0; n < count; n++) begin
            uart_rx = 1'b0;
            #(BIT_NS);
            for (int i = 0; i < 8; i++) begin
                uart_rx = packet[n][i];
                #(BIT_NS);
            end
            uart_rx = 1'b1;
            #(BIT_NS);
        end
    endtask

    task automatic flip_switch(input logic value);
        repeat (5) begin
            load_switch = value;
            #($urandom_range(40000, 100)) load_switch = ~value;
            #($urandom_range(40000, 100));
        end
        load_switch = value;
        #(DEBOUNCE_CLKS * 10 + 100);
        check("led_load_mode follows the switch", {31'b0, led_load_mode}, {31'b0, value});
    endtask

    task automatic check_leds(input string what, input logic running, input logic error);
        check({what, ": led"}, {31'b0, led}, {31'b0, running});
        check({what, ": led_load_error"}, {31'b0, led_load_error}, {31'b0, error});
    endtask

    initial begin
        if ($test$plusargs("trace")) begin
            $dumpfile("waves.vcd");
            $dumpvars;
        end
        declare_bin("program from the bitstream");
        declare_bin("switch up in the middle of the text");
        declare_bin("load and run");
        declare_bin("start_count restored by a load");
        declare_bin("damaged transfer");
        declare_bin("broken off transfer");
        declare_bin("bytes while the CPU runs");

        // The program in the bitstream still works, and stops when SW0 goes up
        #203 cpu_resetn = 1'b1;
        #(45.3 * BIT_NS);
        check_leds("hello running", 1'b1, 1'b0);
        flip_switch(1'b1);
        check_leds("hello stopped", 1'b0, 1'b0);
        #(12 * BIT_NS);
        check("hello was cut short", 32'(text.len() > 0 && text.len() < HELLO.len()), 32'd1);
        text = "";
        hit("program from the bitstream");
        hit("switch up in the middle of the text");

        // Load another one. Nothing runs until SW0 goes down, and then it starts exactly once,
        // although the switch bounces
        read_packet("load_check");
        send_packet(packet_size);
        expect_text("reply", "K");
        check_leds("loaded, SW0 still up", 1'b0, 1'b0);
        flip_switch(1'b0);
        #(25 * BIT_NS);
        expect_text("load_check, first start", "1!");
        check_leds("load_check", 1'b1, 1'b0);
        check("tohost", dut.u_core.u_dmem.memory[0], 32'd1);
        hit("load and run");

        // The reset button starts it again but doesn't restore .data
        cpu_resetn = 1'b0;
        #1003 cpu_resetn = 1'b1;
        #(25 * BIT_NS);
        expect_text("load_check, after the button", "2!");

        // With SW0 down the CPU must not care about the line
        send_packet(40);
        check_leds("bytes while running", 1'b1, 1'b0);
        expect_text("bytes while running", "");
        hit("bytes while the CPU runs");

        // One flipped bit: the CPU may not start, not even with SW0 down or after the button
        flip_switch(1'b1);
        packet[packet_size/2] ^= 8'h10;
        send_packet(packet_size);
        expect_text("reply to a damaged packet", "C");
        check_leds("damaged", 1'b0, 1'b1);
        flip_switch(1'b0);
        cpu_resetn = 1'b0;
        #1003 cpu_resetn = 1'b1;
        #(30 * BIT_NS);
        expect_text("damaged program", "");
        check_leds("damaged, SW0 down", 1'b0, 1'b1);
        hit("damaged transfer");

        // The cable is pulled in the middle, then the whole thing is sent again
        flip_switch(1'b1);
        read_packet("load_check");
        send_packet(packet_size / 2);
        expect_text("broken off", "");
        check_leds("broken off", 1'b0, 1'b1);
        flip_switch(1'b0);
        flip_switch(1'b1);
        hit("broken off transfer");
        send_packet(packet_size);
        expect_text("reply after a broken transfer", "K");
        flip_switch(1'b0);
        #(25 * BIT_NS);
        expect_text("a load restores start_count", "1!");
        hit("start_count restored by a load");

        // Back to hello, this time loaded
        flip_switch(1'b1);
        read_packet("hello");
        send_packet(packet_size);
        expect_text("reply for hello", "K");
        flip_switch(1'b0);
        #(10 * (HELLO.len() + 2) * BIT_NS);
        expect_text("hello, loaded", HELLO);
        check_leds("hello, loaded", 1'b1, 1'b0);
        finish_test("fpga_load");
    end

    initial begin
        #(2000ms) $fatal(1, "fpga_load: timeout");
    end
endmodule

`default_nettype wire
