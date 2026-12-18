// Two older instructions write the same register: the newer one wins
#include "test_macros.h"
PROGRAM_START
    li   a0, 1
    li   a0, 2
    addi a1, a0, 0
    CHECK(1, a1, 2)
    li   a0, 1
    li   a0, 2
    li   a0, 3
    add  a1, a0, a0
    CHECK(2, a1, 6)
    la   s0, data
    li   a0, 50
    lw   a0, 0(s0)          // a newer load against an older li
    addi a1, a0, 1
    CHECK(3, a1, 12)
    lw   a0, 0(s0)
    li   a0, 50             // a newer li against an older load
    addi a1, a0, 1
    CHECK(4, a1, 51)
PROGRAM_END
.data
data: .word 11
