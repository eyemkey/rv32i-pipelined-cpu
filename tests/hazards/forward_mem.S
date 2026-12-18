// The value comes from the instruction just before (forward_mem)
#include "test_macros.h"
PROGRAM_START
    li   a0, 5
    addi a1, a0, 1          // rs1
    CHECK(1, a1, 6)
    li   a3, 100
    li   a0, 7
    sub  a1, a3, a0         // rs2
    CHECK(2, a1, 93)
    li   a0, 9
    add  a1, a0, a0         // both
    CHECK(3, a1, 18)
    li   a0, 1              // a chain, each one needs the one before
    add  a0, a0, a0
    add  a0, a0, a0
    add  a0, a0, a0
    CHECK(4, a0, 8)
    la   s0, data
    li   a0, 0x1234
    sw   a0, 0(s0)          // store data
    lw   a1, 0(s0)
    CHECK(5, a1, 0x1234)
    addi s1, s0, 4
    sw   a0, 0(s1)          // store address
    lw   a1, 4(s0)
    CHECK(6, a1, 0x1234)
    auipc a0, 0             // a result that comes from the pc
    addi a1, a0, 0
    sub  a1, a1, a0
    CHECK(7, a1, 0)
PROGRAM_END
.data
data: .word 0, 0
