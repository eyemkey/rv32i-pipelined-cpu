`timescale 1ns / 1ps
`default_nettype none

// Instruction memory: a BRAM used as a ROM, read on the clock edge. See imem.txt.
module imem #(
    parameter int    SIZE_BYTES = 65536,         // a power of two
    parameter string INIT_FILE  = "program.mem"  // "" leaves the memory unloaded
) (
    input  wire logic        clk,
    input  wire logic        rst,
    input  wire logic        en,
    input  wire logic [31:0] pc,
    output logic      [31:0] instruction
);

    localparam logic [31:0] NOP = 32'h0000_0013;  // ADDI x0, x0, 0
    localparam int WORDS = SIZE_BYTES / 4;
    localparam int INDEX_BITS = $clog2(WORDS);

    (* ram_style = "block" *)logic [          31:0] memory      [WORDS];
    logic [INDEX_BITS-1:0] index;
    logic                  unused_bits;

    assign index       = pc[INDEX_BITS+1:2];
    assign unused_bits = &{1'b0, pc[31:INDEX_BITS+2], pc[1:0]};  // see memory_map.txt

    initial if (INIT_FILE != "") $readmemh(INIT_FILE, memory);

    // rst first, so the synthesized BRAM enable is (rst | en)
    always_ff @(posedge clk) begin
        if (rst) instruction <= NOP;
        else if (en) instruction <= memory[index];
    end

endmodule

`default_nettype wire
