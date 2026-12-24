"""Draws colour sheets of worlds: glass, gems and the ball on the wall, and a screen beside it.

    blender --background --factory-startup --python-exit-code 1 \
        --python tools/assets/preview_worlds.py -- --out build/previews

writes worlds_designed.png with all worlds of style.json, and worlds_endless.png with the first
24 endless worlds of --seed. The walls are the sketches of lib/wall_sketches.py, seen from the
front and lit by the game's wall formula, so this shows ideas and colours, not models. Judge
finished models with preview_well.py.
"""

import argparse
import math
import sys
from pathlib import Path

import blf
import imbuf
import numpy as np

sys.path[:0] = [str(Path(__file__).resolve().parent / "lib")]
import asset_config  # noqa: E402
import blender_tools as tools  # noqa: E402
import colours  # noqa: E402
import looks  # noqa: E402
import png  # noqa: E402
import wall_sketches  # noqa: E402

WIDE, HIGH, LABEL = 560, 380, 44  # One world, and the strip for its name.
SCREEN = 186  # The width of the screen beside the wall.
SCALE = 74  # Pixels for a metre of wall.
AWAY_M = 8.0  # How far away the wall is taken to be.
LIGHT = np.array((-0.45, 0.62, 0.64))  # Right, up and out of the wall.


def rgb(colour):
    return np.array(colours.rgb(colour))


def fill(image, points, colour, opacity=1.0, smooth=3):
    """Paints a polygon, with x right and y down in pixels."""
    points = np.array(points, float)
    low = np.maximum(np.floor(points.min(axis=0)).astype(int), 0)
    high = np.minimum(np.ceil(points.max(axis=0)).astype(int) + 1, (image.shape[1], image.shape[0]))
    if (high <= low).any():
        return
    steps = (np.arange(smooth) + 0.5) / smooth
    x = (np.arange(low[0], high[0])[:, None] + steps).ravel()[None, :]
    y = (np.arange(low[1], high[1])[:, None] + steps).ravel()[:, None]
    inside = np.zeros((y.shape[0], x.shape[1]), bool)
    for (x0, y0), (x1, y1) in zip(points, np.roll(points, -1, axis=0)):
        if y0 != y1:
            inside ^= ((y0 > y) != (y1 > y)) & (x < (x1 - x0) * (y - y0) / (y1 - y0) + x0)
    size = high - low
    cover = inside.reshape(size[1], smooth, size[0], smooth).mean(axis=(1, 3))[..., None] * opacity
    part = image[low[1]:high[1], low[0]:high[0]]
    part += (rgb(colour) - part) * cover


def around(x, y, radius, sides=48, turn=0.0, inner=None):
    """A regular shape, or a star if there is an inner radius."""
    count = sides * 2 if inner else sides
    return [(x + r * math.sin(a), y - r * math.cos(a)) for n in range(count)
            for a in [turn + math.tau * n / count] for r in [inner if inner and n % 2 else radius]]


def ring(image, x, y, radius, width, colour, opacity=1.0):
    outer, hole = around(x, y, radius, 72), around(x, y, radius - width, 72)
    fill(image, [*outer, outer[0], hole[0], *hole[::-1]], colour, opacity)


def wall(look, world, wide, high):
    """The sketch of a wall, lit by the WALL part of surface_color.glsl."""
    step = 1 / SCALE / 2
    u, v = np.meshgrid(1.15 + np.arange(wide * 2) * step, 4.65 - np.arange(high * 2) * step)
    depth = wall_sketches.sketch(world, u, v)
    down, right = np.gradient(depth, step)
    normal = np.stack((right, -down, np.ones_like(depth)), axis=-1)
    normal /= np.linalg.norm(normal, axis=-1, keepdims=True)
    # Stands for the shadow that models have baked in.
    is_open = np.clip(1.1 - 3.2 * depth, 0.15, 1)[..., None]
    lit = (normal * LIGHT / np.linalg.norm(LIGHT)).sum(axis=-1, keepdims=True)
    wrap = 0.5 + 0.5 * lit
    sheen = np.clip(lit * 1.02, 0, 1) ** 24
    main, dark, accent = (rgb(look[k]) for k in ("main", "dark", "accent"))
    shown = (dark + (main - dark) * 0.85 * wrap ** 2 * is_open) * (0.2 + 0.6 * is_open)
    shown += (1 + (accent - 1) * 0.85) * 0.22 * sheen * is_open
    near = (1 - AWAY_M / colours.FOG_END_M) ** 2
    shown += (shown - shown.sum(axis=-1, keepdims=True) * 0.333) * 0.35 * near
    fog = look["fogBrightness"] * dark
    shown = np.clip(fog + (shown - fog) * near, 0, 1)
    return shown.reshape(high, 2, wide, 2, 3).mean(axis=(1, 3))


def gem(image, style, name, x, y, radius, rim):
    colour = style["gems"][name]["colour"]
    sides, inner, turn = {"amber": (8, None, math.pi / 8), "jade": (8, None, 0),
                          "star": (5, 0.5, 0)}[name]

    def shape(size):
        points = around(x, y, size, sides, turn, inner and size * inner)
        if name == "amber":  # A square with cropped corners.
            points = [(x + sx * size * a, y + sy * size * b) for sx, sy, a, b in (
                (-1, -1, .55, .9), (1, -1, .55, .9), (1, -1, .9, .55), (1, 1, .9, .55),
                (1, 1, .55, .9), (-1, 1, .55, .9), (-1, 1, .9, .55), (-1, -1, .9, .55))]
        return points
    if rim:
        fill(image, shape(radius * 1.17), style["gemRim"]["colour"])
    outline = shape(radius)
    for n, (a, b) in enumerate(zip(outline, outline[1:] + outline[:1])):
        shade = 0.5 + 0.5 * math.cos(math.tau * n / len(outline) + 0.9)
        fill(image, [(x, y), a, b], colours.between(
            colours.between(colour, "#000000", 0.35), colours.between(colour, "#FFFFFF", 0.25),
            shade))
    fill(image, shape(radius * 0.4), colours.between(colour, "#FFFFFF", 0.35))


def ball(image, style, look, x, y, radius):
    own = style["items"]["ball"]["colour"]
    for n in range(12):
        share = n / 11
        fill(image, around(x - radius * 0.12 * share, y - radius * 0.15 * share,
                           radius * (1 - 0.75 * share)),
             colours.between(colours.between(own, look["main"], 0.35), own, share))
    fill(image, around(x - radius * 0.35, y - radius * 0.4, radius * 0.2), "#FFFFFF")


def slab(image, box, faces, edge, opacity):
    x0, y0, x1, y1 = box
    cut = 9
    outline = [(x0 + cut, y0), (x1 - cut, y0), (x1, y0 + cut), (x1, y1 - cut), (x1 - cut, y1),
               (x0 + cut, y1), (x0, y1 - cut), (x0, y0 + cut)]
    fill(image, [(x, y + 4) for x, y in outline], colours.between(edge, "#000000", 0.5))
    for n in range(12):
        share = n / 11 * (len(faces) - 1)
        first = min(int(share), len(faces) - 2)
        colour = colours.between(faces[first], faces[first + 1], share - first)
        top, bottom = y0 + (y1 - y0) * n / 12, y0 + (y1 - y0) * (n + 1) / 12
        part = image[round(top):round(bottom), x0:x1]
        mask = np.zeros_like(image)
        fill(mask, outline, "#FFFFFF", opacity, 2)
        cover = mask[round(top):round(bottom), x0:x1]
        part += (rgb(colour) - part) * cover
    for a, b in zip(outline, outline[1:] + outline[:1]):
        away = math.dist(a, b)
        side = ((b[1] - a[1]) / away * 1.2, -(b[0] - a[0]) / away * 1.2)
        fill(image, [a, b, (b[0] - side[0], b[1] - side[1]), (a[0] - side[0], a[1] - side[1])],
             edge, 0.8)


def tile(style, look, world, title, note):
    """One world. Returns the picture and its texts as (text, x, y, size, colour)."""
    image = np.empty((LABEL + HIGH, WIDE, 3))
    image[:] = rgb("#15171A")
    texts = [(title, 10, 19, 17, "#FFFFFF"), (note, 10, 36, 11, "#B9C0C8")]
    wide = WIDE - SCREEN
    part = image[LABEL:, :wide]
    part[:] = wall(look, world, wide, HIGH)

    # The middle of the well, seen past a pane.
    fog = colours.between("#000000", look["dark"], look["fogBrightness"])
    fill(part, around(96, 292, 76), fog)
    glass = style["glass"]["glass"]
    for x, y, radius in ((96, 292, 66), (110, 98, 82)):
        fill(part, around(x, y, radius, 72), glass["colour"], glass["opacity"])
        ring(part, x, y, radius, 9, colours.between(glass["colour"], "#24505E", 0.5), 0.7)
        ring(part, x, y, radius, 3.5, glass["edgeColour"], 0.95)
    for n, name in enumerate(style["gems"]):
        rim = name in look["gemsNeedingRim"]
        gem(part, style, name, 230 + 52 * n, 48, 22, rim)
        gem(part, style, name, 64 + 32 * n, 292, 11, rim)
        gem(part, style, name, 78 + 32 * n, 98, 11, rim)
    ball(part, style, look, 334, 104, 17)

    screen = image[LABEL:, wide:]
    colour = look["screen"]
    for y in range(HIGH):
        screen[y] = rgb(colours.between(colour["stone"], colour["deep"], y / HIGH))
    for n in range(14):
        fill(screen, around(SCREEN / 2, HIGH + 30, 170 - 9 * n), colour["light"], 0.035)
    opacity = style["screens"]["slabOpacity"]
    slab(screen, (14, 14, SCREEN - 14, 214), colour["panel"], colour["edge"], opacity)
    tones = looks.ornament_tones(colour)
    for tone, points in style["ornaments"][look["ornament"]]["polygons"]:
        fill(screen, [(SCREEN / 2 + 46 * x, 74 + 46 * y) for x, y in points], tones[tone])
    left = wide + SCREEN / 2
    texts += [("Best depth", left - 38, LABEL + 152, 14, colour["text"]),
              ("1,284 m", left - 42, LABEL + 184, 22, colour["text"])]
    slab(screen, (14, 232, SCREEN - 14, 284), colour["button"], colour["light"], 1.0)
    slab(screen, (14, 302, SCREEN - 14, 346), colour["quiet"], colour["edge"], opacity)
    texts += [("Play", left - 20, LABEL + 265, 22, colour["buttonText"]),
              ("Settings", left - 29, LABEL + 330, 15, colour["text"])]
    for n, key in enumerate(("main", "dark", "accent")):
        fill(image, [(WIDE - 92 + 29 * n, 9), (WIDE - 66 + 29 * n, 9), (WIDE - 66 + 29 * n, 35),
                     (WIDE - 92 + 29 * n, 35)], look[key])
    return image, texts


def sheet(tiles, path, columns=6):
    """Joins the pictures, saves them and writes the texts on top."""
    gap = 10
    rows = math.ceil(len(tiles) / columns)
    whole = np.zeros((rows * (LABEL + HIGH + gap) + gap, columns * (WIDE + gap) + gap, 3))
    whole[:] = rgb("#15171A")
    texts = []
    for n, (image, own) in enumerate(tiles):
        x, y = gap + n % columns * (WIDE + gap), gap + n // columns * (LABEL + HIGH + gap)
        whole[y:y + image.shape[0], x:x + WIDE] = image
        texts += [(text, x + a, y + b, *rest) for text, a, b, *rest in own]
    png.write_colour(path, np.round(np.clip(whole, 0, 1) * 255).astype(np.uint8))
    picture = imbuf.load(str(path))
    with blf.bind_imbuf(0, picture):
        for text, x, y, size, colour in texts:
            blf.position(0, x, whole.shape[0] - y, 0)
            blf.size(0, size)
            blf.color(0, *colours.linear(colour), 1)
            blf.draw_buffer(0, text)
    imbuf.write(picture, filepath=str(path))
    print(f"wrote {path}")


def main():
    parser = argparse.ArgumentParser(prog="preview_worlds.py")
    parser.add_argument("--seed", type=int, default=1, help="of the run for the endless worlds")
    parser.add_argument("--worlds", nargs="+", help="only these designed worlds")
    parser.add_argument("--out", type=tools.folder,
                        default=asset_config.REPO / "build" / "previews")
    args = parser.parse_args(tools.script_args())
    style, _ = asset_config.load()
    args.out.mkdir(parents=True, exist_ok=True)

    tiles = []
    for world in args.worlds or asset_config.WORLDS:
        look = {**style["worlds"][world], "ornament": world,
                "fogBrightness": style["fog"]["brightness"]}
        tiles.append(tile(style, look, world, f"{world}  {look['name']}",
                          f"{look['wallShape']} / {', '.join(look['props'])}"))
    sheet(tiles, args.out / "worlds_designed.png", 6 if len(tiles) > 6 else 3)
    if args.worlds:
        return
    tiles = []
    for number in range(24):
        look = looks.endless_world(style, args.seed, number)
        look["screen"] = looks.screen_colours(style, look["main"], look["dark"], look["accent"])
        guest = f" + {look['guestKit']}" if look["guestKit"] else ""
        tiles.append(tile(style, look, look["wallKit"], f"{number + 1}  {look['name']}",
                          f"walls {look['wallKit']}{guest}, props "
                          + ", ".join(p.replace("_prop_0", ".") for p in look["props"])))
    sheet(tiles, args.out / "worlds_endless.png")


if __name__ == "__main__":
    main()
