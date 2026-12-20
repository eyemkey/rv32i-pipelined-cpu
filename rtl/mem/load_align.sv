`timescale 1ns / 1ps
`default_nettype none

// Picks the loaded bytes out of the word and extends them. See load_align.txt.
module load_align
    import rv32i_pkg::*;
(
    input  wire logic [31:0] read_data_raw,
    input  wire logic [ 1:0] byte_offset,       // address[1:0]: which byte of the word
    input  wire logic [ 1:0] mem_access_size,
    input  wire logic        is_read_unsigned,
    output logic      [31:0] read_data
);

    logic [15:0] shifted;  // a byte or halfword never needs more than 16 bits

    assign shifted = 16'(read_data_raw >> {byte_offset, 3'b000});

    always_comb begin
        case (mem_access_size)
            SIZE_BYTE: read_data = {{24{!is_read_unsigned && shifted[7]}}, shifted[7:0]};
            SIZE_HALF: read_data = {{16{!is_read_unsigned && shifted[15]}}, shifted};
            default:   read_data = read_data_raw;
        endcase
    end

endmodule

`default_nettype wire
