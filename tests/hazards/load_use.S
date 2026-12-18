// A load followed right away by an instruction that needs its value: one stall
#include "test_macros.h"
PROGRAM_START
    la   s0, data
    lw   a0, 0(s0)
    addi a1, a0, 1          // rs1
    CHECK(1, a1, 11)
    li   a3, 100
    lw   a0, 0(s0)
    sub  a1, a3, a0         // rs2
    CHECK(2, a1, 90)
    lw   a0, 0(s0)
    add  a1, a0, a0         // both
    CHECK(3, a1, 20)
    lw   a0, 4(s0)          // loads a pointer
    lw   a1, 0(a0)          // load address
    CHECK(4, a1, 33)
    lw   a0, 0(s0)
    sw   a0, 12(s0)         // store data
    lw   a1, 12(s0)
    CHECK(5, a1, 10)
    li   a2, 10
    lw   a0, 0(s0)
    beq  a0, a2, 1f         // branch operand, taken
    li   a2, 0
1:  CHECK(6, a2, 10)
    lw   a0, 0(s0)
    bne  a0, a2, fail       // branch operand, not taken
    lw   a0, 16(s0)
    jalr ra, 0(a0)          // JALR base
    j    fail
jalr_target:
    lw   a0, 0(s0)
    lw   a1, 8(s0)          // two loads in a row, then both are needed
    add  a2, a0, a1
    CHECK(7, a2, 43)
    lw   a0, 0(s0)
    lui  a1, 0x50           // the bits where rs1 and rs2 would be say a0, but LUI reads nothing
    CHECK(8, a1, 0x50000)
    lw   a5, 0(s0)
    addi a1, a3, 15         // the bits where rs2 would be say a5: also no stall
    CHECK(9, a1, 115)
PROGRAM_END
.data
data: .word 10, data + 8, 33, 0, jalr_target
