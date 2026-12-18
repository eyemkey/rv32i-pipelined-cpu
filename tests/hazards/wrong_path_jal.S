// A taken branch or JALR with a JAL right behind it: the JAL is on the wrong path and must lose
#include "test_macros.h"
PROGRAM_START
    li   a2, 0
    beq  x0, x0, 1f
    jal  a2, fail           // in ID while the branch is in EX
1:  CHECK(1, a2, 0)
    beq  x0, x0, 2f
    nop
    jal  a2, fail           // in IF while the branch is in EX
2:  CHECK(2, a2, 0)
    la   a0, 3f
    jalr x0, 0(a0)
    jal  a2, fail
3:  CHECK(3, a2, 0)
    li   a0, 1
    beq  x0, a0, fail       // not taken, so this JAL does run
    jal  a2, 4f
    j    fail
4:  sltu a2, x0, a2
    CHECK(4, a2, 1)
PROGRAM_END
