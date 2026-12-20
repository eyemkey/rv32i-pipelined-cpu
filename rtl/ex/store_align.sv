`timescale 1ns / 1ps
`default_nettype none

// Places store data in the right byte lanes of the word. See store_align.txt.
module store_align
    import rv32i_pkg::*;
(
    input  wire logic [31:0] rs2_data,
    input  wire logic [ 1:0] byte_offset,      // address[1:0]: which byte of the word
    input  wire logic [ 1:0] mem_access_size,
    input  wire logic        is_mem_write,
    output logic      [31:0] store_data,
    output logic      [ 3:0] w_en
);

    // The data is repeated in every lane, so w_en alone decides which bytes are written
    always_comb begin
        store_data = rs2_data;
        w_en       = 4'b0000;
        case (mem_access_size)
            SIZE_BYTE: begin
                store_data = {4{rs2_data[7:0]}};
                w_en       = 4'b0001 << byte_offset;
            end
            SIZE_HALF: begin
                store_data = {2{rs2_data[15:0]}};
                w_en       = 4'b0011 << byte_offset;
            end
            SIZE_WORD: w_en = 4'b1111;
            default:   w_en = 4'b0000;  // size 3 is never generated
        endcase
        if (!is_mem_write) w_en = 4'b0000;
    end

endmodule

`default_nettype wire
