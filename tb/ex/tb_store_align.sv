`timescale 1ns / 1ps
`default_nettype none

// Technique: exhaustive. There are only 7 legal size and offset pairs, so test all of them. The check
// looks at the effect on a word of memory, because lanes with w_en = 0 don't matter.
module tb_store_align;
    import tb_pkg::*;

    logic [31:0] rs2_data, store_data;
    logic [1:0] byte_offset, mem_access_size;
    logic       is_mem_write;
    logic [3:0] w_en;

    store_align dut (.*);

    initial begin
        logic [7:0] memory[4], old_bytes[4];
        if ($test$plusargs("trace")) begin
            $dumpfile("waves.vcd");
            $dumpvars;
        end
        for (int size = 0; size < 3; size++)
        for (int offset = 0; offset < 4; offset += 1 << size)
        declare_bin($sformatf("size %0d offset %0d", size, offset));
        declare_bin("not a store");

        repeat (500)
        for (int size = 0; size < 3; size++)
        for (int offset = 0; offset < 4; offset += 1 << size)
        for (int is_store = 0; is_store < 2; is_store++) begin
            rs2_data                                     = $urandom;
            {mem_access_size, byte_offset, is_mem_write} = {2'(size), 2'(offset), 1'(is_store)};
            foreach (old_bytes[i]) old_bytes[i] = 8'($urandom);
            #1;
            foreach (memory[i]) memory[i] = w_en[i] ? store_data[8*i+:8] : old_bytes[i];
            foreach (memory[i]) begin
                logic       written;
                logic [7:0] expected;
                written  = is_store != 0 && i >= offset && i < offset + (1 << size);
                expected = written ? 8'(rs2_data >> (8 * (i - offset))) : old_bytes[i];
                check($sformatf("size %0d offset %0d byte %0d", size, offset, i), 32'(memory[i]),
                      32'(expected));
                check($sformatf("size %0d offset %0d w_en[%0d]", size, offset, i), 32'(w_en[i]),
                      32'(written));
            end
            if (is_store != 0) hit($sformatf("size %0d offset %0d", size, offset));
            else hit("not a store");
        end
        finish_test("store_align");
    end
endmodule

`default_nettype wire
