// Our version of the startup code for the official riscv-tests. The tests themselves are unchanged.
// The original sets up traps through CSRs and reports the result with ECALL, which this core doesn't
// have. This one clears the registers, runs the test, and stores the result to tohost:
// 1 = pass, (number of the failed check << 1) | 1 = fail.

#ifndef RISCV_TEST_H
#define RISCV_TEST_H

#define RVTEST_RV32U
#define RVTEST_RV64U

#define TESTNUM gp

#define RVTEST_CODE_BEGIN \
    .section .text.init; \
    .globl _start; \
_start: \
    .irp r, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, \
            24, 25, 26, 27, 28, 29, 30, 31; \
    li x\r, 0; \
    .endr

#define RVTEST_CODE_END

#define RVTEST_PASS \
    li TESTNUM, 1; \
    j write_tohost

#define RVTEST_FAIL \
    slli TESTNUM, TESTNUM, 1; \
    ori TESTNUM, TESTNUM, 1; \
    j write_tohost

#define RVTEST_DATA_BEGIN \
    .pushsection .text.init; \
write_tohost: \
    la t5, tohost; \
    sw TESTNUM, 0(t5); \
1:  j 1b; \
    .popsection; \
    .pushsection .tohost, "aw"; \
    .globl tohost; \
tohost: \
    .word 0, 0; \
    .globl fromhost; \
fromhost: \
    .word 0, 0; \
    .popsection; \
    .align 4

#define RVTEST_DATA_END

#endif
