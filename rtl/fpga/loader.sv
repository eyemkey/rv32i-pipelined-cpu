`timescale 1ns / 1ps
`default_nettype none

// Receives a program over the UART and writes it into IMEM and DMEM. See loader.txt.
module loader (
    input  wire logic        clk,
    input  wire logic        rst,
    input  wire logic        load_mode,
    input  wire logic        rx_valid,
    input  wire logic [ 7:0] rx_data,
    output logic             load_w_en,
    output logic      [31:0] load_address,
    output logic      [31:0] load_data,
    output logic             reply_valid,
    output logic      [ 7:0] reply_data,
    output logic             memory_ok = 1'b1  // the bitstream contains a program
);

    localparam logic [31:0] START_WORD = 32'h3233_5652;  // "RV32", first character in the low byte
    localparam logic [31:0] IMEM_WORDS = 32'd32768;
    localparam logic [31:0] DMEM_WORDS = 32'd16384;
    localparam logic [31:0] CRC_POLYNOMIAL = 32'hEDB8_8320;

    typedef enum logic [2:0] {
        WAIT_START,
        IMEM_COUNT,
        DMEM_COUNT,
        IMEM_DATA,
        DMEM_DATA,
        CHECK_CRC
    } state_e;

    state_e        state;
    logic   [31:0] word;  // the last 4 bytes, the newest on top
    logic   [ 1:0] byte_count;
    logic byte_done, word_done;  // one cycle after the byte, when it is in word
    logic [15:0] imem_count, dmem_count, index;  // a count can be 32768, which needs 16 bits
    logic [31:0] crc;
    logic [ 7:0] crc_bits;  // the byte that is going into the CRC
    logic [ 3:0] crc_bits_left;
    logic is_data, is_count_bad;

    // The word itself is the data, so nothing needs to be copied
    assign is_data      = (state == IMEM_DATA) || (state == DMEM_DATA);
    assign load_w_en    = word_done && is_data;
    assign load_data    = word;
    assign load_address = {14'h2000, state == DMEM_DATA, index[14:0], 2'b00};

    assign is_count_bad = (word == 32'd0) || (word > (state == IMEM_COUNT ? IMEM_WORDS : DMEM_WORDS));

    // ---- Bytes into words ----

    always_ff @(posedge clk) begin
        byte_done <= rx_valid;
        word_done <= rx_valid && (byte_count == 2'd3);
        if (rx_valid) begin
            word       <= {rx_data, word[31:8]};
            byte_count <= byte_count + 2'd1;
        end
        // The start word can begin at any byte, so counting starts behind it
        if (state == WAIT_START) byte_count <= 2'd0;
        if (rst || !load_mode) begin
            byte_done <= 1'b0;
            word_done <= 1'b0;
        end
    end

    // ---- What the next word means ----

    always_ff @(posedge clk) begin
        reply_valid <= 1'b0;
        if (rst || !load_mode) state <= WAIT_START;
        else if (state == WAIT_START) begin
            index <= 16'd0;
            if (byte_done && word == START_WORD) state <= IMEM_COUNT;
        end else if (word_done) begin
            case (state)
                IMEM_COUNT: begin
                    imem_count <= word[15:0];
                    state      <= DMEM_COUNT;
                end
                DMEM_COUNT: begin
                    dmem_count <= word[15:0];
                    state      <= IMEM_DATA;
                end
                IMEM_DATA: begin
                    index <= index + 16'd1;
                    if (index + 16'd1 == imem_count) begin
                        index <= 16'd0;
                        state <= DMEM_DATA;
                    end
                end
                DMEM_DATA: begin
                    index <= index + 16'd1;
                    if (index + 16'd1 == dmem_count) state <= CHECK_CRC;
                end
                default: begin  // CHECK_CRC
                    reply_valid <= 1'b1;
                    reply_data  <= (word == ~crc) ? "K" : "C";
                    state       <= WAIT_START;
                end
            endcase
            if ((state == IMEM_COUNT || state == DMEM_COUNT) && is_count_bad) begin
                reply_valid <= 1'b1;
                reply_data  <= "L";
                state       <= WAIT_START;
            end
        end
    end

    // Not reset by rst or load_mode, because neither of them repairs the memory
    // It falls one cycle before load_w_en
    always_ff @(posedge clk) begin
        if (rx_valid && byte_count == 2'd3 && is_data) memory_ok <= 1'b0;
        else if (word_done && state == CHECK_CRC && word == ~crc) memory_ok <= 1'b1;
    end

    // ---- CRC-32, one bit per cycle ----

    always_ff @(posedge clk) begin
        if (state == WAIT_START) begin
            crc           <= 32'hFFFF_FFFF;
            crc_bits_left <= 4'd0;
        end else if (rx_valid && state != CHECK_CRC) begin
            crc_bits      <= rx_data;
            crc_bits_left <= 4'd8;
        end else if (crc_bits_left != 4'd0) begin
            crc           <= (crc[0] ^ crc_bits[0]) ? CRC_POLYNOMIAL ^ (crc >> 1) : crc >> 1;
            crc_bits      <= crc_bits >> 1;
            crc_bits_left <= crc_bits_left - 4'd1;
        end
    end

endmodule

`default_nettype wire
