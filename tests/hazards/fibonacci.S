// Recursive Fibonacci: calls, returns, the stack, and loads next to branches, all mixed
#include "test_macros.h"
PROGRAM_START
    la   sp, _stack_top
    li   s0, 0              // fib saves s0, and registers have no reset value
    li   a0, 10
    call fib
    CHECK(1, a0, 55)
    la   a1, _stack_top
    CHECK(2, a1, 0x80030000)
    sub  a1, a1, sp         // the stack pointer came back
    CHECK(3, a1, 0)
PROGRAM_END
.text
fib:
    li   t0, 2
    blt  a0, t0, 1f
    addi sp, sp, -12
    sw   ra, 8(sp)
    sw   s0, 4(sp)
    mv   s0, a0
    addi a0, s0, -1
    call fib
    sw   a0, 0(sp)
    addi a0, s0, -2
    call fib
    lw   t0, 0(sp)
    add  a0, a0, t0
    lw   s0, 4(sp)
    lw   ra, 8(sp)
    addi sp, sp, 12
1:  ret
