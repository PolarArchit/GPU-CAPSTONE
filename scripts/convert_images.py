#!/usr/bin/env python3
"""Image helpers built on Pillow (pip install pillow).

  to-pgm   Convert any images (TIFF, PNG, JPEG, ... e.g. from the USC SIPI
           database) to 8-bit grayscale PGM inputs for gpu_fft_filter.
             python scripts/convert_images.py to-pgm downloads/*.tiff --out data/input

  to-png   Convert the PGM outputs to PNG so they display on GitHub.
             python scripts/convert_images.py to-png data/output --out docs/images

  montage  Build side-by-side comparison figures (input | filtered | spectra).
             python scripts/convert_images.py montage --input data/input \
                 --output data/output --out docs/images
"""
import argparse
import glob
import os
import sys

try:
    from PIL import Image, ImageDraw
except ImportError:
    sys.exit("Pillow is required: pip install pillow")


def to_pgm(args):
    os.makedirs(args.out, exist_ok=True)
    paths = [p for pattern in args.files for p in glob.glob(pattern)]
    for path in paths:
        img = Image.open(path).convert("L")
        if args.max_size and max(img.size) > args.max_size:
            img.thumbnail((args.max_size, args.max_size))
        name = os.path.splitext(os.path.basename(path))[0] + ".pgm"
        dst = os.path.join(args.out, name)
        img.save(dst)
        print(f"{path} -> {dst} {img.size[0]}x{img.size[1]}")


def to_png(args):
    os.makedirs(args.out, exist_ok=True)
    for path in sorted(glob.glob(os.path.join(args.src, "*.pgm"))):
        dst = os.path.join(args.out, os.path.splitext(os.path.basename(path))[0] + ".png")
        Image.open(path).save(dst)
        print(f"{path} -> {dst}")


def labelled(img, text, tile):
    img = img.convert("L").copy()
    img.thumbnail((tile, tile))
    canvas = Image.new("L", (tile, tile + 22), 255)
    canvas.paste(img, ((tile - img.size[0]) // 2, 22))
    ImageDraw.Draw(canvas).text((4, 4), text, fill=0)
    return canvas


def montage(args):
    os.makedirs(args.out, exist_ok=True)
    for src in sorted(glob.glob(os.path.join(args.input, "*.pgm"))):
        stem = os.path.splitext(os.path.basename(src))[0]
        tiles = [labelled(Image.open(src), "input", args.tile)]
        spec_in = os.path.join(args.output, f"{stem}_spectrum.pgm")
        if os.path.exists(spec_in):
            tiles.append(labelled(Image.open(spec_in), "input spectrum", args.tile))
        outputs = sorted(p for p in glob.glob(os.path.join(args.output, f"{stem}_*.pgm"))
                         if not p.endswith("_spectrum.pgm"))
        for out in outputs:
            tag = os.path.splitext(os.path.basename(out))[0][len(stem) + 1:]
            tiles.append(labelled(Image.open(out), tag, args.tile))
        if len(tiles) == 1:
            continue
        sheet = Image.new("L", (args.tile * len(tiles), tiles[0].size[1]), 255)
        for i, t in enumerate(tiles):
            sheet.paste(t, (i * args.tile, 0))
        dst = os.path.join(args.out, f"{stem}_montage.png")
        sheet.save(dst)
        print(f"wrote {dst}")


def main():
    ap = argparse.ArgumentParser(description="Image helpers for gpu_fft_filter")
    sub = ap.add_subparsers(dest="cmd", required=True)

    a = sub.add_parser("to-pgm")
    a.add_argument("files", nargs="+", help="input image files or glob patterns")
    a.add_argument("--out", default="data/input")
    a.add_argument("--max-size", type=int, default=1024,
                   help="downscale so the longest side is at most this (0 = keep)")
    a.set_defaults(func=to_pgm)

    b = sub.add_parser("to-png")
    b.add_argument("src", help="directory of .pgm files")
    b.add_argument("--out", default="docs/images")
    b.set_defaults(func=to_png)

    c = sub.add_parser("montage")
    c.add_argument("--input", default="data/input")
    c.add_argument("--output", default="data/output")
    c.add_argument("--out", default="docs/images")
    c.add_argument("--tile", type=int, default=256)
    c.set_defaults(func=montage)

    args = ap.parse_args()
    args.func(args)


if __name__ == "__main__":
    main()
