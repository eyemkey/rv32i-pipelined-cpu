# Official RISC-V tests

Copied without changes from https://github.com/riscv-software-src/riscv-tests, commit
`43127247b7c94e73101e0b00f39b4ed5ef384311`. See `LICENSE`.

`isa/rv32ui` holds the RV32I tests. Most of them only include the file with the same name in
`isa/rv64ui`.

The startup code, `riscv_test.h`, is the only part that is ours. It lives in `tests/common`.
41 of the 43 tests run. `fence_i` and `ma_data` don't, because they need instruction memory that can
be written and misaligned loads and stores.
