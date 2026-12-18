// The value is being written to the register file in the same cycle it is read
#include "test_macros.h"
PROGRAM_START
    li   a0, 5
    nop
    nop
    addi a1, a0, 1          // rs1
    CHECK(1, a1, 6)
    li   a3, 100
    li   a0, 7
    nop
    nop
    sub  a1, a3, a0         // rs2
    CHECK(2, a1, 93)
    li   a0, 8
    nop
    nop
    nop
    addi a1, a0, 1          // one later, so it is already stored
    CHECK(3, a1, 9)
PROGRAM_END
