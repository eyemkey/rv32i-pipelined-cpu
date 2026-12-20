`timescale 1ns / 1ps
`default_nettype none

// Guesses taken branches and JALs while they are being fetched: a BTB with a 2-bit state in every entry.
// See branch_predictor.txt.
module branch_predictor #(
    parameter int ENTRIES = 64  // a power of two. One LUT holds 64 bits
) (
    input wire logic clk,
    input wire logic rst,

    // IF: the guess for the instruction at pc
    input  wire logic [31:0] pc,
    output logic             predicted_taken,
    output logic      [31:0] predicted_target,
    output logic             btb_hit,
    output logic      [ 1:0] btb_state,

    // EX: what a branch really did, with the btb_hit and btb_state from its own lookup
    input wire logic        update,
    input wire logic [31:0] update_pc,
    input wire logic [31:0] update_target,
    input wire logic        update_taken,
    input wire logic        update_hit,
    input wire logic [ 1:0] update_state
);

    localparam int ADDRESS_BITS = 17;  // IMEM is 128 KiB, the bits above are the same for every pc
    localparam int INDEX_BITS = $clog2(ENTRIES);
    localparam int TAG_BITS = ADDRESS_BITS - INDEX_BITS - 2;

    // Bit 1 is the guess
    typedef enum logic [1:0] {
        STRONGLY_NOT_TAKEN = 2'b00,
        WEAKLY_NOT_TAKEN   = 2'b01,
        WEAKLY_TAKEN       = 2'b10,
        STRONGLY_TAKEN     = 2'b11
    } state_e;

    typedef struct packed {
        logic [TAG_BITS-1:0]     tag;
        logic [ADDRESS_BITS-3:0] target;  // without the two low bits, which are always 0
        state_e                  state;
    } entry_t;

    (* ram_style = "distributed" *)entry_t               entries                                             [ENTRIES];
    logic   [ENTRIES-1:0] valid;  // flip-flops, because rst has to clear them

    logic [INDEX_BITS-1:0] index, update_index;
    entry_t entry, new_entry;
    logic write;

    // The update, one cycle later
    logic updating, updating_taken, updating_hit;
    logic [ADDRESS_BITS-1:2] updating_pc, updating_target;
    logic [1:0] updating_state;

    logic unused_bits;

    // ---- Lookup ----

    assign index            = pc[INDEX_BITS+1:2];
    assign entry            = entries[index];
    assign btb_hit          = valid[index] && (entry.tag == pc[ADDRESS_BITS-1:INDEX_BITS+2]);
    assign btb_state        = entry.state;
    assign predicted_taken  = btb_hit && entry.state[1];
    assign predicted_target = {pc[31:ADDRESS_BITS], entry.target, 2'b00};

    // ---- Update ----

    // Arman's 2-bit state machine: a wrong guess in a weak state goes to the opposite strong state
    function automatic state_e next_state(input state_e state, input logic taken);
        case (state)
            STRONGLY_NOT_TAKEN: return taken ? WEAKLY_NOT_TAKEN : STRONGLY_NOT_TAKEN;
            WEAKLY_NOT_TAKEN:   return taken ? STRONGLY_TAKEN : STRONGLY_NOT_TAKEN;
            WEAKLY_TAKEN:       return taken ? STRONGLY_TAKEN : STRONGLY_NOT_TAKEN;
            default:            return taken ? STRONGLY_TAKEN : WEAKLY_TAKEN;
        endcase
    endfunction

    // update_taken comes late in EX, so the entry is written from flip-flops
    always_ff @(posedge clk) begin
        if (rst) updating <= 1'b0;
        else updating <= update;
    end

    always_ff @(posedge clk) begin
        updating_pc     <= update_pc[ADDRESS_BITS-1:2];
        updating_target <= update_target[ADDRESS_BITS-1:2];
        updating_taken  <= update_taken;
        updating_hit    <= update_hit;
        updating_state  <= update_state;
    end

    // A branch that isn't in the table and isn't taken doesn't need an entry: no entry already means
    // not taken
    assign write = updating && (updating_hit || updating_taken);
    assign update_index = updating_pc[INDEX_BITS+1:2];
    assign new_entry.tag = updating_pc[ADDRESS_BITS-1:INDEX_BITS+2];
    assign new_entry.target = updating_target;
    assign new_entry.state = updating_hit ? next_state(
        state_e'(updating_state), updating_taken
    ) : WEAKLY_TAKEN;

    always_ff @(posedge clk) if (write) entries[update_index] <= new_entry;

    always_ff @(posedge clk) begin
        if (rst) valid <= '0;
        else if (write) valid[update_index] <= 1'b1;
    end

    assign unused_bits = &{1'b0, pc[1:0], update_pc[31:ADDRESS_BITS], update_pc[1:0],
                           update_target[31:ADDRESS_BITS], update_target[1:0]};

endmodule

`default_nettype wire
