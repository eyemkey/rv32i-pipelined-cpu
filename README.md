# Pipelined RV32I CPU

A 32-bit RISC-V processor designed from scratch in SystemVerilog. It runs C programs on a real FPGA
board, a Nexys A7 with an Artix-7 chip, at **150 MHz**.

It implements RV32I, the base instruction set of 32-bit RISC-V: arithmetic, loads and stores, branches
and jumps. That is enough to run ordinary C code compiled with GCC. This is what it
prints over USB when it runs [`maze.c`](tests/fpga/maze.c), which looks for the shortest way out of a
maze:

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

## How it works

![The five pipeline stages](docs/microarchitecture/overview.svg)

The CPU works like an assembly line. Every instruction passes through five stages, and up to five
instructions are being worked on at once, so in the best case one finishes every clock cycle. Most of the
design is about staying close to that best case:

- **Forwarding.** An instruction often needs a result that isn't in the registers yet. It gets the result
  straight from a later stage instead of waiting. Only one case still costs a cycle: using a value right
  after loading it from memory.
- **Branch prediction.** The CPU learns where the last 64 branches and jumps went and guesses the next
  instruction before it knows the answer. A right guess is free, a wrong one costs two cycles.
  Function returns aren't predicted yet and always cost two. The predictor made the CPU 17% faster at the
  same clock speed.
- **A program loader.** Programs are sent over the USB cable and checked for errors, which takes seconds.
  Without it, every new program would mean rebuilding the FPGA design, which takes minutes.

The [full datapath](docs/microarchitecture/rv32i_core.png) shows every signal, and each module has a
[short description](docs/microarchitecture/module_descriptions) of what it does and why.

## Making it fast

A CPU's speed is the clock speed times the work it does per cycle. The clock can only be as fast as the
slowest path between two flip-flops, so raising it means finding that path, shortening it, and then
finding the next one. The work per cycle is measured with CoreMark, a standard benchmark for small
processors.

| Step | Clock limit | CoreMark per MHz | CoreMark |
|---|---|---|---|
| Start, with the branch predictor | 117 MHz | 1.09 | 127 |
| Shortened the paths for jumps and wrong guesses | 128 MHz | 1.09 | 139 |
| **Moved the load stall behind a flip-flop (final design)** | **152 MHz** | **1.09** | **165** |
| Tried deciding branches one stage later | 155 MHz | 1.01 | 157 |

The last step is why both numbers matter: the clock got slightly faster, but wrong guesses cost one more
cycle and the CPU got slower overall. That version was rejected.

The clock limits are averages of three builds each. The final design was then built for a real 150 MHz
clock and **meets timing**: Vivado, the FPGA tool, confirms that every path is fast enough, even on the
slowest chip in the worst conditions. It uses 1,560 LUTs and 736 flip-flops, about 2% of the FPGA's logic.

The next big improvement would be a multiply instruction. Multiplications run in software now, and their
unpredictable branches cause 90% of the wrong branch guesses in CoreMark.

All the measurements, including what didn't work, are in [fmax.md](docs/results/fmax.md) and
[coremark.md](docs/results/coremark.md).

## How it was tested

A CPU can look fine and still be wrong in one rare combination of instructions, so it was checked in
several independent ways:

- **Every module has its own testbench** that checks the results by itself. There are 21, including one
  for the whole CPU with assertions that watch the pipeline in every cycle.
- **Comparison with Spike**, the RISC-V reference simulator. Both run the same program, and every single
  instruction must do the same thing: 69 test programs and 1,000 randomly generated ones, no differences.
- **The official RISC-V architecture tests** for RV32I: all 39 pass.
- **On the board**, CoreMark checks its own results with checksums, and they are correct.

## Try it

To simulate it, you need Verilator, `riscv64-unknown-elf-gcc` and Python 3:

```bash
make test        # run all the tests
make coremark    # run the benchmark
```

To run it on a Nexys A7-100T, you also need Vivado and `pyserial`:

```bash
make bitstream-150                             # build the FPGA design, about 15 minutes
make program BIT=build/fpga_150/cpu_150.bit    # put it on the board
```

Then flip switch SW0 up, send a program, and flip it down to start:

```bash
make load PROGRAM=fpga_maze
```

The output arrives on the board's USB serial port at 115200 baud. Your own program works the same way: save
it as `tests/fpga/name.c` and load `fpga_name`. The [Makefile](Makefile) lists all the other commands.

## Where things are

- [`rtl/`](rtl): the CPU, with one folder per pipeline stage
- [`tb/`](tb): the testbenches
- [`tests/`](tests): the programs that run on the CPU
- [`docs/`](docs): the design and the results
- [`fpga/`](fpga) and [`scripts/`](scripts): the FPGA build, the program loader and the test tools

`tests/riscv-tests` and `tests/coremark` were written by others. Their licenses are in those folders.
