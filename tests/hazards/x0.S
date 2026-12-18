// Writes to x0 are ignored, and are never forwarded
#include "test_macros.h"
PROGRAM_START
    addi x0, x0, 5
    addi a0, x0, 1          // one after
    CHECK(1, a0, 1)
    addi x0, x0, 5
    nop
    addi a0, x0, 1          // two after
    CHECK(2, a0, 1)
    addi x0, x0, 5
    nop
    nop
    addi a0, x0, 1          // three after
    CHECK(3, a0, 1)
    la   s0, data
    lw   x0, 0(s0)          // a load to x0 causes no stall
    addi a0, x0, 1
    CHECK(4, a0, 1)
    jal  x0, 1f
1:  addi a0, x0, 1
    CHECK(5, a0, 1)
    sw   x0, 0(s0)
    lw   a0, 0(s0)
    CHECK(6, a0, 0)
PROGRAM_END
.data
data: .word 99
