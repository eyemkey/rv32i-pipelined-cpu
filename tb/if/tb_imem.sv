`timescale 1ns / 1ps
`default_nettype none

// Technique: check a one-cycle-latency memory. The testbench writes its own program file, then compares
// each output with the address from the cycle before.
module tb_imem;
    import tb_pkg::*;

    localparam int          WORDS = 16384;
    localparam logic [31:0] NOP   = 32'h0000_0013;  // ADDI x0, x0, 0

    logic clk = 1'b0;
    logic rst, en;
    logic [31:0] pc, instruction;
    logic [31:0] contents[WORDS];

    imem #(.INIT_FILE("")) dut (.*);

    always #5 clk = ~clk;

    initial begin
        logic [31:0] expected;
        if ($test$plusargs("trace")) begin
            $dumpfile("waves.vcd");
            $dumpvars;
        end
        declare_bin("read");
        declare_bin("hold");
        declare_bin("reset while en is low");
        declare_bin("reset while en is high");
        declare_bin("last word");
        foreach (contents[i]) contents[i] = $urandom;
        $writememh("program.mem", contents);
        $readmemh("program.mem", dut.memory);

        {rst, en, pc} = {1'b1, 1'b0, 32'b0};
        @(posedge clk);
        expected = NOP;
        repeat (20000) begin
            @(negedge clk);
            check("instruction", instruction, expected);
            rst = $urandom_range(9) == 0;
            en  = $urandom_range(3) != 0;
            pc  = {$urandom_range(1) == 0 ? 16'h8000 : 16'($urandom), 16'($urandom)};
            if ($urandom_range(50) == 0) pc[15:0] = 16'hFFFC;
            if (rst) begin
                expected = NOP;
                hit(en ? "reset while en is high" : "reset while en is low");
            end else if (en) begin
                expected = contents[(pc%65536)/4];  // only bits 15:2 pick the word
                hit("read");
                if (pc[15:2] == 14'h3FFF) hit("last word");
            end else hit("hold");
        end
        finish_test("imem");
    end
endmodule

`default_nettype wire
