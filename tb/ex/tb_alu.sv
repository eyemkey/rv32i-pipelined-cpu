`timescale 1ns / 1ps
`default_nettype none

// Technique: a reference model written a different way from the RTL. It works in 64-bit signed
// integers, so a width or sign mistake in the RTL isn't copied here. Every operation sees all
// pairs of edge values, then random operands.
module tb_alu;
    import rv32i_pkg::*;
    import tb_pkg::*;

    logic [31:0] alu_src1, alu_src2, alu_out;
    alu_op_e alu_op;
    logic    comparison_true;

    alu dut (.*);

    localparam int EDGES = 8;
    logic [31:0] edge_values[EDGES] = '{
        32'h0,
        32'h1,
        32'h1F,
        32'h20,
        32'h7FFF_FFFF,
        32'h8000_0000,
        32'hFFFF_FFFE,
        32'hFFFF_FFFF
    };

    function automatic void expected_result(input logic [31:0] a, b, input logic [3:0] op,
                                            output logic [31:0] result, output logic taken);
        longint sa, sb, ua, ub, power;
        sa    = longint'($signed(a));
        sb    = longint'($signed(b));
        ua    = longint'({32'b0, a});
        ub    = longint'({32'b0, b});
        power = 64'd1 << (ub % 32);
        taken = 1'b0;
        case (op)
            0: begin
                result = b;
                taken  = 1'b1;
            end
            1:  result = 32'(ua + ub);
            2:  result = 32'(ua - ub);
            3:  for (int i = 0; i < 32; i++) result[i] = (a[i] + b[i]) == 2'd2;
            4:  for (int i = 0; i < 32; i++) result[i] = (2'(a[i]) + 2'(b[i])) != 2'd0;
            5:  for (int i = 0; i < 32; i++) result[i] = a[i] != b[i];
            6:  result = 32'(ua * power);
            7:  result = 32'(ua / power);
            // Division rounds toward zero, an arithmetic shift rounds down
            8:  result = 32'((sa >= 0) ? sa / power : -((-sa + power - 1) / power));
            9:  taken = sa < sb;
            10: taken = ua < ub;
            11: taken = ua == ub;
            12: taken = ua != ub;
            13: taken = sa >= sb;
            14: taken = ua >= ub;
            15: begin
                result = 32'(((ua + ub) / 2) * 2);
                taken  = 1'b1;
            end
        endcase
        if (op >= 9 && op <= 14) result = taken ? 32'd1 : 32'd0;
    endfunction

    task automatic apply(input logic [31:0] a, b, input int op);
        logic [31:0] result;
        logic        taken;
        alu_src1 = a;
        alu_src2 = b;
        alu_op   = alu_op_e'(op);
        #1;
        expected_result(a, b, 4'(op), result, taken);
        check($sformatf("op %0d a=%h b=%h alu_out", op, a, b), alu_out, result);
        check($sformatf("op %0d a=%h b=%h comparison_true", op, a, b), 32'(comparison_true),
              32'(taken));
        if (op < 9 || op > 14) hit($sformatf("op %0d", op));
        else if (taken) hit($sformatf("op %0d true", op));
        else hit($sformatf("op %0d false", op));
    endtask

    initial begin
        if ($test$plusargs("trace")) begin
            $dumpfile("waves.vcd");
            $dumpvars;
        end
        for (int op = 0; op < 16; op++)
        if (op >= 9 && op <= 14) begin
            declare_bin($sformatf("op %0d true", op));
            declare_bin($sformatf("op %0d false", op));
        end else declare_bin($sformatf("op %0d", op));

        for (int op = 0; op < 16; op++) begin
            foreach (edge_values[i])
            foreach (edge_values[j]) apply(edge_values[i], edge_values[j], op);
            repeat (2000) apply($urandom, $urandom, op);
            repeat (200) begin
                logic [31:0] same;
                same = $urandom;
                apply(same, same, op);
            end
        end
        finish_test("alu");
    end
endmodule

`default_nettype wire
