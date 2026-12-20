// A JAL that runs twice is in the Branch Predictor the second time, so the instruction at its target
// comes right behind it. Those instructions read the link register, which must be forwarded from MEM
#include "test_macros.h"
PROGRAM_START
    la   s0, data
    li   s1, 4              // four rounds
    li   a5, 0
loop:
    jal  ra, first          // rs1 of the instruction at the target
back1:
    la   a0, back1
    bne  a1, a0, fail
    jal  t0, second         // store data
back2:
    lw   a1, 0(s0)
    la   a0, back2
    bne  a1, a0, fail
    jal  t1, third          // rs2, and both operands after it
back3:
    la   a0, back3
    bne  a1, a0, fail
    jal  t2, fourth         // the base register of a jump
back4:
    addi a5, a5, 1
    jal  x0, fifth          // a guessed JAL that writes x0
    j    fail
fifth:
    mv   a4, x0             // must read 0, not a link
    bnez a4, fail
    addi s1, s1, -1
    jal  x0, sixth          // a JAL that lands on a JAL
    j    fail
sixth:
    jal  x0, seventh
    j    fail
seventh:
    bnez s1, loop
    CHECK(1, a5, 4)
    j    done
first:
    mv   a1, ra
    ret
second:
    sw   t0, 0(s0)
    jr   t0
third:
    add  a1, x0, t1
    jr   t1
fourth:
    jr   t2
done:
PROGRAM_END
.data
data: .word 0
