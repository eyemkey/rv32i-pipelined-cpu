`timescale 1ns / 1ps
`default_nettype none

// Measures CoreMark, it doesn't test the core (tb_rv32i_core does). It runs one program, prints what
// the program sends to the UART, and counts between the first instruction of start_time and the first
// of stop_time, where CoreMark would read a clock. scripts/coremark.py gives it the two addresses.
module bench_rv32i_core;

    logic clk = 1'b0;
    logic rst = 1'b1;
    logic wb_valid, io_write;
    logic [31:0] io_address;
    logic [ 7:0] io_write_data;
    logic        load_w_en = 1'b0;
    logic [31:0] load_address = 32'b0, load_data = 32'b0;

    rv32i_core dut (
        .*,
        .io_read_data(32'd1)  // a UART that is always ready
    );

    always #5 clk = ~clk;

    logic [31:0] start_pc, stop_pc;
    logic measuring = 1'b0;
    longint cycles = 0, total_cycles = 0, max_cycles = 100_000_000;
    longint instructions = 0, stalls = 0, jals = 0, missed_jals = 0, jalrs = 0;
    longint branches = 0, taken = 0, mispredicts = 0, flushes = 0;

    // Everything is counted in EX. An instruction runs there for exactly one cycle, after the stall if
    // it has one, and an instruction from a wrong path never gets that far
    always @(posedge clk)
        if (!rst) begin
            total_cycles++;
            if (dut.ex_valid && dut.ex_pc == start_pc) measuring = 1'b1;
            if (dut.ex_valid && dut.ex_pc == stop_pc) measuring = 1'b0;
            if (measuring) begin
                cycles++;
                if (dut.ex_valid && !dut.stall) instructions++;
                if (dut.stall) stalls++;
                if (dut.ex_is_branch_or_jump && !dut.stall) begin
                    if (dut.ex_is_jalr) jalrs++;
                    else if (dut.ex_reg_write) begin  // JAL, a branch writes no register
                        jals++;
                        if (dut.is_mispredicted) missed_jals++;
                    end else begin
                        branches++;
                        if (dut.is_target_taken) taken++;
                        if (dut.is_mispredicted) mispredicts++;
                    end
                end
                if (dut.is_mispredicted) flushes++;
            end
            if (io_write && !io_address[2]) $write("%c", io_write_data);
            if (total_cycles == max_cycles)
                $fatal(1, "no tohost store after %0d cycles", max_cycles);
        end

    initial begin
        if (!$value$plusargs("start=%h", start_pc)) $fatal(1, "+start is missing");
        if (!$value$plusargs("stop=%h", stop_pc)) $fatal(1, "+stop is missing");
        void'($value$plusargs("max_cycles=%d", max_cycles));
        repeat (3) @(negedge clk);
        rst = 1'b0;
        wait (dut.u_dmem.memory[0] != 32'b0);
        repeat (5) @(negedge clk);
        $display("COUNT tohost %0d", dut.u_dmem.memory[0]);
        $display("COUNT cycles %0d", cycles);
        $display("COUNT instructions %0d", instructions);
        $display("COUNT load-use stalls %0d", stalls);
        $display("COUNT JAL %0d", jals);
        $display("COUNT JAL not guessed %0d", missed_jals);
        $display("COUNT JALR %0d", jalrs);
        $display("COUNT branches %0d", branches);
        $display("COUNT branches taken %0d", taken);
        $display("COUNT mispredicts %0d", mispredicts);
        $display("COUNT flushes from EX %0d", flushes);
        $finish;
    end
endmodule

`default_nettype wire
