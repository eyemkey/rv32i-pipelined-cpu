`timescale 1ns / 1ps
`default_nettype none

// 32 registers, two immediate reads, one clocked write, same-cycle bypass. See regfile.txt.
// No reset, so Vivado can build the array from LUT RAM.
module regfile (
    input  wire logic        clk,
    input  wire logic [ 4:0] rs1,
    input  wire logic [ 4:0] rs2,
    input  wire logic [ 4:0] rd,
    input  wire logic [31:0] wr_data,
    input  wire logic        reg_write,
    output logic      [31:0] rs1_data,
    output logic      [31:0] rs2_data
);

    logic [31:0] registers[32];
    logic        writes;

    // Writes to x0 are ignored
    assign writes = reg_write && (rd != 5'd0);

    // Starting values, loaded when the FPGA is configured
    initial for (int i = 0; i < 32; i++) registers[i] = 32'b0;

    always_ff @(posedge clk) begin
        if (writes) registers[rd] <= wr_data;
    end

    always_comb begin
        if (rs1 == 5'd0) rs1_data = 32'b0;
        else if (writes && rd == rs1) rs1_data = wr_data;
        else rs1_data = registers[rs1];
    end

    always_comb begin
        if (rs2 == 5'd0) rs2_data = 32'b0;
        else if (writes && rd == rs2) rs2_data = wr_data;
        else rs2_data = registers[rs2];
    end

endmodule

`default_nettype wire
