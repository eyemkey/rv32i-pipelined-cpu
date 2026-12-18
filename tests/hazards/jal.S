// JAL jumps from ID: one instruction is flushed, and the link register gets pc + 4
#include "test_macros.h"
PROGRAM_START
    li   a2, 0
    jal  ra, 1f
link1:
    addi a2, a2, 1          // wrong path
1:  mv   a1, ra             // reads the link register right at the target
    la   a0, link1
    sub  a1, a1, a0
    CHECK(1, a1, 0)
    CHECK(2, a2, 0)
    jal  x0, 2f
    j    fail
2:  jal  x0, 3f             // a JAL that lands on a JAL
    j    fail
3:  jal  x0, 4f
    la   s0, data           // wrong path
4:  li   a0, 3
    jal  x0, 6f
    j    fail
5:  jal  x0, 7f             // backward, then forward again
    j    fail
6:  addi a0, a0, 1
    jal  x0, 5b
    j    fail
7:  CHECK(3, a0, 4)
    la   s0, data
    jal  x0, 8f
    sw   x0, 0(s0)          // wrong-path store
8:  lw   a0, 0(s0)
    CHECK(4, a0, 0x77)
PROGRAM_END
.data
data: .word 0x77
