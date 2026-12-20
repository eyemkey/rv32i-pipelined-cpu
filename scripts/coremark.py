"""Run CoreMark on the simulated core and print the score.

Usage: coremark.py build/programs/coremark build/bench/sim iterations

A run counts only if CoreMark's own CRCs are the published ones for this run type.
"""

import re
import subprocess
import sys
from pathlib import Path

# From core_main.c, for the "2K performance run": seeds 0, 0, 0x66 and 2000 bytes of data
EXPECTED = {"seedcrc": 0xE9F5, "crclist": 0xE714, "crcmatrix": 0x1FD7, "crcstate": 0x8E3A}


def main():
    folder, sim, iterations = Path(sys.argv[1]).resolve(), Path(sys.argv[2]).resolve(), int(sys.argv[3])
    symbols = subprocess.run(
        ["riscv64-unknown-elf-nm", folder / "program.elf"], check=True, capture_output=True, text=True
    ).stdout
    address = {name: value for value, _, name in (line.split() for line in symbols.splitlines())}
    run = subprocess.run(
        [sim, f"+start={address['start_time']}", f"+stop={address['stop_time']}"],
        cwd=folder, capture_output=True, text=True,
    )
    (folder / "output.txt").write_text(run.stdout)
    if run.returncode != 0:
        sys.exit(run.stdout + run.stderr)

    count = {name: int(value) for name, value in re.findall(r"^COUNT (.+) (\d+)\s*$", run.stdout, re.M)}
    crc = {name: int(value, 16) for name, value in re.findall(r"(\w*crc\w*) +: 0x(\w+)", run.stdout)}
    for name, value in EXPECTED.items():
        if crc.get(name) != value:
            sys.exit(f"CoreMark got the wrong {name}: {crc.get(name)}, expected {value:#x}")
    if count["tohost"] != 1:
        sys.exit(f"tohost is {count['tohost']}")

    for line in run.stdout.splitlines():
        if line.startswith("Compiler"):
            print(line.strip())
    print(f"CRCs are right, {iterations} iterations")
    for name, value in count.items():
        if name != "tohost":
            print(f"{name:20} {value:12,}")
    cycles, branches = count["cycles"], count["branches"]
    print(f"{'CPI':20} {cycles / count['instructions']:12.3f}")
    if "mispredicts" in count:
        print(f"{'mispredict rate':20} {100 * count['mispredicts'] / branches:11.2f}%")
    else:  # fetch always goes on at pc + 4, so every taken branch is a wrong guess
        print(f"{'mispredict rate':20} {100 * count['branches taken'] / branches:11.2f}%")
    print(f"{'CoreMark/MHz':20} {iterations * 1e6 / cycles:12.3f}")


if __name__ == "__main__":
    main()
