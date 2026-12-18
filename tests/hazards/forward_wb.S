// The value comes from two instructions before (forward_wb)
#include "test_macros.h"
PROGRAM_START
    li   a0, 5
    nop
    addi a1, a0, 1          // rs1
    CHECK(1, a1, 6)
    li   a3, 100
    li   a0, 7
    nop
    sub  a1, a3, a0         // rs2
    CHECK(2, a1, 93)
    li   a0, 30
    li   a2, 4
    sub  a1, a0, a2         // rs1 from WB and rs2 from MEM at the same time
    CHECK(3, a1, 26)
    li   a2, 4
    li   a0, 30
    sub  a1, a0, a2         // the other way around
    CHECK(4, a1, 26)
    la   s0, data
    li   a0, 77
    nop
    sw   a0, 0(s0)          // store data
    lw   a1, 0(s0)
    nop
    addi a1, a1, 1          // a load, one instruction in between: no stall
    CHECK(5, a1, 78)
PROGRAM_END
.data
data: .word 0
