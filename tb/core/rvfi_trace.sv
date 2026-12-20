`timescale 1ns / 1ps
`default_nettype none

// Reports every instruction that retires. Simulation only, see rvfi.txt.
// Attached inside rv32i_core with a bind, so every input below is a signal of the core.
module rvfi_trace
    import rv32i_pkg::*;
(
    input wire logic clk,
    input wire logic rst,

    // ID
    input wire logic [31:0] id_instruction,
    input wire logic [ 4:0] rs1,
    input wire logic [ 4:0] rs2,
    input wire logic        uses_rs1,
    input wire logic        uses_rs2,
    input wire logic        is_jal,
    input wire logic [31:0] jal_target_pc,

    // EX
    input wire logic [31:0] ex_pc,
    input wire logic [31:0] ex_pc_plus_4,
    input wire logic [31:0] actual_rs1_data,
    input wire logic [31:0] actual_rs2_data,
    input wire logic        is_target_taken,
    input wire logic        ex_is_jalr,
    input wire logic [31:0] branch_target,
    input wire logic [31:0] jalr_target,
    input wire logic        ex_is_load,
    input wire logic        ex_is_mem_write,
    input wire logic [ 1:0] ex_mem_access_size,
    input wire logic [31:0] ex_address,
    input wire logic [31:0] store_data,
    input wire logic [ 3:0] w_en,

    // MEM
    input wire logic [31:0] read_data_raw,

    // WB
    input wire logic        wb_valid,
    input wire logic        wb_reg_write,
    input wire logic [ 4:0] wb_rd,
    input wire logic [31:0] wb_data
);

    // What the trace carries from stage to stage
    typedef struct packed {
        logic [31:0] insn;
        logic [31:0] pc_rdata;
        logic [31:0] pc_wdata;
        logic [4:0]  rs1_addr;
        logic [4:0]  rs2_addr;
        logic [31:0] rs1_rdata;
        logic [31:0] rs2_rdata;
        logic [31:0] mem_addr;
        logic [3:0]  mem_rmask;
        logic [3:0]  mem_wmask;
        logic [31:0] mem_rdata;
        logic [31:0] mem_wdata;
    } trace_t;

    // ID/EX
    logic [31:0] ex_insn, ex_jal_target_pc;
    logic [4:0] ex_rs1, ex_rs2;
    logic ex_uses_rs1, ex_uses_rs2, ex_is_jal;

    always_ff @(posedge clk) begin
        ex_insn          <= id_instruction;
        ex_rs1           <= rs1;
        ex_rs2           <= rs2;
        ex_uses_rs1      <= uses_rs1;
        ex_uses_rs2      <= uses_rs2;
        ex_is_jal        <= is_jal;
        ex_jal_target_pc <= jal_target_pc;
    end

    // EX/MEM and MEM/WB
    trace_t ex_trace, mem_trace, wb_trace;

    always_comb begin
        ex_trace          = '0;
        ex_trace.insn     = ex_insn;
        ex_trace.pc_rdata = ex_pc;
        ex_trace.pc_wdata = ex_pc_plus_4;
        if (ex_is_jal) ex_trace.pc_wdata = ex_jal_target_pc;
        if (is_target_taken) ex_trace.pc_wdata = ex_is_jalr ? jalr_target : branch_target;
        if (ex_uses_rs1) begin
            ex_trace.rs1_addr  = ex_rs1;
            ex_trace.rs1_rdata = actual_rs1_data;
        end
        if (ex_uses_rs2) begin
            ex_trace.rs2_addr  = ex_rs2;
            ex_trace.rs2_rdata = actual_rs2_data;
        end
        if (ex_is_load || ex_is_mem_write) ex_trace.mem_addr = {ex_address[31:2], 2'b00};
        if (ex_is_load)
            case (ex_mem_access_size)
                SIZE_BYTE: ex_trace.mem_rmask = 4'b0001 << ex_address[1:0];
                SIZE_HALF: ex_trace.mem_rmask = 4'b0011 << ex_address[1:0];
                default:   ex_trace.mem_rmask = 4'b1111;
            endcase
        if (ex_is_mem_write) begin
            ex_trace.mem_wmask = w_en;
            ex_trace.mem_wdata = store_data;
        end
    end

    always_ff @(posedge clk) begin
        mem_trace          <= ex_trace;
        wb_trace           <= mem_trace;
        wb_trace.mem_rdata <= (mem_trace.mem_rmask != 4'b0) ? read_data_raw : 32'b0;
    end

    // The retiring instruction
    logic        rvfi_valid;
    logic [63:0] rvfi_order;
    logic [31:0] rvfi_insn, rvfi_pc_rdata, rvfi_pc_wdata;
    logic [4:0] rvfi_rs1_addr, rvfi_rs2_addr, rvfi_rd_addr;
    logic [31:0] rvfi_rs1_rdata, rvfi_rs2_rdata, rvfi_rd_wdata;
    logic [31:0] rvfi_mem_addr, rvfi_mem_rdata, rvfi_mem_wdata;
    logic [3:0] rvfi_mem_rmask, rvfi_mem_wmask;

    assign rvfi_valid     = wb_valid;
    assign rvfi_insn      = wb_trace.insn;
    assign rvfi_pc_rdata  = wb_trace.pc_rdata;
    assign rvfi_pc_wdata  = wb_trace.pc_wdata;
    assign rvfi_rs1_addr  = wb_trace.rs1_addr;
    assign rvfi_rs2_addr  = wb_trace.rs2_addr;
    assign rvfi_rs1_rdata = wb_trace.rs1_rdata;
    assign rvfi_rs2_rdata = wb_trace.rs2_rdata;
    assign rvfi_rd_addr   = wb_reg_write ? wb_rd : 5'd0;
    assign rvfi_rd_wdata  = (rvfi_rd_addr != 5'd0) ? wb_data : 32'b0;
    assign rvfi_mem_addr  = wb_trace.mem_addr;
    assign rvfi_mem_rmask = wb_trace.mem_rmask;
    assign rvfi_mem_wmask = wb_trace.mem_wmask;
    assign rvfi_mem_rdata = wb_trace.mem_rdata;
    assign rvfi_mem_wdata = wb_trace.mem_wdata;

    always_ff @(posedge clk) begin
        if (rst) rvfi_order <= 64'd0;
        else if (rvfi_valid) rvfi_order <= rvfi_order + 64'd1;
    end

endmodule

`default_nettype wire
