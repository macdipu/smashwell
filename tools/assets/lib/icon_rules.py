"""The rules for menu icons, for check.py. They measure the finished PNG file."""

import math
from dataclasses import dataclass
from pathlib import Path

import numpy as np

import geometry
import icons
import items
import png

BYTES = 8192  # The 20 icons together then stay under 0.2 MB.
FILLS = 0.85  # Of the space inside the margin, along the longer side. All icons then look as large.
OFF_CENTRE = 0.05  # Shares of the side, for the middle of the outline and for that of the area.
AREA_OFF_CENTRE = 0.12  # An arrow has most of its area at its head, a feather above its quill.
LINE_TOLERANCE_PX = 2  # Edges are rounded to whole pixels when a line is measured.
CROSSING = 1.75  # How much thicker than a line it may be where lines meet.
THIN_SHARE = 0.05  # Of the area of the lines. Outer corners are pointed, so some is always thinner.
SOFT_SHARE = 0.25  # Of the pixels that are drawn. A glow in the file would have far more.
SMALL_PX = 24
ALIKE = 0.7  # Share of what two icons have in common at 24 px. Our two closest have 0.53.
MODEL_SHARE = 0.7  # Share of what the outlines of an icon and of its model have in common.
ASPECT = 0.15


@dataclass
class MenuIcon:
    name: str
    folder: Path
    style: dict
    bytes: int
    pixels: np.ndarray

    @property
    def kind(self):
        return self.name.split("_")[1]

    @property
    def alpha(self):
        return self.pixels[..., 3].astype(float) / 255

    def choice(self, name):
        return self.style["choices"][name]


def read(name, folder, style):
    path = folder / f"{name}.png"
    rows = png.read_colour(path, alpha=True)
    pixels = np.array(rows, np.uint8).reshape(len(rows), -1, 4)
    return MenuIcon(name, folder, style, path.stat().st_size, pixels)


def describe(icon):
    left, top, right, bottom = _bounds(icon.alpha)
    return (f"{icon.pixels.shape[1]} x {icon.pixels.shape[0]}, drawn {right - left} x "
            f"{bottom - top}, {icon.bytes} bytes")


def _bounds(alpha):
    down, across = np.nonzero(alpha)
    return across.min(), down.min(), across.max() + 1, down.max() + 1


def _disc(radius):
    reach = math.ceil(radius)
    return [(x, y) for y in range(-reach, reach + 1) for x in range(-reach, reach + 1)
            if x * x + y * y <= radius * radius]


def _moved(mask, x, y):
    """The mask moved by less than its margin, so nothing comes in from the other side."""
    return np.roll(mask, (y, x), (0, 1))


def _holds_disc(mask, radius):
    """Where the middle of a disc can be, if all of it lies in the mask."""
    return np.logical_and.reduce([_moved(mask, x, y) for x, y in _disc(radius)])


def outline(alpha):
    """What the icon covers, with everything that its lines enclose."""
    drawn = np.pad(alpha >= 0.5, 1)
    outside = np.zeros_like(drawn)
    outside[0, 0] = True
    while True:
        grown = outside.copy()
        for x, y in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            grown |= _moved(outside, x, y)
        grown &= ~drawn
        if (grown == outside).all():
            return ~outside[1:-1, 1:-1]
        outside = grown


# --- Rules -----------------------------------------------------------------

def right_size(icon):
    size, (high, wide) = icon.choice("uiIconPx"), icon.pixels.shape[:2]
    return [] if wide == high == size else [f"is {wide} x {high}, expected {size} x {size}"]


def small_file(icon):
    return [] if icon.bytes <= BYTES else [f"is {icon.bytes} bytes, the limit is {BYTES}"]


def one_colour(icon):
    """Also where it is clear, or a wrong colour would show at the edges of a smaller picture."""
    colour = icon.choice("uiIconColour")
    want = [int(colour[i:i + 2], 16) for i in (1, 3, 5)]
    wrong = int((icon.pixels[..., :3] != want).any(2).sum())
    return [f"{wrong} pixels are not {colour}, so the app cannot colour it"] if wrong else []


def drawn(icon):
    alpha = icon.alpha
    if alpha.max() < 1:
        return ["has no line that covers what is behind it"]
    ink = alpha > 0
    soft = ink & (alpha < 1) & (np.abs(alpha - icons.FILL) > 0.01)
    share = soft.sum() / ink.sum()
    return ([] if share <= SOFT_SHARE
            else [f"{share:.0%} of what is drawn is half clear, the limit is {SOFT_SHARE:.0%}"])


def clear_margin(icon):
    """Clear around the drawing. A drawing that is cut off would reach the edge."""
    margin, size = icon.choice("uiIconMarginPx"), icon.choice("uiIconPx")
    left, top, right, bottom = _bounds(icon.alpha)
    least = min(left, top, size - right, size - bottom)
    return [] if least >= margin else [f"has {least} px of clear margin, needs {margin}"]


def fills_square(icon):
    room = icon.choice("uiIconPx") - 2 * icon.choice("uiIconMarginPx")
    left, top, right, bottom = _bounds(icon.alpha)
    longest = max(right - left, bottom - top)
    return ([] if longest >= FILLS * room
            else [f"is only {longest} px long, needs {FILLS * room:.0f}, so it looks small"])


def centred(icon):
    size, (left, top, right, bottom) = icon.choice("uiIconPx"), _bounds(icon.alpha)
    places = np.arange(size) + 0.5
    total = icon.alpha.sum()
    middles = (("outline", OFF_CENTRE, (left + right) / 2, (top + bottom) / 2),
               ("area", AREA_OFF_CENTRE, (icon.alpha.sum(0) * places).sum() / total,
                (icon.alpha.sum(1) * places).sum() / total))
    return [f"the middle of its {label} is {away:.0f} px off, the limit is {most * size:.0f}"
            for label, most, x, y in middles
            for away in [math.hypot(x - size / 2, y - size / 2)] if away > most * size]


def line_width(icon):
    """Every line is as wide as in all other icons, and there are no solid blots."""
    solid, line = icon.alpha >= 0.5, icon.choice("uiIconLinePx")
    problems = []
    radius = (line - LINE_TOLERANCE_PX) / 2
    middles = _holds_disc(solid, radius)
    wide_enough = np.logical_or.reduce([_moved(middles, x, y) for x, y in _disc(radius)])
    thin = (solid & ~wide_enough).sum() / max(solid.sum(), 1)
    if thin > THIN_SHARE:
        problems.append(f"{thin:.0%} of its lines are thinner than {line} px")
    if _holds_disc(solid, line * CROSSING / 2).any():
        problems.append(f"has a solid part over {line * CROSSING:.0f} px wide")
    return problems


def _small(alpha):
    """The icon at 24 px."""
    step = alpha.shape[0] // SMALL_PX
    return alpha.reshape(SMALL_PX, step, SMALL_PX, step).mean((1, 3))


def in_common(first, second):
    return float(np.minimum(first, second).sum() / np.maximum(first, second).sum())


def different(icon):
    """Unlike the other icons in the same folder at 24 px."""
    own, problems = _small(icon.alpha), []
    for kind in icons.DRAWINGS:
        name = f"ui_{kind}_01"
        if name == icon.name or not (icon.folder / f"{name}.png").is_file():
            continue
        other = read(name, icon.folder, icon.style)
        if right_size(other):
            continue  # Its own check reports it.
        share = in_common(own, _small(other.alpha))
        if share > ALIKE:
            problems.append(f"is too much like {name}: {share:.2f} in common, the limit is {ALIKE}")
    return problems


def like_model(icon):
    """The outline of a power-up is that of its model from above."""
    points, faces = getattr(items, icon.kind)(1.0)
    flat = [(x, -y, 0.0) for x, y, _ in points]
    (low_x, low_y, _), (high_x, high_y, _) = geometry.bounds(flat)
    own = outline(icon.alpha)
    left, top, right, bottom = _bounds(own)
    want, found = (high_x - low_x) / (high_y - low_y), (right - left) / (bottom - top)
    if abs(found / want - 1) > ASPECT:
        return [f"is {found:.2f} times as wide as high, its model {want:.2f}"]
    places = [((x - low_x) / (high_x - low_x) * (right - left) + left,
               (y - low_y) / (high_y - low_y) * (bottom - top) + top) for x, y, _ in flat]
    size = own.shape[0]
    canvas = icons.Drawing(size, 1)
    model = np.zeros_like(own)
    for face in faces:
        model |= canvas.inside([(places[i][0] * icons.GRID / size, places[i][1] * icons.GRID / size)
                                for i in face])
    share = in_common(own, model)
    return ([] if share >= MODEL_SHARE else
            [f"has {share:.2f} of its outline in common with its model, needs {MODEL_SHARE}"])


COMMON = [small_file, one_colour, drawn, clear_margin, fills_square, centred, line_width, different]
RULES = {f"ui_{kind}_01": [*COMMON, *([like_model] if kind in ("feather", "burst", "rain") else [])]
         for kind in icons.DRAWINGS}
