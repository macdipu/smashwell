"""Makes the wall textures. Only world 1 is written so far.

    blender --background --factory-startup --python-exit-code 1 \
        --python tools/assets/make_texture.py -- --world w01 --out build/assets

World 1 is a very quiet, soft cloudiness, almost white. It is meant to weaken a wall's
light a little, before the mix with the dark colour, so a wall looks nearly the same without it. It repeats without a seam in both directions, and
the wall models have texture positions that fit it: see UV_AROUND and UV_UP in lib/walls.py.
"""

import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent / "lib"))
import asset_config  # noqa: E402
import blender_tools as tools  # noqa: E402
import png  # noqa: E402

# World: (darkest, lightest, [(patches across the image, strength), ...]).
CLOUDINESS = {"w01": (234, 255, [(3, 1.0), (6, 0.5), (13, 0.2), (32, 0.06)])}


def soft_noise(size, patches, rng):
    """Random values at patches x patches places, joined smoothly, also across the borders."""
    grid = np.array([[rng.random() for _ in range(patches)] for _ in range(patches)])
    at = np.arange(size) * patches / size
    low = np.floor(at).astype(int)
    share = at - low
    share = share * share * share * (share * (share * 6 - 15) + 10)
    high = (low + 1) % patches
    top = grid[low][:, low] * (1 - share) + grid[low][:, high] * share
    bottom = grid[high][:, low] * (1 - share) + grid[high][:, high] * share
    return top * (1 - share[:, None]) + bottom * share[:, None]


def add_args(parser):
    parser.add_argument("--world", required=True, choices=asset_config.WORLDS)


def main():
    job = tools.start(__file__, add_args)
    if job.args.world not in CLOUDINESS:
        sys.exit(f"ERROR: {job.name}: make_texture.py cannot make this world's texture yet")
    size = job.style["imageSizes"]["wallTexturePx"]
    dark, light, layers = CLOUDINESS[job.args.world]
    total = sum(strength * soft_noise(size, patches, job.random) for patches, strength in layers)
    total = (total - total.min()) / (total.max() - total.min())
    pixels = np.rint(dark + (light - dark) * total).astype(np.uint8)
    path = job.output(".png")
    png.write_grey(path, pixels)
    print(f"Wrote {path}: {size} x {size}, {pixels.min()} to {pixels.max()}, "
          f"{path.stat().st_size} bytes")


main()
