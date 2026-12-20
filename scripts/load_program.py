"""Send a program to the board over the USB cable, instead of building a new bitstream.

Usage: load_program.py build/programs/fpga_hello [--port /dev/ttyUSB1]
       load_program.py build/programs/fpga_hello --save packet.bin    (write the bytes to a file)

The folder holds program.mem and data.mem. SW0 must be up. The format is in loader.txt.
"""

import argparse
import struct
import sys
import time
import zlib
from pathlib import Path

BAUD = 115200
REPLIES = {
    b"K": "the CRC matches, the program is in memory",
    b"L": "the board got a word count that doesn't fit. Nothing was written, try again",
    b"C": "the CRC doesn't match, so a byte got damaged. Try again",
}


def read_mem(path):
    """One 32-bit word per line, in hex."""
    return [int(line, 16) for line in Path(path).read_text().split()]


def build_packet(imem, dmem):
    if not 1 <= len(imem) <= 32768 or not 1 <= len(dmem) <= 16384:
        raise ValueError(f"{len(imem)} IMEM words and {len(dmem)} DMEM words don't fit")
    words = [len(imem), len(dmem), *imem, *dmem]
    body = struct.pack(f"<{len(words)}I", *words)  # < = least significant byte first
    return b"RV32" + body + struct.pack("<I", zlib.crc32(body))


def send(port, packet):
    """Send the packet and return the board's reply, or b"" if there is none."""
    port.reset_input_buffer()  # text from the program that ran before
    start = time.monotonic()
    for i in range(0, len(packet), 1024):
        port.write(packet[i : i + 1024])
        port.flush()
        print(f"\r{min(i + 1024, len(packet))} of {len(packet)} bytes", end="", flush=True)
    reply = port.read(1)
    print(f", {time.monotonic() - start:.1f} s")
    return reply


def main():
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    parser.add_argument("folder", type=Path, help="holds program.mem and data.mem")
    parser.add_argument("--port", default="/dev/ttyUSB1")
    parser.add_argument("--save", type=Path, help="write the packet to this file and send nothing")
    arguments = parser.parse_args()

    packet = build_packet(
        read_mem(arguments.folder / "program.mem"), read_mem(arguments.folder / "data.mem")
    )
    if arguments.save:
        arguments.save.write_bytes(packet)
        return

    import serial  # only here, so --save works without pyserial

    with serial.Serial(arguments.port, BAUD, timeout=3, exclusive=True) as port:
        reply = send(port, packet)
        if reply != b"K":
            no_reply = (
                "no reply. Is SW0 up and LD1 on? If it is, flip SW0 down and up again and retry"
            )
            sys.exit(f"FAILED: {REPLIES.get(reply, no_reply if not reply else f'reply {reply!r}')}")
        print(f"OK: {REPLIES[reply]}")
        print("Flip SW0 down to start it. Its text appears here, Ctrl-C to stop")
        port.timeout = 0.1
        try:
            while True:
                sys.stdout.buffer.write(port.read(256))
                sys.stdout.flush()
        except KeyboardInterrupt:
            print()


if __name__ == "__main__":
    main()
