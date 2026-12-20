"""Turn a program (ELF file) into program.mem and data.mem, the files IMEM and DMEM load.

Usage: elf2mem.py program.elf output_folder
"""

import struct
import sys
from pathlib import Path

# See memory_map.txt
# file: (first address, size in bytes)
MEMORIES = {"program.mem": (0x8000_0000, 0x2_0000), "data.mem": (0x8002_0000, 0x1_0000)}


def load_segments(elf):
    """Yield (address, bytes) for each part of the file that belongs in memory."""
    if elf[:6] != b"\x7fELF\x01\x01":
        raise ValueError("not a 32-bit little-endian ELF file")
    (header_offset,) = struct.unpack_from("<I", elf, 28)
    entry_size, count = struct.unpack_from("<HH", elf, 42)
    for i in range(count):
        kind, offset, _, address, file_size = struct.unpack_from(
            "<5I", elf, header_offset + i * entry_size
        )
        if kind == 1 and file_size > 0:  # 1 = PT_LOAD
            yield address, elf[offset : offset + file_size]


def convert(elf_path, out):
    images = {name: bytearray() for name in MEMORIES}
    for address, data in load_segments(Path(elf_path).read_bytes()):
        for name, (base, size) in MEMORIES.items():
            start = address - base
            if 0 <= start and start + len(data) <= size:
                image = images[name]
                image.extend(bytes(max(0, start + len(data) - len(image))))
                image[start : start + len(data)] = data
                break
        else:
            raise ValueError(f"{len(data)} bytes at {address:#x} don't fit in IMEM or DMEM")
    for name, image in images.items():
        if not image:
            image.extend(bytes(4))
        image.extend(bytes(-len(image) % 4))
        words = struct.unpack(f"<{len(image) // 4}I", image)
        (Path(out) / name).write_text("".join(f"{word:08x}\n" for word in words))


if __name__ == "__main__":
    convert(sys.argv[1], sys.argv[2])
