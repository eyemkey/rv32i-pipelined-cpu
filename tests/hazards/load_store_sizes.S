// Every size, offset and sign, and stores followed right away by loads
#include "test_macros.h"
PROGRAM_START
    la   s0, data
    lb   a0, 0(s0)
    CHECK(1, a0, 0xFFFFFF81)
    lb   a0, 1(s0)
    CHECK(2, a0, 0x02)
    lb   a0, 2(s0)
    CHECK(3, a0, 0xFFFFFF83)
    lb   a0, 3(s0)
    CHECK(4, a0, 0x04)
    lbu  a0, 0(s0)
    CHECK(5, a0, 0x81)
    lbu  a0, 1(s0)
    CHECK(6, a0, 0x02)
    lbu  a0, 2(s0)
    CHECK(7, a0, 0x83)
    lbu  a0, 3(s0)
    CHECK(8, a0, 0x04)
    lh   a0, 4(s0)
    CHECK(9, a0, 0xFFFF8005)
    lh   a0, 6(s0)
    CHECK(10, a0, 0x0607)
    lhu  a0, 4(s0)
    CHECK(11, a0, 0x8005)
    lhu  a0, 6(s0)
    CHECK(12, a0, 0x0607)
    li   a1, 0xAABBCCDD
    sb   a1, 8(s0)
    lw   a0, 8(s0)          // each store is read back by the next instruction
    CHECK(13, a0, 0x111111DD)
    sb   a1, 9(s0)
    lw   a0, 8(s0)
    CHECK(14, a0, 0x1111DDDD)
    sb   a1, 10(s0)
    lw   a0, 8(s0)
    CHECK(15, a0, 0x11DDDDDD)
    sb   a1, 11(s0)
    lw   a0, 8(s0)
    CHECK(16, a0, 0xDDDDDDDD)
    sh   a1, 12(s0)
    lw   a0, 12(s0)
    CHECK(17, a0, 0x2222CCDD)
    sh   a1, 14(s0)
    lw   a0, 12(s0)
    CHECK(18, a0, 0xCCDDCCDD)
    sw   a1, 16(s0)
    lw   a0, 16(s0)
    CHECK(19, a0, 0xAABBCCDD)
    addi s1, s0, 20
    lw   a0, -4(s1)         // a negative offset
    CHECK(20, a0, 0xAABBCCDD)
    sw   a1, -4(s1)
    li   a2, 1
    sw   a2, -4(s1)         // two stores in a row
    lw   a0, -4(s1)
    CHECK(21, a0, 1)
PROGRAM_END
.data
data:
    .word 0x04830281, 0x06078005, 0x11111111, 0x22222222, 0x33333333
