"""The snow village of w01: a valley in the mountains, on a clear morning. See docs/style.md.

Things are larger than real ones, because the flight is 12 m above the snow and the panes are 6 m
wide. The camera is always on the +z side, so houses have no back.
"""

import math

from kit_shapes import add, cross, unit
from land_shapes import Land

# --- Colours ---------------------------------------------------------------------------
# (land of the style file, tone) or a colour of its own for something under 1 m wide. The first
# three slots of a model take the light of the place, the last one is shown as it is.

SNOW, FIRS, ROCK, WOOD = (("Snow", 0), ("Firs", 0), ("Rock", 0), ("Wood", 0))
RED, TEAL, GOLD, ROPE = "#8E3140", "#3E6473", "#C79A3C", "#54423A"
HOUSE = [WOOD, SNOW, ROCK]
PAINTS = {
    # Snow, the path and steps, then fences, lamps and stumps, and young firs.
    "ground": [SNOW, ("Snow", 0, 0.28), WOOD, FIRS],
    "far_01": [SNOW, ("Snow", 0, 0.62), ("Rock", 0.3), SNOW],
    "far_02": [SNOW, FIRS, ROCK, SNOW],
    "piece_01": [*HOUSE, TEAL],
    "piece_02": [*HOUSE, RED],
    "piece_03": [WOOD, SNOW, ("Rock", 0.35), GOLD],
    "piece_04": [*HOUSE, TEAL],
    "piece_05": [FIRS, SNOW, WOOD, SNOW],
    "piece_06": [FIRS, SNOW, WOOD, SNOW],
    "piece_07": [WOOD, SNOW, FIRS, RED],
    "piece_08": [FIRS, SNOW, WOOD, ("Rock", 0.4)],
    "hold": [WOOD, SNOW, ROPE, RED],
}

# --- Where things stand ------------------------------------------------------------------
# The fields of TurnedPiece in lib/render/turned_world/turned_kit.dart, in this order. Those that
# need the most room come first. The game does not look at what is on the ground, so each has its own
# strip: the path, its fence, lamp, stump and young firs stay within OWN_STRIP of the middle, what holds the
# panes stands from there on to PIECE_STRIP, and no foot of a piece is nearer than that. Numbers and
# `room` were searched so that over 5,200 m no two things touch and no side is empty for long:
# check.py says what is wrong after a change.

OWN_STRIP, PIECE_STRIP = 4.0, 5.7

PIECES = {
    "piece_01": dict(name="chalet", copies=8, metresApart=42, **{"from": 12.7, "to": 13.1},
                     smallest=0.92, largest=1.0, sink=0.2, room=11, turns=False),
    "piece_02": dict(name="cabin", copies=6, metresApart=64, **{"from": 13.8, "to": 15.8},
                     smallest=0.92, largest=0.98, sink=0.2, room=11, turns=False),
    "piece_03": dict(name="tower", copies=4, metresApart=125, **{"from": 15.7, "to": 18.1},
                     smallest=0.95, largest=1.05, sink=0.4, room=15, turns=False),
    "piece_04": dict(name="hamlet", copies=7, metresApart=50, **{"from": 32.2, "to": 41.8},
                     smallest=0.95, largest=1.2, sink=0.4, room=16.5, turns=False),
    "piece_05": dict(name="firs", copies=13, metresApart=23, **{"from": 12.7, "to": 19.7},
                     smallest=0.85, largest=1.2, sink=0.3, room=7.5, turns=True),
    "piece_06": dict(name="wood", copies=8, metresApart=47, **{"from": 36.7, "to": 60.1},
                     smallest=0.95, largest=1.4, sink=0.4, room=0, turns=False),
    "piece_07": dict(name="snowman", copies=9, metresApart=36, **{"from": 7.9, "to": 9.7},
                     smallest=0.95, largest=1.1, sink=0.18, room=7, turns=False),
    "piece_08": dict(name="pond", copies=8, metresApart=46, **{"from": 13.5, "to": 17.5},
                     smallest=0.95, largest=1.1, sink=0.0, room=0, turns=False),
}
BACKDROPS = {"far_01": dict(leastHaze=0.22, sway=0.05), "far_02": dict(leastHaze=0.40, sway=0.1)}

# The light of the game's finish `scenery`: what the sun adds to a face that looks at it, and the light
# where it does not reach. The sun stands where the style file says.
LIGHT = {"sunlight": "#FFBD56", "shade": "#88A8E0"}

# How the shadow of each model on itself is baked: see Land.build.
SHADOW = {"ground": dict(shadow_on=False), "far": dict(shadow_on=False),
          "piece": dict(), "hold": dict(reach=0.6)}

LONG, HALF_WIDE, FOOT = 80.0, 110.0, 12.0  # Of a ground, and from the flight down to it.


def rise(low, high, x):
    t = min(max((x - low) / (high - low), 0.0), 1.0)
    return t * t * (3 - 2 * t)


# --- Ground --------------------------------------------------------------------------------

NEAR_COLUMNS = (0.45, 0.85, 1.35, 2.4, 5.0, 7.5, 11.0, 15.5, 21.0, 28.0)
FAR_COLUMNS = (40.0, 58.0, 80.0, HALF_WIDE)  # With half as many rows.
ROWS = 18
RUT = {0.45: -0.11, 0.85: -0.13, 1.35: 0.0, 2.4: 0.10}  # The trodden path lies in the snow.
RUT_SHADE = {0.45: 1.0, 0.85: 0.94, 1.35: 1.0}

# How far the path swings, how often and from where; the fence as its side, and from where to where
# along z; lamps and stumps as how far from the path and z; young firs as x, z and height; and where
# steps lead away from the path: their side, z and direction. All but the steps stand on the side from
# which the path swings away, so that they stay in their strip.
GROUNDS = {
    1: dict(swing=2.4, waves=1.0, start=0.0, fence=(1, -9, -25), lamps=((-3.3, 14.0),),
            stumps=((3.1, -31.0),), steps=((-1, 3.0, 0.5), (1, 27.0, -0.5)),
            firs=((-3.15, 20.5, 2.5), (-3.3, 22.6, 1.7), (3.2, 35.0, 2.3), (-3.2, -36.0, 2.0))),
    2: dict(swing=2.2, waves=0.5, start=0.5, fence=(1, 15, -1), lamps=((-3.4, -17.0),),
            stumps=((3.2, 22.0),), steps=((1, -14.0, 0.6), (-1, 30.0, -0.4)),
            firs=((-3.2, -27.0, 2.4), (-3.3, -8.5, 1.8), (3.15, 29.0, 2.5), (3.3, 31.2, 1.7))),
    3: dict(swing=-2.5, waves=1.0, start=0.3, fence=(1, -5, -21), lamps=((3.3, 13.0),),
            stumps=((-3.1, -29.0),), steps=((-1, 12.0, 0.4), (1, -29.0, -0.6)),
            firs=((3.2, 3.2, 2.3), (3.3, 0.9, 1.7), (-3.2, 25.0, 2.5), (-3.2, -36.5, 1.9))),
}


class Ground:
    def __init__(self, number):
        self.number = number
        for name, value in GROUNDS[number].items():
            setattr(self, name, value)

    @staticmethod
    def window(z):
        """0 at both ends, so that every piece fits every other one, and flat there."""
        return math.sin(math.pi * (z / LONG + 0.5)) ** 2 if abs(z) < LONG / 2 else 0.0

    def path(self, z):
        return self.swing * self.window(z) * math.sin(math.tau * (self.waves * z / LONG + self.start))

    def loose(self, own, z):
        """-1 to 1: the edges of the path are trodden, not drawn. 0 at both ends."""
        side = 1.0 if own > 0 else -1.0
        return self.window(z) ** 0.5 * (0.6 * math.sin(z * 0.61 + 2.0 * side + self.number)
                                        + 0.4 * math.sin(z * 0.97 - 1.3 * side + 2 * self.number))

    def place(self, own, z):
        """Where a column goes: those by the path swing with it."""
        x = own + self.path(z) * max(0.0, 1 - abs(own) / 26)
        return x + math.copysign(0.14, own) * self.loose(own, z) if 0.5 < abs(own) < 3 else x

    def height(self, own, z):
        x, away = self.place(own, z), abs(own)
        out = max(0.0, away - 15)
        high, n = 0.24 * out + 0.0024 * out * out, self.number
        wide = 0.10 + 0.24 * rise(1, 5, away) + 1.9 * rise(14, 36, away)  # Quiet where houses stand.
        high += self.window(z) * wide * (
            0.42 * math.sin(x * 0.23 + 2.1 * n) * math.sin(z * 0.19 + n)
            + 0.34 * math.sin(x * 0.41 - z * 0.27 + 1.3 * n)
            + 0.26 * math.sin(x * 0.11 + z * 0.33 - n))
        return high + RUT.get(away, 0.0) * (1 + 0.6 * self.loose(-own, z))

    def ground(self, x, z):
        """The height of the finished net at a place: between the 4 corners around it."""
        columns = [-c for c in NEAR_COLUMNS[::-1]] + list(NEAR_COLUMNS)
        step = LONG / ROWS
        r = int((LONG / 2 - z) // step)
        ends = []
        for row in (r, r + 1):
            v = LONG / 2 - row * step
            line = [(self.place(c, v), self.height(c, v)) for c in columns]
            (a, low), (b, high) = next(p for p in zip(line, line[1:]) if p[0][0] <= x <= p[1][0])
            ends.append(low + (high - low) * (x - a) / (b - a))
        share = (LONG / 2 - z) / step - r
        return ends[0] + (ends[1] - ends[0]) * share


def ground(land, number):
    own = Ground(number)
    columns = [-c for c in (*NEAR_COLUMNS, *FAR_COLUMNS)][::-1] + [*NEAR_COLUMNS, *FAR_COLUMNS]
    step = LONG / ROWS
    points = [[(own.place(c, z), own.height(c, z), z) for c in columns]
              for z in (LONG / 2 - r * step for r in range(ROWS + 1))]
    first_near = len(FAR_COLUMNS)  # Its strips have all rows, those outside of it half.
    last_near = len(columns) - 1 - first_near
    faces = []
    for r in range(ROWS):
        for c in range(first_near, last_near):
            faces.append(((r, c), (r, c + 1), (r + 1, c + 1), (r + 1, c)))
    for r in range(0, ROWS, 2):
        for c in [*range(first_near), *range(last_near, len(columns) - 1)]:
            quad = [(r, c), (r, c + 1), (r + 2, c + 1), (r + 2, c)]
            if c == first_near - 1:
                quad.insert(2, (r + 1, c + 1))
            elif c == last_near:
                quad.insert(4, (r + 1, c))
                quad = quad[1:] + quad[:1]
            faces.append(tuple(quad))
    triangles = []
    for face in faces:
        if len(face) == 4 and (face[0][0] + face[0][1]) % 2:
            face = face[1:] + face[:1]
        if len(face) == 5:  # The point in the middle of the seam sees all the others.
            middle = next(n for n, (r, _) in enumerate(face) if r % 2)
            face = face[middle:] + face[:middle]
        triangles += [(face[0], face[k], face[k + 1]) for k in range(1, len(face) - 1)]
    sums = {}
    for triangle in triangles:
        a, b, c = (points[r][k] for r, k in triangle)
        normal = cross(add(b, a, -1), add(c, a, -1))
        for corner in triangle:
            sums[corner] = add(sums.get(corner, (0, 0, 0)), normal)
    for r in (0, ROWS):  # The ends: the same for all pieces, and from both sides.
        for k, c in enumerate(columns):
            before, after = points[r][max(k - 1, 0)], points[r][min(k + 1, len(columns) - 1)]
            sums[r, k] = (-(after[1] - before[1]), after[0] - before[0], 0.0)
    for triangle in triangles:
        away = max(abs(columns[k]) for _, k in triangle)
        is_path = away <= NEAR_COLUMNS[2]
        shades = []
        for r, k in triangle:
            shade = RUT_SHADE.get(abs(columns[k]), 1.0) if is_path else 1.0
            shades.append(shade)
        land.poly([points[r][k] for r, k in triangle], 1 if is_path else 0, shades, out=(0, 1, 0),
                  normals=[unit(sums[corner]) for corner in triangle])
    side, start, end = own.fence
    posts = []
    for n in range(5):
        z = start + (end - start) * n / 4
        x = side * 3.7 + land.random.uniform(-0.08, 0.08)
        posts.append((x, own.ground(x, z), z))
    fence(land, posts, 2, 0)
    for things, build in ((own.lamps, lamp), (own.stumps, stump)):
        for c, z in things:
            x = c + own.path(z) * 0.87
            build(land, (x, own.ground(x, z), z), 2, 0)
    for x, z, high in own.firs:
        young_fir(land, (x, own.ground(x, z), z), high)
    for side, z, way in own.steps:
        steps(land, own, side, z, way)


# Low and across the way of the sun, so blue shade falls there, also when a ground has half a turn.
SHADED = unit((0.643, 0.58, 0.766))


def young_fir(land, at, high, green=3, snow=0):
    """Each tier is green with snow on it. The snow of the ground cuts through the lowest one all around,
    in a soft drift that is darker at the tree."""
    x, y, z = at
    rim = land.ring((x, y - 0.12, z), 0.48 * high, 5, land.random.uniform(0, math.tau), 0.08)
    for k in range(5):
        land.poly([rim[k], rim[(k + 1) % 5], (x, y + 0.12 * high, z)], snow, (1.0, 1.0, 0.72),
                  away=(x, y - 1, z), normals=[(0.0, 1.0, 0.0), (0.0, 1.0, 0.0), SHADED])
    start = land.random.uniform(0, math.tau)
    for n, (low, wide, tall, bare) in enumerate(((-0.12, 0.31, 0.74, 0.27), (0.40, 0.21, 0.60, 0.11))):
        middle, tip = (x, y + low * high, z), (x, y + (low + tall) * high, z)
        tips = land.ring(middle, wide * high, 6, start + n, 0.06, 0.05 * high, 0.25)
        for slot, up, size in ((green, 0.0, 1.0), (snow, bare, 0.85)):  # The same star, a little smaller.
            foot = middle[1] + up * high
            ring = [(x + size * (a - x), b + up * high, z + size * (c - z)) for a, b, c in tips]
            for k in range(6):  # The green takes no light: with one normal its corners need less room.
                land.poly([ring[k], ring[(k + 1) % 6], tip], slot, 1.0, away=(x, foot - 1, z),
                          normals=[(0.0, 1.0, 0.0)] * 3 if slot == green else None)


def steps(land, own, side, z, way, count=8):
    """Somebody left the path here: dents one after the other, left and right in turn."""
    ahead = unit((side, 0.0, way))
    across = (ahead[2], 0.0, -ahead[0])
    start = (own.path(z) + side * 1.7, 0.0, z)
    for n in range(count):
        middle = add(add(start, ahead, 0.95 * n), across, 0.24 if n % 2 else -0.24)
        corners = []
        for a, b in ((0.34, 0.0), (0.18, 0.17), (-0.26, 0.13), (-0.34, 0.0), (-0.26, -0.13), (0.18, -0.17)):
            x, _, v = add(add(middle, ahead, a), across, b)
            corners.append((x, own.ground(x, v) + 0.03, v))
        land.poly(corners, 1, (0.92, 0.88, 0.80, 0.76, 0.80, 0.88), out=(0, 1, 0),
                  normals=[(0.0, 1.0, 0.0)] * 6)


def fence(land, posts, wood, snow, high=1.45):
    """Posts with caps of snow and two thin rails, from all sides. One looks almost along it from far
    above, so only wide gaps between posts, rails and snow keep these apart."""
    for x, y, z in posts:
        land.box((x - 0.10, y - 0.8, z - 0.10), (x + 0.10, y + high, z + 0.10), wood, (0.6, 0.85),
                 "fblr")
        land.cone((x, y + high - 0.04, z), 0.22, 0.26, 4, snow, (0.85, 1.0), turn=0.4)
    for (x, y, z), (u, v, w) in zip(posts, posts[1:]):
        for up, shade in ((0.50, 0.72), (1.12, 0.85)):
            across = unit((z - w, 0, u - x))
            tip = [(x, y + up + 0.11, z), (u, v + up + 0.11, w)]
            for face in (1, -1):  # Three-sided, the edge up: from above both sides show.
                land.poly([add((x, y + up, z), across, 0.05 * face), add((u, v + up, w), across, 0.05 * face),
                           tip[1], tip[0]], wood, shade, out=(across[0] * face, 0.3, across[2] * face))


# --- Far land ------------------------------------------------------------------------------

# Degrees to the right of straight ahead, metres away, degrees over the horizon, steepness: wide
# mountains whose sides meet, high to the left and the right and low where the way goes on.
PEAKS = ((8.0, 850, 21.0, 1.32), (-15.2, 860, 19.8, 1.28), (-8.8, 880, 15.4, 1.25),
         (17.0, 850, 15.6, 1.2), (0.4, 900, 11.6, 0.95), (25.5, 860, 18.5, 1.3),
         (-24.5, 850, 16.5, 1.3), (35.0, 850, 16.0, 1.3), (-35.0, 860, 19.0, 1.35))
# Shoulders and tops of the ridges that come down from them, so that no outline is straight.
SHOULDERS = ((5.9, 846, 17.6, 1.5), (10.2, 842, 17.4, 1.5), (12.6, 838, 14.6, 1.35), (3.4, 850, 13.6, 1.35),
             (7.4, 790, 13.4, 1.5), (14.8, 850, 14.4, 1.4), (-17.6, 850, 17.0, 1.45),
             (-13.0, 850, 16.6, 1.45), (-11.0, 850, 13.6, 1.35), (-15.4, 795, 13.0, 1.45),
             (-6.4, 850, 12.6, 1.35), (-20.4, 840, 15.0, 1.3), (20.6, 845, 14.6, 1.35))
SPREAD = 41.0  # Degrees to each side: a wide screen, and how far a backdrop turns.


def at_angle(degrees, away, up):
    a = math.radians(degrees)
    return (away * math.sin(a), up, -away * math.cos(a))


def far_land(land, columns, rows, height, tall=()):
    """A net of points around the eye, of which only the faces that look at it are kept."""
    if isinstance(columns, int):
        columns = [-SPREAD + 2 * SPREAD * c / columns for c in range(columns + 1)]
    count = len(columns) - 1
    net = []
    for r, away in enumerate(rows):
        line = []
        for c, turn in enumerate(columns):
            loose = 0.36 if 0 < r < len(rows) - 1 else 0.0
            if 0 < c < count:
                turn += land.random.uniform(-loose, loose) * (columns[c + 1] - columns[c - 1]) / 2
            line.append([turn, away + land.random.uniform(-loose, loose) * 30])
        net.append(line)
    for turn, away, *_ in tall:  # A point of the net goes to the tip of each mountain.
        r = min(range(len(rows)), key=lambda n: abs(rows[n] - away))
        c = min(range(count + 1), key=lambda n: abs(net[r][n][0] - turn))
        net[r][c] = [turn, away]
    points = [[at_angle(turn, away, height(turn, away)) for turn, away in line] for line in net]
    faces = []
    for r in range(len(rows) - 1):
        for c in range(count):
            a, b, d, e = points[r][c], points[r][c + 1], points[r + 1][c + 1], points[r + 1][c]
            for face in (((a, b, d), (a, d, e)) if (r + c) % 2 else ((a, b, e), (b, d, e))):
                normal = unit(cross(add(face[1], face[0], -1), add(face[2], face[0], -1)))
                middle = [sum(p[k] for p in face) / 3 for k in range(3)]
                if sum(n * m for n, m in zip(normal, middle)) < 0:  # It looks at the eye.
                    faces.append((face, normal, middle))
    return faces


def peaks(land):
    def height(turn, away):
        x, _, z = at_angle(turn, away, 0)
        high = -70.0
        for px, far, up, steep in (*PEAKS, *SHOULDERS):
            top = far * math.tan(math.radians(up))
            a, _, b = at_angle(px, far, 0)
            dx, dz = x - a, z - b
            angle = math.atan2(dz, dx)
            ridges = 1 + 0.30 * abs(math.sin(2.5 * angle + px)) + 0.10 * math.sin(5 * angle + px)
            high = max(high, top - steep * math.hypot(dx, dz) * ridges)
        return high + 5 * rise(0, 90, high) * math.sin(x * 0.11 + z * 0.07) * math.sin(z * 0.13 - x * 0.05)
    # Finer where a phone looks.
    columns = [-41, -37, -33, -29.5, -26.5, -23.5, *[-21.5 + 1.05 * n for n in range(42)], 23.5, 26.5, 29.5,
               33, 37, 41]
    for face, normal, middle in far_land(land, columns, (585, 685, 745, 785, 815, 838, 852, 880, 920),
                                         height, (*SHOULDERS, *PEAKS)):
        if max(p[1] for p in face) < -25:
            continue
        # Blue where it turns away from the sun, and large patches of rock where it is steep.
        patch = math.sin(middle[0] * 0.043 + 0.6) * math.sin(middle[1] * 0.031 + middle[0] * 0.017)
        sunny = -0.68 * normal[0] + 0.57 * normal[2] + 0.45 * normal[1]
        slot = 2 if normal[1] < 0.60 and patch > 0.45 else 1 if sunny < 0.42 else 0
        # Steep snow takes light from the snow around it, so its normals lean up.
        land.poly(face, slot, land.vary(0.94, 0.06), normals=[unit(add(normal, (0, 0.4, 0)))] * 3)


def woods(land):
    """Hills before the mountains, low where the way goes on, with firs up to three quarters of them."""
    def crest(turn):
        side = min(1.0, abs(turn + 1.5) / 17)
        return 2.2 + 8.6 * side ** 1.2 + (0.9 * math.sin(turn * 0.5 + 1) + 0.7 * math.sin(turn * 1.1)) * side

    def height(turn, away):
        return away * math.tan(math.radians(-2.0 + (crest(turn) + 2.0) * rise(380, 600, away)))
    hills, sums = [face for face, _, _ in far_land(land, 30, (400, 470, 530, 580), height)], {}
    for face in hills:  # Soft snow, and corners that faces share need less room in the file.
        normal = cross(add(face[1], face[0], -1), add(face[2], face[0], -1))
        for p in face:
            sums[p] = add(sums.get(p, (0, 0, 0)), normal)
    for face in hills:
        land.poly(face, 0, 0.95, normals=[unit(sums[p]) for p in face])
    trees = []
    for n in range(114):
        turn = -SPREAD + 2 * SPREAD * (n + land.random.uniform(0.1, 0.9)) / 114
        trees.append((land.random.uniform(455, 525), turn, land.random.uniform(15, 24)))
    for away, turn, high in sorted(trees):  # Each has a side in the sun and one in the shade.
        light = [unit(at_angle(turn, -1, 0.8))] * 3  # One for both sides, so that they share corners.
        foot = height(turn, away) - 2
        half = math.degrees(high * 0.22 / away)
        tip, low = at_angle(turn, away - 4, foot + high), at_angle(turn, away - 9, foot)
        for side, shade in ((-1, 1.0), (1, 0.6)):
            land.poly([at_angle(turn + side * half, away - 4, foot + 1), low, tip], 1, (shade, 0.85, 0.85),
                      away=at_angle(turn, away + 50, foot), normals=light)


# --- Houses -------------------------------------------------------------------------------

def roof(land, wide, deep, wall, ridge, over=0.85, end=0.8, thick=0.5, back=None):
    """Two slopes of deep snow with a round edge on dark boards. The gable is at the front."""
    half, run = wide / 2 + over, ridge / (wide / 2)
    front, rear = deep / 2 + end, -deep / 2 - 0.3 if back is None else back
    top = wall + ridge

    def under(x):
        return top - run * abs(x)
    for side in (-1, 1):
        line = [(0, top + thick * 1.05), (side * half * 0.62, under(half * 0.62) + thick * 1.1),
                (side * (half + 0.02), under(half) + thick * 0.75), (side * (half + 0.12), under(half) + 0.1)]
        shades = (1.0, 1.0, 0.97, 0.72)
        for (x, y), (u, v), dark, light in zip(line, line[1:], shades, shades[1:]):
            land.poly([(x, y, front), (u, v, front), (u, v, rear), (x, y, rear)], 1,
                      (dark, light, light, dark), out=(side * (v < y), 1 if u != x else 0, 0))
        land.poly([(0, top, front), (side * half, under(half), front),
                   *[(x, y, front) for x, y in line[::-1]]], 1, (0.8, 0.8, 0.8, 0.92, 0.95, 0.95),
                  out=(0, 0, 1))
        land.poly([(0, top, front - 0.06), (side * half, under(half), front - 0.06),
                   (side * half, under(half) - 0.32, front - 0.06), (0, top - 0.36, front - 0.06)], 0,
                  0.5, out=(0, 0, 1))
    return under


def walls(land, wide, deep, wall, ridge, courses=3, low=-1.2):
    """Of logs: each course is a little lighter or darker than the next."""
    w, d = wide / 2, deep / 2
    for n in range(courses):
        a, b = (low if n == 0 else wall * n / courses), wall * (n + 1) / courses
        tone = 1.0 if n % 2 else 0.84
        shade = (tone * (0.75 if n == 0 else 1), tone * (0.62 if n == courses - 1 else 1))
        land.box((-w, a, -d), (w, b, d), 0, shade, "flr")
    for side in (-1, 1):  # The gable of upright boards.
        land.poly([(0, wall, d), (side * w, wall, d), (0, wall + ridge, d)], 0,
                  (0.8, 0.62, 0.62) if side < 0 else (0.92, 0.7, 0.7), out=(0, 0, 1))


def window(land, x, y, z, wide=1.0, high=1.15, shutters=True, side=0, panes=2):
    """On the front at z, or on the wall at x that faces `side`."""
    def face(a, b, c, d, lift, slot, shade):  # From a to b along the wall and from c to d up.
        if side:
            corners = [(x + side * lift, v, z - side * u) for u, v in ((a, c), (b, c), (b, d), (a, d))]
        else:
            corners = [(x + u, v, z + lift) for u, v in ((a, c), (b, c), (b, d), (a, d))]
        land.poly(corners, slot, shade, out=(side, 0, 0) if side else (0, 0, 1))
    w = wide / 2
    face(-w - 0.13, w + 0.13, y - 0.13, y + high + 0.13, 0.05, 1, 0.93)
    step = wide / panes
    for n in range(panes):
        face(-w + n * step + 0.04, -w + (n + 1) * step - 0.04, y, y + high, 0.09, 2, (0.42, 0.42, 0.6, 0.6))
    if shutters:
        for s in (-1, 1):
            a = s * (w + 0.42)
            face(a - 0.24, a + 0.24, y - 0.08, y + high + 0.08, 0.10, 3, 1.0)


def door(land, x, z, wide=0.98, high=2.2):
    land.box((x - wide / 2 - 0.16, 0, z), (x + wide / 2 + 0.16, high + 0.16, z + 0.07), 0, 0.45, "f")
    land.box((x - wide / 2, 0, z), (x + wide / 2, high, z + 0.12), 3, 1.0, "f")
    land.box((x - 1.1, -0.6, z), (x + 1.1, 0.32, z + 1.2), 1, (0.8, 0.95), "flrt", 0.15)


def chimney(land, x, z, low, top, wide=0.95):
    w = wide / 2
    land.box((x - w, low, z - w), (x + w, top, z + w), 2, (0.7, 0.9), "flr")
    land.box((x - w - 0.12, top, z - w - 0.12), (x + w + 0.12, top + 0.42, z + w + 0.12), 1,
             (0.8, 1.0), "flrt", 0.16)


def bank(land, wide, deep, out=1.5, high=0.5):
    """Snow that has drifted against the walls, darker where it meets them."""
    w, d = wide / 2, deep / 2
    inner = [(-w, high, -d), (-w, high, d), (w, high, d), (w, high, -d)]
    outer = [(-w - out, -0.35, -d), (-w - out, -0.35, d + 0.3), (-w + 0.2, -0.35, d + out),
             (w - 0.2, -0.35, d + out), (w + out, -0.35, d + 0.3), (w + out, -0.35, -d)]
    dark, light = 0.84, 1.0
    for corners, shades in (((inner[0], outer[0], outer[1], inner[1]), (dark, light, light, dark)),
                            ((inner[1], outer[1], outer[2]), (dark, light, light)),
                            ((inner[1], outer[2], outer[3], inner[2]), (dark, light, light, dark)),
                            ((inner[2], outer[3], outer[4]), (dark, light, light)),
                            ((inner[2], outer[4], outer[5], inner[3]), (dark, light, light, dark))):
        land.poly(corners, 1, shades, out=(0, 1, 0))


def icicles(land, wide, deep, wall, ridge, count, over=0.85, end=0.8):
    half, run = wide / 2 + over, ridge / (wide / 2)
    for side in (-1, 1):
        for n in range(count):
            x = side * half * (0.42 + 0.56 * n / (count - 1))
            y, z = wall + ridge - run * abs(x) - 0.28, deep / 2 + end - 0.03
            long = land.random.uniform(0.35, 0.95)
            land.poly([(x - 0.09, y, z), (x + 0.09, y, z), (x, y - long, z)], 1, (0.9, 0.9, 0.75),
                      out=(0, 0, 1))


def woodpile(land, at, wide=2.6, rows=3, wood=0):
    """Cut logs, their ends to the front, under snow."""
    x, y, z = at
    count = round(wide / 0.52)
    land.box((x - wide / 2, y - 0.5, z - 1.1), (x + wide / 2, y + rows * 0.46, z), wood, 0.42, "flr")
    for r in range(rows):
        for n in range(count - r % 2):
            a, b = x - wide / 2 + 0.27 + (n + 0.5 * (r % 2)) * 0.52, y + 0.23 + r * 0.46
            land.poly([(a - 0.23, b, z + 0.05), (a, b - 0.21, z + 0.05), (a + 0.23, b, z + 0.05),
                       (a, b + 0.21, z + 0.05)], wood, land.random.uniform(0.85, 1.0), out=(0, 0, 1))
    top = y + rows * 0.46
    land.box((x - wide / 2 - 0.15, top, z - 1.2), (x + wide / 2 + 0.15, top + 0.4, z + 0.18), 1,
             (0.8, 1.0), "flrt", 0.16)


def uphill(z):
    """The height of the snow in front of a house, which stands upright where the land goes down ahead."""
    return 0.07 * z


def chalet(land):
    """The large house: a balcony under its gable and logs by the wall."""
    wide, deep, wall, ridge = 7.4, 7.6, 3.5, 2.9
    z = deep / 2
    walls(land, wide, deep, wall, ridge)
    roof(land, wide, deep, wall, ridge)
    chimney(land, 1.9, -0.6, 4.4, 6.9)
    window(land, -1.8, 1.15, z)
    door(land, 1.6, z)
    window(land, 0, 4.3, z, 0.95, 0.95)
    for side in (-1, 1):
        window(land, side * wide / 2, 1.3, 0.4, 1.1, 1.1, side=side)
    y = wall + 0.05  # The balcony.
    land.box((-3.2, y - 0.25, z), (3.2, y, z + 1.2), 0, (0.45, 0.6), "flrt")
    land.box((-3.25, y + 0.75, z + 1.05), (3.25, y + 0.9, z + 1.25), 0, 0.6, "f")
    land.box((-3.3, y + 0.9, z + 0.98), (3.3, y + 1.12, z + 1.32), 1, (0.85, 1.0), "ft", 0.04)
    for n in range(7):
        x = -3.0 + n
        land.poly([(x - 0.09, y, z + 1.2), (x + 0.09, y, z + 1.2), (x + 0.09, y + 0.8, z + 1.2),
                   (x - 0.09, y + 0.8, z + 1.2)], 0, 0.95, out=(0, 0, 1))
    icicles(land, wide, deep, wall, ridge, 3)
    bank(land, wide, deep)
    woodpile(land, (-wide / 2 - 1.5, -0.1, 1.2), 2.6, 2)
    fence(land, [(x, uphill(v), v) for x, v in ((-3.5, 6.0), (-1.4, 6.4), (0.5, 6.5))], 0, 1)


SLEDGE = ((1.4, 1.0, 5.0), 0.9)  # In front of the cabin. See SHOWN and HIDDEN.


def cabin(land):
    """The small house: a shed at its side, so that it has another outline than the chalet."""
    wide, deep, wall, ridge = 6.0, 6.6, 3.1, 3.2
    z = deep / 2
    walls(land, wide, deep, wall, ridge, 3)
    roof(land, wide, deep, wall, ridge)
    chimney(land, -1.5, 0.3, 4.2, 6.7, 0.9)
    window(land, 1.45, 1.05, z)
    door(land, -1.2, z)
    window(land, 0, 3.6, z, 0.8, 1.0, shutters=False)
    window(land, -wide / 2, 1.05, 0.9, 1.0, 1.1, side=-1)
    # The shed leans against the right wall. Its roof has one slope.
    a, b, back, front = wide / 2, wide / 2 + 2.9, -2.9, 1.7
    land.box((a, -1.2, back), (b, 1.7, front), 0, (0.6, 0.72), "fr")
    land.poly([(a, 1.7, front), (b, 1.7, front), (a, 2.9, front)], 0, 0.62, out=(0, 0, 1))
    land.poly([(a, 3.1, front + 0.5), (b + 0.6, 1.75, front + 0.5), (b + 0.6, 1.75, back),
               (a, 3.1, back)], 1, (0.75, 1, 1, 0.75), out=(0, 1, 0))
    land.poly([(a, 2.7, front + 0.5), (b + 0.6, 1.35, front + 0.5), (b + 0.6, 1.75, front + 0.5),
               (a, 3.1, front + 0.5)], 1, 0.85, out=(0, 0, 1))
    land.poly([(b + 0.6, 1.35, front + 0.5), (b + 0.6, 1.75, front + 0.5), (b + 0.6, 1.75, back),
               (b + 0.6, 1.35, back)], 1, 0.8, out=(1, 0, 0))
    woodpile(land, (4.4, -0.1, front + 0.55), 2.1, 2)
    icicles(land, wide, deep, wall, ridge, 3)
    bank(land, wide, deep)
    sledge(land, *SLEDGE)


def tower(land):
    """The bell tower with its onion roof, and the small hall beside it."""
    s = 1.75
    land.box((-s - 0.3, -1.5, -s - 0.3), (s + 0.3, 1.5, s + 0.3), 2, (0.5, 0.7), "flr", 0.25)
    land.box((-s, 1.5, -s), (s, 9.4, s), 2, (0.85, 1.0), "flr", 0.12)
    for low, high in ((9.4, 9.8), (12.6, 13.0)):
        land.box((-s - 0.15, low, -s - 0.15), (s + 0.15, high, s + 0.15), 0, 0.55, "flr")
    land.box((-s - 0.25, 9.8, -s - 0.25), (s + 0.25, 10.1, s + 0.25), 1, (0.85, 1), "flrt", 0.2)
    land.box((-1.0, 10.0, -1.0), (1.0, 12.6, 0.1), 0, 0.28, "flr")
    for x in (-1.4, 1.4):
        for z in (-1.4, 1.4):
            land.box((x - 0.24, 10.0, z - 0.24), (x + 0.24, 12.6, z + 0.24), 0, (0.7, 0.55), "flr")
    # The bell. Its sway is the share of a swing around its upper end.
    land.lathe((0, 10.7, 0.8), [(0.5, 0), (0.38, 0.4), (0.22, 1.1)], 5, 3, sway=0.5)
    onion = [(2.05, 13.0, 0.6), (2.5, 13.9, 0.62), (2.1, 15.0, 1.0), (1.1, 16.2, 1.0), (0.35, 17.3, 0.6),
             (0, 19.8, 0.6)]
    land.lathe((0, 0, 0), onion, 7, (2, 1, 1, 1, 2), turn=math.pi / 8)
    for y, high in ((3.4, 1.5), (6.4, 1.5)):
        window(land, 0, y, s - 0.02, 0.7, high, shutters=False, panes=1)
    hall = Land(land.random)
    walls(hall, 4.6, 6.0, 2.9, 2.9, 2)
    roof(hall, 4.6, 6.0, 2.9, 2.9, 0.7, 0.6)
    window(hall, 0, 1.1, 3.0, 0.9, 1.4, shutters=False)
    land.join(hall, (-4.0, 0, -0.8))
    bank(land, 3.8, 3.8, 1.3, 0.4)


def hut(land, wide, deep, wall, ridge, side=1, loft=True):
    """A house for further away: only what shows from there. It has no door, as the snow in front of it
    may be 3 m lower or higher from place to place. `loft`: with a window under its gable."""
    w, d = wide / 2, deep / 2
    land.box((-w, -4.8, -d), (w, 0.3, d), 2, (0.7, 0.9), "flr")  # Of stone where the snow falls away.
    land.box((-w, 0.3, -d), (w, wall, d), 0, (0.8, 0.62), "flr")
    land.poly([(-w, wall, d), (w, wall, d), (0, wall + ridge, d)], 0, 0.75, out=(0, 0, 1))
    half, run, top, thick = w + 0.8, ridge / w, wall + ridge, 0.55
    low, front, back = top - run * half, d + 0.7, -d - 0.3
    for s in (-1, 1):
        land.poly([(0, top + thick, front), (s * half, low + thick, front), (s * half, low + thick, back),
                   (0, top + thick, back)], 1, 1.0, out=(0, 1, 0))
        land.poly([(0, top - 0.05, front), (s * half, low - 0.05, front), (s * half, low + thick, front),
                   (0, top + thick, front)], 1, 0.86, out=(0, 0, 1))
        land.poly([(s * half, low, front), (s * half, low, back), (s * half, low + thick, back),
                   (s * half, low + thick, front)], 1, 0.75, out=(s, 0, 0))
        window(land, s * w * 0.48, 1.1, d, 0.85, 1.1, shutters=False, panes=1)
    if loft:
        window(land, 0, wall + 0.25, d, 0.75, 0.95, shutters=False, panes=1)
    x = side * w * 0.45
    land.box((x - 0.45, wall, -0.9), (x + 0.45, top + 0.8, 0), 2, 0.8, "fr" if side < 0 else "fl")
    land.box((x - 0.55, top + 0.8, -1.0), (x + 0.55, top + 1.15, 0.1), 1, (0.85, 1), "flrt", 0.12)


def hamlet(land):
    """Three houses one behind the other, not beside each other: that would be up the slope."""
    for at, turn, size in (((-3.4, 0.0, -8.0), 0.25, (6.0, 6.5, 2.9, 2.7, 1, False)),
                           ((2.9, 0.0, -1.0), -0.15, (5.2, 6.0, 2.6, 2.9, -1)),
                           ((-3.0, 0.0, 6.5), 0.1, (6.4, 6.5, 3.3, 2.8, 1))):
        one = Land(land.random)
        hut(one, *size)
        land.join(one, at, turn)


# --- Trees and small things ------------------------------------------------------------------

def fir(land, at, high, tiers, sides=8, deep=1.4):
    """Each tier is a star of green branches with a smaller star of snow on it, turned by one tip."""
    x, y, z = at
    start = land.random.uniform(0, math.tau)
    if deep:  # So far down goes the trunk, for a slope.
        land.bar((x, y - deep, z), (x, y + 0.2 * high, z), 0.036 * high, 2, 3, shade=0.6)
    wide = 0.25 * high
    for n in range(tiers):
        share = n / tiers
        low = y + high * (0.13 + 0.84 * share)
        radius = wide * (1 - share) ** 0.75 + 0.03 * high
        tall = high * (0.46 - 0.16 * share) if n < tiers - 1 else y + high - low
        turn = start + n * 0.9
        land.cone((x, low, z), radius, tall, sides, 0, (0.62 if n else 0.5, 1.0), turn, 0.07,
                  0.05 * high, 0.24)
        land.cone((x, low + 0.27 * tall, z), radius * 0.80, tall * 0.76, sides, 1, (0.9, 1.0), turn, 0.07,
                  0.10 * high, 0.36)


def firs(land):
    fir(land, (0, 0, 0), 11.0, 4)
    fir(land, (3.4, -0.7, 1.9), 7.4, 2, 6)
    fir(land, (-2.8, -0.5, 2.6), 5.0, 2, 6)


def wood(land):
    for x, z, high in ((0, -0.6, 12.0), (2.7, 3.8, 9.6), (-2.6, 4.6, 10.6), (-1.6, -5.6, 9.0)):
        fir(land, (x, -0.10 * high, z), high, 2, 6, deep=2.6)


def ball(land, at, radius, sides, slot=1, closed=True):
    """`closed`: with its top, unless that is inside of what sits on it."""
    r = radius
    outline = [(0.62 * r, -0.80 * r, 0.62), (r, -0.12 * r, 0.9), (0.72 * r, 0.68 * r, 1.0), (0, 0.98 * r, 1.0)]
    land.lathe(at, outline if closed else outline[:3], sides, slot, turn=0.3)


def lamp(land, at, wood=0, snow=1, high=4.4):
    """Not lit by day: pale panes between dark bars, under a roof with snow."""
    x, y, z = at
    land.bar((x, y - 0.4, z), (x, y + 0.7, z), 0.24, wood, 4, 0.17, 0.4)
    land.bar((x, y + 0.7, z), (x, y + high - 1.1, z), 0.11, wood, 3, shade=0.42)
    land.box((x - 0.6, y + high - 1.75, z - 0.06), (x + 0.6, y + high - 1.62, z + 0.06), wood, 0.42, "f")
    low, top = y + high - 1.1, y + high - 0.1
    for grow, slot, shade, a, b in ((0.40, wood, 0.38, low, top), (0.0, snow, 0.86, low + 0.16, top - 0.1)):
        for turn in range(4):  # Dark sides, and a pale pane a little in front of each.
            c, s = ((1, 0), (0, 1), (-1, 0), (0, -1))[turn]
            half, out = (0.40, 0.40) if slot == wood else (0.29, 0.43)
            corners = [(x + c * u + s * out, v, z - s * u + c * out)
                       for u, v in ((-half, a), (half, a), (half, b), (-half, b))]
            land.poly(corners, slot, shade, out=(s, 0, c))
    land.cone((x, top - 0.02, z), 0.78, 0.75, 4, snow, (0.88, 1.0), turn=math.pi / 4)
    land.box((x - 0.56, top - 0.12, z - 0.56), (x + 0.56, top - 0.01, z + 0.56), wood, 0.4, "fblr")


def stump(land, at, wood=0, snow=1):
    x, y, z = at
    land.lathe((x, y, z), [(0.5, -0.3, 0.6), (0.42, 0.55, 0.9)], 6, wood)
    land.cone((x, y + 0.53, z), 0.52, 0.34, 6, snow, (0.85, 1.0))


def snowman(land, at):
    x, y, z = at
    for radius, up in ((1.0, 0.75), (0.72, 2.05), (0.5, 3.0)):
        ball(land, (x, y + up, z), radius, 7 if radius == 1 else 6 if radius > 0.6 else 5, closed=radius > 0.6)
    land.lathe((x, y + 3.3, z), [(0.74, 0, 0.8), (0.42, 0.1, 1.0), (0.40, 0.72, 1.0), (0, 0.73, 1.0)], 6, 2)
    land.lathe((x, y + 2.52, z), [(0.62, 0), (0.50, 0.28)], 6, 3)
    land.poly([(x + 0.18, y + 2.6, z + 0.60), (x + 0.44, y + 2.6, z + 0.55), (x + 0.50, y + 1.75, z + 0.80),
               (x + 0.24, y + 1.75, z + 0.84)], 3, sway=(0, 0, 0.6, 0.6), out=(0, 0, 1))
    for side in (-1, 1):
        land.bar((x + side * 0.6, y + 2.2, z), (x + side * 1.55, y + 2.85, z + 0.2), 0.06, 0, 3, 0.04, 0.6)


DRIFT = ((0.62, -1.75), (1.02, -1.0), (1.02, 1.0), (0.62, 1.95), (-0.62, 1.95), (-1.02, 1.0), (-1.02, -1.0),
         (-0.62, -1.75))  # Around the runners. Its foot is 1.4 m lower and 1 m further out.
RUNNER = 0.04  # The underside of the runners, a little in the drift.


def drift_foot():
    return [(x * (1 + 1 / math.hypot(x, z)), RUNNER - 1.4, z * (1 + 1 / math.hypot(x, z))) for x, z in DRIFT]


def on_slope(x, y, z):
    return x, y + 0.08 * z, z


def sledge(land, at, turn):
    """On a drift of its own, whose top is higher than the snow of the ground at any place."""
    own = Land(land.random)
    top, foot = [(x, RUNNER + 0.02, z) for x, z in DRIFT], drift_foot()
    own.poly(top, 1, 1.0, out=(0, 1, 0))
    for k in range(len(top)):
        m = (k + 1) % len(top)
        own.poly([foot[k], foot[m], top[m], top[k]], 1, 1.0, away=(0, -2, 0))
    for x in (-0.5, 0.5):  # The runners bend up in front.
        for (a, b), (c, d) in zip(((-1.4, 0.1), (1.2, 0.1)), ((1.2, 0.1), (1.85, 0.75))):
            own.bar((x, b, a), (x, d, c), 0.08, 0, 3, shade=0.55)
        own.box((x - 0.05, 0.1, -0.95), (x + 0.05, 0.6, -0.8), 0, 0.7, "blr")
        own.box((x - 0.05, 0.1, 0.65), (x + 0.05, 0.6, 0.8), 0, 0.7, "flr")
    for x in (-0.42, 0, 0.42):
        own.box((x - 0.18, 0.58, -1.45), (x + 0.18, 0.7, 1.2), 0, (0.7, 1.0), "ft")
    own.box((-0.48, 0.7, -1.0), (0.48, 1.02, 0.1), 3, 1.0, "blrt", 0.1)
    for n, (points, *rest) in enumerate(own.faces):  # It lies on ground that goes down ahead.
        own.faces[n] = (tuple(on_slope(*p) for p in points), *rest)
    land.join(own, at, turn)


def pond(land):
    """Ice that somebody has swept, with the snow around it. It lies along the ground, which goes down
    ahead by the slope of the world."""
    def up(z):
        return 0.07 * z
    sides, wide, long = 11, 2.7, 3.1
    rings = [[], [], []]
    for k in range(sides):
        a, loose = k * math.tau / sides, land.vary(1, 0.07)
        for ring, (r, y) in zip(rings, ((1.0, 0.20), (1.18, 0.38), (1.75, -0.75))):
            x, z = wide * r * loose * math.cos(a), long * r * loose * math.sin(a)
            ring.append((x, y + up(z), z))
    land.poly(rings[0], 3, out=(0, 1, 0))
    for low, high, dark, light in ((rings[0], rings[1], 0.8, 1.0), (rings[1], rings[2], 1.0, 0.97)):
        for k in range(sides):
            m = (k + 1) % sides
            land.poly([low[k], low[m], high[m], high[k]], 1, (dark, dark, light, light), out=(0, 1, 0))
    for x, z, far in ((-1.3, 1.0, 1.6), (0.1, 0.1, 1.2), (0.4, 1.3, 0.9)):  # Skates were here.
        a, b = (x, 0.23 + up(z), z), (x + far, 0.23 + up(z - 0.5 * far), z - 0.5 * far)
        land.poly([a, b, add(b, (0, 0, -0.12))], 1, out=(0, 1, 0))
    fir(land, (-2.6, -0.3, -3.6), 5.2, 2, 6)
    fir(land, (0.4, -0.2, -4.5), 3.8, 2, 6)


# --- What holds the panes --------------------------------------------------------------------
# The middle of the pane is 0, 0, 0 and its rim 3 m away. The snow is 12 m below, a little higher
# or lower, so posts go on to 17 m.

RIM = 3.03
DEEP = -17.0


def on_rim(degrees, out=RIM):
    """Degrees from straight up, to the right."""
    a = math.radians(degrees)
    return (out * math.sin(a), out * math.cos(a), 0.0)


def mast(land, x, top, lean=0.25, radius=0.17):
    foot = (x + math.copysign(lean, x), DEEP, 0)
    land.bar(foot, (x, top, 0), radius, 0, 4, radius * 0.72, (0.75, 1.0))
    land.cone((x, top - 0.04, 0), radius * 1.6, 0.42, 4, 1, (0.85, 1.0))
    middle = x + math.copysign(lean, x) * (top + FOOT) / (top - DEEP)
    land.lathe((middle, -FOOT, 0), [(1.35, -0.55, 1.0), (0.85, 0.42, 0.97), (0, 0.72, 0.9)], 5, 1, 0.4)


def rope(land, start, end, sag=0.0, steps=1, radius=0.045):
    points = []
    for k in range(steps + 1):
        t = k / steps
        points.append((start[0] + (end[0] - start[0]) * t,
                       start[1] + (end[1] - start[1]) * t - 4 * sag * t * (1 - t), 0.0))
    for a, b in zip(points, points[1:]):
        land.bar(a, b, radius, 2, 3)
    return points


def hang(land, start, turn, sag=0.0, steps=1):
    """A rope from `start` to the rim, with a clamp where it holds the pane."""
    end = on_rim(turn)
    before = rope(land, start, end, sag, steps)[-2]
    way = unit(add(before, end, -1))
    foot = land.ring((0, 0, 0), 0.12, 3, math.pi / 2)  # Around the rope, the corners along the rim.
    side = (way[1], -way[0], 0.0)
    ring = [add(add(on_rim(turn, RIM + 0.07), side, a), (0, 0, 1), b) for a, _, b in foot]
    tip = add(on_rim(turn, RIM + 0.07), way, 0.42)
    for n in range(3):
        land.poly([ring[n], ring[(n + 1) % 3], tip], 0, (0.5, 0.5, 0.65), away=end)


def two_masts(land):
    for side, top in ((-1, 5.2), (1, 5.7)):
        mast(land, side * 5.0, top)
        hang(land, (side * 5.02, 4.6, 0), side * 48, 0.12, 2)
        hang(land, (side * 5.08, -3.4, 0), side * 127, 0.18, 2)


def one_mast(land):
    mast(land, 5.2, 6.2, radius=0.2)
    start, end = (5.7, 4.75, 0), (-2.7, 5.15, 0)
    land.bar(start, end, 0.15, 0, 4, 0.1, (0.8, 1.0), turn=math.pi / 4)
    land.bar((5.25, 2.6, 0), (3.0, 4.8, 0), 0.09, 0, 3, shade=0.85)
    a, b, low, high = 5.0, -2.6, 4.9, 5.24  # Snow all along it.
    land.poly([(a, low - 0.04, 0.17), (b, high - 0.04, 0.15), (b, high + 0.16, 0), (a, low + 0.17, 0)],
              1, 0.95, out=(0, 0, 1))
    land.poly([(a, low - 0.04, -0.17), (b, high - 0.04, -0.15), (b, high + 0.16, 0), (a, low + 0.17, 0)],
              1, 0.95, out=(0, 1, -0.2))
    for x, turn in ((-2.15, -43), (2.15, 43)):  # From the middle of the beam.
        share = (x - start[0]) / (end[0] - start[0])
        hang(land, (x, start[1] + (end[1] - start[1]) * share, 0), turn)
    hang(land, (5.3, -3.2, 0), 125, 0.15, 2)


def long_rope(land):
    """A rope between two stakes, with small flags on it, from which the pane hangs."""
    for side, top in ((-1, 5.6), (1, 6.1)):
        mast(land, side * 5.2, top, radius=0.15)
    line = rope(land, (-5.2, 5.35, 0), (5.2, 5.85, 0), 1.25, 6, 0.05)
    for n, turn in ((2, -36), (3, 0), (4, 36)):
        hang(land, line[n], turn)
    for n, share in ((0, 0.45), (1, 0.35), (4, 0.65), (5, 0.55)):
        x, y, _ = [a + (b - a) * share for a, b in zip(line[n], line[n + 1])]
        land.poly([(x - 0.27, y - 0.03, 0.05), (x + 0.27, y - 0.03, 0.05), (x + 0.04, y - 0.75, 0.1)],
                  3 if n % 5 == 0 else 1, sway=(0, 0, 1.0), out=(0, 0, 1))


def by_the_cabin(points):
    """Points of the sledge as points of the cabin."""
    (x, y, z), turn = SLEDGE
    c, s = math.cos(turn), math.sin(turn)
    return [(x + c * a + s * b, y + up, z - s * a + c * b) for a, up, b in (on_slope(*p) for p in points)]


# Of a piece, wherever it stands: points that the snow of the ground never covers, and points that it
# always covers. check.py looks at all places.
SHOWN = {"piece_02": by_the_cabin([(x, RUNNER, z) for x in (-0.5, 0.5) for z in (-1.4, -0.5, 0.4, 1.2)])}
HIDDEN = {"piece_02": by_the_cabin(drift_foot())}

PARTS = {
    **{f"ground_{n:02d}": lambda land, n=n: ground(land, n) for n in GROUNDS},
    "far_01": peaks, "far_02": woods,
    "piece_01": chalet, "piece_02": cabin, "piece_03": tower, "piece_04": hamlet, "piece_05": firs,
    "piece_06": wood, "piece_07": lambda land: snowman(land, (0, 0, 0)), "piece_08": pond,
    "hold_01": two_masts, "hold_02": one_mast, "hold_03": long_rope,
}
