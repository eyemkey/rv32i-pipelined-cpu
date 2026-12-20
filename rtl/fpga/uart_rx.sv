`timescale 1ns / 1ps
`default_nettype none

// Receives bytes from a serial line, 8N1. See uart_rx.txt.
module uart_rx #(
    parameter int CLKS_PER_BIT = 868  // 100 MHz / 115200 baud
) (
    input  wire logic       clk,
    input  wire logic       rst,
    input  wire logic       rx,
    output logic      [7:0] data,
    output logic            valid
);

    localparam int COUNT_BITS = $clog2(CLKS_PER_BIT);
    localparam logic [COUNT_BITS-1:0] LAST_CLK = COUNT_BITS'(CLKS_PER_BIT - 1);
    localparam logic [COUNT_BITS-1:0] HALF_BIT = COUNT_BITS'(CLKS_PER_BIT / 2 - 1);

    typedef enum logic [2:0] {
        IDLE,
        START,
        DATA,
        STOP,
        WAIT_HIGH
    } state_e;

    (* ASYNC_REG = "TRUE" *)logic   [           1:0] rx_sync = 2'b11;
    state_e                  state;
    logic   [COUNT_BITS-1:0] clk_count;
    logic   [           2:0] bit_count;
    logic                    line;

    always_ff @(posedge clk) rx_sync <= {rx_sync[0], rx};

    assign line = rx_sync[1];

    always_ff @(posedge clk) begin
        valid     <= 1'b0;
        clk_count <= clk_count + 1'b1;
        if (rst) state <= IDLE;
        else begin
            case (state)
                IDLE: begin
                    clk_count <= '0;
                    if (!line) state <= START;
                end
                // Half a bit after the edge, so every later sample is in the middle of a bit
                START:
                if (clk_count == HALF_BIT) begin
                    clk_count <= '0;
                    bit_count <= 3'd0;
                    state     <= line ? IDLE : DATA;
                end
                DATA:
                if (clk_count == LAST_CLK) begin
                    clk_count <= '0;
                    data      <= {line, data[7:1]};  // bit 0 comes first
                    bit_count <= bit_count + 3'd1;
                    if (bit_count == 3'd7) state <= STOP;
                end
                STOP:
                if (clk_count == LAST_CLK) begin
                    valid <= line;
                    state <= line ? IDLE : WAIT_HIGH;
                end
                default: if (line) state <= IDLE;  // WAIT_HIGH
            endcase
        end
    end

endmodule

`default_nettype wire
