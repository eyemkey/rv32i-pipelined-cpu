`timescale 1ns / 1ps
`default_nettype none

// Rules that must hold on every cycle of every program. See the assertions in core.txt.
// Attached inside rv32i_core with a bind. If a rule breaks, the simulation stops right there, which
// is much closer to the bug than a wrong result many instructions later.
//
// How to read them:
//   a |-> b     whenever a is true, b is true in the same cycle
//   a |=> b     whenever a is true, b is true one cycle later
//   $stable(x)  x has the same value as one cycle earlier
//   disable iff (rst)  don't check while rst is high
module core_assertions
    import rv32i_pkg::*;
(
    input wire logic clk,
    input wire logic rst,
    input wire logic load_w_en,

    input wire logic [31:0] if_pc,
    input wire logic [31:0] id_pc,
    input wire logic [31:0] id_instruction,
    input wire logic        id_valid,
    input wire logic        stall,
    input wire logic        flush_ifid,

    input wire logic [31:0] ex_pc,
    input wire logic        ex_valid,
    input wire logic        ex_reg_write,
    input wire logic [ 4:0] ex_rd,
    input wire logic        ex_is_branch_or_jump,
    input wire logic        ex_is_jalr,
    input wire logic        ex_predicted_taken,
    input wire logic        ex_is_load,
    input wire logic        ex_is_mem_write,
    input wire logic [ 1:0] ex_mem_access_size,
    input wire logic [31:0] ex_address,
    input wire logic        ex_is_io,
    input wire logic        is_target_taken,
    input wire logic        is_mispredicted,
    input wire logic [31:0] branch_target,
    input wire logic [31:0] jalr_target,
    input wire logic [31:0] if_predicted_target,

    input wire logic    mem_valid,
    input wire wb_sel_e mem_wb_sel
);

    logic [31:0] ex_instruction;  // the core doesn't keep it, so the checker does
    always_ff @(posedge clk) if (!stall) ex_instruction <= id_instruction;

    // The same for the guessed target, which the core doesn't need again after the fetch
    logic [31:0] id_predicted_target, ex_predicted_target;
    always_ff @(posedge clk) begin
        if (!stall) begin
            id_predicted_target <= if_predicted_target;
            ex_predicted_target <= id_predicted_target;
        end
    end

    // An instruction that waits for a load doesn't have its operands yet, so nothing about it counts
    logic ex_runs;
    assign ex_runs = ex_valid && !stall;

    function automatic logic is_legal(input logic [31:0] instruction);
        logic [2:0] funct3;
        logic [6:0] funct7;
        funct3 = instruction[14:12];
        funct7 = instruction[31:25];
        case (instruction[6:0])
            OPCODE_LUI, OPCODE_AUIPC, OPCODE_JAL: return 1'b1;
            OPCODE_JALR: return funct3 == 3'b000;
            OPCODE_BRANCH: return !(funct3 inside {3'b010, 3'b011});
            OPCODE_LOAD: return !(funct3 inside {3'b011, 3'b110, 3'b111});
            OPCODE_STORE: return funct3 inside {3'b000, 3'b001, 3'b010};
            OPCODE_OP_IMM: begin
                if (funct3 == 3'b001) return funct7 == 7'b0000000;
                if (funct3 == 3'b101) return funct7 inside {7'b0000000, 7'b0100000};
                return 1'b1;
            end
            OPCODE_OP: begin
                if (funct3 inside {3'b000, 3'b101}) return funct7 inside {7'b0000000, 7'b0100000};
                return funct7 == 7'b0000000;
            end
            OPCODE_FENCE: return funct3 == 3'b000;
            OPCODE_SYSTEM:
            return instruction inside {32'h0000_0073, 32'h0010_0073};  // ECALL, EBREAK
            default: return 1'b0;
        endcase
    endfunction

    // ---- The program only does what this core supports. Valid instructions only ----

    legal_instruction :
    assert property (@(posedge clk) disable iff (rst) ex_valid |-> is_legal(ex_instruction))
    else $fatal(1, "illegal instruction %h at pc %h", ex_instruction, ex_pc);

    pc_in_imem :
    assert property (@(posedge clk) disable iff (rst) ex_valid |-> ex_pc[31:17] == 15'h4000)
    else $fatal(1, "pc %h is outside IMEM", ex_pc);

    address_on_the_map :
    assert property (@(posedge clk) disable iff (rst)
        (ex_runs && (ex_is_load || ex_is_mem_write)) |->
        (ex_address[31:16] == 16'h8002 || ex_address inside {32'h1000_0000, 32'h1000_0004}))
    else $fatal(1, "address %h at pc %h is outside DMEM and the UART", ex_address, ex_pc);

    // ex_is_io looks at the base register, because the address comes too late
    base_is_on_the_same_side :
    assert property (@(posedge clk) disable iff (rst)
        (ex_runs && (ex_is_load || ex_is_mem_write)) |-> ex_is_io == !ex_address[31])
    else $fatal(1, "base and address differ in bit 31, address %h at pc %h", ex_address, ex_pc);

    half_aligned :
    assert property (@(posedge clk) disable iff (rst)
        (ex_runs && (ex_is_load || ex_is_mem_write) && ex_mem_access_size == SIZE_HALF)
        |-> !ex_address[0])
    else $fatal(1, "misaligned halfword address %h at pc %h", ex_address, ex_pc);

    word_aligned :
    assert property (@(posedge clk) disable iff (rst)
        (ex_runs && (ex_is_load || ex_is_mem_write) && ex_mem_access_size == SIZE_WORD)
        |-> ex_address[1:0] == 2'b00)
    else $fatal(1, "misaligned word address %h at pc %h", ex_address, ex_pc);

    target_aligned :
    assert property (@(posedge clk) disable iff (rst)
        is_target_taken |-> (ex_is_jalr ? jalr_target[1:0] : branch_target[1:0]) == 2'b00)
    else $fatal(1, "misaligned target at pc %h", ex_pc);

    // The PC only keeps 17 bits, so a jump out of IMEM would come back in at the wrong place
    target_in_imem :
    assert property (@(posedge clk) disable iff (rst)
        is_target_taken |-> (ex_is_jalr ? jalr_target[31:17] : branch_target[31:17]) == 15'h4000)
    else $fatal(1, "the jump at pc %h leaves IMEM", ex_pc);

    // ---- The pipeline control does what the descriptions say. Every cycle ----

    // No disable iff here, because rst is what it checks
    load_only_in_reset :
    assert property (@(posedge clk) load_w_en |-> rst)
    else $fatal(1, "the loader wrote a memory while the CPU was running");

    stall_never_meets_flush :
    assert property (@(posedge clk) disable iff (rst) !(stall && flush_ifid))
    else $fatal(1, "stall and flush_ifid are both high, pc in ID %h", id_pc);

    stall_holds_if_id_and_ex :
    assert property (@(posedge clk) disable iff (rst) stall |=> ($stable(
        if_pc
    ) && $stable(
        id_pc
    ) && $stable(
        id_instruction
    ) && $stable(
        id_valid
    ) && $stable(
        ex_pc
    ) && $stable(
        ex_valid
    )))
    else $fatal(1, "IF, ID or EX moved during a stall, pc in EX %h", ex_pc);

    stall_sends_bubble :
    assert property (@(posedge clk) disable iff (rst) stall |=> !mem_valid)
    else $fatal(1, "no bubble in MEM after a stall");

    stall_waits_for_a_load :
    assert property (@(posedge clk) disable iff (rst)
        stall |-> (ex_valid && mem_valid && mem_wb_sel == WB_READ_DATA))
    else $fatal(1, "a stall without a load in MEM, pc in EX %h", ex_pc);

    stall_lasts_one_cycle :
    assert property (@(posedge clk) disable iff (rst) stall |=> !stall)
    else $fatal(1, "two stalls in a row, pc in EX %h", ex_pc);

    misprediction_flushes_two :
    assert property (@(posedge clk) disable iff (rst) is_mispredicted |=> (!id_valid && !ex_valid))
    else $fatal(1, "a wrong-path instruction survived a mispredicted branch or a JALR");

    // EX doesn't compare targets, because a guess can't be about another instruction or another place.
    // This proves it
    guess_is_about_this_branch :
    assert property (@(posedge clk) disable iff (rst)
        (ex_valid && ex_predicted_taken) |->
        (ex_is_branch_or_jump && !ex_is_jalr && ex_predicted_target == branch_target))
    else $fatal(1, "wrong entry in the BTB for pc %h: target %h", ex_pc, ex_predicted_target);

    bubble_goes_on :
    assert property (@(posedge clk) disable iff (rst) !id_valid |=> !ex_valid)
    else $fatal(1, "a flushed instruction got into EX");

    bubble_is_harmless :
    assert property (@(posedge clk) disable iff (rst)
        !ex_valid |-> (!(ex_reg_write && ex_rd != 5'd0) && !ex_is_mem_write && !ex_is_branch_or_jump))
    else $fatal(1, "a bubble in EX could change something");

endmodule

`default_nettype wire
