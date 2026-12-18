`timescale 1ns / 1ps
`default_nettype none

// Technique: exhaustive over size, offset and sign. The expected value is built byte by byte, like
// reading from a byte-addressed memory.
module tb_load_align;
    import tb_pkg::*;

    logic [31:0] read_data_raw, read_data;
    logic [1:0] mem_alu_out, mem_access_size;
    logic is_read_unsigned;

    load_align dut (.*);

    initial begin
        if ($test$plusargs("trace")) begin
            $dumpfile("waves.vcd");
            $dumpvars;
        end
        for (int size = 0; size < 3; size++)
        for (int offset = 0; offset < 4; offset += 1 << size)
        for (int top = 0; top < 2; top++)
        declare_bin($sformatf("size %0d offset %0d top bit %0d", size, offset, top));

        repeat (1000)
        for (int size = 0; size < 3; size++)
        for (int offset = 0; offset < 4; offset += 1 << size)
        for (int u = 0; u < 2; u++) begin
            logic [31:0] expected;
            logic        top;
            read_data_raw                                    = $urandom;
            {mem_access_size, mem_alu_out, is_read_unsigned} = {2'(size), 2'(offset), 1'(u)};
            #1;
            top = read_data_raw[8*(offset+(1<<size))-1];
            for (int i = 0; i < 4; i++)
            expected[8*i+:8] = i < (1 << size) ? read_data_raw[8*(offset+i)+:8]
                                             : (top && u == 0) ? 8'hFF : 8'h00;
            check($sformatf(
                  "size %0d offset %0d unsigned %0d raw %h", size, offset, u, read_data_raw),
                  read_data, expected);
            hit($sformatf("size %0d offset %0d top bit %0d", size, offset, top));
        end
        finish_test("load_align");
    end
endmodule

`default_nettype wire
