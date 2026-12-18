// Loads, stores and register writes behind a taken branch or JALR have no effect
#include "test_macros.h"
PROGRAM_START
    la   s0, data
    li   a0, 5
    beq  x0, x0, 1f
    lw   a0, 0(s0)          // wrong path
    addi a0, a0, 1          // wrong path, would need the load
1:  CHECK(1, a0, 5)
    la   a1, 2f
    li   a2, 9
    jalr x0, 0(a1)
    sw   a2, 0(s0)          // wrong path
    sw   a2, 4(s0)          // wrong path
2:  lw   a0, 0(s0)
    CHECK(2, a0, 0x11)
    lw   a0, 4(s0)
    CHECK(3, a0, 0x22)
    li   a0, 5
    jal  x0, 3f
    li   a0, 6              // wrong path
3:  addi a0, a0, 1          // the older a0, not the flushed one
    CHECK(4, a0, 6)
    lw   a1, 0(s0)
    beq  x0, x0, 4f         // a load, then a taken branch, then a reader of the load
    nop
4:  addi a1, a1, 1
    CHECK(5, a1, 0x12)
PROGRAM_END
.data
data: .word 0x11, 0x22
