`timescale 1ns / 1ps
`default_nettype none

// fpga_top with a faster clock, made by the FPGA's clock generator (MMCM). See board_top.txt.
module board_top #(
    parameter string IMEM_INIT_FILE = "program.mem",
    parameter string DMEM_INIT_FILE = "data.mem",
    parameter real   MULT           = 9.0,
    parameter real   DIVIDE         = 6.0,
    parameter int    MHZ            = 150             // must be 100 * MULT / DIVIDE
) (
    input  wire logic clk_100mhz,
    input  wire logic cpu_resetn,
    input  wire logic load_switch,
    input  wire logic uart_rx,
    output logic      uart_tx,
    output logic      led,
    output logic      led_load_mode,
    output logic      led_load_error
);

    logic clk_fast, clk_mmcm, feedback, locked;

    MMCME2_BASE #(
        .CLKIN1_PERIOD   (10.0),
        .CLKFBOUT_MULT_F (MULT),
        .CLKOUT0_DIVIDE_F(DIVIDE)
    ) u_mmcm (
        .CLKIN1  (clk_100mhz),
        .CLKFBIN (feedback),
        .CLKFBOUT(feedback),
        .CLKOUT0 (clk_mmcm),
        .LOCKED  (locked),
        .RST     (1'b0),
        .PWRDWN  (1'b0)
    );

    // Puts the clock on the clock network, which reaches the whole chip
    BUFG u_bufg (
        .I(clk_mmcm),
        .O(clk_fast)
    );

    // The UART and the debouncer count clock cycles, so their numbers grow with the clock.
    // Everything stays in reset until the new clock is stable
    fpga_top #(
        .IMEM_INIT_FILE(IMEM_INIT_FILE),
        .DMEM_INIT_FILE(DMEM_INIT_FILE),
        .CLKS_PER_BIT  (MHZ * 1_000_000 / 115200),
        .DEBOUNCE_CLKS (MHZ * 10_000)
    ) u_fpga_top (
        .clk_100mhz    (clk_fast),
        .cpu_resetn    (cpu_resetn & locked),
        .load_switch   (load_switch),
        .uart_rx       (uart_rx),
        .uart_tx       (uart_tx),
        .led           (led),
        .led_load_mode (led_load_mode),
        .led_load_error(led_load_error)
    );

endmodule

`default_nettype wire
