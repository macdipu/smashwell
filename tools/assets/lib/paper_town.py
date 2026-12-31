"""Stand-in shapes of w14, the town of folded paper at a festival night, for the concept picture of Home.
They are no assets: T083 makes those. Metres, x to the right, y ahead over the ground and z up.
"""

import math

from valley import Shape, tone

SLOPE = math.radians(6)
BELOW = 11.0

LAMP = (1.0, 0.76, 0.42)


def floor(x, y):
    """The street goes down with the way."""
    return -math.tan(SLOPE) * y - BELOW


def folds(corners, step):
    """More points along an outline seen from above, every second one a little further in, like a fan."""
    result = []
    for n, a in enumerate(corners):
        b = corners[(n + 1) % len(corners)]
        many = max(2, 2 * round(math.dist(a, b) / step / 2))
        for k in range(many):
            t = k / many
            result.append((a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t, k % 2))
    return result


def ring(points, scale, z, deep=0.0):
    return [(x * (scale - deep * d), y * (scale - deep * d), z) for x, y, d in points]


def tower(rng, paint, tiers=4, wide=5.0, high=3.0, sides=4):
    """A folded tower: storeys with pleated walls, wide folded roofs and lit windows."""
    shape, z = Shape(), 0.0
    turn = math.pi / sides
    for n in range(tiers):
        r = wide / 2 / math.cos(math.pi / sides) * (1 - 0.15 * n)
        corners = [(r * math.cos(turn + k * math.tau / sides), r * math.sin(turn + k * math.tau / sides))
                   for k in range(sides)]
        wall, storey = folds(corners, 0.8), high * (1 - 0.06 * n)
        count = len(wall)
        low, top = ring(wall, 0.96, z, 0.03), ring(wall, 0.90, z + storey, 0.03)
        body = tone(paint["walls"], rng.uniform(-0.12, 0.12))
        shape.add(low + top, [(k, (k + 1) % count, count + (k + 1) % count, count + k)
                              for k in range(count)],
                  [tone(body, 0.10 if k % 2 else -0.12) for k in range(count)], "paper")
        # Windows: lit paper between dark bars, two on each side.
        for k in range(sides):
            a, b = corners[k], corners[(k + 1) % sides]
            along = ((b[0] - a[0]), (b[1] - a[1]))
            long = math.hypot(*along)
            along = (along[0] / long, along[1] / long)
            out = (along[1], -along[0])
            for share in (0.30, 0.70):
                lit = rng.random() < 0.72
                x, y = a[0] + along[0] * long * share, a[1] + along[1] * long * share
                half, up, tall = long * 0.115, z + storey * 0.22, storey * 0.50
                for grow, away, colour, kind in ((0.07, 0.03, tone(paint["street"], -0.2), "paper"),
                                                 (0.0, 0.06, LAMP if lit else (0.20, 0.17, 0.40),
                                                  "lit" if lit else "paper")):
                    w = half + grow
                    p = [(x * 0.95 + along[0] * i * w + out[0] * away,
                          y * 0.95 + along[1] * i * w + out[1] * away, up + j)
                         for i, j in ((-1, -grow), (1, -grow), (1, tall + grow), (-1, tall + grow))]
                    shape.add(p, [(0, 1, 2, 3)], colour, kind)
                p = [(x * 0.95 + along[0] * i + out[0] * 0.08, y * 0.95 + along[1] * i + out[1] * 0.08, up + j)
                     for i, j in ((-0.03, 0), (0.03, 0), (0.03, tall), (-0.03, tall))]
                shape.add(p, [(0, 1, 2, 3)], tone(paint["street"], -0.2), "paper")
        # The roof: a skirt that turns up at the corners.
        roof = folds(corners, 0.55)
        count = len(roof)
        colour = paint["roofs"] if n % 2 == 0 else paint["accent"]
        lift = [0.55 * (math.hypot(x, y) / r) ** 6 for x, y, _ in roof]
        edge = [(x * 1.36, y * 1.36, z + storey - 0.35 + h - 0.12 * d) for (x, y, d), h in zip(roof, lift)]
        rise = [(x * 0.80, y * 0.80, z + storey + 0.75) for x, y, d in roof]
        shape.add(edge + rise, [(k, (k + 1) % count, count + (k + 1) % count, count + k)
                                for k in range(count)],
                  [tone(colour, 0.22 if k % 2 else -0.14) for k in range(count)], "paper")
        under = [(x * 1.36, y * 1.36, z + storey - 0.35 + h - 0.12 * d - 0.10)
                 for (x, y, d), h in zip(roof, lift)]
        shape.add(edge + under, [(k, count + k, count + (k + 1) % count, (k + 1) % count)
                                 for k in range(count)], paint["gold"], "paper")
        inner = [(x * 0.85, y * 0.85, z + storey - 0.25) for x, y, _ in roof]
        shape.add(under + inner, [(k, count + k, count + (k + 1) % count, (k + 1) % count)
                                  for k in range(count)], tone(colour, -0.35), "paper")
        z += storey + 0.55
    r = wide / 2 * (1 - 0.15 * tiers) * 1.1
    shape.lathe([(r * 1.25, -0.2), (r * 0.5, 1.1), (0.08, 2.4), (0.0, 3.0)], paint["roofs"], "paper", 8,
                (0, 0, z - 0.2), False, lambda k, _: 1.0 if k % 2 else 0.80)
    return shape, z


def lantern(size=0.45, colour=LAMP, dark=(0.23, 0.12, 0.30), sides=12):
    """A round paper lantern with folds, hanging from its top at z = 0."""
    shape = Shape()
    outline = [(0.45, -1.95), (0.80, -1.70), (1.0, -1.15), (0.92, -0.62), (0.50, -0.25)]
    shape.lathe([(r * size, z * size) for r, z in outline], colour, "lit", sides, (0, 0, 0), False,
                lambda k, _: 1.0 if k % 2 else 0.93)
    for z, h in ((-2.08, 0.14), (-0.26, 0.14)):
        shape.lathe([(0.0, z * size), (0.50 * size, z * size), (0.50 * size, (z + h) * size),
                     (0.0, (z + h) * size)], dark, "paper", 8)
    shape.rod((0, 0, -2.75 * size), (0, 0, -2.05 * size), 0.07 * size, (0.70, 0.25, 0.36), "paper", 5)
    shape.rod((0, 0, -0.15 * size), (0, 0, 0.0), 0.03 * size, dark, "paper", 4)
    return shape


def string(shape, lamps, a, b, sag, count, size=0.42):
    """A cord from roof to roof with lanterns on it. Their middles go to lamps."""
    def at(t):
        return tuple(p + (q - p) * t for p, q in zip(a[:2], b[:2])) + (
            a[2] + (b[2] - a[2]) * t - sag * 4 * t * (1 - t),)
    steps = 16
    for k in range(steps):
        shape.rod(at(k / steps), at((k + 1) / steps), 0.03, (0.16, 0.10, 0.24), "paper", 4)
    for k in range(count):
        p = at((k + 0.7) / (count + 0.4))
        tint = (LAMP, (1.0, 0.55, 0.40), LAMP, (1.0, 0.84, 0.60))[k % 4]
        shape.join(lantern(size, tint), k * 0.7, p)
        lamps.append((p[0], p[1], p[2] - size, 1.0))


def bird(colour):
    """A folded paper bird that flies to the right."""
    shape = Shape()
    points = [(0, 0, 0), (0.55, 0.0, 0.10), (-0.60, 0.0, 0.16), (0.0, 0.0, -0.18),
              (-0.12, -0.75, 0.42), (-0.12, 0.75, 0.42), (0.95, 0.0, 0.42), (1.16, 0.0, 0.30)]
    shape.add(points, [(1, 0, 4), (0, 2, 4), (0, 1, 5), (2, 0, 5), (1, 3, 2), (3, 1, 0), (1, 6, 3), (6, 7, 1)],
              [tone(colour, t) for t in (0.0, -0.10, -0.18, -0.25, -0.35, -0.30, 0.0, -0.1)], "paper")
    return shape
