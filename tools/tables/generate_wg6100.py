# Copyright (C) 2026 Videodr0me
# SPDX-License-Identifier: GPL-3.0-or-later
"""Build 9 x 9 x 9 RGB vertices for the Wells-Gardner 6100 color XY monitor (running Space Duel).
Interpolate camera area and estimated aperture by hue and white fraction.
The 0.60 correction and 0.06 intermediate adjustment are visual choices.
Keep peak codes and check signed edge differences before packing.
"""

import argparse
import json
from bisect import bisect_right
from itertools import product
from pathlib import Path

HERE = Path(__file__).resolve().parent
HEX = HERE.parents[1] / "rtl" / "videodr0me_fb" / "wg6100_vertices.hex"


def mix(a, b, weight):
    return a + weight * (b - a)


def sample_curve(points, kind, channel):
    axis = [round(point["white"] * 255) for point in points] + [255]
    levels = [point[kind][channel] for point in points] + [1.0]
    if axis[0] != 0 or axis != sorted(set(axis)) or not all(0 <= v <= 1 for v in levels):
        raise ValueError("Invalid white axis or RGB level")
    samples = []
    for code in range(255):
        i = bisect_right(axis, code) - 1
        fraction = (code - axis[i]) / (axis[i + 1] - axis[i])
        samples.append(mix(levels[i], levels[i + 1], fraction))
    return samples + [levels[-1]]


def vertex(rgb, curves, correction, intermediate):
    peak, low = max(rgb), min(rgb)
    if peak == low:
        return rgb
    primary = 4 >> rgb.index(peak)
    secondary = 7 ^ (4 >> rgb.index(low))
    hue = (sum(rgb) - peak - 2 * low) / (peak - low)
    white = low * 255 / peak

    def reference(mask, kind, channel):
        samples = curves[mask, kind, channel]
        i = int(white)
        return mix(samples[i], samples[i + 1], white - i)

    def blended(kind):
        return [mix(reference(primary, kind, c), reference(secondary, kind, c), hue)
                for c in range(3)]

    area, aperture = blended("area"), blended("aperture")
    bottom, top = min(aperture), max(aperture)
    if top <= bottom or max(area) <= 0:
        raise ValueError(f"Unusable WG6100 measurements at {rgb}")

    def adjusted(c):
        position = (aperture[c] - bottom) / (top - bottom)
        weight = correction + intermediate * 4 * position * (1 - position)
        bounds = (area[c] * peak, area[c] * peak / max(area),
                  aperture[c] * peak / top)
        target = max(min(bounds), min(rgb[c], max(bounds)))
        return rgb[c] + weight * max(target - rgb[c], rgb[c] - peak)

    moved = [adjusted(c) for c in range(3)]
    limit = max(low, peak * min(min(area) / max(area), bottom / top))
    room = max(0, limit - min(moved))
    return tuple(int(min(value, limit + room + code - low) + 0.5 + 1e-10)
                 for value, code in zip(moved, rgb))


def generate(config):
    curves = {(mask, kind, c): sample_curve(config["curves"][color], kind, c)
              for mask, color in enumerate("BGCRMY", 1)
              for kind in ("area", "aperture") for c in range(3)}
    vertices = []
    for rgb in product(range(0, 257, 32), repeat=3):
        value = vertex(rgb, curves, config["correction_fraction"], config["intermediate_fraction"])
        if min(value) < 0 or max(value) != max(rgb) or any(
                y != x for x, y in zip(rgb, value) if x == max(rgb)):
            raise ValueError(f"Peak mismatch at {rgb}")
        vertices.append(value)

    for i, origin in enumerate(vertices):
        for stride in (81, 9, 1):
            if (i // stride) % 9 < 8:
                for a, b in zip(origin, vertices[i + stride]):
                    if not -64 <= b - a <= 63:
                        raise ValueError(f"Signed edge overflow at {i} along stride {stride}")
    return "".join(f"{r << 18 | g << 9 | b:07x}\n" for r, g, b in vertices)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--write", action="store_true", help="Replace the complete vertex file")
    args = parser.parse_args()
    data = generate(json.loads((HERE / "wg6100_curves.json").read_text(encoding="ascii")))
    if args.write:
        HEX.write_bytes(data.encode("ascii"))
    if HEX.read_text(encoding="ascii") != data:
        raise SystemExit(f"{HEX.name} differs from generated values")
    print(f"{HEX.name} verified (729 vertices and 5832 channel differences)")


if __name__ == "__main__":
    main()
