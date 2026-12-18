`timescale 1ns / 1ps
`default_nettype none

// Data memory: a 32-bit wide BRAM with byte write enables. See dmem.txt.
module dmem #(
    parameter int    SIZE_BYTES = 65536,      // a power of two
    parameter string INIT_FILE  = "data.mem"  // "" leaves the memory unloaded
) (
    input  wire logic        clk,
    input  wire logic [31:0] address,
    input  wire logic [31:0] d_in,
    input  wire logic [ 3:0] w_en,
    output logic      [31:0] read_data_raw
);

    localparam int WORDS = SIZE_BYTES / 4;
    localparam int INDEX_BITS = $clog2(WORDS);

    (* ram_style = "block" *)logic [          31:0] memory      [WORDS];
    logic [INDEX_BITS-1:0] index;
    logic                  unused_bits;

    assign index       = address[INDEX_BITS+1:2];
    assign unused_bits = &{1'b0, address[31:INDEX_BITS+2], address[1:0]};  // see memory_map.txt

    initial if (INIT_FILE != "") $readmemh(INIT_FILE, memory);

    always_ff @(posedge clk) begin
        for (int i = 0; i < 4; i++) begin
            if (w_en[i]) memory[index][8*i+:8] <= d_in[8*i+:8];
        end
        read_data_raw <= memory[index];
    end

endmodule

`default_nettype wire
