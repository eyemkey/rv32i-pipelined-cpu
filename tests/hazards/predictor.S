// The Branch Predictor: every state with every result, branches that share one place in the table,
// and loops so short that the next lookup comes before the last update. The program can't see a wrong
// guess. The testbench does: it counts the cycles
#include "test_macros.h"

// One branch that follows a pattern, bit 0 of the pattern first. 1 = taken
#define PATTERN(number, bits, count) \
    li   a0, bits; \
    li   a1, count; \
    li   a2, 0; \
1:  andi a3, a0, 1; \
    srli a0, a0, 1; \
    addi a1, a1, -1; \
    bnez a3, 2f; \
    addi a2, a2, 1; \
2:  bnez a1, 1b; \
    CHECK(number, a2, count - __builtin_popcount_##bits)

#define __builtin_popcount_0x0F0F 8
#define __builtin_popcount_0x5555 8
#define __builtin_popcount_0x36D3 9
#define __builtin_popcount_0x0001 1

PROGRAM_START
    PATTERN(1, 0x0F0F, 16)
    PATTERN(2, 0x5555, 16)
    PATTERN(3, 0x36D3, 16)
    PATTERN(4, 0x0001, 16)

    // Loops of one, two and three instructions
    li   a0, 0
    li   a1, 20
3:  addi a0, a0, 1
    bne  a0, a1, 3b
    CHECK(5, a0, 20)
4:  addi a0, a0, -1
    nop
    bnez a0, 4b
    CHECK(6, a0, 0)
    li   a0, 5
5:  bltz a0, 5b             // never taken, and jumps to itself
    CHECK(7, a0, 5)

    // Two branches 256 bytes apart use the same place in the table. They take turns
    li   a0, 10
    li   a1, 0
    j    6f
    .balign 256
6:  addi a1, a1, 1
    bnez a0, 7f             // the first branch, always taken
    j    fail
    .balign 256
7:  addi a1, a1, 1
    bgtz a0, 8f             // the second one, same place, always taken
    j    fail
8:  addi a0, a0, -1
    bnez a0, 6b
    CHECK(8, a1, 20)

    // A loop that is run again and again: one wrong guess each time, not two
    li   a2, 6
    li   a1, 0
9:  li   a0, 5
10: addi a1, a1, 1
    addi a0, a0, -1
    bnez a0, 10b
    addi a2, a2, -1
    bnez a2, 9b
    CHECK(9, a1, 30)

    // A branch that depends on a load, so it waits in ID, and a guessed branch right behind it
    la   s0, data
    li   a0, 8
    li   a1, 0
11: lw   a3, 0(s0)
    beqz a3, 12f
    addi a1, a1, 1
12: addi a0, a0, -1
    bnez a0, 11b
    CHECK(10, a1, 8)
PROGRAM_END
.data
data: .word 1
