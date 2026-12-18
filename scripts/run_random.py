"""Run many random programs on the core and compare every instruction with Spike.

Usage: run_random.py [--count 1000] [--first 1] [--jobs 8] [--sim build/rv32i_core/sim]

Seeds go from first to first + count - 1. A program that fails stays in build/random/<seed>. It also
adds up the testbench's coverage over all programs, and fails if a pipeline case never happened.
"""

import argparse
import shutil
import subprocess
import sys
from collections import Counter
from concurrent.futures import ProcessPoolExecutor
from pathlib import Path

from compare_spike import compare
from elf2mem import convert
from random_program import Generator

ROOT = Path(__file__).resolve().parent.parent
BATCH = 25  # programs for each run of the simulator
COMPILE = ["riscv64-unknown-elf-gcc", "-march=rv32i", "-mabi=ilp32", "-mno-relax", "-nostdlib",
           "-nostartfiles", "-static", "-Wl,-n", "-T", str(ROOT / "tests/common/link.ld")]
# The random programs can't produce these
NOT_EXPECTED = {"reset while running"}


def run_batch(job):
    """Return (instructions compared, coverage, {seed: what went wrong})."""
    seeds, out, sim = job
    batch = out / f"batch_{seeds[0]}"
    batch.mkdir(parents=True, exist_ok=True)
    for seed in seeds:
        folder = batch / str(seed)
        folder.mkdir(exist_ok=True)
        (folder / "program.S").write_text(Generator(seed).program())
        subprocess.run([*COMPILE, str(folder / "program.S"), "-o", str(folder / "program.elf")],
                       check=True)
        convert(folder / "program.elf", folder)
    (batch / "list.txt").write_text("".join(f"{seed}\n" for seed in seeds))
    run = subprocess.run([str(sim), "+log", f"+programs={batch}"], cwd=batch, text=True,
                         stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=600)
    coverage, failures, total = Counter(), {}, 0
    for line in run.stdout.splitlines():
        if line.startswith("COVER "):
            _, count, name = line.split(" ", 2)
            coverage[name] += int(count)
    if run.returncode != 0:  # the testbench or an assertion found it first
        problem = [line for line in run.stdout.splitlines() if "FAIL" in line or "Fatal" in line]
        failures[f"batch {seeds[0]}"] = "\n  ".join(problem[:3]) or "the simulator failed"
    for seed in seeds:
        try:
            count, difference = compare(batch / str(seed))
        except (OSError, ValueError) as error:
            count, difference = 0, str(error)
        total += count
        if difference:
            failures[seed] = difference
    if failures:
        (batch / "simulator.txt").write_text(run.stdout)
    else:
        shutil.rmtree(batch)
    return total, coverage, failures


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--count", type=int, default=1000)
    parser.add_argument("--first", type=int, default=1)
    parser.add_argument("--jobs", type=int, default=8)
    parser.add_argument("--sim", type=Path, default=ROOT / "build/rv32i_core/sim")
    parser.add_argument("--out", type=Path, default=ROOT / "build/random")
    args = parser.parse_args()

    seeds = list(range(args.first, args.first + args.count))
    jobs = [(seeds[i : i + BATCH], args.out.resolve(), args.sim.resolve())
            for i in range(0, len(seeds), BATCH)]
    instructions, coverage, failures = 0, Counter(), {}
    with ProcessPoolExecutor(args.jobs) as pool:
        for total, cover, failed in pool.map(run_batch, jobs):
            instructions += total
            coverage.update(cover)
            failures.update(failed)
    for seed, problem in list(failures.items())[:5]:
        print(f"FAILED seed {seed}: {problem}")
    missing = [name for name, count in coverage.items() if count == 0 and name not in NOT_EXPECTED]
    if missing:
        print("never happened:", ", ".join(sorted(missing)))
    print(f"random programs: {len(seeds)} seeds from {args.first}, {instructions} instructions, "
          f"{len(failures)} failures")
    for name, count in sorted(coverage.items(), key=lambda item: item[1])[:4]:
        print(f"  rarest cases: {count:8d} {name}")
    sys.exit(1 if failures or missing or not instructions else 0)


if __name__ == "__main__":
    main()
