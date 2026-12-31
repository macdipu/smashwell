"""Stand-in shapes of the snow village for the concept picture of w01. They are no assets: T062 makes
those. Metres, x to the right, y ahead over the ground and z up. Needs numpy only.
"""

import math
import random

import numpy as np

SLOPE = math.radians(5)
BELOW = 7.0  # From the way down to the floor of the valley.


class Shape:
    """Points and faces with one colour and one kind of surface for each face."""

    def __init__(self):
        self.points, self.faces, self.colours, self.kinds, self.smooth = [], [], [], [], []

    def add(self, points, faces, colour, kind="plain", smooth=False):
        first = len(self.points)
        self.points += [tuple(map(float, p)) for p in points]
        for n, face in enumerate(faces):
            self.faces.append(tuple(first + i for i in face))
            self.colours.append(colour[n] if isinstance(colour, list) else colour)
            self.kinds.append(kind)
            self.smooth.append(smooth)

    def join(self, other, turn=0.0, at=(0, 0, 0), scale=1.0):
        c, s = math.cos(turn) * scale, math.sin(turn) * scale
        first = len(self.points)
        self.points += [(c * x - s * y + at[0], s * x + c * y + at[1], z * scale + at[2])
                        for x, y, z in other.points]
        self.faces += [tuple(first + i for i in f) for f in other.faces]
        self.colours += other.colours
        self.kinds += other.kinds
        self.smooth += other.smooth

    def triangles(self):
        return sum(len(f) - 2 for f in self.faces)

    # Simple solids.
    def box(self, low, high, colour, kind="plain", taper=0.0):
        (a, b, c), (d, e, f) = low, high
        t = taper
        points = [(a, b, c), (d, b, c), (d, e, c), (a, e, c),
                  (a + t, b + t, f), (d - t, b + t, f), (d - t, e - t, f), (a + t, e - t, f)]
        self.add(points, [(0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7), (4, 5, 6, 7)],
                 colour, kind)

    def rod(self, start, end, radius, colour, kind="wood", sides=7, thin=None):
        a, b = np.array(start, float), np.array(end, float)
        way = (b - a) / np.linalg.norm(b - a)
        side = np.cross(way, (0, 0, 1) if abs(way[2]) < 0.9 else (1, 0, 0))
        side /= np.linalg.norm(side)
        up = np.cross(way, side)
        points = []
        for centre, r in ((a, radius), (b, radius if thin is None else thin)):
            points += [centre + r * (math.cos(k * math.tau / sides) * side
                                     + math.sin(k * math.tau / sides) * up) for k in range(sides)]
        faces = [(k, sides + k, sides + (k + 1) % sides, (k + 1) % sides) for k in range(sides)]
        self.add(points, [f[::-1] for f in faces] + [tuple(range(sides, 2 * sides))[::-1]],
                 colour, kind, smooth=False)

    def rope(self, start, end, radius, colour, sag=0.1, steps=6):
        a, b = np.array(start, float), np.array(end, float)
        points = [a + (b - a) * k / steps - (0, 0, sag * 4 * (k / steps) * (1 - k / steps))
                  for k in range(steps + 1)]
        for one, two in zip(points, points[1:]):
            self.rod(one, two, radius, colour, "rope", sides=5)

    def lathe(self, outline, colour, kind="plain", sides=12, at=(0, 0, 0), smooth=True, wave=None):
        """outline: (radius, height) from bottom to top."""
        points, faces = [], []
        for r, z in outline:
            for k in range(sides):
                turn = k * math.tau / sides
                w = 1 if wave is None else wave(k, z)
                points.append((at[0] + r * w * math.cos(turn), at[1] + r * w * math.sin(turn),
                               at[2] + z))
        for n in range(len(outline) - 1):
            for k in range(sides):
                i, j = n * sides + k, n * sides + (k + 1) % sides
                faces.append((i, j, j + sides, i + sides))
        self.add(points, faces, colour, kind, smooth)


class Noise:
    """Smooth random hills between -1 and 1, the same for the same seed."""

    def __init__(self, seed):
        self.table = np.random.default_rng(seed).uniform(-1, 1, (64, 64))

    def __call__(self, x, y):
        x, y = np.asarray(x, float), np.asarray(y, float)
        i, j = np.floor(x).astype(int), np.floor(y).astype(int)
        u, v = x - i, y - j
        u, v = u * u * (3 - 2 * u), v * v * (3 - 2 * v)
        t = self.table
        a, b = t[i % 64, j % 64], t[(i + 1) % 64, j % 64]
        c, d = t[i % 64, (j + 1) % 64], t[(i + 1) % 64, (j + 1) % 64]
        return (a + (b - a) * u) * (1 - v) + (c + (d - c) * u) * v


def rise(low, high, x):
    t = np.clip((np.asarray(x, float) - low) / (high - low), 0, 1)
    return t * t * (3 - 2 * t)


def tone(colour, change):
    return tuple(min(max(v * (1 + change), 0), 1) for v in colour)


# --- Land --------------------------------------------------------------------------

HILLS = Noise(6001)
POND = (-3.5, 19.2, 2.1, 3.0)  # Middle x and y, half the width and half the length.
POND_Z = -math.tan(SLOPE) * POND[1] - BELOW - 0.15


def lane(y):
    """Where the trodden lane is, as x."""
    return 1.6 * np.sin(np.asarray(y, float) * 0.075 + 0.6) + 0.02 * np.asarray(y, float) * np.sin(
        np.asarray(y, float) * 0.021)


def floor(x, y):
    """The height of the snow."""
    x, y = np.asarray(x, float), np.asarray(y, float)
    base = -np.tan(SLOPE) * y - BELOW
    wide = 11 + 0.10 * y
    out = np.maximum(np.abs(x) - wide, 0)
    sides = 0.42 * out + 0.0035 * out ** 2
    sides = np.minimum(sides, 60 + 0.1 * out)
    bumps = 0.55 * HILLS(x * 0.11 + 7, y * 0.11) + 0.22 * HILLS(x * 0.31, y * 0.31 + 9)
    bumps += 2.2 * rise(5, 30, out) * HILLS(x * 0.045, y * 0.045 + 3)
    away = np.abs(x - lane(y))
    groove = -0.24 * (1 - rise(0.55, 1.55, away)) + 0.10 * np.exp(-((away - 1.75) / 0.5) ** 2)
    land = base + sides + bumps * rise(0.8, 3.0, away) + groove
    # The pond lies level in the sloping snow, with a soft bank around it.
    px, py, wide, long = POND
    out = np.hypot((x - px) / wide, (y - py) / long)
    return land + (POND_Z - 0.16 - land) * (1 - rise(0.95, 2.1, out))


def on_pond(x, y, share=1.0):
    """Whether a place is on the ice, or for a larger share also on its bank."""
    px, py, wide, long = POND
    return math.hypot((x - px) / wide, (y - py) / long) < 1.12 * share


def ground(colours):
    shape = Shape()
    rows = [3.0]
    while rows[-1] < 330:
        rows.append(rows[-1] + 0.62 + 0.020 * rows[-1] + 0.00012 * rows[-1] ** 2)
    across = 56
    spread = np.linspace(-1, 1, across + 1)
    points = []
    for y in rows:
        half = 11 + 0.62 * y
        near = lane(y)
        # Closer together at the lane, which is the smallest shape of the land.
        u = np.sign(spread) * (0.25 * np.abs(spread) + 0.75 * np.abs(spread) ** 2.1)
        x = near * (1 - np.abs(spread)) + u * half
        points += list(zip(x, np.full_like(x, y), floor(x, y)))
    wide = across + 1
    faces = [(r * wide + k, r * wide + k + 1, (r + 1) * wide + k + 1, (r + 1) * wide + k)
             for r in range(len(rows) - 1) for k in range(across)]
    shape.add(points, faces, colours["snow"], "snow", smooth=True)
    return shape


def pond():
    shape, count = Shape(), 40
    px, py, wide, long = POND
    ring = [(px + 1.12 * wide * math.cos(k * math.tau / count),
             py + 1.12 * long * math.sin(k * math.tau / count), POND_Z) for k in range(count)]
    shape.add(ring, [tuple(range(count))], (0.62, 0.77, 0.87), "ice")
    return shape


# (x, y, height of the top over the horizon, steepness, turn of its ridges)
PEAKS = [(66, 470, 176, 1.30, 0.4), (112, 455, 128, 1.15, 1.9), (24, 520, 116, 1.12, 2.6),
         (-78, 505, 138, 1.22, 1.1), (-128, 470, 166, 1.25, 0.2), (-34, 545, 98, 1.0, 0.9),
         (176, 480, 150, 1.2, 2.2), (-200, 480, 130, 1.1, 1.4)]


def peaks(colours, seed=6101):
    """High mountains as one land of ridges, coloured by how steep each face is."""
    shape, hills = Shape(), Noise(seed)
    xs, ys = np.linspace(-250, 250, 92), np.linspace(330, 570, 36)
    x, y = np.meshgrid(xs + 0.0, ys)
    x = x + 1.6 * hills(x * 0.21, y * 0.21)
    y = y + 2.0 * hills(x * 0.19 + 11, y * 0.19)
    z = np.full_like(x, -60.0)
    for px, py, top, steep, turn in PEAKS:
        dx, dy = x - px, y - py
        away, angle = np.hypot(dx, dy), np.arctan2(dy, dx)
        ridges = 1 + 0.30 * np.abs(np.sin(2.5 * angle + turn)) + 0.13 * np.abs(
            np.sin(5.5 * angle + 2 * turn + away * 0.02))
        z = np.maximum(z, top - steep * away * ridges + 0.0025 * away ** 2)
    high = rise(-40, 60, z)
    z = z + high * (7.0 * np.abs(hills(x * 0.05, y * 0.05)) + 3.6 * hills(x * 0.13 + 5, y * 0.13)
                    + 1.8 * hills(x * 0.29, y * 0.29))
    points = np.stack([x, y, z], -1).reshape(-1, 3)
    # How flat the land is over 3 faces, so that rock comes in whole sides and not in specks.
    soft = z.copy()
    for _ in range(2):
        soft[1:-1, 1:-1] = (soft[:-2, 1:-1] + soft[2:, 1:-1] + soft[1:-1, :-2] + soft[1:-1, 2:]
                            + 2 * soft[1:-1, 1:-1]) / 6
    along_y, along_x = np.gradient(soft, ys, xs)
    flat = (1 / np.sqrt(1 + along_x ** 2 + along_y ** 2)).ravel()
    wide, faces, paint = len(xs), [], []
    rock, snow = colours["rock"], colours["snow"]
    for r in range(len(ys) - 1):
        for k in range(wide - 1):
            a, b, c, d = r * wide + k, r * wide + k + 1, (r + 1) * wide + k + 1, (r + 1) * wide + k
            pairs = ((a, b, c), (a, c, d)) if (r + k) % 2 else ((a, b, d), (b, c, d))
            for face in pairs:
                p = points[list(face)]
                up = flat[list(face)].mean()
                if p[:, 2].max() < -45:
                    continue
                at = p.mean(0)
                # Bare rock in long bands down the steep sides, with snow between them.
                bare = (up + 0.15 * hills(at[0] * 0.050 + at[1] * 0.02, at[2] * 0.014)
                        + 0.04 * hills(at[0] * 0.14, at[2] * 0.04))
                faces.append(face)
                share = float(1 - rise(0.485, 0.565, bare))
                own = tone(rock, 0.18 * hills(at[0] * 0.3, at[2] * 0.3))
                paint.append(tuple(a + (b - a) * share for a, b in zip(snow, own)))
    shape.add(points, faces, paint, "far")
    return shape


# --- Things ------------------------------------------------------------------------

def fir(rng, colours, height, tiers=5, sides=9, snowy=1.0):
    shape = Shape()
    green = tone(colours["firs"], rng.uniform(-0.12, 0.22))
    shape.rod((0, 0, -0.6), (0, 0, height * 0.25), 0.035 * height, tone(colours["wood"], -0.35),
              sides=5)
    wide = height * rng.uniform(0.21, 0.26)
    for n in range(tiers):
        share = n / tiers
        low = height * (0.12 + 0.80 * share)
        top = low + height * (0.36 - 0.17 * share)
        radius = wide * (1 - share) ** 0.85 + 0.03 * height
        start = rng.uniform(0, math.tau)
        for layer, (size, lift, colour, kind) in enumerate((
                (1.0, 0.0, green, "leaves"), (0.86, 0.022 * height, colours["snow"], "snow"))):
            if layer and tiers < 4 and n == 0:
                continue
            count = sides * 2 if tiers > 3 else sides
            ring = []
            for k in range(count):
                tip = k % 2 == 0
                r = radius * size * (1.0 if tip else 0.74) * rng.uniform(0.93, 1.07)
                if layer:
                    r *= rng.uniform(0.80, 1.03) * snowy
                drop = (-0.028 if tip else 0.012) * height * (1 - 0.6 * layer)
                a = start + k * math.tau / count
                ring.append((r * math.cos(a), r * math.sin(a), low + lift + drop + (
                    (radius - r) / radius * (top - low) * 0.9 if layer else 0)))
            ring.append((0, 0, top + (0.012 * height if layer else 0)))
            shape.add(ring, [(k, (k + 1) % count, count) for k in range(count)], colour, kind)
    return shape


def snow_roof(shape, width, depth, wall, ridge, colours, rng, thick=0.42):
    """A gable roof with its ridge along y: boards below and a soft thick layer of snow on it."""
    half, over = width / 2 + 0.75, 0.65
    board = tone(colours["wood"], -0.42)
    drop = ridge / (width / 2) * 0.75
    for side in (-1, 1):
        lines = [(0, wall + ridge), (side * half, wall - drop)]
        points = [(x, y, z + t) for y in (-depth / 2 - over, depth / 2 + over)
                  for x, z in lines for t in (0, 0.14)]
        faces = [(0, 2, 6, 4), (1, 5, 7, 3), (2, 3, 7, 6), (0, 1, 3, 2), (4, 6, 7, 5)]
        shape.add(points, faces if side > 0 else [f[::-1] for f in faces], board, "wood")
    # The outline of the snow, from one edge of the roof over the ridge to the other.
    outline = []
    for share in (-1.02, -1.045, -1.01, -0.9, -0.7, -0.45, -0.2, 0, 0.2, 0.45, 0.7, 0.9, 1.01, 1.045,
                  1.02):
        away = min(abs(share), 1.0)
        base = wall + ridge - (ridge + drop) * away + 0.14
        depth_of = thick * (1.0 - 0.10 * away) if abs(share) < 0.95 else 0
        lift = {1.02: -0.06, 1.045: 0.45 * thick, 1.01: 0.85 * thick}.get(abs(share), depth_of)
        soft = 0.10 * math.exp(-(share / 0.12) ** 2)  # The ridge is round.
        outline.append((share * half, base + lift - soft))
    rows = 9
    points = []
    for r in range(rows):
        y = (r / (rows - 1) - 0.5) * (depth + 2 * over + 0.16)
        end = r in (0, rows - 1)
        for n, (x, z) in enumerate(outline):
            low = wall + ridge - (ridge + drop) * min(abs(x) / half, 1.0) + 0.14
            soft = 0 if end or n in (0, len(outline) - 1) else rng.uniform(-0.05, 0.05)
            points.append((x * (0.985 if end else 1), y, low + (z - low) * (0.62 if end else 1)
                           + soft))
    wide = len(outline)
    faces = [(r * wide + k, r * wide + k + 1, (r + 1) * wide + k + 1, (r + 1) * wide + k)
             for r in range(rows - 1) for k in range(wide - 1)]
    shape.add(points, faces, colours["snow"], "snow", smooth=True)
    for r, turn in ((0, False), (rows - 1, True)):
        ring = [r * wide + k for k in range(wide)]
        own = [points[i] for i in ring]
        low = [(p[0], p[1], wall + ridge - (ridge + drop) * min(abs(p[0]) / half, 1.0) + 0.12)
               for p in own]
        quads = [(k, wide + k, wide + k + 1, k + 1) for k in range(wide - 1)]
        shape.add(own + low, quads if not turn else [q[::-1] for q in quads], colours["snow"], "snow",
                  smooth=False)


def house(rng, colours, width=5.2, depth=6.4, wall=3.0, ridge=2.5, trim="#3E6473", balcony=True):
    """The front with the gable looks to -y, towards the player."""
    shape = Shape()
    wood = tone(colours["wood"], rng.uniform(-0.12, 0.14))
    dark, stone = tone(wood, -0.38), tone(colours["rock"], -0.12)
    trim = tuple(int(trim[i:i + 2], 16) / 255 for i in (1, 3, 5))
    w, d = width / 2, depth / 2
    shape.box((-w - 0.1, -d - 0.1, -2.5), (w + 0.1, d + 0.1, 0.55), stone, "rock")
    # Logs: each course bulges out.
    courses = 7
    for n in range(courses):
        low, high = 0.55 + n * (wall - 0.55) / courses, 0.55 + (n + 1) * (wall - 0.55) / courses
        mid, out = (low + high) / 2, 0.08
        for a, b, nx, ny in (((-w, -d), (w, -d), 0, -1), ((w, -d), (w, d), 1, 0),
                             ((-w, d), (-w, -d), -1, 0)):
            points = [(a[0], a[1], low), (b[0], b[1], low),
                      (b[0] + nx * out, b[1] + ny * out, mid), (a[0] + nx * out, a[1] + ny * out, mid),
                      (b[0], b[1], high), (a[0], a[1], high)]
            shape.add(points, [(0, 1, 2, 3), (3, 2, 4, 5)], tone(wood, rng.uniform(-0.07, 0.07)),
                      "wood")
    for x in (-w, w):
        shape.box((x - 0.14, -d - 0.14, 0.4), (x + 0.14, -d + 0.14, wall), dark, "wood")
    # The gable, of upright boards.
    boards = 10
    for n in range(boards):
        a, b = -w + n * width / boards, -w + (n + 1) * width / boards
        top = [wall + ridge * (1 - abs(x) / w) for x in (a, b)]
        y = -d - (0.03 if n % 2 else 0.0)
        shape.add([(a, y, wall), (b, y, wall), (b, y, top[1]), (a, y, top[0])], [(0, 1, 2, 3)],
                  tone(wood, 0.10 + rng.uniform(-0.06, 0.06)), "wood")
    shape.add([(-w, d, wall), (w, d, wall), (0, d, wall + ridge)], [(1, 0, 2)], wood, "wood")
    shape.box((-w - 0.05, -d - 0.16, wall - 0.12), (w + 0.05, -d, wall + 0.1), dark, "wood")

    def window(x, z, wide, high, shutters=True):
        y = -d - 0.1
        glass = (0.20, 0.29, 0.42)
        shape.box((x - wide / 2 - 0.09, y - 0.06, z - 0.09), (x + wide / 2 + 0.09, y, z + high + 0.09),
                  tone(colours["cream"], -0.04), "plain")
        shape.box((x - wide / 2, y - 0.08, z), (x + wide / 2, y - 0.02, z + high), glass, "window")
        for a, b, c, e in ((x - 0.03, z, x + 0.03, z + high),
                           (x - wide / 2, z + high * 0.55, x + wide / 2, z + high * 0.55 + 0.05)):
            shape.box((a, y - 0.11, b), (c, y - 0.05, e), colours["cream"], "plain")
        if shutters:
            for side in (-1, 1):
                a = x + side * (wide / 2 + 0.30)
                shape.box((a - 0.19, y - 0.09, z - 0.05), (a + 0.19, y - 0.02, z + high + 0.05), trim,
                          "wood")
        shape.box((x - wide / 2 - 0.15, y - 0.24, z - 0.17), (x + wide / 2 + 0.15, y, z - 0.05),
                  colours["snow"], "snow")

    window(-width * 0.25, 1.25, 0.72, 0.95)
    window(0, wall + ridge * 0.22, 0.66, 0.8)
    x = width * 0.24
    shape.box((x - 0.55, -d - 0.16, 0.5), (x + 0.55, -d - 0.04, 2.45), dark, "wood")
    shape.box((x - 0.43, -d - 0.2, 0.5), (x + 0.43, -d - 0.1, 2.32), trim, "wood")
    shape.box((x - 0.9, -d - 1.0, 0.1), (x + 0.9, -d, 0.5), colours["snow"], "snow", 0.12)
    # Windows on the long sides.
    for side in (-1, 1):
        for y in (-depth * 0.2, depth * 0.18):
            a = side * w
            low, high = sorted((a + side * 0.02, a + side * 0.14))
            shape.box((low, y - 0.5, 1.2), (high, y + 0.5, 2.3), colours["cream"])
            low, high = sorted((a + side * 0.02, a + side * 0.17))
            shape.box((low, y - 0.38, 1.3), (high, y + 0.38, 2.2), (0.20, 0.29, 0.42), "window")
    if balcony:
        z = wall + 0.1
        shape.box((-w * 0.85, -d - 1.0, z - 0.12), (w * 0.85, -d, z), dark, "wood")
        for n in range(9):
            a = -w * 0.83 + n * w * 1.66 / 8
            shape.box((a - 0.05, -d - 1.0, z), (a + 0.05, -d - 0.92, z + 0.62), wood, "wood")
        shape.box((-w * 0.87, -d - 1.05, z + 0.6), (w * 0.87, -d - 0.87, z + 0.7), dark, "wood")
        shape.box((-w * 0.87, -d - 1.08, z + 0.7), (w * 0.87, -d - 0.84, z + 0.84), colours["snow"],
                  "snow", 0.04)
    snow_roof(shape, width, depth, wall, ridge, colours, rng)
    if balcony:
        icicles(shape, width, depth, wall, ridge, rng)
    cx, cy = width * 0.24, depth * 0.16
    top = wall + ridge + 0.75
    shape.box((cx - 0.34, cy - 0.34, wall), (cx + 0.34, cy + 0.34, top), stone, "rock")
    shape.box((cx - 0.44, cy - 0.44, top), (cx + 0.44, cy + 0.44, top + 0.14), tone(stone, -0.2),
              "rock")
    shape.lathe([(0.46, 0), (0.48, 0.12), (0.36, 0.27), (0.02, 0.34)], colours["snow"], "snow", 8,
                (cx, cy, top + 0.13))
    return shape, (cx, cy, top + 0.4)


def tower(rng, colours):
    shape = Shape()
    cream, dark = tone(colours["cream"], -0.05), tone(colours["wood"], -0.3)
    shape.box((-1.7, -1.7, -3), (1.7, 1.7, 1.0), tone(colours["rock"], -0.1), "rock", 0.1)
    shape.box((-1.5, -1.5, 1.0), (1.5, 1.5, 8.2), cream, "plain", 0.08)
    shape.box((-1.65, -1.65, 8.1), (1.65, 1.65, 8.4), dark, "wood")
    shape.box((-1.75, -1.75, 8.4), (1.75, 1.75, 8.55), colours["snow"], "snow", 0.1)
    for x in (-1.25, 1.25):
        for y in (-1.25, 1.25):
            shape.box((x - 0.17, y - 0.17, 8.4), (x + 0.17, y + 0.17, 10.6), dark, "wood")
    shape.box((-0.95, -0.95, 8.4), (0.95, 0.95, 10.4), tone(dark, -0.5), "wood")
    shape.lathe([(0.60, 0), (0.52, 0.2), (0.40, 0.55), (0.22, 0.85), (0.0, 0.95)],
                (0.62, 0.50, 0.30), "plain", 10, (0, -1.15, 9.1))
    shape.box((-1.75, -1.75, 10.5), (1.75, 1.75, 10.8), dark, "wood")
    onion = [(1.55, 0), (1.9, 0.5), (2.05, 1.1), (1.8, 1.8), (1.2, 2.5), (0.62, 3.1), (0.3, 3.7),
             (0.12, 4.6), (0.02, 5.6)]
    shape.lathe(onion, (0.30, 0.38, 0.50), "plain", 12, (0, 0, 10.8))
    shape.lathe([(2.10, 0.95), (1.93, 1.72), (1.32, 2.45), (0.70, 3.08), (0.34, 3.72), (0.1, 4.2)],
                colours["snow"], "snow", 12, (0, 0, 10.83),
                wave=lambda k, z: 1.0 if z > 1 else (1.0 if k % 3 else 0.93))
    shape.lathe([(0.01, 0), (0.17, 0.16), (0.01, 0.34)], (0.70, 0.60, 0.42), "plain", 8,
                (0, 0, 16.3))
    for side in (-1, 1):
        for z in (3.2, 6.0):
            shape.box((side * 0.0 - 0.28, -1.56, z), (side * 0.0 + 0.28, -1.38, z + 1.1),
                      (0.20, 0.29, 0.42), "window")
    return shape


def fence(colours, way):
    """Posts with snow caps along points of the land."""
    shape = Shape()
    wood = tone(colours["wood"], -0.2)
    tops = []
    for x, y in way:
        z = float(floor(x, y))
        shape.rod((x, y, z - 0.4), (x, y, z + 0.95), 0.075, wood, sides=5)
        shape.lathe([(0.13, 0), (0.14, 0.07), (0.07, 0.17), (0.0, 0.19)], colours["snow"], "snow", 6,
                    (x, y, z + 0.93))
        tops.append((x, y, z))
    for a, b in zip(tops, tops[1:]):
        for up in (0.38, 0.72):
            shape.rod((a[0], a[1], a[2] + up), (b[0], b[1], b[2] + up), 0.045, wood, sides=4)
    return shape


def lamp(colours):
    shape = Shape()
    dark = tone(colours["wood"], -0.55)
    # A lantern on top of a post: a foot, pale panes behind dark bars, and a roof with snow.
    shape.lathe([(0.17, -0.4), (0.15, 0.35), (0.08, 0.45)], dark, "plain", 8)
    shape.rod((0, 0, 0.3), (0, 0, 2.2), 0.075, dark, sides=7)
    shape.rod((-0.34, 0, 1.92), (0.34, 0, 1.92), 0.035, dark, sides=5)
    shape.lathe([(0.08, 0), (0.25, 0.12), (0.25, 0.17)], dark, "plain", 8, (0, 0, 2.12))
    shape.box((-0.23, -0.23, 2.26), (0.23, 0.23, 2.86), (1.0, 0.97, 0.88), "window", -0.05)
    for x in (-1, 1):
        for y in (-1, 1):
            shape.rod((0.23 * x, 0.23 * y, 2.24), (0.28 * x, 0.28 * y, 2.88), 0.035, dark, sides=4)
    shape.rod((0, -0.25, 2.26), (0, -0.29, 2.86), 0.018, dark, sides=4)
    shape.box((-0.36, -0.36, 2.86), (0.36, 0.36, 2.94), dark, "plain")
    shape.box((-0.33, -0.33, 2.93), (0.33, 0.33, 3.14), dark, "plain", 0.2)
    shape.box((-0.35, -0.35, 2.97), (0.35, 0.35, 3.25), colours["snow"], "snow", 0.17)
    shape.lathe([(0.05, 0), (0.07, 0.06), (0.0, 0.14)], dark, "plain", 6, (0, 0, 3.22))
    return shape


def snowman(colours):
    shape = Shape()
    ball = [(0.05, -0.98), (0.6, -0.78), (0.95, -0.25), (0.95, 0.3), (0.6, 0.8), (0.02, 1.0)]
    for r, z in ((0.62, 0.45), (0.45, 1.25), (0.32, 1.85)):
        shape.lathe([(a * r, b * r) for a, b in ball], colours["snow"], "snow", 10, (0, 0, z))
    shape.lathe([(0.42, 0), (0.42, 0.05), (0.26, 0.06), (0.24, 0.42), (0.0, 0.43)],
                (0.20, 0.24, 0.33), "plain", 10, (0, 0, 2.08))
    shape.lathe([(0.34, 0), (0.37, 0.09), (0.31, 0.17)], (0.55, 0.22, 0.24), "plain", 10, (0, 0, 1.52))
    return shape


def woodpile(rng, colours):
    shape = Shape()
    for row in range(4):
        for k in range(8 - row % 2):
            x, z = -1.05 + (k + 0.5 * (row % 2)) * 0.30, 0.15 + row * 0.26
            shape.rod((x, 0.5, z), (x, -0.5, z), 0.145, tone(colours["wood"], rng.uniform(0.1, 0.45)),
                      sides=7)
    shape.box((-1.3, -0.6, 1.05), (1.3, 0.6, 1.36), colours["snow"], "snow", 0.14)
    return shape


def icicles(shape, width, depth, wall, ridge, rng):
    """Ice along the front edge of a roof."""
    half, drop = width / 2 + 0.75, ridge / (width / 2) * 0.75
    for side in (-1, 1):
        for n in range(7):
            share = 0.52 + 0.075 * n + rng.uniform(-0.02, 0.02)
            z = wall + ridge - (ridge + drop) * share + 0.02
            long, r = rng.uniform(0.18, 0.62), rng.uniform(0.035, 0.06)
            shape.lathe([(0.005, -long), (r, 0)], (0.72, 0.86, 0.95), "ice", 5,
                        (side * share * half, -depth / 2 - 0.62, z), True)


def sledge(colours):
    shape = Shape()
    wood = tone(colours["wood"], 0.35)
    for x in (-0.26, 0.26):
        for a, b in (((x, -0.7, 0.06), (x, 0.6, 0.06)), ((x, 0.6, 0.06), (x, 0.85, 0.22)),
                     ((x, 0.85, 0.22), (x, 0.88, 0.42))):
            shape.rod(a, b, 0.035, tone(wood, -0.35), sides=5)
        for y in (-0.45, 0.35):
            shape.rod((x, y, 0.06), (x * 0.9, y, 0.32), 0.03, wood, sides=5)
    for x in (-0.22, 0, 0.22):
        shape.box((x - 0.09, -0.75, 0.31), (x + 0.09, 0.62, 0.36), wood, "wood")
    shape.box((-0.24, -0.5, 0.36), (0.24, 0.05, 0.48), (0.50, 0.22, 0.25), "plain", 0.05)
    return shape


def hold(kind, colours, place, rng, down):
    """What holds one pane. `place(s, x, u)` is a point s metres along the way, x beside it and u
    above it. `down(x, y)` is the height of the snow."""
    shape = Shape()
    wood, rope = tone(colours["wood"], 0.0), (0.33, 0.26, 0.21)
    snow, iron = colours["snow"], (0.17, 0.20, 0.26)

    def mast(foot, top, radius):
        shape.rod(foot, top, radius, wood, sides=8, thin=radius * 0.72)
        shape.lathe([(radius * 1.25, 0), (radius * 1.35, 0.10), (radius * 0.7, 0.26), (0, 0.3)], snow,
                    "snow", 8, (top[0], top[1], top[2] - 0.03))
        shape.lathe([(radius * 6.5, -0.25), (radius * 4.2, 0.18), (radius * 2.0, 0.36),
                     (radius * 1.0, 0.42)], snow, "snow", 9, (foot[0], foot[1], foot[2] + 0.45))

    def clip(turn):
        a = math.radians(turn)
        shape.rod(place(0.0, 2.90 * math.sin(a), 2.90 * math.cos(a)),
                  place(0.0, 3.16 * math.sin(a), 3.16 * math.cos(a)), 0.055, iron, "plain", 6)
        return place(0.0, 3.14 * math.sin(a), 3.14 * math.cos(a))

    def foot_of(x, u=0):
        p = place(0.0, x, u)
        return (p[0], p[1], float(down(p[0], p[1])) - 0.45)

    if kind == 0:  # Two masts with four ropes.
        for side in (-1, 1):
            lean = 0.35 * side
            top = place(0, side * 3.72 + lean * 0.4, 4.1 + (0.5 if side > 0 else 0))
            mast(foot_of(side * 3.72 - lean), top, 0.13)
            for u, turn in ((3.6, 48), (-2.3, 128)):
                shape.rope(place(0, side * 3.72 + lean * 0.4 * u / 4, u), clip(side * turn), 0.035,
                           rope, 0.06)
            shape.rod(place(-0.16, side * 3.72 + lean * 0.35, 3.62),
                      place(0.16, side * 3.72 + lean * 0.35, 3.62), 0.17, rope, "rope", 8)
    elif kind == 1:  # One mast with a long arm.
        side = 1
        top = place(0, side * 4.15, 5.0)
        mast(foot_of(side * 4.35), top, 0.17)
        arm = place(0, -side * 2.6, 4.35)
        shape.rod(place(0, side * 4.6, 4.05), arm, 0.115, wood, sides=7, thin=0.08)
        # Snow lies along the arm, deeper here and there. Its lower half is inside the wood.
        steps, ridge = 14, []
        for n in range(steps + 1):
            t = 0.115 + 0.875 * n / steps
            x, thick = side * (4.6 - 7.2 * t), 0.145 - 0.04 * t
            deep = 0.02 if n in (0, steps) else thick * rng.uniform(0.85, 1.12)
            ridge.append((place(0, x, 4.05 + 0.30 * t + 0.75 * thick), deep))
        for (one, r1), (two, r2) in zip(ridge, ridge[1:]):
            shape.rod(one, two, r1, snow, "snow", 8, r2)
        shape.rod(place(0, side * 4.17, 2.4), place(0, side * 2.6, 4.12), 0.08, wood, sides=6)
        for x, turn in ((-2.05, -42), (2.0, 42)):
            shape.rope(place(0, x, 4.25 - 0.04 * x), clip(turn), 0.035, rope, 0.0, 2)
        shape.rope(place(0, side * 4.3, -2.6), clip(125), 0.03, rope, 0.12)
    else:  # A rope between two firs or tall stakes, with short ropes down to the pane.
        ends = [place(0, side * 6.4, 5.3 + 0.5 * side) for side in (-1, 1)]
        steps, line = 12, []
        for k in range(steps + 1):
            t = k / steps
            line.append([a + (b - a) * t for a, b in zip(*ends)])
            line[-1][2] -= 1.5 * 4 * t * (1 - t)
        for one, two in zip(line, line[1:]):
            shape.rod(one, two, 0.05, rope, "rope", 6)
        for at, turn in ((3.7, -46), (6.0, 0), (8.3, 46)):
            k = int(at)
            p = [a + (b - a) * (at - k) for a, b in zip(line[k], line[k + 1])]
            shape.rope(p, clip(turn), 0.035, rope, 0.0, 2)
        for side in (-1, 1):
            mast(foot_of(side * 6.4), ends[(side + 1) // 2], 0.16)
            shape.rope(place(0, side * 6.4, -3.5), clip(side * 118), 0.03, rope, 0.25)
        for n, x in enumerate((1.1, 2.4, 9.7, 10.9)):  # Small cloth flags, away from the pane.
            k = int(x)
            p = [a + (b - a) * (x - k) for a, b in zip(line[k], line[k + 1])]
            colour = [(0.55, 0.22, 0.24), (0.86, 0.84, 0.80), (0.24, 0.39, 0.45)][n % 3]
            points = [(p[0] - 0.24, p[1], p[2] - 0.03), (p[0] + 0.24, p[1], p[2] - 0.03),
                      (p[0] + 0.03, p[1] - 0.05, p[2] - 0.62)]
            shape.add(points + [(a, b + 0.01, c) for a, b, c in points], [(2, 1, 0), (3, 4, 5)],
                      colour, "plain")
    return shape
