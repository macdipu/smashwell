"""Shows the app icon at 48, 96 and 192 px, in the round and rounded-square masks of phones.

    blender --background --factory-startup --python-exit-code 1 \
        --python tools/assets/preview_icon.py -- --dir build/assets --out build/previews

Writes store_icon_sizes.png. From left to right: the adaptive icon in a circle, the same in a
rounded square, and the store icon in the rounded square of the store. The upper half has a light
background and the lower half a dark one. Below them are the same 48 px icons, 4 times larger.
"""

import argparse
import sys
from pathlib import Path

import bpy
import numpy

sys.path.insert(0, str(Path(__file__).resolve().parent / "lib"))
import asset_config  # noqa: E402
import blender_tools as tools  # noqa: E402
import png  # noqa: E402

SIZES = (192, 96, 48)
SEEN = 72 / 108  # The share of an adaptive layer that a phone shows at most.
CORNER = 0.22  # Radius of the rounded square, as a share of its side.
GAP = 24


def read(path):
    """The pixels from the top down, with 4 values from 0 to 1."""
    if not path.is_file():
        sys.exit(f"ERROR: {path.name} is missing from {path.parent}")
    image = bpy.data.images.load(str(path))
    image.colorspace_settings.name, image.alpha_mode = "Non-Color", "STRAIGHT"
    pixels = numpy.empty(len(image.pixels), dtype=numpy.float32)
    image.pixels.foreach_get(pixels)
    return pixels.reshape(image.size[1], image.size[0], 4)[::-1]


def smaller(pixels, size):
    """Averages the area under each new pixel, so any smaller size works."""
    for axis in (0, 1):
        old = pixels.shape[axis]
        total = numpy.concatenate([numpy.zeros_like(pixels.take([0], axis)),
                                   numpy.cumsum(pixels, axis, dtype=numpy.float64)], axis)
        places = numpy.arange(size + 1) * old / size
        low = numpy.minimum(places.astype(int), old - 1)
        part = (places - low).reshape([-1 if n == axis else 1 for n in range(3)])
        at = total.take(low, axis) * (1 - part) + total.take(low + 1, axis) * part
        pixels = numpy.diff(at, axis=axis) * size / old
    return pixels


def mask(size, corner):
    """1 inside a rounded square and 0 outside, with a smooth edge. A corner of 0.5 is a circle."""
    away = numpy.abs(numpy.arange(size) + 0.5 - size / 2) - size * (0.5 - corner)
    across, up = numpy.meshgrid(numpy.maximum(away, 0), numpy.maximum(away, 0))
    return numpy.clip(size * corner - numpy.hypot(across, up) + 0.5, 0, 1)[..., None]


def adaptive(folder, name="store_icon"):
    """The two layers over each other, cut to what a phone shows."""
    back, front = read(folder / f"{name}_background.png"), read(folder / f"{name}_foreground.png")
    whole = back[..., :3] * (1 - front[..., 3:]) + front[..., :3] * front[..., 3:]
    edge = round(whole.shape[0] * (1 - SEEN) / 2)
    return whole[edge:-edge, edge:-edge]


def main():
    parser = argparse.ArgumentParser(prog="preview_icon.py")
    parser.add_argument("--dir", type=tools.folder, default=asset_config.REPO / "build" / "assets")
    parser.add_argument("--out", type=tools.folder,
                        default=asset_config.REPO / "build" / "previews")
    args = parser.parse_args(tools.script_args())
    args.out.mkdir(parents=True, exist_ok=True)
    layered, store = adaptive(args.dir), read(args.dir / "store_icon.png")[..., :3]
    kinds = ((layered, 0.5), (layered, CORNER), (store, CORNER))

    row = GAP + 192 + GAP
    wide = GAP + len(kinds) * (sum(SIZES) + 3 * GAP)
    sheet = numpy.zeros((2 * row + 192 + GAP, wide, 3))
    sheet[:row], sheet[row:] = 0.93, 0.09

    def put(picture, corner, x, y, larger=1):
        size = picture.shape[0] * larger
        shape = mask(picture.shape[0], corner)
        place = sheet[y:y + size, x:x + size]
        blended = place[::larger, ::larger] * (1 - shape) + picture * shape
        place[:] = blended.repeat(larger, 0).repeat(larger, 1)
    x = GAP
    for number, (picture, corner) in enumerate(kinds):
        put(smaller(picture, 48), corner, GAP + number * (192 + 2 * GAP), 2 * row, 4)
        for size in SIZES:
            for y in (GAP, row + GAP):
                put(smaller(picture, size), corner, x, y + (192 - size) // 2)
            x += size + GAP
    path = args.out / "store_icon_sizes.png"
    png.write_colour(path, numpy.rint(numpy.clip(sheet, 0, 1) * 255).astype(numpy.uint8))
    print(f"Wrote {path}")


if __name__ == "__main__":
    main()
