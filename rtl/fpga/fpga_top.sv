`timescale 1ns / 1ps
`default_nettype none

// Top level for the Nexys A7 board. See fpga_top.txt.
module fpga_top #(
    parameter string IMEM_INIT_FILE = "program.mem",
    parameter string DMEM_INIT_FILE = "data.mem",
    parameter int    CLKS_PER_BIT   = 868,            // 100 MHz / 115200 baud
    parameter int    DEBOUNCE_CLKS  = 1_000_000       // 10 ms at 100 MHz
) (
    input  wire logic clk_100mhz,
    input  wire logic cpu_resetn,     // the CPU RESET button, 0 while pressed
    input  wire logic load_switch,    // SW0
    input  wire logic uart_rx,
    output logic      uart_tx,
    output logic      led,
    output logic      led_load_mode,
    output logic      led_load_error
);

    logic rst, core_rst, wb_valid, io_write, uart_ready, unused_bits;
    logic [31:0] io_address;
    logic [ 7:0] io_write_data;

    logic load_mode, memory_ok, rx_valid, load_w_en, reply_valid;
    logic [7:0] rx_data, reply_data;
    logic [31:0] load_address, load_data;

    // ---- Reset ----

    // The button can change at any time, so it goes through two flip-flops. 0 means reset
    (* ASYNC_REG = "TRUE" *) logic [1:0] resetn_sync = 2'b00;

    always_ff @(posedge clk_100mhz) resetn_sync <= {resetn_sync[0], cpu_resetn};

    assign rst = ~resetn_sync[1];

    // One flip-flop, so the core's reset doesn't start behind a gate
    always_ff @(posedge clk_100mhz) core_rst <= rst | load_mode | ~memory_ok;

    // ---- The CPU ----

    rv32i_core #(
        .IMEM_INIT_FILE(IMEM_INIT_FILE),
        .DMEM_INIT_FILE(DMEM_INIT_FILE)
    ) u_core (
        .clk          (clk_100mhz),
        .rst          (core_rst),
        .wb_valid     (wb_valid),
        .io_write     (io_write),
        .io_address   (io_address),
        .io_write_data(io_write_data),
        .io_read_data ({31'b0, uart_ready}),
        .load_w_en    (load_w_en),
        .load_address (load_address),
        .load_data    (load_data)
    );

    // io_address[2] is 0 for the data register and 1 for the status register. The loader only
    // replies while the CPU is in reset
    uart_tx #(
        .CLKS_PER_BIT(CLKS_PER_BIT)
    ) u_uart_tx (
        .clk  (clk_100mhz),
        .rst  (rst),
        .start((io_write & ~io_address[2]) | reply_valid),
        .data (reply_valid ? reply_data : io_write_data),
        .ready(uart_ready),
        .tx   (uart_tx)
    );

    assign unused_bits = &{1'b0, io_address[31:3], io_address[1:0]};

    // ---- The program loader ----

    debounce #(
        .STABLE_CLKS(DEBOUNCE_CLKS)
    ) u_debounce (
        .clk(clk_100mhz),
        .in (load_switch),
        .out(load_mode)
    );

    uart_rx #(
        .CLKS_PER_BIT(CLKS_PER_BIT)
    ) u_uart_rx (
        .clk  (clk_100mhz),
        .rst  (rst),
        .rx   (uart_rx),
        .data (rx_data),
        .valid(rx_valid)
    );

    loader u_loader (
        .clk         (clk_100mhz),
        .rst         (rst),
        .load_mode   (load_mode),
        .rx_valid    (rx_valid),
        .rx_data     (rx_data),
        .load_w_en   (load_w_en),
        .load_address(load_address),
        .load_data   (load_data),
        .reply_valid (reply_valid),
        .reply_data  (reply_data),
        .memory_ok   (memory_ok)
    );

    // ---- LEDs ----

    always_ff @(posedge clk_100mhz) begin
        if (core_rst) led <= 1'b0;
        else if (wb_valid) led <= 1'b1;
    end

    assign led_load_mode  = load_mode;
    assign led_load_error = ~memory_ok;

endmodule

`default_nettype wire
