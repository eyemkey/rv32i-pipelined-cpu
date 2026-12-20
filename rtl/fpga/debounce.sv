`timescale 1ns / 1ps
`default_nettype none

// Makes one clean edge out of a bouncing switch. See debounce.txt.
module debounce #(
    parameter int STABLE_CLKS = 1_000_000  // 10 ms at 100 MHz
) (
    input  wire logic clk,
    input  wire logic in,
    output logic      out = 1'b0
);

    localparam int COUNT_BITS = $clog2(STABLE_CLKS);
    localparam logic [COUNT_BITS-1:0] LAST_CLK = COUNT_BITS'(STABLE_CLKS - 1);

    (* ASYNC_REG = "TRUE" *)logic [           1:0] in_sync = 2'b00;
    logic [COUNT_BITS-1:0] clk_count = '0;  // how long in has been different from out

    always_ff @(posedge clk) begin
        in_sync <= {in_sync[0], in};
        if (in_sync[1] == out) clk_count <= '0;
        else if (clk_count == LAST_CLK) begin
            out       <= in_sync[1];
            clk_count <= '0;
        end else clk_count <= clk_count + 1'b1;
    end

endmodule

`default_nettype wire
