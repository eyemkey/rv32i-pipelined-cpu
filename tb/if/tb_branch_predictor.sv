`timescale 1ns / 1ps
`default_nettype none

// Technique: a model with a different structure. The RTL is a small table indexed by pc bits. The model
// is a dictionary from whole pcs to (target, state), which throws out the old branch when a new one
// needs its place. The state is a name looked up in the table of branch_predictor.txt.
module tb_branch_predictor;
    import tb_pkg::*;

    localparam int ENTRIES = 64;

    logic clk = 1'b0;
    logic rst = 1'b1;
    logic [31:0] pc, predicted_target, update_pc, update_target;
    logic predicted_taken, btb_hit, update, update_taken, update_hit;
    logic [1:0] btb_state, update_state;

    branch_predictor #(.ENTRIES(ENTRIES)) dut (.*);

    always #5 clk = ~clk;

    string names         [4] = '{"SNT", "WNT", "WT", "ST"};
    string next_taken    [string] = '{"SNT": "WNT", "WNT": "ST", "WT": "ST", "ST": "ST"};
    string next_not_taken[string] = '{"SNT": "SNT", "WNT": "SNT", "WT": "SNT", "ST": "WT"};

    string        state_of [logic [31:0]];
    logic  [31:0] target_of[logic [31:0]];

    function automatic logic [1:0] code(input string name);
        foreach (names[i]) if (names[i] == name) return 2'(i);
        return 2'bxx;
    endfunction

    task automatic look(input logic [31:0] at);
        logic known, taken;
        pc = at;
        #1;
        known = state_of.exists(at) != 0;
        taken = known && (state_of[at] == "WT" || state_of[at] == "ST");
        check($sformatf("hit at %h", at), {31'b0, btb_hit}, {31'b0, known});
        check($sformatf("predicted_taken at %h", at), {31'b0, predicted_taken}, {31'b0, taken});
        if (known) begin
            check($sformatf("state at %h", at), {30'b0, btb_state}, {30'b0, code(state_of[at])});
            check($sformatf("target at %h", at), predicted_target, target_of[at]);
        end
    endtask

    // One branch leaves EX
    task automatic resolve(input logic [31:0] at, input logic [31:0] target, input logic taken);
        @(negedge clk);
        look(at);
        update = 1'b1;
        update_pc = at;
        update_target = target;
        update_taken = taken;
        update_hit = btb_hit;
        update_state = btb_hit ? btb_state : 2'($urandom);  // without a hit the state means nothing
        #1 look(at);  // the old entry is still there in the same cycle
        @(negedge clk);
        update = 1'b0;
        look(at);  // and one cycle later too, because the update is in flip-flops now
        @(negedge clk);
        learn(at, target, taken);
        look(at);
    endtask

    // What the table must hold after this branch
    function automatic void learn(input logic [31:0] at, input logic [31:0] target,
                                  input logic taken);
        string        old;
        logic  [31:0] victim;
        if (state_of.exists(at) != 0) begin
            old          = state_of[at];
            state_of[at] = taken ? next_taken[old] : next_not_taken[old];
            if (taken) hit({old, " taken"});
            else hit({old, " not taken"});
        end else if (taken) begin
            victim = at;
            foreach (state_of[other])
            if (other[7:2] == at[7:2]) begin
                victim = other;
                hit("new branch replaces an old one");
            end
            state_of.delete(victim);
            target_of.delete(victim);
            state_of[at]  = "WT";
            target_of[at] = target;
            hit("new entry");
        end else hit("not taken without an entry");
    endfunction

    // One update in every cycle, for branches in different places of the table
    task automatic burst();
        logic [31:0] at[8], to[8];
        logic taken[8], known;
        logic [5:0] first;
        first = 6'($urandom);
        @(negedge clk);
        foreach (at[i]) begin
            at[i] = 32'h8000_0000 + 4 * (32'(first + 6'(i)) + 64 * $urandom_range(511));
            foreach (target_of[other]) if (other == at[i]) at[i] = other;
            known    = state_of.exists(at[i]) != 0;
            to[i]    = known ? target_of[at[i]] : 32'h8000_0000 + 4 * $urandom_range(32767);
            taken[i] = 1'($urandom);
            look(at[i]);
            update        = 1'b1;
            update_pc     = at[i];
            update_target = to[i];
            update_taken  = taken[i];
            update_hit    = btb_hit;
            update_state  = btb_state;
            @(negedge clk);
        end
        update = 1'b0;
        @(negedge clk);
        foreach (at[i]) learn(at[i], to[i], taken[i]);
        foreach (at[i]) look(at[i]);
        hit("an update in every cycle");
    endtask

    logic [31:0] branches[200], targets[200];

    initial begin
        if ($test$plusargs("trace")) begin
            $dumpfile("waves.vcd");
            $dumpvars;
        end
        foreach (names[i]) begin
            declare_bin({names[i], " taken"});
            declare_bin({names[i], " not taken"});
        end
        declare_bin("new entry");
        declare_bin("new branch replaces an old one");
        declare_bin("not taken without an entry");
        declare_bin("same index, other tag");
        declare_bin("update = 0");
        declare_bin("reset");
        declare_bin("reset throws out a waiting update");
        declare_bin("an update in every cycle");

        {update, update_pc, update_target, update_taken, update_hit, update_state} = '0;
        pc                                                                         = 32'h8000_0000;
        repeat (2) @(negedge clk);
        rst = 1'b0;

        // Real programs cluster, so do these: 200 branches in 64 places, some of them next to each other
        foreach (branches[i]) begin
            branches[i] = 32'h8000_0000 + 4 * $urandom_range(i < 100 ? 99 : 32767);
            if (i == 0) branches[i] = 32'h8000_0000;
            if (i == 1) branches[i] = 32'h8001_FFFC;
            targets[i] = 32'h8000_0000 + 4 * $urandom_range(32767);
            for (int j = 0; j < i; j++) if (branches[j] == branches[i]) targets[i] = targets[j];
        end

        for (int round = 0; round < 5; round++) begin
            repeat (4000) begin
                int i;
                i = $urandom_range(199);
                // Each branch has its own habit, so every state is visited often
                resolve(branches[i], targets[i], 32'($urandom_range(199)) < 32'(i));
                look(branches[$urandom_range(199)]);
                look(branches[i] ^ 32'h0000_0100);
                hit("same index, other tag");
            end
            // Nothing may change without update
            update        = 1'b0;
            update_pc     = branches[5];
            update_target = $urandom;
            update_taken  = 1'b1;
            update_hit    = 1'b0;
            repeat (5) @(negedge clk);
            foreach (branches[i]) look(branches[i]);
            hit("update = 0");
            repeat (100) burst();
            // Reset forgets everything, also the update that is in the flip-flops or just arrives
            update = 1'b1;
            @(negedge clk);
            rst = 1'b1;
            @(negedge clk);
            rst    = 1'b0;
            update = 1'b0;
            hit("reset throws out a waiting update");
            @(negedge clk);
            state_of.delete();
            target_of.delete();
            foreach (branches[i]) look(branches[i]);
            hit("reset");
        end
        finish_test("branch_predictor");
    end
endmodule

`default_nettype wire
