# Going faster: three versions

How far the clock can go without making the core much bigger. There are three versions, and
each one contains the version before it. Version 2 is the one in this repository.

What counts is CoreMark/MHz × MHz, the work done per second. A higher clock is worth nothing if the
core loses as many cycles as it gains.

| Version | Commit | Fmax of the three builds | Average | LUTs | FFs | CoreMark/MHz | CoreMark at that Fmax |
|---|---|---|---|---|---|---|---|
| Branch Predictor (start) | 22e9970 | 122, 115, 114 MHz | 117 MHz | 1,632 | 800 | 1.088 | 127 |
| 1. Shorter paths | 231310e | 123, 126, 134 MHz | 128 MHz | 1,418 | 695 | 1.090 | 139 |
| **2. Stall from a flip-flop** | e40d67f | 153, 149, 153 MHz | **152 MHz** | 1,514 | 734 | **1.090** | **165** |
| 3. Late redirect | not kept | 159, 155, 152 MHz | 155 MHz | 1,528 | 760 | 1.013 | 157 |

**Version 2 is the best one.** Version 3 has a slightly higher clock, but the difference is hardly
more than luck, and the cycle it adds to every wrong guess costs 7%. It can only win on programs
with very few wrong guesses.

With `-O3 -funroll-loops` the scores are 1.127 (start), 1.129 (version 2) and 1.048 (version 3)
CoreMark/MHz.

## How it is measured

Vivado 2026.2, xc7a100t speed grade 1, the whole board design with the loader, after routing. IMEM
and DMEM are full of random data, because Vivado shrinks a memory that holds a small program.

Vivado only works as hard as it has to, so the clock target is a little too fast for each version: 8
ns for the start, 7 ns for version 1, 6.5 ns for version 2 and 6 ns for version 3. With 6 ns,
version 2 gets worse (148 MHz on average), because Vivado has too many paths to fix at once. Fmax is
1000 / (target - worst slack). Placement is partly luck, so each version is built with three
place_design directives (ExtraTimingOpt, Explore, ExtraNetDelay_high). The three builds of version 1
are 11 MHz apart, so small differences mean nothing.

Vivado's numbers are for the slowest chip in the worst conditions. These builds compare the versions,
none of them met its target. The build that runs at 150 MHz is in the next section.

## Closing timing at 150 MHz

An Fmax is a calculation. Closing timing means one real build meets every requirement of its real clock.
`make bitstream-150` builds that one: `board_top`, where the FPGA's clock generator turns the board's
100 MHz into 150 MHz.

| Check | Worst slack | Failing endpoints |
|---|---|---|
| Setup | +0.007 ns | 0 of 3,997 |
| Hold | +0.027 ns | 0 of 3,997 |
| Pulse width | +2.083 ns | 0 |

1,560 LUTs, 736 flip-flops, 48 BRAMs. The result is the same with another program in the memories.

150 MHz is close to the limit, so the placement decides. Vivado stops improving a path once it meets the
target, so these builds ask for a faster clock until the design is placed and get the real one back
before routing. 16 builds with different settings, setup slack in ns:

| Placement | No push | 0.1 ns | 0.2 ns | 0.3 ns | 0.4 ns |
|---|---|---|---|---|---|
| Explore | -0.197 | | | -0.040 | **+0.007** |
| ExtraTimingOpt | -0.076 | -0.174 | -0.191 | -0.073 | -0.097 |
| ExtraNetDelay_high | -0.228 | | **+0.002** | | |
| ExtraNetDelay_low | | | **+0.003** | | |
| ExtraPostPlacementOpt | -0.292 | | -0.152 | | |
| AltSpreadLogic_high | | | -0.239 | | |

The other two continued from the -0.040 build with a new routing and got worse (-0.402 and -0.334).
At 140 MHz both builds closed, without a push.

On the board, CoreMark ran 2,000 iterations with the right CRCs at 150, 175 and 200 MHz, in 12.2, 10.5
and 9.2 seconds. Those bitstreams were earlier builds that missed timing (at 150 MHz by 0.076 ns). They
worked because Vivado calculates with the slowest chip in the worst conditions, but only a build that
closes is guaranteed to work on every chip.

## What was slow

Two things make a path long here:
- A BRAM needs 2.45 ns from the clock to its output. Everything in ID that depends on the instruction
  starts that late
- IMEM is 32 BRAMs spread over the chip. A signal that goes to all of their enable or reset pins needs
  2 to 5 ns for the wires alone

## Version 1: shorter paths

No instruction gets slower. Every change takes something out of a long path.

| Change | Why |
|---|---|
| A flush doesn't reset IMEM any more | The flush came last in EX and then went to 32 BRAMs. Now only `id_valid` is cleared, one flip-flop, and the old instruction is ignored |
| JAL goes through the Branch Predictor | It had an adder in ID, behind IMEM's 2.45 ns. Now it is a branch that is always taken, and the Branch Predictor knows its target in IF. The first time costs 2 cycles instead of 1, after that 0 instead of 1 |
| The ALU's operands are picked in ID | In EX, only forwarding is left in front of the ALU |
| The ALU and the Branch Unit each use one comparator for all six comparisons | Less logic |
| The PC has 17 bits | IMEM is 128 KiB, so the other 15 bits never change |

It is smaller than the start: the JAL adder, the operand muxes in EX and the upper PC bits are gone.
What limits it: the load-use stall. IMEM's output, the register comparison, then IMEM's enable pins.

## Version 2: the stall starts from a flip-flop

The load-use stall is still found in ID, but it goes into a flip-flop. The instruction moves on into
EX and waits there for the load. A stall still costs one cycle.

- `stall` has almost the whole cycle to reach the enable pins
- The instruction that waits must do nothing: no store, no redirect, no lesson for the Branch Predictor
- If its other operand comes from WB in that cycle, the operand is saved, because it is gone one cycle later
- The Branch Predictor's update goes through flip-flops too. It is written one cycle later, and on
  CoreMark nothing changes
- DMEM's write enable looks at bit 31 of the base register instead of the address, so it doesn't wait for
  the adder

What limits it: many paths at once, all within a few tenths of a nanosecond. The branch decision to
the PC, the ALU result back into the ALU, IMEM to the operand registers, and the address to DMEM.

## Version 3: late redirect

The branch decision goes into a flip-flop, and the PC is redirected from MEM. A wrong guess and
every JALR cost 3 cycles instead of 2.

- On CoreMark that is 694,728 more cycles, 7.6%: 9,867,666 instead of 9,172,938
- The instruction right behind a wrong guess now gets into EX, so it has to be stopped there: no store and
  no second redirect

What limits it: one addition with forwarding in front, IMEM's clock-to-output and the wires to the
BRAMs. Each of these needs about 6 ns. Going further means a longer pipeline, for example a second
cycle for IMEM.

## What didn't work

**No load-use stall.** If loads are forwarded from the end of MEM straight into EX, no instruction
ever waits for a load. CoreMark/MHz goes up by 2%, but then one cycle has to fit DMEM's 2.45 ns,
Load Align, the forwarding mux, the ALU or the branch decision, and the redirect.

| | Fmax | LUTs | CoreMark/MHz | CoreMark at that Fmax |
|---|---|---|---|---|
| Branch Predictor without the stall | 89 MHz | 1,843 | 1.112 | 99 |
| Version 1 without the stall | 96 MHz | 1,535 | 1.115 | 107 |

Loads that are used right away are only 3% of all instructions here, so saving their cycle can't pay
for a clock that is a quarter slower. This is why the classic 5-stage pipeline has the stall.

**One change alone.** The long paths are almost equally long, so fixing one only shows the next one.
These are quick prototypes with one build each (7 ns target, ExtraTimingOpt), so take them as a
rough order:

| Change on top of the Branch Predictor | Fmax |
|---|---|
| None | 111 MHz |
| A flush doesn't reset IMEM | 118 MHz |
| The predictor's update through flip-flops | 117 MHz |
| Operands picked in ID | 114 MHz |
| One comparator for all comparisons | 117 MHz |
| Late redirect | 123 MHz |
| All of version 1's changes | 137 MHz (the final RTL: 123, 126 and 134) |

## Tests

Each version passes `make lint`, all 20 testbenches, every program against Spike, all 39
architecture tests and at least 3,000 random programs. The testbench knows how many cycles every
instruction may take, so a stall or a flush that is one cycle too long fails as well.

## Every build

| Version | Directive | Target | Worst slack | Fmax | LUTs | FFs |
|---|---|---|---|---|---|---|
| Branch Predictor | ExtraTimingOpt | 8 ns | -0.203 ns | 121.9 MHz | 1,656 | 805 |
| Branch Predictor | Explore | 8 ns | -0.687 ns | 115.1 MHz | 1,624 | 797 |
| Branch Predictor | ExtraNetDelay_high | 8 ns | -0.772 ns | 114.0 MHz | 1,616 | 799 |
| Version 1 | ExtraTimingOpt | 7 ns | -1.146 ns | 122.8 MHz | 1,415 | 695 |
| Version 1 | Explore | 7 ns | -0.963 ns | 125.6 MHz | 1,413 | 695 |
| Version 1 | ExtraNetDelay_high | 7 ns | -0.447 ns | 134.3 MHz | 1,426 | 695 |
| Version 2 | ExtraTimingOpt | 6.5 ns | -0.036 ns | 153.0 MHz | 1,503 | 735 |
| Version 2 | Explore | 6.5 ns | -0.226 ns | 148.7 MHz | 1,537 | 733 |
| Version 2 | ExtraNetDelay_high | 6.5 ns | -0.028 ns | 153.2 MHz | 1,501 | 733 |
| Version 2 | ExtraTimingOpt | 6 ns | -0.626 ns | 150.9 MHz | 1,561 | 738 |
| Version 2 | Explore | 6 ns | -0.854 ns | 145.9 MHz | 1,544 | 736 |
| Version 2 | ExtraNetDelay_high | 6 ns | -0.751 ns | 148.1 MHz | 1,511 | 736 |
| Version 3 | ExtraTimingOpt | 6 ns | -0.285 ns | 159.1 MHz | 1,517 | 762 |
| Version 3 | Explore | 6 ns | -0.457 ns | 154.9 MHz | 1,539 | 754 |
| Version 3 | ExtraNetDelay_high | 6 ns | -0.587 ns | 151.8 MHz | 1,528 | 764 |
