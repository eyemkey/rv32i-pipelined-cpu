`timescale 1ns / 1ps
`default_nettype none

// Technique: check a one-cycle-latency memory. The testbench writes its own program file, then compares
// each output with the address from the cycle before. The load port writes at the same time, like the
// second port of the BRAM can.
module tb_imem;
    import tb_pkg::*;

    localparam int          WORDS = 16384;
    localparam logic [31:0] NOP   = 32'h0000_0013;  // ADDI x0, x0, 0

    logic clk = 1'b0;
    logic rst, en;
    logic [31:0] pc, instruction;
    logic load_w_en = 1'b0;
    logic [31:0] load_address = 32'b0, load_data = 32'b0;
    logic [31:0] contents[WORDS];

    imem #(.INIT_FILE("")) dut (.*);

    always #5 clk = ~clk;

    initial begin
        logic [31:0] expected;
        logic        compare;
        if ($test$plusargs("trace")) begin
            $dumpfile("waves.vcd");
            $dumpvars;
        end
        declare_bin("read");
        declare_bin("hold");
        declare_bin("reset while en is low");
        declare_bin("reset while en is high");
        declare_bin("last word");
        declare_bin("load a word");
        declare_bin("read a loaded word");
        foreach (contents[i]) contents[i] = $urandom;
        $writememh("program.mem", contents);
        $readmemh("program.mem", dut.memory);

        {rst, en, pc} = {1'b1, 1'b0, 32'b0};
        @(posedge clk);
        expected = NOP;
        compare  = 1'b1;
        repeat (20000) begin
            @(negedge clk);
            if (compare) check("instruction", instruction, expected);
            rst = $urandom_range(9) == 0;
            en  = $urandom_range(3) != 0;
            pc  = {$urandom_range(1) == 0 ? 16'h8000 : 16'($urandom), 16'($urandom)};
            if ($urandom_range(50) == 0) pc[15:0] = 16'hFFFC;
            if ($urandom_range(3) == 0) pc[15:2] = load_address[15:2];
            if (rst) begin
                expected = NOP;
                hit(en ? "reset while en is high" : "reset while en is low");
            end else if (en) begin
                expected = contents[(pc%65536)/4];  // only bits 15:2 pick the word
                hit("read");
                if (pc[15:2] == 14'h3FFF) hit("last word");
            end else hit("hold");
            if (en && !rst && load_w_en && pc[15:2] == load_address[15:2])
                hit("read a loaded word");
            // Reading the word that is being written gives an undefined value, so skip that one
            load_w_en    = $urandom_range(2) == 0;
            load_address = {16'h8000, 14'($urandom), 2'b00};
            if ($urandom_range(1) == 0) load_address[15:2] = pc[15:2] ^ 14'($urandom_range(1));
            load_data = $urandom;
            compare = !(load_w_en && en && !rst && load_address[15:2] == pc[15:2])
                && (compare || en || rst);
            if (load_w_en) begin
                contents[load_address[15:2]] = load_data;
                hit("load a word");
            end
        end
        finish_test("imem");
    end
endmodule

`default_nettype wire
