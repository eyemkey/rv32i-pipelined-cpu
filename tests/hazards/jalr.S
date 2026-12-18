// JALR jumps from EX: two instructions are flushed
#include "test_macros.h"
PROGRAM_START
    li   a2, 0
    la   a0, 1f
    nop
    nop
    nop
    jalr ra, 0(a0)          // base from the register file
link1:
    addi a2, a2, 1          // wrong path
    addi a2, a2, 2          // wrong path
1:  mv   a1, ra             // reads the link register right at the target
    la   a0, link1
    sub  a1, a1, a0
    CHECK(1, a1, 0)
    CHECK(2, a2, 0)
    la   a0, 2f
    jalr x0, 0(a0)          // base forwarded from the instruction before
    j    fail
    j    fail
2:  la   a0, 3f
    nop
    jalr x0, 0(a0)          // base forwarded from two before
    j    fail
    j    fail
3:  la   a0, 4f - 12
    jalr x0, 12(a0)         // with an offset
    j    fail
    j    fail
4:  la   a0, 5f + 1
    jalr x0, 0(a0)          // an odd target: the lowest bit is cleared
    j    fail
    j    fail
5:  la   a0, 6f
    jalr a0, 0(a0)          // the same register is the base and the link
link6:
    j    fail
    j    fail
6:  la   a1, link6
    sub  a1, a1, a0
    CHECK(3, a1, 0)
    li   a0, 4
    call double
    call double
    CHECK(4, a0, 16)
PROGRAM_END
.text
double:
    add  a0, a0, a0
    ret
