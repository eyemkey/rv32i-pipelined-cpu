// Every branch, taken and not taken. Nothing on the wrong path may have an effect
#include "test_macros.h"

// The branch must jump. The two instructions behind it are fetched and then flushed
#define TAKEN(number, op, x, y) \
    li   a0, x; \
    li   a1, y; \
    li   a2, 0; \
    op   a0, a1, 1f; \
    addi a2, a2, 1; \
    sw   a2, 0(s0); \
    addi a2, a2, 4; \
1:  CHECK(number, a2, 0)

#define NOT_TAKEN(number, op, x, y) \
    li   a0, x; \
    li   a1, y; \
    li   a2, 0; \
    op   a0, a1, 1f; \
    addi a2, a2, 1; \
1:  CHECK(number, a2, 1)

PROGRAM_START
    la   s0, data
    TAKEN(1, beq, 5, 5)
    NOT_TAKEN(2, beq, 5, 6)
    TAKEN(3, bne, 5, 6)
    NOT_TAKEN(4, bne, 5, 5)
    TAKEN(5, blt, -1, 1)
    NOT_TAKEN(6, blt, 1, -1)
    NOT_TAKEN(7, blt, 1, 1)
    TAKEN(8, bge, 1, -1)
    TAKEN(9, bge, 1, 1)
    NOT_TAKEN(10, bge, -1, 1)
    TAKEN(11, bltu, 1, -1)
    NOT_TAKEN(12, bltu, -1, 1)
    TAKEN(13, bgeu, -1, 1)
    NOT_TAKEN(14, bgeu, 1, -1)
    lw   a0, 0(s0)          // no wrong-path store reached memory
    CHECK(15, a0, 0x55)
    li   a0, 0
    li   a1, 10
2:  addi a0, a0, 1          // a loop, so a branch also jumps backward
    blt  a0, a1, 2b
    CHECK(16, a0, 10)
    beq  x0, x0, 3f         // a taken branch that lands on another taken branch
    j    fail
3:  beq  x0, x0, 4f
    j    fail
4:  beq  x0, x0, 5f         // a wrong-path branch must not redirect
    beq  x0, x0, fail
    beq  x0, x0, fail
5:  li   a0, 1
    CHECK(17, a0, 1)
PROGRAM_END
.data
data: .word 0x55
