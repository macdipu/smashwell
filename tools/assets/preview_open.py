"""Draws a sheet of the open worlds: the ground from above with glass, gems, power-ups and the ball,
and the buttons of each world beside it.

    blender --background --factory-startup --python-exit-code 1 \
        --python tools/assets/preview_open.py -- --out build/previews

writes open_designed.png with all worlds of style.json and open_endless.png with 24 endless ones of
--seed. The grounds are flat sketches in the colours of play, so this shows whether worlds look
alike and whether things stand out. Glowing parts wider than LARGE are dark, narrow ones bright.
The large pane has an opening with its glowing ring. It shows no models and no landmarks.
"""

import argparse
import math
import sys
from pathlib import Path

import numpy as np

sys.path[:0] = [str(Path(__file__).resolve().parent), str(Path(__file__).resolve().parent / "lib")]
import asset_config  # noqa: E402
import blender_tools as tools  # noqa: E402
import colours  # noqa: E402
import looks  # noqa: E402
from preview_worlds import (HIGH, LABEL, WIDE, around, ball, fill, gem, rgb, ring,  # noqa: E402
                            sheet)

VIEW = 330  # The width of the part that shows play.
LARGE = 23  # The same share of VIEW as 75 pixels of 1080. See "What glows" in docs/style-old.md.


def _lines(value, wide):
    """1 on the lines where value is whole, falling to 0 at `wide` beside them."""
    return np.clip(1 - np.abs((value + 0.5) % 1 - 0.5) / wide, 0, 1)


def _cells(x, y, seed, count=46):
    """Distances to the nearest and second nearest of some random points, and which is nearest."""
    points = np.random.default_rng(seed).uniform(-2.2, 2.2, (count, 2))
    away = np.stack([np.hypot(x - a, y - b) for a, b in points])
    order = np.sort(away, axis=0)
    return order[0], order[1], away.argmin(axis=0)


def _dots(x, y, seed, count, size):
    return np.clip(1.4 - _cells(x, y, seed, count)[0] / size, 0, 1)


def ground(world, x, y):
    """The sketch of a ground: shares of the first light, the second one and the second ground
    colour. x and y go from about -1.6 to 1.6, r and a are the same place from the middle."""
    r, a = np.hypot(x, y), np.arctan2(y, x)
    wave = np.sin(3 * x + 1) * np.cos(2.3 * y)
    near, next_, cell = _cells(x, y, int(world[1:]))
    edge, lit = next_ - near, cell % 4 == 0
    hexes = np.minimum(np.abs(np.sin(5.2 * x)), np.abs(np.sin(2.6 * x + 4.5 * y)))
    square = np.maximum(np.abs((2.2 * x) % 1 - .5), np.abs((2.2 * y) % 1 - .5))
    none = np.zeros_like(x)
    bank = np.sin(4.5 * y + 1.6 * np.sin(1.7 * x) + wave)
    return {
        "w01": (np.clip(1 - np.abs(bank - .25) * 4, 0, 1), _dots(x, y, 5, 14, .025), bank > .25),
        "w02": (_dots(x, y, 3, 26, .1), _dots(x, y, 4, 40, .022),
                np.abs(x + .5 * np.sin(2.2 * y)) < .2),
        "w03": (_dots(x, y, 7, 26, .045), _dots(x, y, 8, 20, .03),
                (_lines(1.5 * x + .5 * y, .12) + _lines(1.1 * y - .3 * x, .12)) > 0),
        "w04": (_lines(1.8 * y + .3 * np.sin(2.6 * x) + .1 * wave, .07), _dots(x, y, 2, 8, .14),
                bank > 0),
        "w05": (np.maximum(np.clip(1 - edge / .035, 0, 1),
                           np.abs(x - .4 * y - .2 * np.sin(3 * y)) < .1),
                _dots(x, y, 5, 30, .018), lit),
        "w06": (np.clip(np.cos(2 * a - 5 * np.log(r + .15)), 0, 1) ** 3 * np.exp(-.6 * r),
                _dots(x, y, 5, 90, .012), np.cos(2 * a - 5 * np.log(r + .15)) > 0),
        "w07": (np.clip(1 - edge / .02, 0, 1), np.clip(.5 - edge / .3, 0, 1), lit),
        "w08": (np.clip(1 - np.abs(near - .16) / .025, 0, 1) * lit, _dots(x, y, 5, 14, .03),
                near < .2 + .03 * np.sign(np.sin(40 * near + 18 * a))),
        "w09": (_lines(3.2 * np.hypot(x + .4, y - .5), .06), np.clip(5 - 25 * np.hypot(x + .4, y - .5), 0, 1),
                np.sin(10 * np.hypot(x + .4, y - .5)) > 0),
        "w10": (np.clip(1 - np.abs(np.sin(1.5 * a + 3 * r) - .2 * np.sin(17 * r)) * 9, 0, 1)
                * (np.cos(a) > .2),
                np.clip(1 - np.abs(np.cos(1.5 * a + 3 * r)) * 7, 0, 1), np.sin(3 * a + 6 * r) > 0),
        "w11": (_dots(x, y, 9, 7, .17), np.clip(1 - np.abs(near - .13) / .02, 0, 1)
                * (np.sin(60 * a * r) > 0), near < .13),
        "w12": (np.clip(np.cos(12 * a) * 5 - 4, 0, 1) * np.clip(1.5 - r, 0, 1) + (r < .1),
                _lines(1.4 * r, .02), np.cos(12 * a) > 0),
        "w13": ((square < .3) * (cell % 3 != 0), _dots(x, y, 5, 22, .025), square > .42),
        "w14": (_dots(x, y, 9, 9, .12), _dots(x, y, 12, 9, .09),
                (np.floor(4 * x) + np.floor(6 * y + (np.floor(4 * x) % 2) / 2)) % 2 == 0),
        "w15": (_dots(x, y, 3, 60, .022), none,
                np.where((np.floor(3 * x) + np.floor(3 * y)) % 2 == 0, np.sin(38 * x),
                         np.sin(38 * y)) > 0),
        "w16": (np.clip(np.sin(9 * a + 2 * np.sin(3 * r)) * 3 - 2, 0, 1), _dots(x, y, 5, 16, .03),
                np.sin(9 * a + 2 * np.sin(3 * r)) < 0),
        "w17": ((hexes > .45) * lit, _dots(x, y, 5, 10, .06), hexes < .22),
        "w18": (np.clip(1 - np.abs(np.sin(24 * near + np.arctan2(y, x))) * 3, 0, 1) * lit
                * (near < .3), np.clip(1 - edge / .015, 0, 1) * (cell % 3 == 0), cell % 2 == 0),
        "w19": (np.clip(1 - np.abs(bank - .1) * 5, 0, 1) * (bank > .1), none, bank < .1),
        "w20": (np.clip(np.sin(3 * x + 1.5 * np.sin(2 * y)) * 2 - 1, 0, 1) * .7,
                np.clip(1 - np.abs(np.sin(3 * x + 1.5 * np.sin(2 * y)) - .45) * 7, 0, 1) * .8,
                np.abs(np.sin(4 * y + 2 * np.sin(2 * x))) < .3),
        "w21": (_dots(x, y, 5, 22, .035), np.maximum(_lines(1.7 * x, .025) * (cell % 3 == 0),
                                                     _lines(1.7 * y, .025) * (cell % 3 == 1)),
                square > .4),
        "w22": (_dots(x, y, 11, 34, .055), _dots(x, y, 6, 14, .025),
                (_lines(1.5 * (x + y), .09) + _lines(1.5 * (x - y), .09)) > 0),
        "w23": (_dots(x, y, 5, 8, .1), np.clip(1 - edge / .015, 0, 1) * lit,
                (np.sin(45 * y) > .4) * (np.abs((1.4 * x) % 1 - .5) < .42)),
        "w24": (np.clip(1 - np.abs(r - .42) / .06, 0, 1)
                + np.clip(np.cos(16 * a) * 4 - 3, 0, 1) * (r > .55) * np.clip(1.6 - r, 0, 1),
                np.clip(1 - np.abs(r - 1.05) / .03, 0, 1), np.cos(8 * a) > 0),
    }[world]


def stroke(image, points, wide, colour, opacity=1.0):
    for (x0, y0), (x1, y1) in zip(points, points[1:]):
        away = math.hypot(x1 - x0, y1 - y0) or 1
        a, b = (y1 - y0) / away * wide / 2, -(x1 - x0) / away * wide / 2
        c, d = (x1 - x0) / away * wide / 2, (y1 - y0) / away * wide / 2
        fill(image, [(x0 + a - c, y0 + b - d), (x1 + a + c, y1 + b + d), (x1 - a + c, y1 - b + d),
                     (x0 - a - c, y0 - b - d)], colour, opacity)


def _box(share, wide):
    """The mean over a square of `wide` pixels, an odd number, around each pixel."""
    for axis in (0, 1):
        pad = [(0, 0), (0, 0)]
        pad[axis] = (wide // 2 + 1, wide // 2)
        total = np.cumsum(np.pad(share, pad, mode="edge"), axis=axis)
        ends = np.split(total, [wide], axis=axis)[1]
        share = (ends - np.take(total, range(ends.shape[axis]), axis=axis)) / wide
    return share


def large(share):
    """Where a glowing part is wider than LARGE pixels, so that it has to stay dark."""
    def near_any(places, radius):
        """Where one of the places is at most `radius` pixels away."""
        size = [n + 2 * LARGE for n in places.shape]
        y, x = np.ogrid[-LARGE:LARGE + 1, -LARGE:LARGE + 1]
        disc = (np.hypot(x, y) <= radius).astype(float)
        found = np.fft.irfft2(np.fft.rfft2(places, size) * np.fft.rfft2(disc, size), size)
        return found[LARGE:LARGE + places.shape[0], LARGE:LARGE + places.shape[1]] > 0.5

    # The disc must fit into the part. The 3 pixels more take in its soft edge.
    return near_any(~near_any(share <= 0.3, LARGE / 2), LARGE / 2 + 3)


def button(image, shape, x, y, wide, high, screen, main=True):
    def placed(points):
        return [(x + a * wide / 2, y + b * high / 2) for a, b in points]
    outline = placed(shape["outline"])
    line = screen["line" if main else "quietLine"]
    if main:
        for width, opacity in ((13, .06), (9, .1), (6, .16)):
            stroke(image, [*outline, outline[0]], width, line, opacity)
    fill(image, outline, screen["fill"], 0.84)
    stroke(image, [*outline, outline[0]], 2.6 if main else 1.4, line)
    for points in shape["strokes"] if main else []:
        stroke(image, placed(points), 1.5, screen["secondLine"])


def tile(style, look, kit, title, note):
    image = np.empty((LABEL + HIGH, WIDE, 3))
    image[:] = rgb("#101216")
    texts = [(title, 10, 19, 17, "#FFFFFF"), (note, 10, 36, 11, "#B9C0C8")]
    x, y = np.meshgrid(np.arange(VIEW), np.arange(HIGH))
    x, y = (x - VIEW / 2) / 130, (y - HIGH / 2) / 130
    first, second, other = ground(kit, x, y)
    first, second = (np.clip(np.asarray(share, float), 0, 1) for share in (first, second))
    shown = np.where(np.asarray(other, bool)[..., None], rgb(look["groundColour2"]),
                     rgb(look["groundColour"]))
    haze = 0.3 * np.exp(-2 * np.hypot(x, y))[..., None]
    shown = shown + (rgb(look["haze"]) - shown) * haze
    glow = style["openWorlds"]["glow"]
    most = glow["haloPeak"][1] * (1 - glow["haloCovered"]) ** 2
    lights = [(share, large(share), look[key])
              for share, key in ((first, "light"), (second, "second"))]
    for share, _, light in lights:
        halo = np.minimum(_box(_box(share, 31), 31), most)[..., None]
        shown = np.minimum(shown + halo * rgb(looks.glow_seen(style, light, True)), 1)
    for share, wide, light in lights:
        seen = np.where(wide[..., None], rgb(looks.glow_seen(style, light)),
                        rgb(looks.glow_seen(style, light, True)))
        shown = shown + (seen - shown) * share[..., None]
    part = image[LABEL:, :VIEW]
    part[:] = shown
    glass, middle = style["glass"]["glass"], (VIEW / 2, HIGH / 2)
    for radius in (150, 62):
        fill(part, around(*middle, radius, 72), glass["colour"], glass["opacity"] * .4)
        ring(part, *middle, radius, 3.5, glass["edgeColour"], 0.95)
    opening = (middle[0] - 58, middle[1] + 58)
    ring(part, *opening, 45, 2.5, glass["edgeColour"], 0.95)
    ring(part, *opening, 41, 3, looks.gap_ring(style, look))
    rim = looks.open_rim(style, look)
    for n, name in enumerate(style["gems"]):
        gem(part, style, name, 76 + 84 * n, 78, 23, rim == name)
        gem(part, style, name, 137 + 28 * n, 190, 9, rim == name)
    for n, name in enumerate(("feather", "burst", "rain")):
        fill(part, around(100 + 66 * n, 300, 13), style["items"][name]["colour"])
    ball(part, style, {"main": look["haze"]}, 262, 214, 17)

    screen, panel = looks.open_screen(style, look), image[LABEL:, VIEW:]
    wide, shape = WIDE - VIEW, style["openWorlds"]["worlds"][kit]["button"]
    for row in range(HIGH):
        panel[row] = rgb(colours.between(look["haze"], look["groundColour"], row / HIGH))
    high = min(84, 170 / shape["aspect"])
    high = max(high, 66)
    button(panel, shape, wide / 2, 178, high * shape["aspect"], high, screen)
    pill = {"outline": [(a / 60, b / 20) for a, b in
                        [*around(40, 0, 20, 24)[:13], *around(-40, 0, 20, 24)[12:], (-40, -20)]],
            "strokes": []}
    button(panel, pill, wide / 2, 292, 132, 40, screen, False)
    left = VIEW + wide / 2
    texts += [("SMASHWELL", left - 76, LABEL + 50, 25, screen["text"]),
              ("1,284 m", left - 32, LABEL + 82, 18, screen["number"]),
              ("PLAY", left - 27, LABEL + 187, 22, screen["text"]),
              ("SETTINGS", left - 37, LABEL + 297, 15, screen["text"])]
    return image, texts


def main():
    parser = argparse.ArgumentParser(prog="preview_open.py")
    parser.add_argument("--seed", type=int, default=1, help="of the run for the endless worlds")
    parser.add_argument("--out", type=tools.folder,
                        default=asset_config.REPO / "build" / "previews")
    args = parser.parse_args(tools.script_args())
    style, _ = asset_config.load()
    args.out.mkdir(parents=True, exist_ok=True)
    worlds = style["openWorlds"]["worlds"]
    sheet([tile(style, look, key, f"{key}  {look['name']}", f"{look['hour']} / {look['glows']}")
           for key, look in worlds.items()], args.out / "open_designed.png")
    tiles = []
    for number in range(24):
        look = looks.endless_open(style, args.seed, number)
        tiles.append(tile(style, look, look["kit"], f"{number + 1}  {look['name']}",
                          f"ground {look['kit']}, landmark {look['landmarkKit'] or look['kit']}, "
                          f"props {', '.join(look['propKits'])}"))
    sheet(tiles, args.out / "open_endless.png")


if __name__ == "__main__":
    main()
