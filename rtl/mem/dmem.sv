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
    input  wire logic        load_w_en,
    input  wire logic [31:0] load_address,
    input  wire logic [31:0] load_data,
    output logic      [31:0] read_data_raw
);

    localparam int WORDS = SIZE_BYTES / 4;
    localparam int INDEX_BITS = $clog2(WORDS);

    (* ram_style = "block" *) logic [31:0] memory[WORDS];
    logic [INDEX_BITS-1:0] index, load_index;
    logic unused_bits;

    assign index = address[INDEX_BITS+1:2];
    assign load_index = load_address[INDEX_BITS+1:2];
    // See memory_map.txt
    assign unused_bits = &{1'b0, address[31:INDEX_BITS+2], address[1:0],
                           load_address[31:INDEX_BITS+2], load_address[1:0]};

    initial if (INIT_FILE != "") $readmemh(INIT_FILE, memory);

    // Two plain always blocks, one for each port of the BRAM. Both write memory, which always_ff
    // doesn't allow, and Vivado only infers a BRAM with two write ports from this form
    always @(posedge clk) begin
        for (int i = 0; i < 4; i++) begin
            if (w_en[i]) memory[index][8*i+:8] <= d_in[8*i+:8];
        end
        read_data_raw <= memory[index];
    end

    always @(posedge clk) if (load_w_en) memory[load_index] <= load_data;

endmodule

`default_nettype wire
