`timescale 1ns / 1ps
`default_nettype none

// Top level for the Nexys A7 board. See fpga_top.txt.
module fpga_top #(
    parameter string IMEM_INIT_FILE = "program.mem",
    parameter string DMEM_INIT_FILE = "data.mem"
) (
    input  wire logic clk_100mhz,
    input  wire logic cpu_resetn,  // the CPU RESET button, 0 while pressed
    output logic      uart_tx,
    output logic      led
);

    logic rst, wb_valid, io_write, uart_ready, unused_bits;
    logic [31:0] io_address;
    logic [ 7:0] io_write_data;

    // The button can change at any time, so it goes through two flip-flops. 0 means reset
    (* ASYNC_REG = "TRUE" *) logic [1:0] resetn_sync = 2'b00;

    always_ff @(posedge clk_100mhz) resetn_sync <= {resetn_sync[0], cpu_resetn};

    assign rst = ~resetn_sync[1];

    rv32i_core #(
        .IMEM_INIT_FILE(IMEM_INIT_FILE),
        .DMEM_INIT_FILE(DMEM_INIT_FILE)
    ) u_core (
        .clk          (clk_100mhz),
        .rst          (rst),
        .wb_valid     (wb_valid),
        .io_write     (io_write),
        .io_address   (io_address),
        .io_write_data(io_write_data),
        .io_read_data ({31'b0, uart_ready})
    );

    // io_address[2] is 0 for the data register and 1 for the status register
    uart_tx u_uart_tx (
        .clk  (clk_100mhz),
        .rst  (rst),
        .start(io_write & ~io_address[2]),
        .data (io_write_data),
        .ready(uart_ready),
        .tx   (uart_tx)
    );

    assign unused_bits = &{1'b0, io_address[31:3], io_address[1:0]};

    always_ff @(posedge clk_100mhz) begin
        if (rst) led <= 1'b0;
        else if (wb_valid) led <= 1'b1;
    end

endmodule

`default_nettype wire
