// A stall while the other operand is being forwarded from WB. That value is gone one cycle later, so
// the core has to keep it
#include "test_macros.h"
PROGRAM_START
    la   s0, data
    li   a0, 1
    li   a1, 2
    nop
    nop
    li   a0, 100            // in WB during the stall
    lw   a1, 0(s0)
    sub  a2, a0, a1         // rs1 kept, rs2 from the load
    CHECK(1, a2, 90)
    li   a0, 200
    lw   a1, 0(s0)
    sub  a2, a1, a0         // rs2 kept, rs1 from the load
    CHECK(2, a2, -190)
    li   a0, 0x55
    lw   a1, 4(s0)          // a pointer
    sw   a0, 0(a1)          // store data kept, address from the load
    lw   a2, 12(s0)
    CHECK(3, a2, 0x55)
    addi a3, s0, 16
    lw   a1, 0(s0)
    sw   a1, 0(a3)          // address kept, store data from the load
    lw   a2, 16(s0)
    CHECK(4, a2, 10)
    li   a0, 10
    lw   a1, 0(s0)
    beq  a0, a1, 1f         // both operands of a branch
    j    fail
1:  li   a0, 11
    lw   a1, 0(s0)
    beq  a1, a0, fail
    lw   a0, 0(s0)          // the value that is kept is a load too
    lw   a1, 8(s0)
    sub  a2, a0, a1
    CHECK(5, a2, -23)
    lw   a0, 4(s0)          // two stalls, one behind the other
    lw   a1, -4(a0)
    add  a2, a1, a0
    sub  a2, a2, a0
    CHECK(6, a2, 33)
    li   a0, 7
    lw   a1, 0(s0)
    addi a2, a1, 1          // only one operand, nothing to keep
    addi a3, a0, 1          // read the register file during the stall
    CHECK(7, a2, 11)
    CHECK(8, a3, 8)
PROGRAM_END
.data
data: .word 10, data + 12, 33, 0, 0
