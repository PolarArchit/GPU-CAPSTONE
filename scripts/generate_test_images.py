#!/usr/bin/env python3
"""Generate synthetic grayscale test images (PGM) that show off frequency filters.

Pure Python, no dependencies, so the project runs out of the box.

    python scripts/generate_test_images.py --out data/input --size 512
"""
import argparse
import math
import os
import random


def write_pgm(path, w, h, pixels):
    with open(path, "wb") as f:
        f.write(f"P5\n{w} {h}\n255\n".encode("ascii"))
        f.write(bytes(max(0, min(255, int(round(v)))) for v in pixels))


def zone_plate(w, h):
    """Concentric rings whose frequency grows with radius: every frequency in one image."""
    k = math.pi / max(w, h)
    cx, cy = w / 2, h / 2
    return [127.5 + 127.5 * math.cos(k * ((x - cx) ** 2 + (y - cy) ** 2))
            for y in range(h) for x in range(w)]


def noisy_shapes(w, h, rng):
    """Smooth shapes corrupted by Gaussian noise: a denoising (low-pass) target."""
    out = []
    for y in range(h):
        for x in range(w):
            v = 60.0
            if (x - 0.3 * w) ** 2 + (y - 0.35 * h) ** 2 < (0.18 * w) ** 2:
                v = 200.0
            if 0.55 * w < x < 0.85 * w and 0.5 * h < y < 0.85 * h:
                v = 140.0
            if abs((x - 0.2 * w) - (y - 0.6 * h)) < 0.03 * w and 0.6 * h < y < 0.95 * h:
                v = 240.0
            out.append(v + rng.gauss(0, 30))
    return out


def periodic_interference(w, h):
    """Smooth gradient scene with a strong high-frequency stripe pattern on top."""
    out = []
    for y in range(h):
        for x in range(w):
            base = 128 + 80 * math.sin(2 * math.pi * x / w) * math.cos(2 * math.pi * y / h)
            stripes = 40 * math.sin(2 * math.pi * 0.21 * x + 2 * math.pi * 0.13 * y)
            out.append(base + stripes)
    return out


def checkerboard_edges(w, h, rng):
    """Hard edges at several scales: a target for high-pass / sharpen."""
    out = []
    for y in range(h):
        for x in range(w):
            cell = 64 if y < h // 2 else 16
            v = 200 if ((x // cell) + (y // cell)) % 2 == 0 else 50
            out.append(v + rng.gauss(0, 5))
    return out


def main():
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--out", default="data/input")
    ap.add_argument("--size", type=int, default=512)
    ap.add_argument("--seed", type=int, default=1)
    args = ap.parse_args()

    os.makedirs(args.out, exist_ok=True)
    rng = random.Random(args.seed)
    n = args.size
    # The checkerboard is non-square and not a power of two, which exercises
    # cuFFT's general (mixed-radix) code path.
    cw, ch = n * 3 // 4, n // 2 + 37
    images = {
        "zone_plate": (n, n, zone_plate(n, n)),
        "noisy_shapes": (n, n, noisy_shapes(n, n, rng)),
        "stripes": (n, n, periodic_interference(n, n)),
        "checkerboard": (cw, ch, checkerboard_edges(cw, ch, rng)),
    }

    for name, (w, h, px) in images.items():
        path = os.path.join(args.out, f"{name}.pgm")
        write_pgm(path, w, h, px)
        print(f"wrote {path} ({w}x{h})")


if __name__ == "__main__":
    main()
