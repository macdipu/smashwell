"""Where the game puts the things of a land, for previews and checks. Plain Python.

A copy of lib/render/turned_world/turned_place.dart and of SeededRandom of smashwell_core, so that a
picture has exactly the places of the game. Change them together. test_land.py compares both with
numbers that the Dart code gave.
"""

import math

GROUND_M, GROUNDS_IN_VIEW = 80.0, 5
FREE_M, BEHIND_M = 4.0, 10.0
HAZE_END_M = 240.0  # TurnedStyle.hazeEnd. No piece may come into view nearer than this.
GROUND_STREAM, PIECE_STREAM = 0x3E11, 0x3E20
SWAY_M = 5200.0
MASK = 0xFFFFFFFF


class SeededRandom:
    """PCG32."""

    def __init__(self, seed, stream=0):
        self.increment, self.state = (stream << 1) | 1, 0
        self._advance()
        self.state = (self.state + seed) & 0xFFFFFFFFFFFFFFFF
        self._advance()

    def _advance(self):
        self.state = (self.state * 6364136223846793005 + self.increment) & 0xFFFFFFFFFFFFFFFF

    def next_uint32(self):
        old = self.state
        self._advance()
        word, turn = (((old >> 18) ^ old) >> 27) & MASK, old >> 59
        return ((word >> turn) | (word << (32 - turn))) & MASK

    def next_int(self, limit):
        reject = 2 ** 32 % limit
        while True:
            value = self.next_uint32()
            if value >= reject:
                return value % limit

    def next_double(self):
        return self.next_uint32() / 2 ** 32


def ground_at(number, count):
    """(which ground, whether it has half a turn)"""
    own = SeededRandom(number, GROUND_STREAM)
    variant, turned = own.next_int(count), own.next_int(2) == 1
    if number % 2 and count > 2:
        near = {SeededRandom(n, GROUND_STREAM).next_int(count) for n in (number - 1, number + 1)}
        while variant in near:
            variant = (variant + 1) % count
    return variant, turned


class Mesh:
    """What the placing needs to know of a model: (points, triangles) in the axes of the game."""

    def __init__(self, points, triangles):
        self.points, self.triangles, self.cells = points, triangles, None
        self.height = max(p[1] for p in points)
        self.radius = max(math.hypot(p[0], p[2]) for p in points)

    CELL = 5.0  # Triangles are kept by the squares that they touch, to look only at those near a place.

    def near(self, x, z):
        if self.cells is None:
            self.cells = {}
            for triangle in self.triangles:
                xs, zs = ([self.points[i][k] for i in triangle] for k in (0, 2))
                for a in range(int(min(xs) // self.CELL), int(max(xs) // self.CELL) + 1):
                    for b in range(int(min(zs) // self.CELL), int(max(zs) // self.CELL) + 1):
                        self.cells.setdefault((a, b), []).append(triangle)
        return self.cells.get((int(x // self.CELL), int(z // self.CELL)), ())

    def height_at(self, x, z):
        highest = None
        for i, j, k in self.near(x, z):
            a, b, c = self.points[i], self.points[j], self.points[k]
            ax, az, bx, bz, cx, cz = (a[0] - x, a[2] - z, b[0] - x, b[2] - z, c[0] - x, c[2] - z)
            to_a, to_b, to_c = bx * cz - cx * bz, cx * az - ax * cz, ax * bz - bx * az
            whole = to_a + to_b + to_c
            if abs(whole) < 1e-9 or min(to_a / whole, to_b / whole, to_c / whole) < -1e-6:
                continue
            y = (a[1] * to_a + b[1] * to_b + c[1] * to_c) / whole
            highest = y if highest is None else max(highest, y)
        return highest


class Places:
    """`grounds` and `pieces` are Meshes, `kinds` the pieces of the list of facts."""

    def __init__(self, grounds, pieces, kinds, slope, above):
        self.grounds, self.pieces, self.kinds = grounds, pieces, kinds
        self.slope, self.above = slope, above

    def grounds_from(self, camera):
        first = int(camera // GROUND_M)
        return [(n, *ground_at(n, len(self.grounds))) for n in range(first, first + GROUNDS_IN_VIEW)]

    def ground_height(self, x, depth):
        number = int(depth // GROUND_M)
        variant, turned = ground_at(number, len(self.grounds))
        z = (number + 0.5) * GROUND_M - depth
        side = -1 if turned else 1
        return self.grounds[variant].height_at(side * x, side * z) or 0.0

    def place(self, kind, number):
        """{x, depth, foot, size, turn} of a piece, as if it were the only one."""
        own, model = self.kinds[kind], self.pieces[kind]
        rng = SeededRandom(number, PIECE_STREAM + kind)
        size = own["smallest"] + (own["largest"] - own["smallest"]) * rng.next_double()
        depth = (number + 0.1 + 0.8 * rng.next_double()) * own["metresApart"]
        side = -1 if rng.next_int(2) == 0 else 1
        away = own["from"] + (own["to"] - own["from"]) * rng.next_double()
        turn = rng.next_double()
        foot = self.ground_height(side * away, depth) - own["sink"]
        top = foot + size * (model.height * math.cos(self.slope) + model.radius * math.sin(self.slope))
        if top > self.above - FREE_M and away < FREE_M + model.radius * size:
            away = FREE_M + model.radius * size
            foot = self.ground_height(side * away, depth) - own["sink"]
        return {"x": side * away, "depth": depth, "foot": foot, "size": size,
                "turn": turn * math.tau if own["turns"] else -side * (0.2 + 0.7 * turn)}

    def where(self, site, point):
        """(metres right, metres along the way, metres over the usual ground) of a point of a piece. It
        stands upright, on ground that lies along the flight."""
        c, s = math.cos(site["turn"]), math.sin(site["turn"])
        x, y, z = (site["size"] * v for v in point)
        ahead = s * x - c * z
        return (site["x"] + c * x + s * z, site["depth"] + ahead * math.cos(self.slope) - y * math.sin(self.slope),
                site["foot"] + y * math.cos(self.slope) + ahead * math.sin(self.slope))

    def nearest(self, kind, site):
        """How near a piece comes to the flight, along which the camera and the balls go."""
        return min(math.hypot(right, over - self.above) for right, _, over in
                   (self.where(site, point) for point in self.pieces[kind].points))

    def all_until(self, end):
        """[(kind, number, site)] of all pieces that the game shows up to a place on the way."""
        found = []
        for kind, own in enumerate(self.kinds):
            for number in range(int(end / own["metresApart"])):
                site = self.place(kind, number)
                if self.is_free(kind, site):
                    found.append((kind, number, site))
        return found

    def is_free(self, kind, site):
        for other in range(kind):
            room, apart = self.kinds[other]["room"], self.kinds[other]["metresApart"]
            near = int(site["depth"] // apart)
            for n in range(max(0, near - 2), near + 3) if room else ():
                there = self.place(other, n)
                if (there["x"] - site["x"]) ** 2 + (there["depth"] - site["depth"]) ** 2 < room ** 2:
                    return False
        return True

    def pieces_from(self, camera, kind):
        """The places of all copies that are drawn, hidden ones left out."""
        own = self.kinds[kind]
        first = max(0, math.floor((camera - BEHIND_M) / own["metresApart"]))
        sites = [self.place(kind, n) for n in range(first, first + own["copies"])]
        return [site for site in sites if self.is_free(kind, site)]
