`timescale 1ns / 1ps
`default_nettype none

// Top level of the 5-stage pipeline: every module, the pipeline registers and the logic between
// them. See core.txt and pipeline_registers.txt. Stage prefixes: if_, id_, ex_, mem_, wb_.
module rv32i_core
    import rv32i_pkg::*;
#(
    parameter string IMEM_INIT_FILE = "program.mem",
    parameter string DMEM_INIT_FILE = "data.mem"
) (
    input  wire logic clk,
    input  wire logic rst,
    output logic      wb_valid, // an instruction retires in this cycle

    // I/O, see memory_map.txt. An access happens while the instruction is in MEM
    output logic             io_write,
    output logic      [31:0] io_address,
    output logic      [ 7:0] io_write_data,
    input  wire logic [31:0] io_read_data,

    // The program loader writes the memories through these while rst is 1, see loader.txt
    input wire logic        load_w_en,
    input wire logic [31:0] load_address,
    input wire logic [31:0] load_data
);

    // ---------------------------------------------------------------- Signals

    // Stall and flush
    logic stall, flush_ifid, flush_idex;

    // IF
    logic [31:0] if_pc, if_pc_plus_4, if_next_pc, new_pc, if_predicted_target;
    logic if_predicted_taken, if_btb_hit;
    logic [1:0] if_btb_state;

    // ID
    logic [31:0] id_instruction, id_pc, id_pc_plus_4, id_immediate, jal_target_pc;
    logic [31:0] id_rs1_data, id_rs2_data;
    logic [4:0] rs1, rs2, id_rd;
    logic id_valid, is_jal, id_is_branch_or_jalr, id_is_jalr, id_alu_src1_sel, id_alu_src2_sel;
    logic id_is_mem_write, id_is_read_unsigned, id_reg_write, id_is_load, uses_rs1, uses_rs2;
    logic id_predicted_taken, id_btb_hit;
    logic [1:0] id_mem_access_size, id_forward_mem, id_forward_wb, id_btb_state;
    alu_op_e id_alu_op;
    wb_sel_e id_wb_sel;

    // EX
    logic [31:0] ex_pc, ex_pc_plus_4, ex_immediate, ex_rs1_data, ex_rs2_data;
    logic [31:0] actual_rs1_data, actual_rs2_data, alu_src1, alu_src2, ex_alu_out;
    logic [31:0] branch_target, jalr_target, target_pc, store_data, ex_address;
    logic [4:0] ex_rd;
    logic ex_valid, ex_is_branch_or_jalr, ex_is_jalr, ex_alu_src1_sel, ex_alu_src2_sel;
    logic ex_is_mem_write, ex_is_read_unsigned, ex_reg_write, ex_is_load;
    logic is_target_taken, is_mispredicted, ex_is_io, ex_predicted_taken, ex_btb_hit;
    logic [1:0] ex_mem_access_size, ex_forward_mem, ex_forward_wb, ex_btb_state;
    logic    [3:0] w_en;
    alu_op_e       ex_alu_op;
    wb_sel_e       ex_wb_sel;

    // MEM
    logic [31:0] mem_alu_out, mem_pc_plus_4, read_data_raw, mem_read_data, mem_wb_data;
    logic [4:0] mem_rd;
    logic mem_valid, mem_is_read_unsigned, mem_reg_write, mem_is_mem_write, mem_is_io;
    logic    [ 7:0] mem_store_byte;
    logic    [31:0] dmem_read_data;
    logic    [ 1:0] mem_mem_access_size;
    wb_sel_e        mem_wb_sel;

    // WB
    logic [31:0] wb_data;
    logic [ 4:0] wb_rd;
    logic        wb_reg_write;

    // ---------------------------------------------------------------- Stall and flush

    assign flush_ifid = is_jal | is_mispredicted;
    assign flush_idex = is_mispredicted | stall;

    // ---------------------------------------------------------------- IF

    assign if_pc_plus_4 = if_pc + 32'd4;

    // Guesses from the pc alone, one cycle before the instruction is known. A branch in EX teaches it
    branch_predictor u_branch_predictor (
        .clk             (clk),
        .rst             (rst),
        .pc              (if_pc),
        .predicted_taken (if_predicted_taken),
        .predicted_target(if_predicted_target),
        .btb_hit         (if_btb_hit),
        .btb_state       (if_btb_state),
        .update          (ex_is_branch_or_jalr & ~ex_is_jalr),
        .update_pc       (ex_pc),
        .update_target   (branch_target),
        .update_taken    (is_target_taken),
        .update_hit      (ex_btb_hit),
        .update_state    (ex_btb_state)
    );

    assign if_next_pc = if_predicted_taken ? if_predicted_target : if_pc_plus_4;

    // The oldest instruction wins: a wrong guess in EX, then a JAL in ID, then the guess in IF
    always_comb begin
        case ({
            is_jal, is_mispredicted
        })
            2'b00:   new_pc = if_next_pc;
            2'b10:   new_pc = jal_target_pc;
            default: new_pc = target_pc;
        endcase
    end

    pc u_pc (
        .clk   (clk),
        .rst   (rst),
        .en    (~stall),
        .new_pc(new_pc),
        .pc    (if_pc)
    );

    // Its output register is part of the IF/ID boundary, so the instruction comes out in ID
    imem #(
        .INIT_FILE (IMEM_INIT_FILE),
        .SIZE_BYTES(131072)
    ) u_imem (
        .clk         (clk),
        .rst         (rst | flush_ifid),
        .en          (~stall),
        .pc          (if_pc),
        .load_w_en   (load_w_en & ~load_address[17]),
        .load_address(load_address),
        .load_data   (load_data),
        .instruction (id_instruction)
    );

    // ---------------------------------------------------------------- IF/ID

    always_ff @(posedge clk) begin
        if (rst | flush_ifid) begin
            id_pc              <= 32'b0;
            id_pc_plus_4       <= 32'b0;
            id_valid           <= 1'b0;
            id_predicted_taken <= 1'b0;
            id_btb_hit         <= 1'b0;
            id_btb_state       <= 2'b0;
        end else if (~stall) begin
            id_pc              <= if_pc;  // PC Delay
            id_pc_plus_4       <= if_pc_plus_4;
            id_valid           <= 1'b1;
            id_predicted_taken <= if_predicted_taken;
            id_btb_hit         <= if_btb_hit;
            id_btb_state       <= if_btb_state;
        end
    end

    // ---------------------------------------------------------------- ID

    assign rs1           = id_instruction[19:15];
    assign rs2           = id_instruction[24:20];
    assign id_rd         = id_instruction[11:7];
    assign jal_target_pc = id_pc + id_immediate;

    control_generator u_control_generator (
        .instruction      (id_instruction),
        .is_jal           (is_jal),
        .is_branch_or_jalr(id_is_branch_or_jalr),
        .is_jalr          (id_is_jalr),
        .alu_src1_sel     (id_alu_src1_sel),
        .alu_src2_sel     (id_alu_src2_sel),
        .alu_op           (id_alu_op),
        .is_mem_write     (id_is_mem_write),
        .mem_access_size  (id_mem_access_size),
        .is_read_unsigned (id_is_read_unsigned),
        .wb_sel           (id_wb_sel),
        .reg_write        (id_reg_write),
        .is_load          (id_is_load),
        .uses_rs1         (uses_rs1),
        .uses_rs2         (uses_rs2)
    );

    immgen u_immgen (
        .instruction(id_instruction),
        .immediate  (id_immediate)
    );

    regfile u_regfile (
        .clk      (clk),
        .rs1      (rs1),
        .rs2      (rs2),
        .rd       (wb_rd),
        .wr_data  (wb_data),
        .reg_write(wb_reg_write),
        .rs1_data (id_rs1_data),
        .rs2_data (id_rs2_data)
    );

    hazard_unit u_hazard_unit (
        .rs1            (rs1),
        .rs2            (rs2),
        .uses_rs1       (uses_rs1),
        .uses_rs2       (uses_rs2),
        .idex_is_load   (ex_is_load),
        .idex_reg_write (ex_reg_write),
        .idex_rd        (ex_rd),
        .exmem_reg_write(mem_reg_write),
        .exmem_rd       (mem_rd),
        .stall          (stall),
        .forward_mem    (id_forward_mem),
        .forward_wb     (id_forward_wb)
    );

    // ---------------------------------------------------------------- ID/EX

    // Only the bits that can cause a side effect are cleared, which turns the instruction into a
    // bubble.
    always_ff @(posedge clk) begin
        if (rst | flush_idex) begin
            ex_valid             <= 1'b0;
            ex_reg_write         <= 1'b0;
            ex_is_mem_write      <= 1'b0;
            ex_is_branch_or_jalr <= 1'b0;
        end else begin
            ex_valid             <= id_valid;
            ex_reg_write         <= id_reg_write;
            ex_is_mem_write      <= id_is_mem_write;
            ex_is_branch_or_jalr <= id_is_branch_or_jalr;
        end
    end

    always_ff @(posedge clk) begin
        ex_pc               <= id_pc;
        ex_pc_plus_4        <= id_pc_plus_4;
        ex_rs1_data         <= id_rs1_data;
        ex_rs2_data         <= id_rs2_data;
        ex_immediate        <= id_immediate;
        ex_rd               <= id_rd;
        ex_is_jalr          <= id_is_jalr;
        ex_alu_src1_sel     <= id_alu_src1_sel;
        ex_alu_src2_sel     <= id_alu_src2_sel;
        ex_alu_op           <= id_alu_op;
        ex_mem_access_size  <= id_mem_access_size;
        ex_is_read_unsigned <= id_is_read_unsigned;
        ex_wb_sel           <= id_wb_sel;
        ex_is_load          <= id_is_load;
        ex_forward_mem      <= id_forward_mem;
        ex_forward_wb       <= id_forward_wb;
        ex_predicted_taken  <= id_predicted_taken;
        ex_btb_hit          <= id_btb_hit;
        ex_btb_state        <= id_btb_state;
    end

    // ---------------------------------------------------------------- EX

    forwarding_unit u_forwarding_unit (
        .rs1_data       (ex_rs1_data),
        .rs2_data       (ex_rs2_data),
        .mem_alu_out    (mem_alu_out),
        .wb_data        (wb_data),
        .forward_mem    (ex_forward_mem),
        .forward_wb     (ex_forward_wb),
        .actual_rs1_data(actual_rs1_data),
        .actual_rs2_data(actual_rs2_data)
    );

    assign alu_src1 = ex_alu_src1_sel ? ex_pc : actual_rs1_data;
    assign alu_src2 = ex_alu_src2_sel ? ex_immediate : actual_rs2_data;

    // sum is rs1 + immediate for loads, stores and JALR. It skips the mux in front of alu_out
    alu u_alu (
        .alu_src1(alu_src1),
        .alu_src2(alu_src2),
        .alu_op  (ex_alu_op),
        .sum     (ex_address),
        .alu_out (ex_alu_out)
    );

    branch_unit u_branch_unit (
        .rs1_data         (actual_rs1_data),
        .rs2_data         (actual_rs2_data),
        .alu_op           (ex_alu_op),
        .is_branch_or_jalr(ex_is_branch_or_jalr),
        .predicted_taken  (ex_predicted_taken),
        .is_target_taken  (is_target_taken),
        .is_mispredicted  (is_mispredicted)
    );

    assign branch_target = ex_pc + ex_immediate;
    assign jalr_target   = {ex_address[31:1], 1'b0};

    // Where fetch goes after a wrong guess: to the place that wasn't guessed
    always_comb begin
        if (ex_is_jalr) target_pc = jalr_target;
        else if (ex_predicted_taken) target_pc = ex_pc_plus_4;
        else target_pc = branch_target;
    end

    store_align u_store_align (
        .rs2_data       (actual_rs2_data),
        .byte_offset    (ex_address[1:0]),
        .mem_access_size(ex_mem_access_size),
        .is_mem_write   (ex_is_mem_write),
        .store_data     (store_data),
        .w_en           (w_en)
    );

    assign ex_is_io = ~ex_address[31];

    // Its input register is part of the EX/MEM boundary, so the address comes straight from the adder
    dmem #(
        .INIT_FILE(DMEM_INIT_FILE)
    ) u_dmem (
        .clk          (clk),
        .address      (ex_address),
        .d_in         (store_data),
        .w_en         (ex_is_io ? 4'b0000 : w_en),
        .load_w_en    (load_w_en & load_address[17]),
        .load_address (load_address),
        .load_data    (load_data),
        .read_data_raw(dmem_read_data)
    );

    // ---------------------------------------------------------------- EX/MEM

    always_ff @(posedge clk) begin
        if (rst) begin
            mem_valid        <= 1'b0;
            mem_reg_write    <= 1'b0;
            mem_is_mem_write <= 1'b0;
            mem_alu_out      <= 32'b0;
        end else begin
            mem_valid        <= ex_valid;
            mem_reg_write    <= ex_reg_write;
            mem_is_mem_write <= ex_is_mem_write;
            mem_alu_out      <= ex_alu_out;  // alu_out Delay
        end
    end

    always_ff @(posedge clk) begin
        mem_rd               <= ex_rd;
        mem_pc_plus_4        <= ex_pc_plus_4;
        mem_mem_access_size  <= ex_mem_access_size;
        mem_is_read_unsigned <= ex_is_read_unsigned;
        mem_wb_sel           <= ex_wb_sel;
        mem_store_byte       <= store_data[7:0];
    end

    // ---------------------------------------------------------------- MEM

    assign mem_is_io     = ~mem_alu_out[31];
    assign io_write      = mem_is_mem_write & mem_is_io;
    assign io_address    = mem_alu_out;
    assign io_write_data = mem_store_byte;
    assign read_data_raw = mem_is_io ? io_read_data : dmem_read_data;

    load_align u_load_align (
        .read_data_raw   (read_data_raw),
        .byte_offset     (mem_alu_out[1:0]),
        .mem_access_size (mem_mem_access_size),
        .is_read_unsigned(mem_is_read_unsigned),
        .read_data       (mem_read_data)
    );

    // Chosen here and not in WB, so forwarding from WB starts at a flip-flop
    always_comb begin
        case (mem_wb_sel)
            WB_READ_DATA: mem_wb_data = mem_read_data;
            WB_PC_PLUS_4: mem_wb_data = mem_pc_plus_4;
            default:      mem_wb_data = mem_alu_out;
        endcase
    end

    // ---------------------------------------------------------------- MEM/WB

    always_ff @(posedge clk) begin
        if (rst) begin
            wb_valid     <= 1'b0;
            wb_reg_write <= 1'b0;
        end else begin
            wb_valid     <= mem_valid;
            wb_reg_write <= mem_reg_write;
        end
    end

    always_ff @(posedge clk) begin
        wb_rd   <= mem_rd;
        wb_data <= mem_wb_data;
    end

endmodule

`default_nettype wire
