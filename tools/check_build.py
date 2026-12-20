#!/usr/bin/env python3
"""Sanity-check a machine-code TAP built by tools/mktap.py."""
import sys
from pathlib import Path


def main():
    if len(sys.argv) != 2:
        raise SystemExit("usage: check_build.py <file.tap>")
    path = Path(sys.argv[1])
    tap = path.read_bytes()
    if len(tap) < 4 + 1 + 9 + 1 + 1:
        raise SystemExit("FAIL: TAP is too short")
    if tap[:4] != b"\x16" * 4 or tap[4] != 0x24:
        raise SystemExit("FAIL: bad leader or sync byte")
    hdr = tap[5:14]
    if hdr[2] != 0x80:
        raise SystemExit("FAIL: not a machine-code file")
    if hdr[3] != 0xC7:
        raise SystemExit("FAIL: autorun flag is not set")
    start = (hdr[6] << 8) | hdr[7]
    end = (hdr[4] << 8) | hdr[5]
    if start != 0x0500:
        raise SystemExit(f"FAIL: unexpected start address ${start:04X}")
    nul = tap.index(0, 14)
    name = tap[14:nul].decode("ascii", "replace")
    data = tap[nul + 1:]
    if end != start + len(data) - 1:
        raise SystemExit("FAIL: end address does not match data length")
    if len(data) < 6000:
        raise SystemExit("FAIL: binary is much smaller than expected")
    print(f"OK: {path} name={name} start=${start:04X} end=${end:04X} "
          f"data={len(data)} bytes, machine code, autorun")


if __name__ == "__main__":
    main()
