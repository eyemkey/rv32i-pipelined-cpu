`timescale 1ns / 1ps
`default_nettype none

// Technique: the same reference idea as tb_alu. The expected answer is worked out in 64-bit signed
// integers, so a sign or width mistake in the RTL isn't copied here.
module tb_branch_unit;
    import rv32i_pkg::*;
    import tb_pkg::*;

    logic [31:0] rs1_data, rs2_data;
    alu_op_e alu_op;
    logic is_branch_or_jalr, predicted_taken, is_target_taken, is_mispredicted;

    branch_unit dut (.*);

    logic [31:0] edge_values[8] = '{
        32'h0,
        32'h1,
        32'h1F,
        32'h20,
        32'h7FFF_FFFF,
        32'h8000_0000,
        32'hFFFF_FFFE,
        32'hFFFF_FFFF
    };

    task automatic apply(input logic [31:0] a, b, input int op, input bit is_jump);
        longint sa, sb, ua, ub;
        bit result;
        sa                = longint'($signed(a));
        sb                = longint'($signed(b));
        ua                = longint'({32'b0, a});
        ub                = longint'({32'b0, b});
        rs1_data          = a;
        rs2_data          = b;
        alu_op            = alu_op_e'(op);
        is_branch_or_jalr = is_jump;
        predicted_taken   = 1'($urandom);
        #1;
        case (op)
            9:       result = sa < sb;
            10:      result = ua < ub;
            11:      result = ua == ub;
            12:      result = ua != ub;
            13:      result = sa >= sb;
            14:      result = ua >= ub;
            default: result = 1'b1;
        endcase
        check($sformatf("op %0d a=%h b=%h jump=%0d", op, a, b, is_jump), 32'(is_target_taken),
              32'(is_jump && result));
        check(
            $sformatf(
            "op %0d a=%h b=%h jump=%0d guess=%0d: mispredicted", op, a, b, is_jump, predicted_taken
            ), 32'(is_mispredicted), 32'(is_jump && (result != predicted_taken)));
        if (is_jump) hit($sformatf("guess %0d, result %0d", predicted_taken, result));
        if (!is_jump) hit("not a branch or JALR");
        else if (op >= 9 && op <= 14) hit($sformatf("op %0d %0d", op, result));
        else if (op == 15) hit("JALR");
    endtask

    initial begin
        if ($test$plusargs("trace")) begin
            $dumpfile("waves.vcd");
            $dumpvars;
        end
        declare_bin("not a branch or JALR");
        declare_bin("JALR");
        for (int i = 0; i < 4; i++) declare_bin($sformatf("guess %0d, result %0d", i / 2, i % 2));
        for (int op = 9; op <= 14; op++) begin
            declare_bin($sformatf("op %0d 0", op));
            declare_bin($sformatf("op %0d 1", op));
        end

        for (int op = 0; op < 16; op++) begin
            foreach (edge_values[i])
            foreach (edge_values[j]) begin
                apply(edge_values[i], edge_values[j], op, 1'b1);
                apply(edge_values[i], edge_values[j], op, 1'b0);
            end
            repeat (2000) apply($urandom, $urandom, op, 1'($urandom));
            repeat (200) begin
                logic [31:0] same;
                same = $urandom;
                apply(same, same, op, 1'b1);
            end
        end
        finish_test("branch_unit");
    end
endmodule

`default_nettype wire
