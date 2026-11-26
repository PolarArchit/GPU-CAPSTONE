#!/usr/bin/env python3
"""Convert the PGM inputs/outputs the deck uses into PNGs in presentation/assets."""
import os

from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "presentation", "assets")

FILES = {
    "noisy_input": "data/input/noisy_shapes.pgm",
    "noisy_spectrum": "data/output/noisy_shapes_spectrum.pgm",
    "noisy_lp": "data/output/noisy_shapes_gaussian-lp.pgm",
    "noisy_lp_spectrum": "data/output/noisy_shapes_gaussian-lp_spectrum.pgm",
    "noisy_hp": "data/output/noisy_shapes_gaussian-hp.pgm",
    "noisy_sharpen": "data/output/noisy_shapes_sharpen.pgm",
    "zone_input": "data/input/zone_plate.pgm",
    "zone_blp": "data/output/zone_plate_butterworth-lp.pgm",
    "zone_bandpass": "data/output/zone_plate_bandpass.pgm",
    "zone_hp": "data/output/zone_plate_gaussian-hp.pgm",
    "stripes_input": "data/input/stripes.pgm",
    "stripes_lp": "data/output/stripes_gaussian-lp.pgm",
    "stripes_hp": "data/output/stripes_gaussian-hp.pgm",
    "stripes_spectrum": "data/output/stripes_spectrum.pgm",
}

os.makedirs(OUT, exist_ok=True)
for name, rel in FILES.items():
    img = Image.open(os.path.join(ROOT, rel)).convert("L")
    img.save(os.path.join(OUT, name + ".png"))
    print("wrote", name + ".png", img.size)

# The stripes are too fine to see when a 512px image is shown at slide size,
# so also save a zoomed-in crop (top-left 128x128, scaled up 4x).
for name in ("stripes_input", "stripes_lp", "stripes_hp"):
    img = Image.open(os.path.join(OUT, name + ".png"))
    zoom = img.crop((0, 0, 128, 128)).resize((512, 512), Image.NEAREST)
    zoom.save(os.path.join(OUT, name + "_zoom.png"))
    print("wrote", name + "_zoom.png")
