`timescale 1ns / 1ps
`default_nettype none

// Runs every program in build/programs on the whole core. Three things are checked at once:
//   1. The program checks its own results and stores 1 to tohost.
//   2. Every retired instruction is checked against a simple model that has no pipeline: the
//      registers it read, the value a load or link wrote, and which instruction came next.
//   3. The number of cycles between two retired instructions must be exactly what the
//      descriptions say.
// Technique: the retire trace and the assertions are attached with bind, which places a module
// inside another one from the outside. The core's own files never mention them.
module tb_rv32i_core;
    import rv32i_pkg::*;
    import tb_pkg::*;

    localparam int          IMEM_WORDS = 32768;
    localparam int          DMEM_WORDS = 16384;
    localparam int          MAX_CYCLES = 1000000;
    localparam logic [31:0] RESET_PC   = 32'h8000_0000;
    localparam logic [31:0] TOHOST     = 32'h8002_0000;

    logic clk = 1'b0;
    logic rst = 1'b1;
    logic wb_valid, io_write;
    logic [31:0] io_address, io_read_data;
    logic [7:0] io_write_data;

    // The programs go straight into the memories here. tb_fpga_load tests the load port
    logic load_w_en = 1'b0;
    logic [31:0] load_address = 32'b0, load_data = 32'b0;

    rv32i_core #(
        .IMEM_INIT_FILE(""),
        .DMEM_INIT_FILE("")
    ) dut (
        .*
    );

    // No program here uses I/O. tb_fpga_top tests it
    assign io_read_data = 32'b0;

    bind rv32i_core rvfi_trace trace (.*);
    bind rv32i_core core_assertions assertions (.*);

    always #5 clk = ~clk;

    // ---- The model: registers, memory and the next pc, with no pipeline ----

    logic [31:0] regs[32];
    logic known[32];  // registers aren't reset, so a value counts only after a write
    logic [7:0] memory[4*DMEM_WORDS];
    logic [31:0] next_pc;
    int penalty;  // cycles lost because of the previous instruction alone
    logic [4:0] load_rd;  // the previous instruction's rd if it was a load, otherwise 0
    logic last_stalled;  // the previous instruction waited in EX, and this one right behind it in ID
    int cycle, last_retire;
    logic         done;
    logic  [31:0] tohost;
    string        program_name;
    int           log_file = 0;  // with +log, every retired instruction is written here

    // The Branch Predictor, from branch_predictor.txt. An update is seen by lookups in later cycles
    // only, so updates wait in a queue until the model gets to a lookup that is late enough
    typedef struct {
        logic        valid;
        logic [31:0] pc;
        string       state;
    } guess_t;
    typedef struct {
        int     cycle;
        int     place;
        guess_t entry;
    } guess_update_t;
    guess_t        guesses       [64];
    guess_update_t updates       [ $];
    string         next_taken    [string] = '{"SNT": "WNT", "WNT": "ST", "WT": "ST", "ST": "ST"};
    string         next_not_taken[string] = '{"SNT": "SNT", "WNT": "SNT", "WT": "SNT", "ST": "WT"};

    // Returns 1 if the guess for this branch or JAL was wrong. The lookup is in its last cycle in IF, the
    // update is written one cycle after EX
    function automatic logic mispredicted(input logic [31:0] pc, input logic taken,
                                          input int lookup_cycle, input int ex_cycle);
        int place;
        logic hit_entry, guess;
        guess_t entry;
        string  old;
        while (updates.size() != 0 && updates[0].cycle < lookup_cycle) begin
            guesses[updates[0].place] = updates[0].entry;
            void'(updates.pop_front());
        end
        place     = int'(pc[7:2]);
        hit_entry = guesses[place].valid && guesses[place].pc == pc;
        old       = guesses[place].state;
        guess     = hit_entry && (old == "WT" || old == "ST");
        entry     = '{valid: 1'b1, pc: pc, state: "WT"};
        if (hit_entry) begin
            entry.state = taken ? next_taken[old] : next_not_taken[old];
            if (taken) hit({"predictor ", old, " taken"});
            else hit({"predictor ", old, " not taken"});
        end else if (guesses[place].valid && taken) hit("predictor replaces a branch");
        if (updates.size() != 0 && updates[$].entry.pc == pc) hit("predictor state one step old");
        if (hit_entry || taken) updates.push_back('{ex_cycle, place, entry});
        return guess != taken;
    endfunction

    function automatic logic branch_taken(input logic [2:0] funct3, input logic [31:0] a, b);
        case (funct3)
            3'b000:  return a == b;
            3'b001:  return a != b;
            3'b100:  return $signed(a) < $signed(b);
            3'b101:  return $signed(a) >= $signed(b);
            3'b110:  return a < b;
            default: return a >= b;
        endcase
    endfunction

    function automatic void check_instruction();
        logic [31:0] insn, pc, a, b, address, loaded, wrote;
        logic [6:0] opcode;
        logic [2:0] funct3;
        logic [4:0] rs1, rs2, rd;
        logic uses_rs1, uses_rs2, writes;
        int size, gap;
        logic stalled, taken;
        string at;

        insn = dut.trace.rvfi_insn;
        pc = dut.trace.rvfi_pc_rdata;
        opcode = insn[6:0];
        funct3 = insn[14:12];
        rs1 = insn[19:15];
        rs2 = insn[24:20];
        rd = insn[11:7];
        uses_rs1 = opcode inside {OPCODE_JALR, OPCODE_BRANCH, OPCODE_LOAD, OPCODE_STORE, OPCODE_OP_IMM,
                                  OPCODE_OP};
        uses_rs2 = opcode inside {OPCODE_BRANCH, OPCODE_STORE, OPCODE_OP};
        writes = !(opcode inside {OPCODE_BRANCH, OPCODE_STORE, OPCODE_FENCE, OPCODE_SYSTEM});
        at = $sformatf("%s pc %h", program_name, pc);

        // The right instruction, in the right order, after the right number of cycles
        check({at, " is the next pc"}, pc, next_pc);
        check({at, " instruction"}, insn, dut.u_imem.memory[pc[16:2]]);
        stalled = load_rd != 0 && ((uses_rs1 && rs1 == load_rd) || (uses_rs2 && rs2 == load_rd));
        if (dut.trace.rvfi_order != 0) begin
            gap = 1 + penalty + 32'(stalled);
            check({at, " cycles since the previous instruction"}, cycle - last_retire, gap);
        end
        last_retire = cycle;

        // The operands, which is where a forwarding mistake shows
        a = 32'b0;
        b = 32'b0;
        check({at, " rs1 address"}, 32'(dut.trace.rvfi_rs1_addr), uses_rs1 ? 32'(rs1) : 32'b0);
        check({at, " rs2 address"}, 32'(dut.trace.rvfi_rs2_addr), uses_rs2 ? 32'(rs2) : 32'b0);
        if (uses_rs1) begin
            a = known[rs1] ? regs[rs1] : dut.trace.rvfi_rs1_rdata;
            check({at, " rs1 value"}, dut.trace.rvfi_rs1_rdata, a);
        end
        if (uses_rs2) begin
            b = known[rs2] ? regs[rs2] : dut.trace.rvfi_rs2_rdata;
            check({at, " rs2 value"}, dut.trace.rvfi_rs2_rdata, b);
        end

        // Memory
        wrote = dut.trace.rvfi_rd_wdata;
        size  = 1 << funct3[1:0];
        if (opcode == OPCODE_LOAD) begin
            address = a + 32'($signed(insn[31:20]));
            loaded  = 32'b0;
            for (int i = 0; i < size; i++) loaded[8*i+:8] = memory[(address%65536)+i];
            if (!funct3[2] && size < 4 && loaded[8*size-1]) loaded |= 32'hFFFF_FFFF << (8 * size);
            if (rd != 0) check({at, " loaded value"}, wrote, loaded);
            hit($sformatf("load funct3 %0d offset %0d", funct3, address[1:0]));
        end
        if (opcode == OPCODE_STORE) begin
            address = a + 32'($signed({insn[31:25], insn[11:7]}));
            for (int i = 0; i < size; i++) memory[(address%65536)+i] = b[8*i+:8];
            check({at, " store mask"}, 32'(dut.trace.rvfi_mem_wmask),
                  ((1 << size) - 1) << address[1:0]);
            check({at, " store address"}, dut.trace.rvfi_mem_addr, {address[31:2], 2'b00});
            hit($sformatf("store size %0d offset %0d", size, address[1:0]));
            if (address == TOHOST) begin
                done   = 1'b1;
                tohost = b;
            end
        end else check({at, " store mask"}, 32'(dut.trace.rvfi_mem_wmask), 32'b0);

        // The next pc, and how many instructions behind this one get flushed
        next_pc = pc + 4;
        penalty = 0;
        case (opcode)
            OPCODE_JAL: begin
                next_pc = pc + 32'($signed({insn[31], insn[19:12], insn[20], insn[30:21], 1'b0}));
                if (mispredicted(pc, 1'b1, cycle - 4 - 32'(last_stalled), cycle - 1)) begin
                    penalty = 2;
                    hit("JAL not guessed");
                end else hit("JAL guessed");
            end
            OPCODE_JALR: begin
                next_pc = (a + 32'($signed(insn[31:20]))) & 32'hFFFF_FFFE;
                penalty = 2;
                hit("JALR");
            end
            OPCODE_BRANCH: begin
                taken = branch_taken(funct3, a, b);
                if (taken)
                    next_pc = pc + 32'($signed({insn[31], insn[7], insn[30:25], insn[11:8], 1'b0}));
                if (taken) hit($sformatf("branch funct3 %0d taken", funct3));
                else hit($sformatf("branch funct3 %0d not taken", funct3));
                // It retires two cycles after its last cycle in EX, and IF was two cycles before EX. If it
                // stalled it was in EX for two cycles, and if the one in front did, in ID for two
                if (mispredicted(
                        pc, taken, cycle - 4 - 32'(stalled) - 32'(last_stalled), cycle - 1
                    ))
                    penalty = 2;
            end
            default: ;
        endcase
        check({at, " next pc"}, dut.trace.rvfi_pc_wdata, next_pc);

        // The register it writes
        check({at, " rd"}, 32'(dut.trace.rvfi_rd_addr), writes ? 32'(rd) : 32'b0);
        if (opcode inside {OPCODE_JAL, OPCODE_JALR} && rd != 0) check({at, " link"}, wrote, pc + 4);
        if (writes && rd != 0) begin
            regs[rd]  = wrote;
            known[rd] = 1'b1;
        end
        load_rd      = (opcode == OPCODE_LOAD) ? rd : 5'd0;
        // After a wrong guess the next instruction is fetched later, so it never saw that stall
        last_stalled = stalled && penalty == 0;
    endfunction

    // One line for scripts/compare_spike.py
    function automatic void log_instruction();
        $fdisplay(log_file, "%h %h %0d %h %h %b %b %h", dut.trace.rvfi_pc_rdata,
                  dut.trace.rvfi_insn, dut.trace.rvfi_rd_addr, dut.trace.rvfi_rd_wdata,
                  dut.trace.rvfi_mem_addr, dut.trace.rvfi_mem_rmask, dut.trace.rvfi_mem_wmask,
                  dut.trace.rvfi_mem_wdata);
    endfunction

    // ---- Coverage: did the programs really exercise each hazard? ----

    logic link_in_mem;
    always_ff @(posedge clk) link_in_mem <= dut.ex_valid && dut.trace.ex_insn[6:0] == OPCODE_JAL;

    function automatic void cover_hazards();
        if (dut.stall) begin
            if (dut.ex_forward_mem[2]) hit("stall for rs1");
            if (dut.ex_forward_mem[0]) hit("stall for rs2");
            // The other operand comes from WB right now, and has to be there after the stall too
            if (dut.ex_forward_wb[2]) hit("alu_src1 saved during a stall");
            if (dut.ex_forward_wb[1]) hit("alu_src2 saved during a stall");
            if (dut.ex_forward_wb[0] && !dut.ex_forward_wb[1])
                hit("store data saved during a stall");
        end
        if (dut.ex_valid && !dut.stall) begin
            if (dut.ex_forward_mem[2]) hit("forward_mem to rs1");
            if (dut.ex_forward_mem[0]) hit("forward_mem to rs2");
            if (dut.ex_forward_wb[2]) hit("forward_wb to rs1");
            if (dut.ex_forward_wb[0]) hit("forward_wb to rs2");
            if (dut.ex_forward_mem[2] && link_in_mem) hit("link right behind its JAL");
        end
        if (dut.id_valid && !dut.is_mispredicted) begin
            if (dut.u_hazard_unit.mem_rs1 && dut.u_hazard_unit.wb_rs1) hit("two producers for rs1");
            if (dut.u_hazard_unit.mem_rs2 && dut.u_hazard_unit.wb_rs2) hit("two producers for rs2");
            if (dut.u_regfile.writes && dut.uses_rs1 && dut.wb_rd == dut.rs1) hit("bypass to rs1");
            if (dut.u_regfile.writes && dut.uses_rs2 && dut.wb_rd == dut.rs2) hit("bypass to rs2");
        end
        if (dut.is_mispredicted && dut.id_valid) begin
            if (dut.id_instruction[6:0] == OPCODE_JAL) hit("wrong-path JAL");
            if (dut.id_is_mem_write) hit("wrong-path store");
            if (dut.id_is_load) hit("wrong-path load");
            if (dut.id_instruction[6:0] == OPCODE_BRANCH) hit("wrong-path branch");
        end
    endfunction

    function automatic void declare_bins();
        string names[14] = '{
            "stall for rs1",
            "stall for rs2",
            "forward_mem to rs1",
            "forward_mem to rs2",
            "forward_wb to rs1",
            "forward_wb to rs2",
            "two producers for rs1",
            "two producers for rs2",
            "bypass to rs1",
            "bypass to rs2",
            "wrong-path JAL",
            "wrong-path store",
            "wrong-path load",
            "wrong-path branch"
        };
        foreach (names[i]) declare_bin(names[i]);
        declare_bin("predictor replaces a branch");
        declare_bin("predictor state one step old");
        foreach (next_taken[s]) begin
            declare_bin({"predictor ", s, " taken"});
            declare_bin({"predictor ", s, " not taken"});
        end
        declare_bin("JAL guessed");
        declare_bin("JAL not guessed");
        declare_bin("link right behind its JAL");
        declare_bin("JALR");
        declare_bin("alu_src1 saved during a stall");
        declare_bin("alu_src2 saved during a stall");
        declare_bin("store data saved during a stall");
        declare_bin("reset while running");
        for (int f = 0; f < 8; f++)
        if (f != 2 && f != 3) begin
            declare_bin($sformatf("branch funct3 %0d taken", f));
            declare_bin($sformatf("branch funct3 %0d not taken", f));
        end
        for (int f = 0; f < 6; f++)
        if (f != 3)
            for (int offset = 0; offset < 4; offset += 1 << (f % 4)) begin
                declare_bin($sformatf("load funct3 %0d offset %0d", f, offset));
                if (f < 3) declare_bin($sformatf("store size %0d offset %0d", 1 << f, offset));
            end
    endfunction

    always @(posedge clk) begin
        cycle++;
        if (!rst) begin
            cover_hazards();
            if (dut.trace.rvfi_valid && !done) begin
                if (log_file != 0) log_instruction();
                check_instruction();
            end
        end
    end

    // ---- Running programs ----

    string folder = "../programs";

    // Both memories are filled completely, so nothing is left over from the program before
    task automatic start(input string name);
        logic [31:0] program_image[IMEM_WORDS];
        logic [31:0] data_image   [DMEM_WORDS];
        @(negedge clk);
        rst = 1'b1;
        repeat (2) @(negedge clk);  // a store already in EX still writes on the first reset edge
        program_name = name;
        foreach (program_image[i]) program_image[i] = 32'b0;
        $readmemh({folder, "/", name, "/program.mem"}, program_image);
        $writememh("program_image.mem", program_image);
        $readmemh("program_image.mem", dut.u_imem.memory);
        foreach (data_image[i]) data_image[i] = 32'b0;
        $readmemh({folder, "/", name, "/data.mem"}, data_image);
        $writememh("data_image.mem", data_image);
        $readmemh("data_image.mem", dut.u_dmem.memory);
        foreach (data_image[i]) for (int b = 0; b < 4; b++) memory[4*i+b] = data_image[i][8*b+:8];
        foreach (known[i]) known[i] = (i == 0);
        regs[0]      = 32'b0;
        next_pc      = RESET_PC;
        penalty      = 0;
        load_rd      = 5'd0;
        last_stalled = 1'b0;
        foreach (guesses[i]) guesses[i].valid = 1'b0;
        updates.delete();
        done  = 1'b0;
        cycle = 0;
        rst   = 1'b0;
    endtask

    task automatic run(input string name);
        start(name);
        if ($test$plusargs("log")) log_file = $fopen({folder, "/", name, "/retire.log"}, "w");
        while (!done && cycle < MAX_CYCLES) @(negedge clk);
        if (!done) $fatal(1, "%s: no tohost store after %0d cycles, pc %h", name, cycle, dut.if_pc);
        if (log_file != 0) $fclose(log_file);
        log_file = 0;
        check({name, " tohost (failed check number * 2 + 1)"}, tohost, 32'd1);
    endtask

    initial begin
        int list;
        string name, only;
        if ($test$plusargs("trace")) begin
            $dumpfile("waves.vcd");
            $dumpvars;
        end
        declare_bins();
        void'($value$plusargs("programs=%s", folder));

        if ($value$plusargs("only=%s", only)) begin
            run(only);
            if (errors != 0) $fatal(1, "%s failed", only);
            $display("PASS %s (%0d instructions, %0d cycles)", only, dut.trace.rvfi_order, cycle);
            $finish;
        end else begin
            list = $fopen({folder, "/list.txt"}, "r");
            if (list == 0) $fatal(1, "can't open %s/list.txt", folder);
            while ($fscanf(
                list, "%s", name
            ) == 1) begin
                run(name);
                $display("  %-20s %5d instructions %5d cycles", name, dut.trace.rvfi_order, cycle);
            end
            $fclose(list);

            // With +log the programs come from a script, which adds up the coverage of many runs
            if ($test$plusargs("log")) begin
                foreach (case_counts[i]) $display("COVER %0d %s", case_counts[i], i);
                if (errors != 0) $fatal(1, "%0d failures in %0d checks", errors, checks);
                $display("LOGGED %0d checks", checks);
                $finish;
            end

            // Reset at a random moment, then another program must still run correctly
            repeat (50) begin
                start("fibonacci");
                repeat ($urandom_range(400, 1)) @(negedge clk);
                hit("reset while running");
                run("load_use");
            end
            finish_test("rv32i_core");
        end
    end
endmodule

`default_nettype wire
