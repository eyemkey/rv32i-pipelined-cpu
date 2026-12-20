"""Make one random RV32I program. The same seed always gives the same program.

Usage: random_program.py seed > program.S

Plain random instructions almost never depend on each other, so the choices are weighted toward what
breaks pipelines: few registers (many dependencies), loads followed by uses, stores followed by loads
of the same word, short jumps, and side effects on the wrong path. Nothing jumps backward except
counted loops and one kind of far jump that runs once, so a program always ends. It doesn't check itself: the comparison with Spike does.
"""

import random
import sys

DATA_WORDS = 512  # random data, with s0 pointing at the middle so offsets go both ways
MIDDLE = DATA_WORDS * 2
EDGE_VALUES = [0, 1, 2, 31, 32, 0x7FF, 0x800, 0x7FFF, 0x8000, 0xFFFF,
               0x7FFFFFFF, 0x80000000, 0xFFFFFFFE, 0xFFFFFFFF]
REG_OPS = ["add", "sub", "sll", "slt", "sltu", "xor", "srl", "sra", "or", "and"]
IMM_OPS = ["addi", "slti", "sltiu", "xori", "ori", "andi"]
SHIFT_OPS = ["slli", "srli", "srai"]
BRANCHES = ["beq", "bne", "blt", "bge", "bltu", "bgeu"]
LOADS = {"lb": 1, "lbu": 1, "lh": 2, "lhu": 2, "lw": 4}
STORES = {"sb": 1, "sh": 2, "sw": 4}

# s0 = data pointer, s1 and s2 = loop counters, ra and t6 = calls and jump targets.
# Random instructions only read these, so they can't break an address, a loop or a return.
READ_ONLY = ["s0", "s1", "s2", "ra", "t6"]
FREE = ["sp", "gp", "tp", "t0", "t1", "t2", "t3", "t4", "t5", "a0", "a1", "a2", "a3", "a4", "a5",
        "a6", "a7", "s3", "s4", "s5", "s6", "s7", "s8", "s9", "s10", "s11"]


class Generator:
    def __init__(self, seed):
        self.r = random.Random(seed)
        self.pool = self.r.sample(FREE, self.r.randint(2, 7))
        self.labels = 0
        self.tables = []  # labels whose addresses are stored in memory
        self.last_load = None

    def label(self):
        self.labels += 1
        return f"L{self.labels}"

    def source(self):
        if self.last_load and self.r.random() < 0.35:
            return self.last_load
        pick = self.r.random()
        if pick < 0.06:
            return "x0"
        if pick < 0.12:
            return self.r.choice(READ_ONLY)
        return self.r.choice(self.pool)

    def target(self):
        return "x0" if self.r.random() < 0.05 else self.r.choice(self.pool)

    def immediate(self):
        if self.r.random() < 0.2:
            return self.r.choice([-2048, -1, 0, 1, 2047])
        return self.r.randint(-2048, 2047)

    def address(self, size):
        """Return (instructions that prepare it, 'offset(base)') for an aligned address."""
        r = self.r
        offset = r.choice([0, 4, 8, 12, r.randrange(-MIDDLE, MIDDLE, 4)]) // 4 * 4
        offset += r.randrange(0, 4, size)
        if r.random() < 0.6:
            return [], f"{min(offset, MIDDLE - size)}(s0)"
        base = r.choice(self.pool)  # a computed address, so the base needs forwarding too
        lines = [f"andi {base}, {self.source()}, {r.choice([0x7C, 0x1C, 0x3FC])}",
                 f"add  {base}, {base}, s0"]
        if r.random() < 0.3:  # a pointer from memory: the access waits for the load of its own base
            word = f"{r.randrange(-MIDDLE, MIDDLE, 4)}(s0)"
            other = r.choice([name for name in self.pool if name != base])
            lines += [f"sw   {base}, {word}", f"{r.choice(REG_OPS)} {other}, {other}, {self.source()}",
                      f"lw   {base}, {word}"]
        return lines, f"{r.randrange(0, 4, size)}({base})"

    def simple(self):
        """One unit without a jump: a list of instructions."""
        r, kind = self.r, self.r.random()
        load, self_load = None, None
        if kind < 0.30:
            lines = [f"{r.choice(REG_OPS)} {self.target()}, {self.source()}, {self.source()}"]
        elif kind < 0.48:
            lines = [f"{r.choice(IMM_OPS)} {self.target()}, {self.source()}, {self.immediate()}"]
        elif kind < 0.55:
            lines = [f"{r.choice(SHIFT_OPS)} {self.target()}, {self.source()}, {r.randrange(32)}"]
        elif kind < 0.60:
            lines = [f"{r.choice(['lui', 'auipc'])} {self.target()}, {r.randrange(1 << 20)}"]
        elif kind < 0.82:
            op = r.choice(list(LOADS))
            lines, where = self.address(LOADS[op])
            load = self.target()
            lines = lines + [f"{op} {load}, {where}"]
        elif kind < 0.99:
            op = r.choice(list(STORES))
            lines, where = self.address(STORES[op])
            value = self.source()
            lines = lines + [f"{op} {value}, {where}"]
            if r.random() < 0.4:  # read it back right away
                self_load = r.choice([name for name in LOADS if LOADS[name] <= STORES[op]])
                load = r.choice(self.pool)
                lines.append(f"{self_load} {load}, {where}")
        else:
            lines = ["fence"]
        self.last_load = load
        return lines

    def block(self, units, depth=0):
        lines = []
        for _ in range(units):
            kind = self.r.random()
            if kind < 0.66:
                lines += self.simple()
            elif kind < 0.84:
                lines += self.branch(depth)
            elif kind < 0.91:
                lines += self.jal(depth)
            elif kind < 0.95:
                lines += self.jalr(depth)
            elif kind < 0.97:
                lines.append(f"call f{self.r.randrange(2)}")
            elif depth < 2:
                lines += self.loop(depth)
        return lines

    def skipped(self, depth):
        """What sits between a jump and its target. It runs only if the jump isn't taken."""
        if depth >= 3 or self.r.random() < 0.7:
            return [line for _ in range(self.r.randint(0, 3)) for line in self.simple()]
        return self.block(self.r.randint(1, 3), 3)

    def branch(self, depth):
        end, a = self.label(), self.source()
        b = a if self.r.random() < 0.15 else self.source()
        head = [f"{self.r.choice(BRANCHES)} {a}, {b}, {end}"]
        self.last_load = None
        return head + self.skipped(depth) + [f"{end}:"]

    def jal(self, depth):
        end = self.label()
        head = [f"jal {self.target()}, {end}"]
        return head + self.skipped(depth) + [f"{end}:"]

    def jalr(self, depth):
        end, r = self.label(), self.r
        if r.random() < 0.4:  # the target comes from memory, often in the instruction before
            head = [f"lw   t6, {4 * DATA_WORDS + 4 * len(self.tables) - MIDDLE}(s0)"]
            self.tables.append(end)
            offset = 0
        else:
            offset = r.choice([0, 0, 1, 4, -4, r.randrange(-2048, 2048, 4)])  # 1: bit 0 is cleared
            head = [f"la   t6, {end} - {offset & ~1}"]
        for _ in range(r.choice([0, 0, 1, 2, 3])):
            head += self.simple()
        head.append(f"jalr {self.target()}, {offset}(t6)")
        return head + self.skipped(depth) + [f"{end}:"]

    def loop(self, depth):
        start, counter = self.label(), ["s1", "s2"][depth]
        body = self.block(self.r.randint(1, 8), depth + 1)
        return ([f"li   {counter}, {self.r.randint(1, 5)}", f"{start}:"] + body
                + [f"addi {counter}, {counter}, -1", f"bnez {counter}, {start}"])

    def far_jumps(self):
        """Jump far forward, far back, then far forward again, to use the high offset bits."""
        r, back, middle, end = self.r, self.label(), self.label(), self.label()
        reach_of_a_branch = r.random() < 0.7
        padding = r.randint(512, 900) if reach_of_a_branch else r.randint(900, 3000)

        def jump(to):
            if reach_of_a_branch and r.random() < 0.7:
                reg = r.choice(self.pool)
                return f"{r.choice(['beq', 'bge', 'bgeu'])} {reg}, {reg}, {to}"  # always taken
            return f"jal {self.target()}, {to}"

        return ([jump(middle), f"{back}:"] + self.simple() + [jump(end)]
                + [f".fill {padding}, 4, 0x13", f"{middle}:"] + self.simple()
                + [jump(back), f"{end}:"])

    def function(self, number):
        body = [line for _ in range(self.r.randint(1, 5)) for line in self.simple()]
        return [f"f{number}:"] + body + ["ret"]

    def value(self):
        return self.r.choice(EDGE_VALUES) if self.r.random() < 0.3 else self.r.getrandbits(32)

    def program(self):
        main = self.block(self.r.randint(20, 60))
        if self.r.random() < 0.3:
            main += self.far_jumps()
        main += self.block(self.r.randint(20, 60))
        functions = self.function(0) + self.function(1)
        setup = [f"li   {reg}, {self.value():#x}" for reg in FREE + ["s1", "s2", "ra", "t6"]]
        lines = ["    .section .text.init", "    .globl _start", "_start:"]
        lines += setup + [f"la   s0, data + {MIDDLE}"] + main
        lines += ["li   t0, 1", "la   t1, tohost", "sw   t0, 0(t1)", "end: j end"] + functions
        lines += ["    .section .tohost, \"aw\"", "    .globl tohost", "tohost: .word 0, 0",
                  "    .globl fromhost", "fromhost: .word 0, 0", "    .data", "data:"]
        lines += [f".word {self.value():#x}" for _ in range(DATA_WORDS)]
        lines += ["table:"] + [f".word {label}" for label in self.tables]
        return "\n".join(line if line.startswith(" ") or line.endswith(":") else "    " + line
                         for line in lines) + "\n"


if __name__ == "__main__":
    print(f"// Made by scripts/random_program.py {sys.argv[1]}")
    print(Generator(int(sys.argv[1])).program(), end="")
