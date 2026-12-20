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

"No prediction" fetches pc + 4 every time, so every taken branch is a wrong guess.

## Where the cycles go

With `-O2`, and no prediction:

| | Count | Cycles lost each | Cycles lost |
|---|---|---|---|
| Taken branches | 1,261,340 | 2 | 2,522,680 |
| JALR (returns) | 224,334 | 2 | 448,668 |
| Load-use stalls | 203,642 | 1 | 203,642 |
| JAL (calls and jumps) | 25,239 | 1 | 25,239 |

Together with one cycle per instruction, that is 7,579,840 + 3,200,229 = 10,780,069 cycles, exactly what
was measured. Taken branches are 79% of the loss, so branch prediction is the first thing to add.
