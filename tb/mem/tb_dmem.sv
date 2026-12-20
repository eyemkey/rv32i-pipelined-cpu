`timescale 1ns / 1ps
`default_nettype none

// Technique: a byte-level scoreboard. The model is an array of bytes, so byte enables are checked
// without copying how the RTL stores words. Random traffic stays in a few words, so reads often hit
// something just written. The load port writes whole words at the same time, never the word that the
// other port is using.
module tb_dmem;
    import tb_pkg::*;

    localparam int WORDS = 16384;

    logic clk = 1'b0;
    logic [31:0] address, d_in, read_data_raw;
    logic [3:0] w_en;
    logic       load_w_en = 1'b0;
    logic [31:0] load_address = 32'b0, load_data = 32'b0;
    logic [31:0] contents[  WORDS];
    logic [ 7:0] model   [4*WORDS];

    dmem #(.INIT_FILE("")) dut (.*);

    always #5 clk = ~clk;

    initial begin
        logic [31:0] expected, last_written;
        logic compare;
        int   base;
        if ($test$plusargs("trace")) begin
            $dumpfile("waves.vcd");
            $dumpvars;
        end
        for (int i = 0; i < 16; i++) declare_bin($sformatf("w_en %b", 4'(i)));
        declare_bin("store then load from the same word");
        declare_bin("last word");
        declare_bin("load a word during a store");
        declare_bin("load a word during a read");
        declare_bin("read a loaded word");
        foreach (contents[i]) begin
            contents[i] = $urandom;
            for (int b = 0; b < 4; b++) model[4*i+b] = contents[i][8*b+:8];
        end
        $writememh("data.mem", contents);
        $readmemh("data.mem", dut.memory);

        {address, d_in, w_en} = '0;
        compare               = 1'b0;
        last_written          = '1;
        repeat (50000) begin
            @(negedge clk);
            if (compare) check($sformatf("read %h", address), read_data_raw, expected);
            address = {16'h8002, 16'($urandom_range(3) == 0 ? $urandom : $urandom_range(31))};
            if ($urandom_range(50) == 0) address[15:0] = 16'hFFFF;
            if ($urandom_range(20) == 0) address[31:16] = 16'($urandom);  // upper bits are ignored
            if ($urandom_range(4) == 0) address[15:2] = load_address[15:2];
            d_in = $urandom;
            w_en = $urandom_range(1) == 0 ? 4'($urandom) : 4'b0;
            base = (address % 65536) / 4 * 4;
            hit($sformatf("w_en %b", w_en));
            if (base == 65532) hit("last word");
            compare = w_en == 4'b0;  // dmem.txt: a store's read data is never used
            if (compare) begin
                for (int b = 0; b < 4; b++) expected[8*b+:8] = model[base+b];
                if (load_w_en && load_address[15:2] == address[15:2]) hit("read a loaded word");
                if (last_written == base) hit("store then load from the same word");
            end
            for (int b = 0; b < 4; b++) if (w_en[b]) model[base+b] = d_in[8*b+:8];
            last_written = (w_en != 0) ? base : '1;

            load_address = {16'h8002, 14'($urandom_range(7)), 2'b00};
            load_data    = $urandom;
            load_w_en    = $urandom_range(2) == 0 && load_address[15:2] != address[15:2];
            if (load_w_en) begin
                for (int b = 0; b < 4; b++) model[load_address[15:0]+b] = load_data[8*b+:8];
                hit(w_en != 0 ? "load a word during a store" : "load a word during a read");
            end
        end
        finish_test("dmem");
    end
endmodule

`default_nettype wire
