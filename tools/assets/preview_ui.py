"""Shows all menu icons side by side at 24, 48 and 96 px, in the colours of the screens.

    blender --background --factory-startup --python-exit-code 1 \
        --python tools/assets/preview_ui.py -- --dir build/assets --out build/previews

ui_icons.png has three parts, each with all icons:
- Dark: `text` on the darkest fill of a button in the 24 worlds.
- Bright: `fill` on the brightest `line`, as on a switch that is on.
- Weak: `quietLine` on the lightest fill, with white behind it, in the world where they differ the
  least. This is a switch that is off, at its worst.
ui_icons_24.png is the 24 px of the three parts, 5 times larger.

--blind SEED writes a sheet for somebody who must say what each icon means, without being told: the
same as ui_icons_24.png in mixed order, with numbers instead of names. It is blind/sheet.png in the
folder of --out. The answers are in key/key.txt, so that nobody sees them by listing the folder.
"""

import argparse
import math
import random
import sys
from pathlib import Path

import blf
import imbuf
import numpy as np

sys.path[:0] = [str(Path(__file__).resolve().parent), str(Path(__file__).resolve().parent / "lib")]
import asset_config  # noqa: E402
import blender_tools as tools  # noqa: E402
import colours  # noqa: E402
import icons  # noqa: E402
import looks  # noqa: E402
import png  # noqa: E402

SIZES = (24, 48, 96)
GAP, LABEL, COLUMNS = 16, 18, 5
CELL = (sum(SIZES) + 4 * GAP, SIZES[-1] + LABEL + GAP)


def rgb(colour):
    return np.array(colours.rgb(colour)) * 255


def smaller(alpha, size):
    """Averages the pixels under each new one, as a phone does with mipmaps."""
    step = alpha.shape[0] // size
    return alpha[:step * size, :step * size].reshape(size, step, size, step).mean((1, 3))


def grounds(style):
    """(name, colour of the icon, colour behind it) for the three parts."""
    rules = style["openWorlds"]["screens"]
    worlds = {key: looks.open_screen(style, world)
              for key, world in style["openWorlds"]["worlds"].items()}
    light = {key: asset_config.lightness(own["fill"]) for key, own in worlds.items()}
    dark = min(worlds, key=light.get)
    bright = max(worlds, key=lambda key: asset_config.lightness(worlds[key]["line"]))

    def over_white(key):
        return looks.between("#FFFFFF", worlds[key]["fill"], rules["fillOpacity"])
    weak = min(worlds, key=lambda key: looks.contrast(worlds[key]["quietLine"], over_white(key)))
    return [(f"Dark: {dark}", worlds[dark]["text"], worlds[dark]["fill"]),
            (f"Bright: {bright}", worlds[bright]["fill"], worlds[bright]["line"]),
            (f"Weak: {weak}", worlds[weak]["quietLine"], over_white(weak))]


def save(path, picture, texts):
    png.write_colour(path, np.rint(np.clip(picture, 0, 255)).astype(np.uint8))
    image = imbuf.load(str(path))
    with blf.bind_imbuf(0, image):
        for text, x, y, colour in texts:
            blf.position(0, x, picture.shape[0] - y, 0)
            blf.size(0, 13)
            blf.color(0, *colours.rgb(colour), 1)
            blf.draw_buffer(0, text)
    imbuf.write(image, filepath=str(path))
    print(f"Wrote {path}")


def put(picture, alpha, colour, x, y):
    size = alpha.shape[0]
    place = picture[y:y + size, x:x + size]
    place[:] = place * (1 - alpha[..., None]) + rgb(colour) * alpha[..., None]


def sheet(alphas, parts, path):
    rows = math.ceil(len(alphas) / COLUMNS)
    high = LABEL + GAP + rows * CELL[1]
    picture, texts = np.zeros((high * len(parts), COLUMNS * CELL[0], 3)), []
    for n, (title, front, behind) in enumerate(parts):
        picture[n * high:(n + 1) * high] = rgb(behind)
        texts.append((f"{title}, {front} on {behind}", GAP, n * high + LABEL, front))
        for i, (name, alpha) in enumerate(alphas.items()):
            x = i % COLUMNS * CELL[0] + GAP
            y = n * high + LABEL + GAP + i // COLUMNS * CELL[1]
            texts.append((name, x, y + 12, front))
            for size in SIZES:
                put(picture, smaller(alpha, size), front, x, y + LABEL + (SIZES[-1] - size) // 2)
                x += size + GAP
    save(path, picture, texts)


def larger(alphas, parts, path, times=5):
    wide, high = SIZES[0] * times + GAP, SIZES[0] * times + LABEL + GAP
    columns = 10
    rows = math.ceil(len(alphas) / columns)
    picture, texts = np.zeros((rows * high * len(parts), columns * wide, 3)), []
    for n, (_, front, behind) in enumerate(parts):
        picture[n * rows * high:(n + 1) * rows * high] = rgb(behind)
        for i, (name, alpha) in enumerate(alphas.items()):
            x, y = i % columns * wide + GAP // 2, (n * rows + i // columns) * high
            texts.append((name, x, y + 14, front))
            put(picture, smaller(alpha, SIZES[0]).repeat(times, 0).repeat(times, 1), front, x,
                y + LABEL)
    save(path, picture, texts)


def main():
    parser = argparse.ArgumentParser(prog="preview_ui.py")
    parser.add_argument("--dir", type=tools.folder, default=asset_config.REPO / "build" / "assets")
    parser.add_argument("--out", type=tools.folder,
                        default=asset_config.REPO / "build" / "previews")
    parser.add_argument("--blind", type=int, metavar="SEED", help="only the sheet without names")
    args = parser.parse_args(tools.script_args())
    style, _ = asset_config.load()
    alphas = {}
    for kind in icons.DRAWINGS:
        rows = png.read_colour(args.dir / f"ui_{kind}_01.png", alpha=True)
        alphas[kind] = np.array(rows, float)[:, 3::4] / 255
    args.out.mkdir(parents=True, exist_ok=True)
    parts = grounds(style)
    if args.blind is not None:
        order = random.Random(args.blind).sample(list(alphas), len(alphas))
        for folder in ("blind", "key"):
            (args.out / folder).mkdir(exist_ok=True)
        larger({str(n): alphas[kind] for n, kind in enumerate(order, 1)}, parts,
               args.out / "blind" / "sheet.png")
        key = "".join(f"{n} {kind}\n" for n, kind in enumerate(order, 1))
        (args.out / "key" / "key.txt").write_text(key, encoding="utf-8")
        return
    sheet(alphas, parts, args.out / "ui_icons.png")
    larger(alphas, parts, args.out / "ui_icons_24.png")


if __name__ == "__main__":
    main()
