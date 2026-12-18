// Our version of the header for the official architecture tests (riscv-arch-test). The tests
// themselves are unchanged. The original header needs CSRs and 64-bit tools, which this core doesn't
// have. The tests only use the macros below.
//
// Each test stores every result in memory, in the "signature". The right values aren't in the test:
// they come from a reference model. Here that is Spike, through scripts/compare_spike.py, so these
// tests mean something only with that comparison (make arch-test).

#ifndef RISCV_ARCH_TEST_H
#define RISCV_ARCH_TEST_H

#define SREG sw
#define LREG lw
#define REGWIDTH 4
#define SIG_STRIDE 4

#define LI(reg, value) li reg, value
#define LA(reg, label) la reg, label

// x2 points at the signature and x3 at the test's data
.macro RVTEST_BEGIN
    .section .text.init
    .globl _start
_start:
    .irp r, 1, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25, \
            26, 27, 28, 29, 30, 31
    li x\r, 0
    .endr
    la x2, signature
    la x3, rvtest_data_begin
.endm

#define RVTEST_TESTDATA_LOAD_INT(pointer, reg) \
    lw reg, 0(pointer); \
    addi pointer, pointer, 4

#define RVTEST_SIGUPD(pointer, link, temp, reg, instruction, text) \
    sw reg, 0(pointer); \
    addi pointer, pointer, 4

// Only says that the test reached its end. The comparison with Spike checks the results.
.macro RVTEST_CODE_END
    li t1, 1
    la t0, tohost
    sw t1, 0(t0)
1:  j 1b
.endm

.macro RVTEST_DATA_BEGIN
    .section .tohost, "aw"
    .globl tohost
tohost:
    .word 0, 0
    .globl fromhost
fromhost:
    .word 0, 0
    .data
    .p2align 8
scratch:
    .fill 66, 4, 0xdeadbeef
    .p2align 4
rvtest_data_begin:
.endm

.macro RVTEST_DATA_END
.endm

.macro RVTEST_SIG_SETUP
    .p2align 4
signature:
    .fill SIGUPD_COUNT, 4, 0xdeadbeef
.endm

#endif
