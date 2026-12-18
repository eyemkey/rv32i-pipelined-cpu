`timescale 1ns / 1ps
`default_nettype none

// Technique: test the inverse. Pick a random immediate, encode it the way an assembler would, and
// check that the module recovers it. The other instruction bits are random, so a wrong bit shows.
module tb_immgen;
    import rv32i_pkg::*;
    import tb_pkg::*;

    logic [31:0] instruction, immediate;

    immgen dut (.*);

    task automatic apply(input string name, input logic [31:0] encoded,
                         input logic [31:0] expected);
        instruction = encoded;
        #1;
        check($sformatf("%s %h", name, encoded), immediate, expected);
        hit(name);
        if (expected[31]) hit("negative immediate");
    endtask

    logic [6:0] i_opcodes[3] = '{7'h13, 7'h03, 7'h67};
    logic [6:0] u_opcodes[2] = '{7'h37, 7'h17};

    initial begin
        logic [31:0] r, v;
        if ($test$plusargs("trace")) begin
            $dumpfile("waves.vcd");
            $dumpvars;
        end
        foreach (i_opcodes[i]) declare_bin($sformatf("I %h", i_opcodes[i]));
        foreach (u_opcodes[i]) declare_bin($sformatf("U %h", u_opcodes[i]));
        declare_bin("S");
        declare_bin("B");
        declare_bin("J");
        declare_bin("none");
        declare_bin("negative immediate");
        declare_bin("SRAI");

        repeat (5000) begin
            r = $urandom;
            v = 32'($signed($urandom_range(4095)) - 2048);  // 12 bits: -2048 to 2047
            foreach (i_opcodes[i])
            apply($sformatf("I %h", i_opcodes[i]), {v[11:0], r[19:7], i_opcodes[i]}, v);
            apply("S", {v[11:5], r[24:12], v[4:0], 7'h23}, v);
            v = 32'(($signed($urandom_range(4095)) - 2048) * 2);  // 13 bits, always even
            apply("B", {v[12], v[10:5], r[24:12], v[4:1], v[11], 7'h63}, v);
            v = 32'(($signed($urandom_range(1048575)) - 524288) * 2);  // 21 bits, always even
            apply("J", {v[20], v[10:1], v[11], v[19:12], r[11:7], 7'h6F}, v);
            v = $urandom & 32'hFFFF_F000;
            foreach (u_opcodes[i])
            apply($sformatf("U %h", u_opcodes[i]), {v[31:12], r[11:7], u_opcodes[i]}, v);
        end
        // SRAI keeps 0100000 above the shift amount, as immgen.txt says
        for (int shamt = 0; shamt < 32; shamt++)
        apply("SRAI", {7'b0100000, 5'(shamt), 5'd1, 3'b101, 5'd2, 7'h13}, 32'h400 + shamt);
        // Every opcode without an immediate gives 0
        for (int op = 0; op < 128; op++)
        if (!(op inside {'h13, 'h03, 'h67, 'h37, 'h17, 'h23, 'h63, 'h6F}))
            repeat (20) apply("none", {25'($urandom), 7'(op)}, 32'b0);
        finish_test("immgen");
    end
endmodule

`default_nettype wire
