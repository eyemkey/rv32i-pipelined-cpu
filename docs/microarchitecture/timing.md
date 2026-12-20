# Timing

This is about the core before the Branch Predictor. What came after it is in `docs/results/fmax.md`.

How the core went from about 106 MHz to 120 MHz without adding a cycle to any instruction.

## The problem

The longest path started at the MEM/WB register. It went through the WB mux, the Forwarding Unit, the
`alu_src` mux, the ALU's comparator and the mux that picks the ALU operation, then Store Align, and ended
at DMEM's write enable. 76% of the delay was wiring.

No instruction uses that whole path, because a store only adds and never compares. Vivado counts it
anyway: it checks every route between two flip-flops and doesn't know which instructions exist.

## The changes

1. **The WB mux moved from WB to MEM.** `wb_data` comes straight from a flip-flop, so forwarding from WB
   starts one mux earlier. It also needs fewer flip-flops, because one 32-bit value is stored and not three.
2. **The ALU's adder result is an output of its own**, `sum`. Loads, stores and JALR use it as their
   address, so they don't wait for the mux that picks the operation. It costs no logic.
3. **Branches have their own comparator**, the Branch Unit. It compares rs1 and rs2 directly, without the
   `alu_src` muxes in front.

## Results

Vivado 2026.2, xc7a100t speed grade 1, the whole board design after routing. IMEM and DMEM were full of
random data, because Vivado shrinks a memory that holds a small program. The clock target was 8 ns and
Fmax is 1000 / (target - worst slack). Each version was built with three place_design directives
(ExtraTimingOpt, Explore, ExtraNetDelay_high), because placement is partly luck.

| Version | Fmax of the three builds | Average | Average LUTs |
|---|---|---|---|
| Original | 106, 107, 104 MHz | 106 MHz | 1,256 |
| Changes 1 and 2 | 111, 111, 107 MHz | 110 MHz | 1,146 |
| **Changes 1, 2 and 3 (this design)** | 122, 119, 118 MHz | **120 MHz** | 1,259 |
| A separate address adder instead of change 2 | 114, 116, 111 MHz | 114 MHz | 1,263 |

## What limits it now

The branch decision. It ends at IMEM's enable pin, because a taken branch turns the instruction that is
being fetched into a NOP.

The board still runs at 100 MHz. Going faster needs a clock generator on the chip, and the UART's
`CLKS_PER_BIT` must change with the clock.
