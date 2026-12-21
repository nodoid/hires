#!/usr/bin/env python3
"""Wrap a raw Oric binary in an autostarting Oric TAP tape image.

TAP layout used here:
    4 x $16 leader, $24 sync, 9-byte header, NUL-terminated name, data.
Header byte 2 is $80 (machine code), byte 3 is $C7 (autorun).  Addresses are
big-endian.  The data length is end - start + 1.
"""
import argparse
from pathlib import Path


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("binary", type=Path, help="raw binary to wrap")
    ap.add_argument("output", type=Path, help="TAP file to write")
    ap.add_argument("--name", default="MIXEDMODE", help="tape file name")
    ap.add_argument("--start", type=lambda s: int(s, 0), default=0x0500,
                    help="load and execution address (default 0x0500)")
    ap.add_argument("--no-autorun", action="store_true",
                    help="clear the autorun flag (load only, return to BASIC)")
    args = ap.parse_args()

    data = args.binary.read_bytes()
    if not data:
        raise SystemExit("error: empty binary")
    if len(data) > 0x7B00:
        raise SystemExit("error: binary is too large for $0500-$7FFF")
    name = args.name.encode("ascii")
    if not name or len(name) > 17 or b"\0" in name:
        raise SystemExit("error: tape name must be 1..17 ASCII characters")

    end = args.start + len(data) - 1
    header = bytes([
        0x00, 0x00,
        0x80,                                   # machine code
        0x00 if args.no_autorun else 0xC7,      # autorun flag
        (end >> 8) & 0xFF, end & 0xFF,          # end address
        (args.start >> 8) & 0xFF, args.start & 0xFF,  # start address
        0x00,
    ])
    tap = b"\x16" * 4 + b"\x24" + header + name + b"\x00" + data
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_bytes(tap)
    print(f"{args.output}: ${args.start:04X}-${end:04X}, {len(data)} data bytes, "
          f"{len(tap)} TAP bytes")


if __name__ == "__main__":
    main()
