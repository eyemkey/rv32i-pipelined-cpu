`timescale 1ns / 1ps
`default_nettype none

// Sends bytes over a serial line, 8N1. See uart_tx.txt.
module uart_tx #(
    parameter int CLKS_PER_BIT = 868  // 100 MHz / 115200 baud
) (
    input  wire logic       clk,
    input  wire logic       rst,
    input  wire logic       start,
    input  wire logic [7:0] data,
    output logic            ready,
    output logic            tx
);

    localparam int COUNT_BITS = $clog2(CLKS_PER_BIT);
    localparam logic [COUNT_BITS-1:0] LAST_CLK = COUNT_BITS'(CLKS_PER_BIT - 1);

    logic [8:0] shift;  // what comes after the bit on tx: the rest of the data, then the stop bit
    logic [3:0] bits_left;  // 10 right after start, 0 when idle
    logic [COUNT_BITS-1:0] clk_count;

    assign ready = bits_left == 4'd0;

    always_ff @(posedge clk) begin
        if (rst) begin
            tx        <= 1'b1;
            bits_left <= 4'd0;
        end else if (ready) begin
            if (start) begin
                tx        <= 1'b0;  // start bit
                shift     <= {1'b1, data};
                bits_left <= 4'd10;
                clk_count <= '0;
            end
        end else if (clk_count == LAST_CLK) begin
            tx        <= shift[0];
            shift     <= {1'b1, shift[8:1]};
            bits_left <= bits_left - 4'd1;
            clk_count <= '0;
        end else begin
            clk_count <= clk_count + 1'b1;
        end
    end

endmodule

`default_nettype wire
