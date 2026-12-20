`timescale 1ns / 1ps
`default_nettype none

// Technique: a packet built by the testbench, with a CRC computed a different way than in the RTL
// (a whole byte at a time from a table, as zlib does). Copies of both memories are filled from the
// load port and compared word by word with what was sent.
module tb_loader;
    import tb_pkg::*;

    localparam logic [31:0] START = 32'h3233_5652;

    logic       clk = 1'b0;
    logic       rst = 1'b1;
    logic       load_mode = 1'b0;
    logic       rx_valid = 1'b0;
    logic [7:0] rx_data = 8'h00;
    logic load_w_en, reply_valid, memory_ok;
    logic [31:0] load_address, load_data;
    logic [7:0] reply_data;

    loader dut (.*);

    always #5 clk = ~clk;

    logic [31:0] imem[32768];
    logic [31:0] dmem[16384];
    int writes = 0, replies = 0;
    logic [7:0] last_reply = 8'h00;

    always @(negedge clk) begin
        if (load_w_en !== 1'b0) begin
            writes++;
            check("address is aligned", {30'b0, load_address[1:0]}, 32'd0);
            if (load_address[31:17] == 15'h4000) imem[load_address[16:2]] = load_data;
            else if (load_address[31:16] == 16'h8002) dmem[load_address[15:2]] = load_data;
            else check("address is inside IMEM or DMEM", load_address, 32'h8000_0000);
        end
        if (reply_valid !== 1'b0) begin
            replies++;
            last_reply = reply_data;
        end
    end

    reply_is_a_pulse :
    assert property (@(posedge clk) disable iff (rst) reply_valid |=> !reply_valid)
    else $fatal(1, "reply_valid lasted more than one cycle");
    write_is_a_pulse :
    assert property (@(posedge clk) disable iff (rst) load_w_en |=> !load_w_en)
    else $fatal(1, "load_w_en lasted more than one cycle");
    quiet_outside_load_mode :
    assert property (@(posedge clk) !load_mode |=> !load_w_en && !reply_valid)
    else $fatal(1, "the loader did something outside load mode");
    writes_clear_memory_ok :
    assert property (@(posedge clk) load_w_en |-> !memory_ok)
    else $fatal(1, "a write while memory_ok is 1");

    // ---- The sender ----

    logic [31:0] table_[256];
    logic [31:0] crc;
    logic [ 7:0] packet[  $];

    task automatic send_byte(input logic [7:0] value);
        @(negedge clk);
        rx_data  = value;
        rx_valid = 1'b1;
        @(negedge clk);
        rx_valid = 1'b0;
        rx_data  = 8'($urandom);  // data only counts together with valid
        repeat ($urandom_range(14, 9)) @(negedge clk);
    endtask

    function automatic void add(input logic [31:0] word, input bit in_crc);
        for (int i = 0; i < 4; i++) begin
            packet.push_back(word[8*i+:8]);
            if (in_crc) crc = table_[crc[7:0]^word[8*i+:8]] ^ (crc >> 8);
        end
    endfunction

    logic [31:0] sent_imem[$], sent_dmem[$];

    function automatic void build(input int imem_words, dmem_words);
        logic [31:0] word;
        packet.delete();
        sent_imem.delete();
        sent_dmem.delete();
        crc = 32'hFFFF_FFFF;
        add(START, 1'b0);
        add(imem_words, 1'b1);
        add(dmem_words, 1'b1);
        for (int i = 0; i < imem_words; i++) begin
            word = $urandom;
            sent_imem.push_back(word);
            add(word, 1'b1);
        end
        for (int i = 0; i < dmem_words; i++) begin
            word = $urandom;
            sent_dmem.push_back(word);
            add(word, 1'b1);
        end
        add(~crc, 1'b0);
    endfunction

    task automatic send_packet();
        foreach (packet[i]) send_byte(packet[i]);
        repeat (20) @(negedge clk);
    endtask

    task automatic expect_reply(input string what, input int count, input logic [7:0] reply);
        check({what, ": number of replies"}, replies, count);
        if (count != 0) check({what, ": reply"}, {24'b0, last_reply}, {24'b0, reply});
        replies = 0;
    endtask

    task automatic good_transfer(input string what, input int imem_words, dmem_words);
        build(imem_words, dmem_words);
        writes = 0;
        send_packet();
        expect_reply(what, 1, "K");
        check({what, ": number of writes"}, writes, imem_words + dmem_words);
        check({what, ": memory_ok"}, {31'b0, memory_ok}, 32'd1);
        foreach (sent_imem[i]) check({what, ": IMEM word"}, imem[i], sent_imem[i]);
        foreach (sent_dmem[i]) check({what, ": DMEM word"}, dmem[i], sent_dmem[i]);
    endtask

    task automatic leave_load_mode();
        @(negedge clk) load_mode = 1'b0;
        @(negedge clk) load_mode = 1'b1;
    endtask

    initial begin
        if ($test$plusargs("trace")) begin
            $dumpfile("waves.vcd");
            $dumpvars;
        end
        foreach (table_[i]) begin
            table_[i] = i;
            repeat (8) table_[i] = table_[i][0] ? 32'hEDB8_8320 ^ (table_[i] >> 1) : table_[i] >> 1;
        end
        declare_bin("smallest transfer");
        declare_bin("full memories");
        declare_bin("noise before the start");
        declare_bin("one flipped bit");
        declare_bin("two swapped words");
        declare_bin("bad word count");
        declare_bin("broken off, then sent again");
        declare_bin("rst in the middle");
        declare_bin("not in load mode");

        // "123456789" must give CBF43926, the published check value. It proves the model, not the RTL
        begin
            string text;
            text = "123456789";
            crc  = 32'hFFFF_FFFF;
            for (int i = 0; i < 9; i++) crc = table_[crc[7:0]^text[i]] ^ (crc >> 8);
            check("the testbench's own CRC", ~crc, 32'hCBF4_3926);
        end

        #1 check("memory_ok at power-up", {31'b0, memory_ok}, 32'd1);
        repeat (3) @(negedge clk);
        rst = 1'b0;

        build(5, 5);
        writes = 0;
        send_packet();
        expect_reply("not in load mode", 0, 8'h00);
        check("writes outside load mode", writes, 0);
        check("memory_ok outside load mode", {31'b0, memory_ok}, 32'd1);
        hit("not in load mode");

        load_mode = 1'b1;
        good_transfer("smallest", 1, 1);
        hit("smallest transfer");
        repeat (20) good_transfer("random size", $urandom_range(60, 1), $urandom_range(60, 1));

        // Noise, including a start word that breaks off, at any byte offset
        repeat (20) begin
            repeat ($urandom_range(9)) send_byte(8'($urandom));
            send_byte("R");
            send_byte("V");
            good_transfer("after noise", 3, 2);
        end
        hit("noise before the start");

        // A flipped bit anywhere after the counts: reply C, and the CPU must not run
        repeat (50) begin
            int position;
            build($urandom_range(9, 1), $urandom_range(9, 1));
            position = $urandom_range(packet.size() - 1, 12);
            packet[position] ^= 8'(1 << $urandom_range(7));
            send_packet();
            expect_reply("flipped bit", 1, "C");
            check("memory_ok after a flipped bit", {31'b0, memory_ok}, 32'd0);
            hit("one flipped bit");
            // Neither rst nor the switch repairs the memory
            leave_load_mode();
            @(negedge clk) rst = 1'b1;
            @(negedge clk) rst = 1'b0;
            check("memory_ok after rst and the switch", {31'b0, memory_ok}, 32'd0);
        end

        // A plain sum would miss this one
        build(4, 4);
        for (int i = 0; i < 4; i++) begin
            logic [7:0] swap;
            swap         = packet[12+i];
            packet[12+i] = packet[16+i];
            packet[16+i] = swap;
        end
        send_packet();
        expect_reply("swapped words", 1, "C");
        hit("two swapped words");
        good_transfer("after swapped words", 4, 4);

        // Word counts that don't fit. Nothing may be written
        for (int i = 0; i < 6; i++) begin
            logic [31:0] counts[6][2] = '{
                '{0, 1},
                '{1, 0},
                '{32769, 1},
                '{1, 16385},
                '{32'h8000_0001, 1},
                '{1, 32'h0001_0001}
            };
            packet.delete();
            add(START, 1'b0);
            add(counts[i][0], 1'b1);
            add(counts[i][1], 1'b1);
            writes = 0;
            send_packet();
            expect_reply("bad count", 1, "L");
            check("writes after a bad count", writes, 0);
            check("memory_ok after a bad count", {31'b0, memory_ok}, 32'd1);
            good_transfer("after a bad count", 2, 2);
        end
        hit("bad word count");

        // The sender stops at a random byte. The switch brings the loader back to the start
        repeat (30) begin
            int stop;
            build(6, 6);
            stop = $urandom_range(packet.size() - 2, 1);
            for (int i = 0; i < stop; i++) send_byte(packet[i]);
            expect_reply("broken off", 0, 8'h00);
            check("memory_ok after a broken transfer", {31'b0, memory_ok}, 32'(stop < 16));
            if ($urandom_range(1) == 0) leave_load_mode();
            else begin
                @(negedge clk) rst = 1'b1;
                @(negedge clk) rst = 1'b0;
                hit("rst in the middle");
            end
            good_transfer("after a broken transfer", 3, 3);
            hit("broken off, then sent again");
        end

        good_transfer("full memories", 32768, 16384);
        hit("full memories");
        finish_test("loader");
    end
endmodule

`default_nettype wire
