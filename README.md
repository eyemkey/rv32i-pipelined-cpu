# Pipelined RV32I CPU

A 5-stage, in-order RV32I core in SystemVerilog, built around synchronous block RAM. It runs bare-metal C
programs on a Nexys A7-100T (Artix-7), with a UART for output and a loader that receives new programs over
USB.

- **150 MHz**, timing closed on an Artix-7 speed grade -1
- **1.09 CoreMark/MHz** with `-O2` (1.13 with `-O3 -funroll-loops`), so about 164 CoreMark at 150 MHz
- **1,560 LUTs, 736 flip-flops, 48 BRAMs**, including the UART and the loader
- 64-entry branch predictor, full forwarding, one-cycle load-use penalty
- 128 KiB of instruction memory and 64 KiB of data memory
- Every retired instruction checked against Spike, on 69 test programs and 1,000 random ones. All 39
  RV32I architecture tests pass

There are no CSRs, interrupts or traps: `ECALL`, `EBREAK` and `FENCE` are NOPs. Memory accesses must be
aligned.

## Microarchitecture

[![Datapath](docs/microarchitecture/rv32i_core.png)](docs/microarchitecture/rv32i_core.png)

Click the diagram for full size. The source is [`uarch.drawio`](docs/microarchitecture/uarch.drawio), and
every module has a [description](docs/microarchitecture/module_descriptions) with its ports, behavior and
the reasons behind it.

| Stage | What happens |
|---|---|
| **IF** | The PC addresses IMEM and the branch predictor. The next PC is the predicted target or PC + 4 |
| **ID** | Decode, register read, immediate generation, ALU operand selection. The hazard unit compares registers and computes the forwarding selects for EX |
| **EX** | Forwarding, ALU, branch resolution. A misprediction redirects the PC and flushes IF/ID and ID/EX. The address and store data go to DMEM |
| **MEM** | DMEM's data arrives, is aligned and extended. Loads and stores with address bit 31 = 0 go to the UART instead. The writeback mux is here |
| **WB** | The register file is written |

**Memories.** Block RAM reads are synchronous, so IMEM's output register is part of IF/ID and DMEM's is part
of EX/MEM. The register file and the predictor need combinational reads, so they are LUT RAM.

**Data hazards.** Results are forwarded from EX/MEM and MEM/WB to EX. The selects are computed in ID and
registered, which keeps the register comparison out of the EX path. A load followed directly by its use
stalls for one cycle: the dependent instruction waits in EX, and the stall signal comes from a flip-flop.

**Control hazards.** The predictor is a direct-mapped BTB with a 2-bit state per entry, covering conditional
branches and JAL. Branches resolve in EX. It raised CoreMark/MHz from 0.93 to 1.09.

| | Penalty |
|---|---|
| Correct prediction | 0 cycles |
| Misprediction | 2 cycles |
| JALR (not predicted) | 2 cycles |
| Load-use | 1 cycle |

### Timing

| Version | Fmax (average of 3 builds) | CoreMark/MHz | CoreMark at Fmax |
|---|---|---|---|
| Baseline with the branch predictor | 117 MHz | 1.088 | 127 |
| JAL through the BTB, flush clears a valid bit instead of resetting IMEM, operand selection moved to ID | 128 MHz | 1.090 | 139 |
| **Registered load-use stall (this design)** | **152 MHz** | **1.090** | **165** |
| Registered redirect, 3-cycle misprediction penalty (rejected) | 155 MHz | 1.013 | 157 |

The rejected version gains 2% in clock speed and loses 7% per cycle. The 150 MHz build uses an MMCM and
meets setup (+0.007 ns), hold (+0.027 ns) and pulse width on all 3,997 endpoints.

More in [`fmax.md`](docs/results/fmax.md) (every build, the critical paths, what didn't work) and
[`coremark.md`](docs/results/coremark.md) (method, cycle breakdown, predictor sizing).

## Verification

| Method | What it covers | Result |
|---|---|---|
| Unit testbenches | Every module, self-checking, written from its description | 21 of 21 pass |
| Assertions (SVA) | 18 pipeline properties, bound to the core and checked in every cycle of the full-core tests | No violations |
| Trace comparison with [Spike](https://github.com/riscv-software-src/riscv-isa-sim) | PC, register write, load address and store of every instruction, on directed hazard tests, riscv-tests and C programs | 69 of 69 match |
| Constrained-random programs | Weighted toward dependencies, load-use, short jumps and wrong-path side effects, compared with Spike | 1,000 of 1,000 match |
| [RISC-V architecture tests](https://github.com/riscv/riscv-arch-test) | The RV32I suite, compared with Spike | 39 of 39 match |
| On the board | CoreMark with 2,000 iterations | All CRCs correct |

Two riscv-tests are excluded because they need features the core leaves out: `fence_i` (self-modifying code)
and `ma_data` (misaligned accesses).

## Running it

**Simulation** needs Verilator, `riscv64-unknown-elf-gcc` and Python 3, plus Spike for the comparisons.

```bash
make lint                  # Verilator, -Wall
make -j8 test              # all testbenches
make spike                 # compare every program with Spike
make random COUNT=1000     # compare random programs with Spike
make coremark              # CoreMark/MHz and a cycle breakdown
```

**On a Nexys A7-100T**, with Vivado on the PATH and `pyserial` installed:

```bash
make bitstream-150                             # build the 150 MHz version, about 15 minutes
make program BIT=build/fpga_150/cpu_150.bit
make load PROGRAM=fpga_maze                    # SW0 up, load, SW0 down to run
```

The UART runs at 115200 baud. `fpga_maze` finds the shortest path through a maze and prints it:

```text
Shortest way: 52 steps, 131 cells explored
###############################
#S....#.......#.....#         #
# ###.#.#####.#.###.# ####### #
#   #...#   #...#...#   #     #
### ##### # #####.##### # #####
#   #     #     #.    # #     #
# ### ######### #.### # ##### #
#     #       # #...#   #...# #
# ##### ##### # ###.#####.#.# #
#           #     #.......#..E#
###############################
```

To run your own program, save it as `tests/fpga/<name>.c` and load `fpga_<name>`.

`tests/riscv-tests` and `tests/coremark` are third-party code under their own licenses.
