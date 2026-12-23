# Copyright (C) 2026 Videodr0me
# SPDX-License-Identifier: GPL-3.0-or-later
"""Build signed CA3080 transfer tables using tanh(Vin / (2*Vt)).
81-11516-01 uses the 390/47390 divider and 26 mV Vt. One table step
represents 1/32 V of noise input or 1/64 V of bell input in the RTL.
80-10875-01 uses 0.0625 mV steps and 25.86 mV Vt.
Use the board's output scale and round once. Verify Q24 amplifier poles at 192 kHz.
"""

import argparse
import math
import re
from pathlib import Path

AUDIO = Path(__file__).resolve().parents[2] / "rtl" / "audio"


def image(count, bits, scale, step):
    values = (round(scale * math.tanh((i - count // 2) * step)) for i in range(count))
    return "".join(f"{value % (1 << bits):0{bits // 4}x}\n" for value in values)


def verify_amp_poles():
    boards = {
        board: (AUDIO / f"audio_{board}.sv").read_text(encoding="utf-8")
        for board in ("80_10875_01", "81_11516_01")
    }
    for name, ohms, farads in (("RF", 2500, 5e-9), ("COUPLING", 15000, 0.68e-6),
                               ("FEEDBACK", 390000, 470e-12)):
        alpha = -math.expm1(-1 / (192000 * ohms * farads))
        key = f"AMP_{name}_Q24"
        expected = round(alpha * 2**24)
        pattern = (rf"^\s*localparam\s+logic\s+signed\s+\[31:0\]\s+"
                   rf"{key}\s*=\s*32'sd([\d_]+)\s*;")
        for board, source in boards.items():
            found = [int(n) for n in re.findall(pattern, source, re.MULTILINE)]
            if found != [expected]:
                raise SystemExit(f"{board} {key} expected {expected}, found {found}")
        print(f"{key} verified on both boards ({expected})")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--write", action="store_true", help="Replace both complete OTA files")
    args = parser.parse_args()
    verify_amp_poles()

    tables = {
        "audio_81_11516_01_ota.hex": image(256, 32, 65536, 390 / 47390 / 32 / 0.052),
        "audio_80_10875_01_ota.hex": image(1024, 16, 32767, 0.0625 / 51.72),
    }
    for name, data in tables.items():
        path = AUDIO / name
        if args.write:
            path.write_bytes(data.encode("ascii"))
        if path.read_text(encoding="ascii") != data:
            raise SystemExit(f"{name} differs from generated values")
        print(f"{name} verified ({len(data.splitlines())} words)")


if __name__ == "__main__":
    main()
