"""The parts that background props are made of. lib/worlds puts them together.

A prop stands in a niche of the wall, on the ground at z = 0. Its front is Blender's -Y, which is
+z in the game, and it fits in PROP_BOX_M of walls.py. make_prop.py centres it and bakes its shadow.
"""

import math

from geometry import cross

# Where stones touch or pass through each other the light fades from full at CREASE_FAR_M away
# from the other stone to CREASE_SHADE at CREASE_NEAR_M inside it. Wider than a triangle, so that
# the crease is even. Rays alone give ragged teeth there.
CREASE_NEAR_M, CREASE_FAR_M, CREASE_SHADE = -0.05, 0.13, 0.45
SHARP_BEND = 0.75  # The cosine of the angle from which a leaf has an edge across it.


class Shape:
    def __init__(self, rng):
        self.points, self.faces, self.random = [], [], rng
        self.stones = []  # (first point, first point after it, middle, radii, turn)
        self.creases = []  # Edges between two points that stay sharp in the light.
        self.least = 0.0  # The darkest shade, for parts that would be black under others.

    def vary(self, value, share=0.05):
        return value * self.random.uniform(1 - share, 1 + share)

    def stone(self, middle, radii, squares=3, turn=0.0):
        """A squashed ball, cut flat where it would go under the ground."""
        steps = [math.tan(math.pi / 4 * (2 * i / squares - 1)) for i in range(squares + 1)]
        first = len(self.points)
        index = {}

        def point(side, sign, i, j):
            cube = [0, 0, 0]
            cube[side] = sign * squares
            cube[(side + 1) % 3], cube[(side + 2) % 3] = 2 * i - squares, 2 * j - squares
            if tuple(cube) not in index:
                place = [0, 0, 0]
                place[side], place[(side + 1) % 3], place[(side + 2) % 3] = sign, steps[i], steps[j]
                x, y, z = (r * v / math.hypot(*place) for r, v in zip(radii, place))
                index[tuple(cube)] = len(self.points)
                self.points.append((middle[0] + x * math.cos(turn) - y * math.sin(turn),
                                    middle[1] + x * math.sin(turn) + y * math.cos(turn),
                                    max(0.0, middle[2] + z)))
            return index[tuple(cube)]

        for side in range(3):
            for sign in (1, -1):
                for i in range(squares):
                    for j in range(squares):
                        corners = [(i, j), (i + 1, j), (i + 1, j + 1), (i, j + 1)][::sign]
                        self.faces.append([point(side, sign, *c) for c in corners])
        self.stones.append((first, len(self.points), middle, radii, turn))

    def crease(self, number):
        """How light a point is near the other stones: 1 far from them, less where they meet."""
        light = 1.0
        for first, end, middle, radii, turn in self.stones:
            if first <= number < end:
                continue
            x, y, z = (a - b for a, b in zip(self.points[number], middle))
            place = (x * math.cos(turn) + y * math.sin(turn),
                     y * math.cos(turn) - x * math.sin(turn), z)
            scaled = math.hypot(*(p / r for p, r in zip(place, radii)))
            slope = math.hypot(*(p / r ** 2 for p, r in zip(place, radii)))
            away = scaled * (scaled - 1) / slope if slope else -min(radii)
            share = (away - CREASE_NEAR_M) / (CREASE_FAR_M - CREASE_NEAR_M)
            share = min(1.0, max(0.0, share))
            light *= CREASE_SHADE + (1 - CREASE_SHADE) * share * share * (3 - 2 * share)
        return light

    def ring(self, x, y, reach, tube, lean, around, across):
        """A ring standing on the ground at (x, y), its top leaning back by `lean` degrees."""
        first, tilt = len(self.points), math.radians(lean)
        for i in range(around):
            a = math.tau * i / around
            for j in range(across):
                b = math.tau * j / across
                far, out = reach + tube * math.cos(b), tube * math.sin(b)
                up = far * math.sin(a)
                self.points.append((x + far * math.cos(a),
                                    y + up * math.sin(tilt) - out * math.cos(tilt),
                                    up * math.cos(tilt) + out * math.sin(tilt)))
        lowest = min(p[2] for p in self.points[first:])
        self.points[first:] = [(px, py, pz - lowest) for px, py, pz in self.points[first:]]
        for i in range(around):
            for j in range(across):
                i2, j2 = (i + 1) % around, (j + 1) % across
                self.faces.append([first + i * across + j, first + i2 * across + j,
                                   first + i2 * across + j2, first + i * across + j2])

    def stand(self):
        """Moves everything up or down until the lowest point is on the ground."""
        lowest = min(p[2] for p in self.points)
        self.points = [(x, y, z - lowest) for x, y, z in self.points]

    def tube(self, path, radii, across):
        """A closed tube along a path of (x, y, z), with a radius for each point of it."""
        first, side = len(self.points), None
        for n, (place, radius) in enumerate(zip(path, radii, strict=True)):
            before, after = path[max(0, n - 1)], path[min(len(path) - 1, n + 1)]
            ahead = _unit(tuple(b - a for a, b in zip(before, after)))
            # Turns as little as it can from one point to the next.
            side = side or ((1.0, 0.0, 0.0) if abs(ahead[0]) < 0.8 else (0.0, 1.0, 0.0))
            along = sum(a * b for a, b in zip(side, ahead))
            side = _unit(tuple(s - along * a for s, a in zip(side, ahead)))
            other = cross(ahead, side)
            for i in range(across):
                c, s = (radius * f(math.tau * i / across) for f in (math.cos, math.sin))
                self.points.append(tuple(p + c * a + s * b
                                         for p, a, b in zip(place, side, other)))
        rows = len(path)
        for n in range(rows - 1):
            for i in range(across):
                a, b = first + n * across, first + (n + 1) * across
                j = (i + 1) % across
                self.faces.append([a + i, a + j, b + j, b + i])
        for row, order in ((0, -1), (rows - 1, 1)):
            self.faces.append([first + row * across + i for i in range(across)][::order])

    def turned(self, place, outline, around, lean=(0.0, 0.0), flat=1.0):
        """A round shape from its (radius, height) outline, from the bottom to the top.

        The first and the last radius are 0. lean moves it aside by so much for each metre up.
        flat makes it less deep than wide."""
        def put(radius, turn, up):
            self.points.append((place[0] + radius * math.cos(turn) + lean[0] * up,
                                place[1] + flat * radius * math.sin(turn) + lean[1] * up,
                                place[2] + up))
            return len(self.points) - 1
        bottom = put(0.0, 0.0, outline[0][1])
        rows = [[put(radius, math.tau * i / around, up) for i in range(around)]
                for radius, up in outline[1:-1]]
        top = put(0.0, 0.0, outline[-1][1])
        for i in range(around):
            j = (i + 1) % around
            self.faces.append([bottom, rows[0][j], rows[0][i]])
            self.faces += [[a[i], a[j], b[j], b[i]] for a, b in zip(rows, rows[1:])]
            self.faces.append([rows[-1][i], rows[-1][j], top])

    def blade(self, path, widths, thick):
        """A leaf along a path of (x, y, z), with a sharp fold along its middle.

        It is a point at both ends. widths has the width at each place between them."""
        first = len(self.points)
        self.points.append(tuple(path[0]))
        rows = []
        for n, width in enumerate(widths, 1):
            ahead = _unit(tuple(b - a for a, b in zip(path[n - 1], path[n + 1])))
            flat = _unit((-ahead[1], ahead[0], 0.0))
            up = cross(ahead, flat)
            rows.append([len(self.points) + i for i in range(3)])
            for across, out in ((-width / 2, 0.0), (0.0, thick), (width / 2, 0.0)):
                self.points.append(tuple(p + across * f + out * u
                                         for p, f, u in zip(path[n], flat, up)))
        self.points.append(tuple(path[-1]))
        last = len(self.points) - 1
        a, b = rows[0], rows[-1]
        self.faces += [[first, a[0], a[1]], [first, a[1], a[2]], [first, a[2], a[0]]]
        for a2, b2 in zip(rows, rows[1:]):
            for i, j in ((0, 1), (1, 2), (2, 0)):
                self.faces.append([a2[i], b2[i], b2[j], a2[j]])
        self.faces += [[last, b[1], b[0]], [last, b[2], b[1]], [last, b[0], b[2]]]
        for i in range(3):
            line = [first, *(row[i] for row in rows), last]
            self.creases += zip(line, line[1:])
        # Where it bends sharply, one normal cannot suit the triangles on both sides.
        for n, row in enumerate(rows, 1):
            before, after = (_unit(tuple(b - a for a, b in zip(path[i], path[i + 1])))
                             for i in (n - 1, n))
            if sum(a * b for a, b in zip(before, after)) < SHARP_BEND:
                self.creases += zip(row, row[1:] + row[:1])


def _unit(vector):
    length = math.hypot(*vector)
    return tuple(v / length for v in vector)
