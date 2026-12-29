# Pipelined RV32I CPU

A 5-stage RISC-V CPU in SystemVerilog, running C programs on a Nexys A7-100T (Artix-7) FPGA board.

| | |
|---|---|
| Instruction set | RV32I, bare metal (no interrupts, no CSRs) |
| Pipeline | 5 stages, with forwarding and a 64-entry branch predictor |
| Clock | Timing closed at **150 MHz** (Artix-7, speed grade -1) |
| CoreMark/MHz | **1.09** with `-O2`, 1.13 with `-O3 -funroll-loops` |
| Size | 1,560 LUTs, 736 flip-flops and 48 block RAMs, with the UART and the program loader |
| Memory | 128 KiB for instructions and 64 KiB for data, in block RAM |

![The datapath](docs/microarchitecture/rv32i_core.png)

## How it works

- **IF** fetches an instruction. The branch predictor looks up the PC and guesses the next one.
- **ID** decodes it, reads the registers and looks for hazards.
- **EX** does the arithmetic and checks the branch predictor's guess.
- **MEM** reads or writes data memory, or the UART.
- **WB** writes the result to the register file.

What the interesting parts cost and why they look the way they do:

- **Synchronous block RAM.** Both memories give their data one cycle after the address, so the memories'
  own output registers are part of the pipeline registers.
- **Forwarding** from MEM and WB, chosen in ID and stored in flip-flops, so EX doesn't wait for the
  comparison. Only a load whose result is used by the next instruction costs a cycle.
- **Branch predictor.** 64 entries with the target and a 2-bit state, in LUT RAM. A right guess costs
  nothing, a wrong one costs 2 cycles. It makes CoreMark 17% faster per clock cycle.
- **Program loader.** A new program goes over the USB cable into the running FPGA in seconds, protected
  by a CRC-32. Without it, every new program would need a new bitstream.

The full design is in [`docs/microarchitecture`](docs/microarchitecture): the diagram (`uarch.drawio`,
open it with [draw.io](https://app.diagrams.net)) and one description per module.

## From 117 to 152 MHz

| Version | Average Fmax | CoreMark/MHz |
|---|---|---|
| With the branch predictor | 117 MHz | 1.088 |
| Shorter paths: jumps use the predictor, a flush no longer resets instruction memory | 128 MHz | 1.090 |
| The load-use stall comes from a flip-flop | **152 MHz** | **1.090** |
| Tried and rejected: branches decided one stage later | 155 MHz | 1.013 |

The rejected version has a slightly faster clock but loses more cycles than it gains. All measurements,
including what didn't work, are in [`docs/results/fmax.md`](docs/results/fmax.md) and
[`docs/results/coremark.md`](docs/results/coremark.md).

## How it was tested

| Check | Result |
|---|---|
| Self-checking testbenches, with assertions inside the core | 21 of 21 |
| Hazard tests, riscv-tests and C programs, each instruction compared with [Spike](https://github.com/riscv-software-src/riscv-isa-sim) | 69 of 69 |
| [RISC-V architecture tests](https://github.com/riscv/riscv-arch-test) for RV32I | 39 of 39 |
| Random programs, compared with Spike | 1,000 of 1,000 |

Two riscv-tests are left out, because this CPU doesn't have what they test: instructions that change the
program itself (`fence_i`) and misaligned loads and stores (`ma_data`).

## Try it

Simulation needs Verilator, `riscv64-unknown-elf-gcc` and Python 3. `make spike` and `make random` also
need Spike. The board needs Vivado on the PATH and `pyserial`.

```bash
make lint                # lint every module
make -j8 test            # run every testbench
make wave-alu            # run one testbench and open its waveform in GTKWave
make spike               # compare every program with Spike
make random COUNT=100    # the same with random programs
make coremark            # measure CoreMark/MHz
```

On the board:

```bash
make bitstream-150                               # build the 150 MHz version
make program BIT=build/fpga_150/cpu_150.bit      # put it on the board
make load PROGRAM=fpga_sudoku                    # send a program (flip SW0 up first)
```

`make bitstream` builds a 100 MHz version, which leaves Vivado much more room.

To see what a program prints, open the board's serial port at 115200 baud, for example with
`python3 -m serial.tools.miniterm /dev/ttyUSB1 115200`. Then flip SW0 down, and the program starts. The
programs in [`tests/fpga`](tests/fpga) are `hello`, `primes`, `sudoku` and `maze`, plus two that check
the hardware. To add one, put a `.c` file there and load it with `PROGRAM=fpga_<name>`.

## Folders

| | |
|---|---|
| `rtl/` | the CPU, one folder per pipeline stage, and `rtl/fpga` for the board |
| `tb/` | the testbenches |
| `tests/` | the programs that run on the CPU |
| `fpga/` | pins and Vivado scripts |
| `scripts/` | the program loader, the Spike comparison and the random program generator |
| `docs/` | the diagram, the descriptions and the results |

`tests/riscv-tests` and `tests/coremark` are other people's work, with their licenses in the folders.
