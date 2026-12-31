"""Draws one small colour sketch of each of the 24 places on one sheet: sky, land, light and weather,
with a pane, the three gems and a ball in front, to compare the worlds and their colours.

    blender --background --factory-startup --python-exit-code 1 \
        --python tools/assets/preview_places.py -- --out build/previews

The colours, sun, slope and weather come from `daylight` in style.json. The outlines are only signs for
the places. They say nothing about the models.
"""

import argparse
import math
import random
import sys
from pathlib import Path

import bpy

sys.path.insert(0, str(Path(__file__).resolve().parent / "lib"))
import asset_config  # noqa: E402
import blender_tools as tools  # noqa: E402
import colours  # noqa: E402
import daylight  # noqa: E402
from nodes import Shader  # noqa: E402

WIDE, HIGH = 10.0, 16.0  # One sketch.
GAP, LABEL, ACROSS, TITLE = 0.9, 2.5, 8, 2.6
PIXELS = 33  # For each unit.
PAPER, INK, QUIET = "#F3F1EC", "#1B2430", "#5C6673"


class Sheet:
    """Flat shapes on top of each other, each with a colour and an opacity at every corner."""

    def __init__(self):
        self.points, self.faces, self.paint, self.level = [], [], [], 0
        self.at, self.clip = (0, 0), False

    def shape(self, points, colour, opacity=1.0):
        """One outline. colour and opacity may be lists, one for each point."""
        many = isinstance(colour, list)
        alphas = opacity if isinstance(opacity, list) else [opacity] * len(points)
        corners = [(x, y, *colours.rgb(colour[n] if many else colour), alphas[n])
                   for n, (x, y) in enumerate(points)]
        if self.clip:
            corners = cut(corners)
        if len(corners) < 3:
            return
        self.level += 1
        first = len(self.points)
        self.points += [(self.at[0] + c[0], self.at[1] + c[1], self.level * 0.001) for c in corners]
        self.paint.append([c[2:] for c in corners])
        self.faces.append(tuple(range(first, first + len(corners))))

    def round(self, x, y, wide, high, colour, opacity=1.0, start=0, end=360, sides=28):
        steps = [math.radians(start + (end - start) * k / sides) for k in range(sides + (end - start < 360))]
        self.shape([(x + wide * math.cos(a), y + high * math.sin(a)) for a in steps], colour, opacity)

    def soft(self, x, y, wide, high, colour, opacity, sides=20):
        """Strong in the middle, nothing at the edge."""
        for k in range(sides):
            a, b = k * math.tau / sides, (k + 1) * math.tau / sides
            self.shape([(x, y), (x + wide * math.cos(a), y + high * math.sin(a)),
                        (x + wide * math.cos(b), y + high * math.sin(b))], colour, [opacity, 0, 0])

    def ring(self, x, y, outer, inner, colour, opacity=1.0, sides=48):
        for k in range(sides):
            a, b = k * math.tau / sides, (k + 1) * math.tau / sides
            self.shape([(x + r * math.cos(t), y + r * math.sin(t))
                        for r, t in ((outer, a), (outer, b), (inner, b), (inner, a))], colour, opacity)

    def line(self, a, b, wide, colour, opacity=1.0):
        dx, dy = b[0] - a[0], b[1] - a[1]
        long = math.hypot(dx, dy) or 1
        nx, ny = -dy / long * wide / 2, dx / long * wide / 2
        self.shape([(a[0] + nx, a[1] + ny), (a[0] - nx, a[1] - ny), (b[0] - nx, b[1] - ny),
                    (b[0] + nx, b[1] + ny)], colour, opacity)


def cut(corners):
    """Cuts an outline at the four sides of the sketch, with the colours in between."""
    for axis, limit, keep in ((0, 0.0, 1), (0, WIDE, -1), (1, 0.0, 1), (1, HIGH, -1)):
        result = []
        for n, now in enumerate(corners):
            before = corners[n - 1]
            in_now, in_before = keep * (now[axis] - limit) >= 0, keep * (before[axis] - limit) >= 0
            if in_now != in_before:
                t = (limit - before[axis]) / (now[axis] - before[axis])
                result.append(tuple(a + (b - a) * t for a, b in zip(before, now)))
            if in_now:
                result.append(now)
        corners = result
    return corners


# --- Things. Each is drawn at (x, y) with size k, in a light and a dark tone. ----------------

def poly(s, x, y, k, points, colour):
    s.shape([(x + k * a, y + k * b) for a, b in points], colour)


def house(s, x, y, k, c, d, e):
    poly(s, x, y, k, [(-.8, 0), (.8, 0), (.8, 1), (0, 1.8), (-.8, 1)], c)
    poly(s, x, y, k, [(.1, 0), (.8, 0), (.8, 1), (.1, 1.7)], d)
    poly(s, x, y, k, [(-1.05, .85), (0, 1.95), (1.05, .85), (1.05, 1.15), (0, 2.3), (-1.05, 1.15)], e)


def fir(s, x, y, k, c, d, e):
    for n in range(3):
        w, b = .75 - .18 * n, .3 + .62 * n
        poly(s, x, y, k, [(-w, b), (w, b), (0, b + 1.1)], c)
        poly(s, x, y, k, [(-w * .55, b + .42), (w * .3, b + .5), (0, b + 1.12)], e)


def mushroom(s, x, y, k, c, d, e):
    poly(s, x, y, k, [(-.18, 0), (.22, 0), (.14, 1.9), (-.12, 1.9)], c)
    s.round(x, y + 1.7 * k, 1.15 * k, .85 * k, e, start=0, end=180)
    s.round(x, y + 1.72 * k, 1.1 * k, .16 * k, "#4FD6B4")


def stilts(s, x, y, k, c, d, e):
    for a in (-.6, 0, .6):
        s.line((x + a * k, y - .1 * k), (x + a * k, y + .9 * k), .09 * k, d)
    house(s, x, y + .8 * k, .75 * k, c, d, e)


def rock(s, x, y, k, c, d, e):
    poly(s, x, y, k, [(-.8, 0), (.9, 0), (.7, 1.2), (.75, 2.3), (.1, 2.7), (-.6, 2.2), (-.5, 1.1)], c)
    poly(s, x, y, k, [(.15, 0), (.9, 0), (.7, 1.2), (.75, 2.3), (.1, 2.7), (.3, 1.3)], d)


def spire(s, x, y, k, c, d, e):
    poly(s, x, y, k, [(-.7, 0), (.7, 0), (.25, 1.6), (.1, 2.9), (-.2, 1.5)], c)
    poly(s, x, y, k, [(.1, 0), (.7, 0), (.25, 1.6), (.1, 2.9)], d)


def floating(s, x, y, k, c, d, e):
    poly(s, x, y + k, k, [(-1, .1), (-.6, .9), (.2, 1), (.9, .5), (1, -.3), (.3, -.9), (-.7, -.6)], c)
    poly(s, x, y + k, k, [(.2, 1), (.9, .5), (1, -.3), (.3, -.9), (.1, -.1)], d)


def wheel(s, x, y, k, c, d, e):
    poly(s, x, y, k, [(-.45, 0), (.45, 0), (.3, 2.6), (-.3, 2.6)], c)
    for n in range(10):
        a = n * math.tau / 10
        s.line((x, y + 2.3 * k), (x + 1.12 * k * math.cos(a), y + 2.3 * k + 1.12 * k * math.sin(a)),
               .3 * k, e)
    s.round(x, y + 2.3 * k, .95 * k, .95 * k, e)
    s.round(x, y + 2.3 * k, .55 * k, .55 * k, d)


def gate(s, x, y, k, c, d, e):
    poly(s, x, y, k, [(-1.1, 0), (-.7, 0), (-.7, 2.1), (-1.1, 2.1)], c)
    poly(s, x, y, k, [(.7, 0), (1.1, 0), (1.1, 2.1), (.7, 2.1)], d)
    poly(s, x, y, k, [(-1.25, 2.1), (1.25, 2.1), (1.2, 2.55), (-1.2, 2.5)], c)


def coral(s, x, y, k, c, d, e):
    for a, b, w in ((-.7, 1.5, .2), (-.25, 2.3, .26), (.3, 1.9, .24), (.8, 1.3, .18)):
        s.line((x, y), (x + a * k, y + b * k), w * k, c)
        s.round(x + a * k, y + b * k, w * k, w * k, e)


def crystal(s, x, y, k, c, d, e):
    for a, b, w in ((-.6, 1.4, .3), (.55, 1.7, .3), (0, 2.6, .4)):
        poly(s, x, y, k, [(a * .4 - w, 0), (a * .4 + w, 0), (a + w * .7, b * .8), (a, b), (a - w * .7, b * .75)], c)
        poly(s, x, y, k, [(a * .4, 0), (a * .4 + w, 0), (a + w * .7, b * .8), (a, b)], e)


def dome(s, x, y, k, c, d, e):
    for a in (-.7, -.25, .25, .7):
        s.line((x + a * k, y), (x + a * k, y + 1.2 * k), .16 * k, c)
    poly(s, x, y, k, [(-1, 1.15), (1, 1.15), (1, 1.4), (-1, 1.4)], e)
    s.round(x, y + 1.4 * k, .85 * k, .95 * k, d, start=0, end=180)


def folded(s, x, y, k, c, d, e):
    for n in range(4):
        w = .85 - .13 * n
        poly(s, x, y + .7 * n * k, k, [(-w, 0), (0, .1), (0, .62), (-w * .8, .5)], c)
        poly(s, x, y + .7 * n * k, k, [(w, 0), (0, .1), (0, .62), (w * .8, .5)], d)
        poly(s, x, y + .7 * n * k, k, [(-w * 1.2, .5), (0, .82), (w * 1.2, .5), (0, .6)], e)
    s.round(x - .3 * k, y + 1 * k, .1 * k, .13 * k, "#FFC98A")


def willow(s, x, y, k, c, d, e):
    s.line((x, y), (x + .1 * k, y + 2 * k), .3 * k, d)
    s.round(x, y + 2.1 * k, 1.15 * k, .8 * k, c)
    for n in range(9):
        a = -1.05 + n * .26
        s.line((x + a * k, y + 2.1 * k), (x + a * 1.08 * k, y + (.5 + .35 * (n % 3)) * k), .13 * k,
               c if n % 2 else e)


def tent(s, x, y, k, c, d, e):
    poly(s, x, y, k, [(-.9, 0), (.9, 0), (.8, 1), (-.8, 1)], c)
    for n in range(0, 4, 2):
        poly(s, x, y, k, [(-.9 + .45 * n, 0), (-.45 + .45 * n, 0), (-.4 + .4 * n, 1), (-.8 + .4 * n, 1)], e)
    poly(s, x, y, k, [(-1.1, .95), (1.1, .95), (.12, 1.9), (0, 2.6), (-.12, 1.9)], c)
    poly(s, x, y, k, [(.1, .95), (1.1, .95), (.12, 1.9), (0, 2.6)], d)


def hive(s, x, y, k, c, d, e):
    for n, w in enumerate((.95, 1, .85, .6, .3)):
        s.round(x, y + (.3 + .45 * n) * k, w * k, .3 * k, e if n % 2 else c)
    s.round(x, y + .5 * k, .22 * k, .28 * k, d)


def flower(s, x, y, k, c, d, e):
    s.line((x, y), (x, y + 1.6 * k), .1 * k, d)
    for n in range(7):
        a = n * math.tau / 7
        s.round(x + .32 * k * math.cos(a), y + 1.7 * k + .32 * k * math.sin(a), .22 * k, .22 * k, e)
    s.round(x, y + 1.7 * k, .2 * k, .2 * k, c)


def butte(s, x, y, k, c, d, e):
    poly(s, x, y, k, [(-1.3, 0), (1.3, 0), (.95, 1), (.9, 2.2), (-.8, 2.3), (-.95, 1)], c)
    poly(s, x, y, k, [(.1, 0), (1.3, 0), (.95, 1), (.9, 2.2), (.2, 2.25)], d)
    for b in (.8, 1.4, 1.9):
        poly(s, x, y, k, [(-.95, b), (.92, b - .04), (.92, b + .1), (-.93, b + .14)], e)


def dune(s, x, y, k, c, d, e):
    poly(s, x, y, k, [(-2.4, 0), (-1, .7), (.1, 1.25), (.5, .7), (2.6, 0)], c)
    poly(s, x, y, k, [(.1, 1.25), (.5, .7), (2.6, 0), (-.3, 0), (.2, .6)], d)


def birch(s, x, y, k, c, d, e):
    s.line((x, y), (x + .1 * k, y + 2.7 * k), .16 * k, e)
    for a, b, h in ((-.7, 2.2, 1.1), (.8, 2.5, 1.3), (-.5, 2.8, 1.8), (.5, 2.9, 2)):
        s.line((x + .05 * k, y + h * k), (x + a * k, y + b * k), .07 * k, c)


def mast(s, x, y, k, c, d, e):
    s.line((x - .5 * k, y), (x - .08 * k, y + 3.2 * k), .1 * k, c)
    s.line((x + .5 * k, y), (x + .08 * k, y + 3.2 * k), .1 * k, c)
    for n in range(6):
        w, v, b = .5 - .075 * n, .5 - .075 * (n + 1), .55 * n
        s.line((x - w * k, y + b * k), (x + v * k, y + (b + .55) * k), .06 * k, c)
        s.line((x + w * k, y + b * k), (x - v * k, y + (b + .55) * k), .06 * k, c)
    s.round(x, y + 3.3 * k, .13 * k, .13 * k, "#FF6A5C")


def tower_block(s, x, y, k, c, d, e):
    poly(s, x, y, k, [(-.7, 0), (.7, 0), (.7, 1.8), (-.7, 1.8)], d)
    for n in range(12):
        if n % 5 != 1:
            s.shape([(x + (-.55 + .4 * (n % 3) + a) * k, y + (.2 + .4 * (n // 3) + b) * k)
                     for a, b in ((0, 0), (.2, 0), (.2, .2), (0, .2))], e)
    mast(s, x, y + 1.8 * k, .6 * k, c, d, e)


def hedge(s, x, y, k, c, d, e):
    s.line((x, y), (x, y + 1.2 * k), .15 * k, "#5E4B44")
    for a, b, r in ((-.5, 1.4, .55), (.5, 1.5, .55), (0, 1.9, .65)):
        s.round(x + a * k, y + b * k, r * k, r * k, e)
    poly(s, x, y, k, [(-1.2, 0), (1.2, 0), (1.2, .55), (-1.2, .55)], c)


def shelf(s, x, y, k, c, d, e):
    poly(s, x, y, k, [(-1, 0), (1, 0), (1, 3.6), (-1, 3.6)], c)
    for row in range(4):
        for n in range(7):
            h = .45 + .07 * ((n * 3 + row) % 4)
            tint = (d, e, "#3F5A63")[(n + row) % 3]
            poly(s, x - .88 * k, y + (.12 + .88 * row) * k, k,
                 [(n * .25, 0), (n * .25 + .2, 0), (n * .25 + .2, h), (n * .25, h)], tint)


def palace(s, x, y, k, c, d, e):
    for a, w, h in ((-.6, .3, 1.8), (.6, .3, 2.1), (0, .45, 2.8)):
        poly(s, x, y, k, [(a - w, 0), (a + w, 0), (a + w, h), (a - w, h)], c)
        poly(s, x, y, k, [(a + .05, 0), (a + w, 0), (a + w, h), (a + .05, h)], d)
        poly(s, x, y, k, [(a - w * 1.25, h), (a + w * 1.25, h), (a, h + w * 2.6)], e)
    s.round(x, y, 1.6 * k, .45 * k, "#F3E4E4")


# For each world: far outline, what stands at the sides, and which of its 4 land colours are the
# ground, the light tone, the dark tone and the third tone of that thing.
PICTURES = {
    "w01": ("peaks", (house, fir), (0, 3, 2, 0)), "w02": ("stems", (mushroom,), (0, 1, 3, 2)),
    "w03": ("hills", (stilts,), (0, 1, 2, 2)), "w04": ("cliffs", (rock,), (0, 1, 2, 3)),
    "w05": ("volcano", (spire,), (0, 2, 2, 1)), "w06": ("planet", (floating,), (1, 0, 1, 3)),
    "w07": ("needles", (spire,), (0, 2, 3, 1)), "w08": ("chimneys", (wheel,), (2, 0, 2, 1)),
    "w09": ("mirror", (gate,), (0, 1, 2, 3)), "w10": ("walls", (rock,), (3, 0, 2, 1)),
    "w11": ("reef", (coral,), (0, 1, 3, 2)), "w12": ("heart", (crystal,), (0, 1, 2, 3)),
    "w13": ("steps", (dome,), (0, 2, 0, 1)), "w14": ("roofs", (folded,), (2, 0, 1, 3)),
    "w15": ("hills", (willow,), (0, 2, 3, 1)), "w16": ("tents", (tent,), (0, 1, 2, 3)),
    "w17": ("hills", (hive, flower), (0, 3, 2, 1)), "w18": ("buttes", (butte,), (2, 0, 1, 3)),
    "w19": ("dunes", (dune,), (0, 0, 1, 2)), "w20": ("aurora", (birch,), (0, 2, 3, 0)),
    "w21": ("city", (tower_block,), (2, 1, 0, 3)), "w22": ("trees", (hedge,), (0, 1, 3, 2)),
    "w23": ("lamps", (shelf,), (0, 1, 2, 3)), "w24": ("clouds", (palace,), (0, 1, 3, 2))}


def far_land(s, kind, y, tone, sky, world, rng):
    """The outline at the horizon. tone(n, haze) is a colour of land with haze over it."""
    if kind == "peaks":
        for x, h, w in ((2.0, 3.9, 2.8), (8.0, 4.7, 3.2), (5.2, 2.2, 2.4)):
            s.shape([(x - w, y), (x, y + h), (x + w, y)], tone(0, .30))
            s.shape([(x, y + h), (x + w, y), (x + .1 * w, y), (x + .25, y + h * .5)], tone(0, .35, True))
        for n in range(16):
            fir(s, n * .68, y - .5, .5 + .2 * rng.random(), tone(1, .55), 0, tone(0, .5))
    elif kind in ("hills", "trees", "mirror", "aurora", "stems", "lamps"):
        dark = {"mirror": 1, "aurora": 3, "trees": 1, "stems": 1, "lamps": 1}.get(kind, 3)
        for step, (h, haze) in enumerate(((1.5, .78), (.8, .58))):
            points = [(0, y - .6)] + [(n * .5, y + h * (.55 + .45 * math.sin(n * .55 + step * 2 + rng.random()
                                                                         * .3))) for n in range(21)]
            s.shape(points + [(10, y - .6)], tone(dark, haze))
        if kind == "mirror":
            s.shape([(2.6, y), (5.2, y + 3.4), (8.2, y)], tone(1, .66))
            s.shape([(2.6, y), (5.2, y - 2.9), (8.2, y)], tone(1, .80), .55)
        if kind == "stems":
            for n in range(9):
                x = .4 + n * 1.15
                s.line((x, y - .4), (x, HIGH), .2 + .1 * (n % 3), tone(1, .72))
        if kind == "trees":
            for n in range(9):
                s.round(.5 + n * 1.15, y + .7, .62, .55, tone(2, .45))
        if kind == "lamps":
            for n in range(5):
                for side in (-1, 1):
                    s.soft(5 + side * (.5 + .55 * n), y + .3 + .55 * n, .4 + .22 * n, .4 + .22 * n,
                           world["sun"]["colour"], .75)
        if kind == "aurora":
            for n in range(26):
                x = -.5 + n * .43
                top = 3.4 + 1.2 * math.sin(n * .5)
                low = y + 2 + 1.1 * math.sin(n * .33)
                a, b = "#5FE0A6", "#C86FC0"
                s.shape([(x, low), (x + .45, low + .1), (x + .7, low + top), (x + .25, low + top)],
                        [a, a, b, b], [.55, .55, 0, 0])
    elif kind == "cliffs":
        for x, h, haze in ((3.2, 1.3, .75), (5.0, 2.0, .55), (6.9, 3.0, .35)):
            s.shape([(x, y - .3), (x + .3, y + h), (10, y + h + .5), (10, y - .3)], tone(1, haze))
    elif kind == "volcano":
        for x, h, w in ((2.4, 2.2, 2.2), (7.4, 3.3, 2.9)):
            s.shape([(x - w, y), (x - .4, y + h), (x + .4, y + h), (x + w, y)], tone(3, .3))
            s.shape([(x - .4, y + h), (x + .4, y + h), (x + .1, y + h - 1.2)], tone(1, .1))
            s.soft(x, y + h + .2, 1.5, .8, "#D8683E", .7)
            s.round(x + .5, y + h + 1.7, 1.7, .55, tone(2, .45), .8)
    elif kind == "planet":
        s.round(5.6, y - 3.2, 6.4, 5.6, tone(2, .15))
        s.round(6.6, y - 3.9, 6.0, 5.6, tone(2, .1, True), .8)
        for r in (6.9, 7.5):
            s.shape([(5.6 + r * 1.3 * math.cos(a), y - .6 + r * .22 * math.sin(a) + (5.6 + r * math.cos(a)) * .08)
                     for a in [math.pi * k / 20 for k in range(21)]]
                    + [(5.6 + r * 1.24 * math.cos(a), y - .75 + r * .2 * math.sin(a)
                        + (5.6 + r * math.cos(a)) * .08) for a in [math.pi * k / 20 for k in range(20, -1, -1)]],
                    tone(3, .1), .9)
    elif kind == "needles":
        for n in range(12):
            spire(s, .2 + n * .9, y - .3, .5 + .7 * rng.random(), tone(2, .62), tone(2, .55), 0)
    elif kind == "chimneys":
        for n in range(8):
            x, h = .6 + n * 1.3, 1 + 2.2 * rng.random()
            s.shape([(x - .25, y - .3), (x + .25, y - .3), (x + .17, y + h), (x - .17, y + h)], tone(0, .5))
            s.soft(x + .5, y + h + .5, 1.1, .5, tone(0, .4), .6)
    elif kind == "walls":
        s.shape([(0, y - .5), (0, HIGH), (2.8, HIGH), (3.4, y + 4.4), (4.3, y - .5)], tone(2, .30))
        s.shape([(10, y - .5), (10, HIGH), (7.4, HIGH), (6.6, y + 4), (5.5, y - .5)], tone(0, .35))
        # Far lightning as the slow glow in a cloud, never a bolt.
        for x, up, wide, high in ((4.0, 5.6, 2.0, 1.0), (5.9, 6.0, 2.3, 1.2), (5.0, 5.0, 2.2, .9)):
            s.soft(x, y + up, wide, high, tone(1, .45), .8)
        s.soft(5.1, y + 5.4, 1.9, 1.5, "#E9EDDC", .85)
        s.soft(5.0, y + 5.2, .8, .6, "#FFFFF2", .7)
        for x, up, wide in ((4.3, 4.6, 1.5), (5.8, 4.8, 1.4)):  # The dark underside in front of it.
            s.soft(x, y + up, wide, .45, tone(2, .25), .75)
    elif kind == "reef":
        s.shape([(10, 0), (10, HIGH - 3), (8.6, HIGH - 4.5), (7.5, y + 2), (5.6, y - .4), (5.4, 0)], tone(3, .4))
        for n in range(4):
            s.shape([(1 + n * 1.7, HIGH), (1.7 + n * 1.7, HIGH), (.8 + n * 1.5, y - 1), (-.4 + n * 1.5, y - 1)],
                    "#BDF0F2", [.30, .30, 0, 0])
    elif kind == "heart":
        for side in (-1, 1):
            s.shape([(5, y - .2), (5 + side * 1.9, y + 2.2), (5 + side * 1.5, y + 3.3), (5 + side * .6, y + 3.4),
                     (5, y + 2.7)], tone(3, .05 if side < 0 else .3))
        s.soft(5, y + 1.8, 3.4, 3.2, "#D77A84", .35)
    elif kind == "steps":
        for n in range(4):
            s.shape([(0, y - .6 - .5 * n), (0, y + .5 - .5 * n), (10, y + .2 - .5 * n), (10, y - .9 - .5 * n)],
                    tone(2 if n % 2 else 0, .7 - .15 * n))
            for k in range(6):
                s.round(rng.uniform(0, 10), y + .3 - .5 * n, .05, .05, "#FFD9A0")
    elif kind in ("roofs", "tents", "city", "buttes"):
        for n in range(9):
            x, k = .3 + n * 1.2, .5 + .5 * rng.random()
            if kind == "buttes":
                butte(s, x * 1.3 - 1, y - .3, k * 1.2, tone(0, .6), tone(0, .5, True), tone(1, .6))
            elif kind == "tents":
                tent(s, x, y - .3, k, tone(1 + n % 2, .6), tone(1 + n % 2, .5), tone(3, .6))
            elif kind == "city":
                tower_block(s, x, y - .3, k, tone(1, .6), tone(0, .5), "#C9A27E")
            else:
                folded(s, x, y - .3, k * .8, tone(0, .5), tone(1, .5), tone(3, .5))
    elif kind == "dunes":
        for n, haze in ((0, .8), (1, .6), (2, .4)):
            dune(s, 2 + 3 * n, y - .5 - .3 * n, 1.6 + .3 * n, tone(0, haze), tone(1, haze), 0)
    elif kind == "clouds":
        for n in range(24):
            s.round(rng.uniform(-1, 11), y - .4 - .12 * n + rng.uniform(-.2, .4), 1.6, .55,
                    tone(0 if n % 3 else 3, .55 - .02 * n))


def weather(s, world, rng):
    now = world["weather"]
    kind, colour = now["kind"], now["colour"]
    lean = math.radians(now["direction"])
    dx, dy = math.sin(lean), -math.cos(lean)
    if kind in ("mist", "clouds"):
        for _ in range(10):
            s.soft(rng.uniform(0, 10), rng.uniform(4.5, 9), 3.6, .75, colour, .30)
        return
    drawn = {"none": 0, "lightning": 90, "rain": 80, "sand": 90, "snow": 80, "ash": 60}.get(kind, 34)
    for _ in range(drawn):
        x, y = rng.uniform(0, 10), rng.uniform(0, 16)
        if math.hypot(x - 5, y - 8) < 2.1:
            continue  # Never in front of what is in play.
        k = rng.uniform(.6, 1.3)
        if kind in ("rain", "lightning", "sand"):
            s.line((x, y), (x + dx * k * .7, y + dy * k * .7), .035, colour, .75)
        elif kind == "petals":
            a = rng.uniform(0, 6)
            s.shape([(x, y), (x + .2 * k * math.cos(a), y + .2 * k * math.sin(a)),
                     (x + .13 * k * math.cos(a + 1), y + .13 * k * math.sin(a + 1))], colour, .95)
        elif kind == "bubbles":
            s.ring(x, y, .10 * k, .07 * k, colour, .9, 12)
        else:
            s.round(x, y, .065 * k, .065 * k, colour, .9, sides=8)


def sketch(s, style, key, world, corner):
    s.at, s.clip = corner, True
    rng = random.Random(int(key[1:]))
    sky, haze = world["sky"], world["haze"]["colour"]
    horizon = HIGH * (.5 + math.tan(math.radians(world["slope"])) / math.tan(math.radians(37.5)) / 2)
    middle = horizon + (HIGH - horizon) * .42
    for low, high, a, b in ((0, horizon, haze, sky["horizon"]), (horizon, middle, sky["horizon"], sky["middle"]),
                            (middle, HIGH, sky["middle"], sky["top"])):
        s.shape([(0, low), (WIDE, low), (WIDE, high), (0, high)], [a, a, b, b])
    if world["finish"] == "night" and key not in ("w23",):
        for _ in range(60 if key == "w06" else 26):
            s.round(rng.uniform(0, 10), rng.uniform(horizon + 1, HIGH), .035, .035, "#E8ECFF", .9, sides=6)

    # The sun where it stands in the picture, or its light from the side.
    sun = world["sun"]
    per = HIGH / 2 / math.tan(math.radians(37.5))
    ahead = abs(sun["azimuth"]) < 80
    x = 5 + (per * math.tan(math.radians(sun["azimuth"])) if ahead else 9 * (1 if sun["azimuth"] > 0 else -1))
    y = horizon + (per * math.tan(math.radians(sun["elevation"])) if ahead and sun["elevation"] < 60 else 6)
    seen = -.5 < x < WIDE + .5 and y < HIGH + .5
    if world["hourKind"] == "eclipse":
        s.soft(x, y, 3.6, 3.6, sun["colour"], .5)
        s.round(x, y, .92, .92, "#FFF0DC")
        s.round(x, y, .80, .80, "#140A18")
    elif key not in ("w20", "w23", "w14"):
        s.soft(min(max(x, -1), 11), min(y, HIGH + 1), 6.5, 5.5, sun["colour"], .62 * sun["strength"])
        if seen and key not in ("w13", "w15"):  # Afterglow, and light behind cloud.
            s.round(x, y, .5, .5, colours.between(sun["colour"], "#FFFFFF", .6))

    land = [one["colour"] for one in world["land"]]

    def tone(n, fog, shade=False):
        own = daylight.in_shadow(land[n], world["shadow"]) if shade else land[n]
        return colours.between(own, haze, fog)
    far, things, (ground, light, dark, third) = PICTURES[key]
    far_land(s, far, horizon if horizon > 8.2 else 8.2, tone, sky, world, rng)

    # The land goes towards the middle of the picture, because it slopes like the way.
    if key not in ("w06", "w24"):
        s.shape([(0, 0), (WIDE, 0), (WIDE, 8.1), (0, 8.1)],
                [tone(ground, 0), tone(ground, 0), tone(ground, .75), tone(ground, .75)])
        for n in range(4):  # Broad shadows across it.
            low = .3 + 1.6 * n
            side = -1 if sun["azimuth"] > 0 else 1
            s.shape([(5 + side * 5, low), (5 + side * 5, low + .8), (5 - side * (1 - .5 * n), low + 1.1 - .1 * n)],
                    tone(ground, .15 * n, True), .55)
    if key == "w05":
        s.shape([(3.4, 0), (6.4, 0), (5.7, 3.5), (6.2, 5.6), (5.1, 8), (4.8, 8), (5.1, 5.5), (4.4, 3.4)], tone(1, .05))
    if key == "w04":
        s.shape([(0, 0), (4.6, 0), (4.9, 8), (0, 8)], [tone(0, 0), tone(0, 0), tone(0, .7), tone(0, .7)])
        s.shape([(4.3, 0), (5.0, 0), (5.0, 8), (4.85, 8)], tone(3, .1))
        s.shape([(5.0, 0), (10, 0), (10, 8.1), (5.0, 8.1)], [tone(2, 0), tone(2, 0), tone(2, .7), tone(2, .7)])
    if key in ("w14", "w20"):
        n = 3 if key == "w14" else 1
        s.shape([(3.5, 0), (6.5, 0), (5.9, 3), (5.2, 8), (4.9, 8), (4.7, 3)], [tone(n, 0)] * 3 + [tone(n, .7)] * 2 + [tone(n, .2)])

    for level, (out, base, size, fog) in enumerate(((1.35, 7.35, .55, .60), (2.35, 6.0, 1.0, .33), (4.3, 3.1, 1.95, .06))):
        for side in (-1, 1):
            thing = things[(level + (side > 0)) % len(things)]
            tones = tone(light, fog), tone(dark, fog), tone(third, fog)
            if thing is fir:
                tones = tone(1, fog), tone(1, fog), tone(0, fog)
            if thing is house:
                tones = tone(light, fog), tone(light, fog, True), tone(0, fog)
            if key == "w04" and side < 0:
                if level == 1:
                    rock(s, 1.9, 5.4, .8, tone(1, .4), tone(1, .4, True), 0)
                continue
            if key == "w19":
                dune(s, 5 + side * out * 1.25, base - 1.4, size * 1.05, tones[0], tones[1], 0)
                continue
            up = 1.2 * (rng.random() - .3) * size if key == "w06" else 0
            thing(s, 5 + side * out, base + up, size, *tones)

    weather(s, world, rng)
    play(s, style, world)
    s.clip = False


def play(s, style, world):
    """One pane with its rim, two posts, the three gems and the two kinds of ball."""
    rules = style["daylight"]["play"]
    glass, rim = rules["glass"], rules["rim"][world["finish"]]
    post = colours.between(world["land"][1]["colour"], "#10151C", .55)
    for side in (-1, 1):
        s.line((5 + side * 2.35, 4.4), (5 + side * 2.25, 10.8), .16, post)
        s.line((5 + side * 2.26, 10.4), (5 + side * 1.25, 9.3), .06, post)
    s.round(5, 8, 1.75, 1.75, glass["bodies"]["glass"]["colour"], glass["bodies"]["glass"]["opacity"], sides=48)
    s.shape([(4.0, 6.9), (4.5, 6.6), (6.0, 9.1), (5.5, 9.4)], "#FFFFFF", .22)
    s.ring(5, 8, 1.8, 1.72, glass["darkLine"])
    s.ring(5, 8, 1.72, 1.64, glass["line"])
    rimmed = daylight.rims(style, world)
    for name, x, y, sides, turn in (("amber", 4.35, 8.45, 4, 45), ("jade", 5.75, 8.35, 8, 22), ("star", 4.7, 7.35, 10, 90)):
        def outline(r):
            return [(x + r * (.5 if name == "star" and k % 2 else 1) * math.cos(math.radians(turn + k * 360 / sides)),
                     y + r * (.5 if name == "star" and k % 2 else 1) * math.sin(math.radians(turn + k * 360 / sides)))
                    for k in range(sides)]
        if name in rimmed:
            s.shape(outline(.46), rim)
        s.shape(outline(.38), style["gems"][name]["colour"])
        s.shape(outline(.17), colours.between(style["gems"][name]["colour"], "#FFFFFF", .55))
    for name, x in (("ball", 5.55), ("freeBall", 6.05)):
        ball = rules[name]
        s.round(x, 7.35, .2, .2, ball["dark"])
        r = .165 if name == "ball" else .2 * (1 - ball["darkShare"]) ** .5
        s.round(x, 7.35, r, r, ball["bright"], start=0, end=360 if name == "freeBall" else 180)


def write(text, x, y, size, colour):
    curve = bpy.data.curves.new("text", "FONT")
    curve.body, curve.size = text, size
    s = Shader("ink " + colour)
    curve.materials.append(s.emit(colour))
    obj = bpy.data.objects.new("text", curve)
    obj.location = (x, y, 40)
    bpy.context.scene.collection.objects.link(obj)
    return obj


def wrap(text, most):
    lines = [""]
    for word in text.split():
        if len(lines[-1]) + len(word) + 1 > most and lines[-1]:
            lines.append("")
        lines[-1] = (lines[-1] + " " + word).strip()
    return lines


def main():
    parser = argparse.ArgumentParser(prog="preview_places.py")
    parser.add_argument("--out", type=tools.folder, default=asset_config.REPO / "build" / "previews")
    args = parser.parse_args(tools.script_args())
    style, manifest = asset_config.load()
    asset_config.require_blender(manifest)
    tools.clear_scene()
    worlds = style["daylight"]["worlds"]
    down = math.ceil(len(worlds) / ACROSS)
    wide = ACROSS * (WIDE + GAP) + GAP
    high = down * (HIGH + LABEL + GAP) + GAP + TITLE
    s = Sheet()
    s.shape([(0, 0), (wide, 0), (wide, high), (0, high)], PAPER)
    for n, (key, world) in enumerate(worlds.items()):
        x = GAP + (n % ACROSS) * (WIDE + GAP)
        y = high - TITLE - GAP - (n // ACROSS + 1) * (HIGH + LABEL + GAP) + LABEL + GAP
        sketch(s, style, key, world, (x, y))
        write(f"{key}  {wrap(world['place'], 34)[0]}", x, y - .75, .62, INK)
        kind = {"none": "clear air", "clouds": "drifting clouds"}.get(world["weather"]["kind"], world["weather"]["kind"])
        write(f"{world['hour']}, {kind}", x, y - 1.42, .5, QUIET)
        write(f"{world['view']}", x, y - 2.02, .5, QUIET)
    write("The 24 places: sky, land, light and weather", GAP, high - 1.75, 1.25, INK)
    write("Colour sketches from style.json. The outlines are signs for the places, not models.", 38, high - 1.7, .75, QUIET)

    mesh = bpy.data.meshes.new("sheet")
    mesh.from_pydata(s.points, [], s.faces)
    paint = [v for face in s.paint for corner in face for v in corner]
    mesh.attributes.new("paint", "FLOAT_COLOR", "CORNER").data.foreach_set("color", paint)
    shader = Shader("paint")
    mesh.materials.append(shader.emit(shader.attribute("paint"), shader.attribute("paint", "Alpha")))
    scene = bpy.context.scene
    scene.collection.objects.link(bpy.data.objects.new("sheet", mesh))
    camera = bpy.data.cameras.new("above")
    camera.type, camera.ortho_scale, camera.clip_end = "ORTHO", wide, 200
    obj = bpy.data.objects.new("above", camera)
    obj.location = (wide / 2, high / 2, 100)
    scene.collection.objects.link(obj)
    scene.camera = obj
    scene.render.engine = "CYCLES"
    scene.cycles.samples, scene.cycles.use_denoising, scene.cycles.use_adaptive_sampling = 48, False, False
    scene.cycles.max_bounces, scene.cycles.transparent_max_bounces = 0, 128
    scene.display_settings.display_device = "sRGB"
    scene.view_settings.view_transform = "Raw"
    scene.render.dither_intensity = 0
    scene.render.image_settings.file_format, scene.render.image_settings.color_mode = "PNG", "RGB"
    scene.render.resolution_x, scene.render.resolution_y = round(wide * PIXELS), round(high * PIXELS)
    args.out.mkdir(parents=True, exist_ok=True)
    scene.render.filepath = str(args.out / "places.png")
    bpy.ops.render.render(write_still=True)
    print(f"picture: {scene.render.filepath}")


if __name__ == "__main__":
    main()
