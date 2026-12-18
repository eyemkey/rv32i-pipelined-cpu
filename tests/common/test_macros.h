// Helpers for the self-checking assembly programs.
// gp holds the number of the current check, so a failure says which one it was.
// t6 is used by CHECK, so programs leave it alone.

#define PROGRAM_START \
    .section .text.init; \
    .globl _start; \
    _start:

// Fail unless reg holds value
#define CHECK(number, reg, value) \
    li gp, number; \
    li t6, value; \
    bne reg, t6, fail

// Every program ends with this. tohost: 1 = pass, (number << 1) | 1 = fail
#define PROGRAM_END \
    li t0, 1; \
    j write_tohost; \
    fail: \
    slli t0, gp, 1; \
    ori t0, t0, 1; \
    write_tohost: \
    la t1, tohost; \
    sw t0, 0(t1); \
    1: j 1b; \
    .section .tohost, "aw"; \
    .globl tohost; \
    tohost: .word 0, 0; \
    .globl fromhost; \
    fromhost: .word 0, 0  // unused, but Spike ignores tohost without it
