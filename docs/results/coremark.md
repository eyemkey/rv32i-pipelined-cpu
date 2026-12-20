# CoreMark

CoreMark runs three small programs (a linked list, a matrix, and a state machine that reads text) and
checks its own results with CRCs. The score per MHz says how much work the core does in one clock cycle,
so it doesn't depend on the clock speed. CoreMark/MHz × MHz is the real score.

## How to run it

`make coremark`, or `make coremark COREMARK_FLAGS="-O3 -funroll-loops"`. It takes a few seconds.

## How it is measured

- The core has no timer, so the simulation counts. `tb/bench/bench_rv32i_core.sv` counts the cycles
  between the first instruction of `start_time` and the first of `stop_time`, which is the part CoreMark
  wants measured.
- The simulation is cycle accurate: the same RTL goes to the board, and nothing in it has a delay that
  changes from run to run. 10 and 40 iterations give the same score.
- CoreMark's source is unmodified (`make coremark` checks its MD5 sums). Only the port files are ours.
- A run counts only if all four CRCs are the published ones.
- The official rules want a run of at least 10 seconds with CoreMark's own timer, so these numbers are
  good for comparing versions of this core, but they aren't an official CoreMark score.
- GCC 14.2.0, `-march=rv32i`. There is no M extension, so every multiplication is a call to a software
  routine (`__mulsi3`), made of a small loop.

## Results

10 iterations each. CPI is cycles per instruction.

| Core | Commit | Flags | Cycles | Instructions | CPI | Mispredicted branches | CoreMark/MHz |
|---|---|---|---|---|---|---|---|
| No prediction | 3a99f8a | `-O2` | 10,780,069 | 7,579,840 | 1.422 | 62.21% | **0.928** |
| No prediction | 3a99f8a | `-O3 -funroll-loops` | 10,294,286 | 7,301,050 | 1.410 | 60.59% | **0.971** |
| 64-entry Branch Predictor | 22e9970 | `-O2` | 9,193,477 | 7,579,840 | 1.213 | 23.09% | **1.088** |
| 64-entry Branch Predictor | 22e9970 | `-O3 -funroll-loops` | 8,873,456 | 7,301,050 | 1.215 | 23.83% | **1.127** |

"No prediction" fetches pc + 4 every time, so every taken branch is a wrong guess.
The Branch Predictor makes the core 17% faster per clock cycle.

## Where the cycles go

With `-O2`:

| | Cycles lost each | No prediction | | Branch Predictor | |
|---|---|---|---|---|---|
| | | Count | Cycles lost | Count | Cycles lost |
| Mispredicted branches | 2 | 1,261,340 | 2,522,680 | 468,044 | 936,088 |
| JALR (returns) | 2 | 224,334 | 448,668 | 224,334 | 448,668 |
| Load-use stalls | 1 | 203,642 | 203,642 | 203,642 | 203,642 |
| JAL (calls and jumps) | 1 | 25,239 | 25,239 | 25,239 | 25,239 |
| **Together** | | | 3,200,229 | | 1,613,637 |

Together with one cycle per instruction, that is 10,780,069 cycles without prediction and 9,193,477 with
it, exactly what was measured.

## Why the predictor still misses 23%

90% of the wrong guesses are in `__mulsi3`, the software multiplication. It has two branches:
- "is this bit of the multiplier 1?": 1,302,760 wrong out of 2,897,920 (40 iterations). The bits are data,
  so there is no pattern to learn
- the end of the loop: 379,840 wrong out of 2,897,920. Each call leaves the loop once, after a number of
  rounds that depends on the data

A bigger predictor can't fix that. The M extension would: a multiplication would be one instruction and
both branches would be gone.

## How many entries?

| Entries | Mispredicted (`-O2`) | CoreMark/MHz (`-O2`) | CoreMark/MHz (`-O3 -funroll-loops`) |
|---|---|---|---|
| 8 | 24.37% | 1.082 | 1.120 |
| 16 | 23.74% | 1.085 | 1.124 |
| 32 | 23.39% | 1.086 | 1.125 |
| **64** | 23.09% | **1.088** | **1.127** |
| 128 | 22.99% | 1.088 | 1.128 |
| 256 | 23.04% | 1.088 | 1.127 |

CoreMark is a small program with few branches, so even 8 entries do well. A larger program has more
branches that compete for the entries. 64 is the most that costs nothing extra, because one LUT holds 64
bits: 16 entries need as many data LUTs as 64, and 128 need twice as many and a mux behind them.

## The state machine

| | Mispredicted (`-O2`) | CoreMark/MHz (`-O2`) | CoreMark/MHz (`-O3 -funroll-loops`) |
|---|---|---|---|
| **Hysteresis (this design)** | 23.09% | 1.088 | 1.127 |
| Saturating counter | 22.74% | 1.089 | 1.127 |

A tie. They only differ after a wrong guess in a weak state.

## What it costs on the FPGA

Vivado 2026.2, the whole board design with full memories, 8 ns clock target, the same method as
`timing.md`. Fmax is for three place_design directives (ExtraTimingOpt, Explore, ExtraNetDelay_high).

| Core | Fmax of the three builds | Average | Average LUTs | Average FFs | CoreMark at that Fmax |
|---|---|---|---|---|---|
| No prediction | 116, 116, 114 MHz | 115 MHz | 1,473 | 741 | 107 |
| 64-entry Branch Predictor | 122, 115, 114 MHz | 117 MHz | 1,632 | 800 | **127** |

The predictor costs about 160 LUTs and 60 flip-flops, and the Fmax is the same within the luck of
placement. The limits are older paths: the load-use stall to IMEM's enable, the JAL target to the PC and
the branch decision to IMEM's reset. The board still runs at 100 MHz, where this is a score of 109
instead of 93.

The faster versions of the core that came after this, with their scores, are in `fmax.md`.
