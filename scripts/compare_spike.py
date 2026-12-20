"""Compare the core with Spike, one retired instruction at a time.

Usage: compare_spike.py programs_folder

The testbench has already run every program in programs_folder/list.txt with +log, which writes
retire.log. This script runs the same programs on Spike and compares, for every instruction: pc,
instruction, register written and its value, load address, and store address, size and data.
"""

import re
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

SPIKE = ["spike", "--isa=rv32i", "-m0x80000000:0x20000", "--log-commits"]
RESET_PC = 0x8000_0000
LINE = re.compile(r"core +0: 3 0x([0-9a-f]+) \(0x([0-9a-f]+)\)(.*)")
REGISTER = re.compile(r" x(\d+) +0x([0-9a-f]+)")
MEMORY = re.compile(r" mem 0x([0-9a-f]+)(?: 0x([0-9a-f]+))?")


def read_spike(path):
    """Yield (pc, instruction, rd, value, load address, store) for each line of Spike's log."""
    started = False
    with open(path) as log:
        for line in log:
            match = LINE.match(line)
            if not match:
                raise ValueError(f"can't read this line from Spike: {line!r}")
            pc = int(match[1], 16)
            started = started or pc == RESET_PC  # Spike first runs a few instructions of its own
            if not started:
                continue
            register, memory = REGISTER.search(match[3]), MEMORY.search(match[3])
            rd, value = (int(register[1]), int(register[2], 16)) if register else (0, 0)
            load = store = None
            if memory and memory[2]:
                store = (int(memory[1], 16), len(memory[2]) // 2, int(memory[2], 16))
            elif memory:
                load = int(memory[1], 16)
            yield pc, int(match[2], 16), rd, value, load, store


def read_core(path):
    """The same, from the testbench's retire.log."""
    with open(path) as log:
        for line in log:
            if not line.endswith("\n") or len(line.split()) != 8:
                raise ValueError("retire.log was cut short")
            pc, insn, rd, value, address, rmask, wmask, wdata = line.split()
            address, rmask, wmask = int(address, 16), int(rmask, 2), int(wmask, 2)
            load = store = None
            if rmask:
                load = address + (rmask & -rmask).bit_length() - 1
            if wmask:
                offset, size = (wmask & -wmask).bit_length() - 1, wmask.bit_count()
                data = (int(wdata, 16) >> (8 * offset)) & ((1 << (8 * size)) - 1)
                store = (address + offset, size, data)
            yield int(pc, 16), int(insn, 16), int(rd), int(value, 16), load, store


def show(entry):
    pc, insn, rd, value, load, store = entry
    text = f"pc {pc:08x} insn {insn:08x} x{rd} = {value:08x}"
    if load is not None:
        text += f" load {load:08x}"
    if store is not None:
        text += f" store {store[1]} bytes {store[2]:x} at {store[0]:08x}"
    return text


def compare(folder):
    """Return (number of instructions compared, None or a description of the first difference)."""
    folder = Path(folder)
    subprocess.run(
        [*SPIKE, f"--log={folder / 'spike.log'}", str(folder / "program.elf")],
        timeout=120, check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
        stdin=subprocess.DEVNULL,  # otherwise Spike can leave the terminal's echo off
    )
    count = 0
    spike = read_spike(folder / "spike.log")
    for count, ours in enumerate(read_core(folder / "retire.log"), start=1):
        theirs = next(spike, None)
        if theirs is None:
            return count, f"instruction {count}: Spike had already stopped\n  core:  {show(ours)}"
        if ours != theirs:
            return count, f"instruction {count}\n  core:  {show(ours)}\n  Spike: {show(theirs)}"
    if count == 0:
        return 0, "the core retired no instructions"
    return count, None


def main():
    folder = Path(sys.argv[1])
    names = (folder / "list.txt").read_text().split()
    with ThreadPoolExecutor(8) as pool:
        results = list(pool.map(lambda name: compare(folder / name), names))
    failed = 0
    for name, (_, difference) in zip(names, results):
        if difference:
            failed += 1
            print(f"DIFFERENT {name}: {difference}")
    total = sum(count for count, _ in results)
    print(f"Spike comparison: {len(names) - failed} of {len(names)} programs match, {total} instructions")
    sys.exit(1 if failed or not names else 0)


if __name__ == "__main__":
    main()
