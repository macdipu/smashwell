"""Moss Valley (w02): giant mushrooms in the deep forest night. docs/style-old.md has the plan.

Each function builds one part of the kit with the shapes of kit_shapes.py, in the coordinates of the
game: metres, +y up. The slots are the colours under `kitColours` in style.json.
"""

import math

from kit_shapes import GLOW, add, along, between, curve, unit

GROUND, CUSHION, STREAM = 0, 1, 2  # The own colours of the far ground.
CAP, MOSS, BARK = 0, 1, 2  # Those of everything near the camera.

# --- Far ground --------------------------------------------------------------------------

# The middle line of the stream, x and z. It winds around the middle, which is under the player.
STREAM_LINE = [(84, -305), (94, -270), (75, -241), (40, -215), (-6, -191), (-47, -169), (-63, -140),
               (-61, -112), (-39, -92), (-7, -75), (24, -59), (48, -40), (57, -17), (51, 5),
               (31, 24), (6, 45), (-25, 60), (-48, 80), (-64, 102), (-59, 129), (-30, 149),
               (5, 170), (38, 189), (61, 210), (59, 238), (39, 269), (8, 305)]
STREAM_HALF_M = 12.0
DISC = ((16, 10), (45, 14), (85, 18), (135, 20), (205, 24), (330, 48))  # Radius and corners.
CUSHIONS = 42


def ground(shape):
    rng = shape.random
    line = [(x, 0.0, z) for x, z in STREAM_LINE]

    def from_stream(x, z):
        return min(math.hypot(x - a, z - b) for a, _, b in fine)
    fine = curve(line, 160)

    # A disc, finer in the middle. Its edge lies lower, so that it never shows as a line.
    rings = [shape.add([(0.0, -1.0, 0.0)], 0.75)]
    for reach, corners in DISC:
        last = reach == DISC[-1][0]
        points = [(reach * math.cos(math.tau * k / corners), -4.0 if last else rng.uniform(-2.8, 1.2),
                   reach * math.sin(math.tau * k / corners)) for k in range(corners)]
        rings.append(shape.add(points, 0.75))
    shape.fan(rings[0][0], rings[1], GROUND, towards=(0, 1, 0))
    for inner, outer in zip(rings[1:], rings[2:]):
        stitch(shape, inner, outer, GROUND)

    # The stream: a dark bed that rises to a bright line in its middle.
    sides = [[], [], []]
    count = 53
    middles = curve(line, count)
    for n, middle in enumerate(middles):
        ahead = unit(add(middles[min(n + 1, count - 1)], middles[max(n - 1, 0)], -1))
        right = (-ahead[2], 0.0, ahead[0])
        wide = STREAM_HALF_M * (1 + 0.22 * math.sin(n * 0.9) + rng.uniform(-0.1, 0.1))
        for row, (way, up, light) in enumerate(((-1, 2.0, 0.2), (0, 3.0, 0.8 if n % 3 else 0.55),
                                                (1, 2.0, 0.2))):
            sides[row] += shape.add([add((middle[0], up, middle[2]), right, way * wide)], 1.0, light)
    for left, right in ((sides[0], sides[1]), (sides[1], sides[2])):
        shape.band(left, right, STREAM, closed=False, towards=(0, 1, 0))

    # Cushions of moss: small and close in the middle, large further out. Never on the stream.
    placed = []
    for number in range(CUSHIONS):
        for _ in range(400):
            far = 14 + 216 * (number / (CUSHIONS - 1)) ** 0.85 + rng.uniform(-6, 6)
            angle = rng.uniform(0, math.tau)
            x, z = far * math.cos(angle), far * math.sin(angle)
            size = 9.5 + 17 * min(far / 200, 1) + rng.uniform(-1.5, 2.5)
            if from_stream(x, z) > size + STREAM_HALF_M * 0.55 and all(
                    math.hypot(x - a, z - b) > (size + other) * 0.82 for a, b, other in placed):
                break
        else:
            raise ValueError(f"no room for cushion {number}")
        placed.append((x, z, size))
        large = size > 23
        shape.dome((x, 0.0, z), (size * rng.uniform(0.9, 1.15), size * rng.uniform(0.9, 1.15)),
                   size * rng.uniform(0.33, 0.43), 10 if large else 9,
                   GROUND if number % 4 == 3 else CUSHION, light=0.05, foot=2.5)

    # Far mushrooms, seen only as groups of four spots of light along the banks.
    for group in range(15):
        x, _, z = along(line, (group + 0.8) / 15.6)
        side = 1 if group % 2 else -1
        ahead = along(line, (group + 0.9) / 15.6)
        way = unit((ahead[2] - z, 0.0, x - ahead[0]))
        x, z = x + side * way[0] * 11, z + side * way[2] * 11
        for spot, size in enumerate((2.0, 3.0, 4.2, 2.5)):
            angle, away = rng.uniform(0, math.tau), (0, 5.2, 5.6, 7.4)[spot]
            angle = group + spot * 2.2 + rng.uniform(-0.3, 0.3)
            shape.disc((x + away * math.cos(angle), 9.0 + 2 * spot, z + away * math.sin(angle)),
                       (0, 1, 0), size, turn=angle)
    for n in range(0, count, 4):  # The stream lights its banks.
        shape.glow((middles[n][0], 8.0, middles[n][2]), 60, 0.55)


def stitch(shape, inner, outer, slot):
    """The strip between two rings with any number of points."""
    a = b = 0
    while a < len(inner) or b < len(outer):
        if b >= len(outer) or (a < len(inner) and (a + 1) / len(inner) < (b + 1) / len(outer)):
            shape.face((inner[a % len(inner)], outer[b % len(outer)], inner[(a + 1) % len(inner)]),
                       slot, towards=(0, 1, 0))
            a += 1
        else:
            shape.face((inner[a % len(inner)], outer[b % len(outer)], outer[(b + 1) % len(outer)]),
                       slot, towards=(0, 1, 0))
            b += 1


# --- Landmarks ---------------------------------------------------------------------------

# The stem of the giant mushroom goes on through the world: 24 m that end as they begin.
STEM = [(0.0, 0.0), (0.03, -0.04), (0.12, -0.09), (0.21, -0.04), (0.21, 0.17), (0.06, 0.46),
        (-0.19, 0.67), (-0.4, 0.67), (-0.47, 0.46), (-0.36, 0.17), (-0.18, -0.04), (-0.04, -0.09),
        (0.0, -0.04), (0.0, 0.0)]
STEM_RADII = (0.86, 0.87, 0.83, 0.9, 0.84, 0.81, 0.96, 0.75, 0.91, 0.88, 0.82, 0.89, 0.85, 0.86)
STEM_HIGH_M = 24.0
# What the caps around it light up. The first and last are the same: they lie on each other.
STEM_LIGHT = (0.2, 0.2, 0.3, 0.36, 0.46, 0.32, 0.34, 0.46, 0.6, 0.66, 0.6, 0.46, 0.32, 0.2)
# Three caps on stems of their own: (top, radius, where the top points, sectors, bands of streaks,
# path of the stem, its radii, where on it the collar sits).
GREAT_CAPS = (
    ((0.66, 19.97, 3.45), 3.3, (0.075, 1, 0.185), 20, 3,
     [(-0.11, 10.5, 0.62), (0.57, 12.0, 1.65), (0.82, 14.0, 2.35), (0.7, 16.6, 2.92),
      (0.6, 18.7, 3.3)], (0.85, 0.4), 0.77),
    ((1.75, 13.0, -3.4), 2.45, (0.06, 1, -0.2), 14, 2,
     [(0.19, 5.0, -0.07), (0.65, 5.8, -0.97), (0.98, 7.2, -1.7), (1.43, 9.8, -2.67),
      (1.7, 11.7, -3.3)], (0.68, 0.32), 0.76),
    ((-1.0, 7.07, 2.65), 1.72, (-0.06, 1, 0.16), 12, 2,
     [(0.03, 1.8, -0.03), (0.27, 2.3, 0.74), (0.1, 3.2, 1.45), (-0.54, 4.85, 2.18),
      (-1.0, 6.1, 2.7)], (0.51, 0.24), 0.76))


def giant_mushroom(shape):
    step = STEM_HIGH_M / (len(STEM) - 1)
    rings = shape.tube([(x, n * step, z) for n, (x, z) in enumerate(STEM)], STEM_RADII, 10, BARK,
                       light=STEM_LIGHT, bumps=0.06, flat_ends=True)
    shape.same = dict(zip(rings[-1], rings[0]))
    places = []
    for top, radius, up, sectors, streaks, path, (thick, thin), collar in GREAT_CAPS:
        points = curve(path, 7)
        radii = [thin + (thick - thin) * (1 - n / 6) ** 1.6 for n in range(7)]
        shape.tube(points, radii, 7, BARK)
        ring(shape, points, radii, collar)
        places.append(shape.cap(top, radius, up, sectors, CAP, streaks))
        # What glows under a cap lights its stem and what stands below it.
        under = add(top, unit(up), -0.75 * radius)
        shape.glow(add(under, (0.0, -0.2, 0.0)), 2.6 * radius, 0.95)
        near = unit((under[0], 0.0, under[2]))  # The great stem beside it is lit as well.
        shape.glow((1.7 * near[0], under[1] + 0.4, 1.7 * near[2]), 5.5, 1.1)
    for number, (size, share, angle) in enumerate((
            (0.86, 0.42, 1.7), (0.5, 0.75, 2.6), (0.42, 0.4, 0.1), (0.68, 0.76, 5.4),
            (0.66, 0.33, 3.0), (0.6, 0.72, 0.6), (0.64, 0.47, 5.9), (0.58, 0.55, 3.9))):
        shape.spot(places[1], angle, share, size, BARK, 8, 0.8, turn=number)
    for number, (size, share, angle) in enumerate((
            (0.6, 0.38, 3.4), (0.32, 0.7, 0.9), (0.42, 0.4, 5.0), (0.48, 0.72, 2.3),
            (0.5, 0.36, 0.3), (0.42, 0.74, 3.9))):
        shape.spot(places[2], angle, share, size, BARK, 8, 0.8, turn=number)
    for top, radius, up, spots in (
            ((-1.17, 15.08, -0.68), 0.93, (-0.14, 1, -0.16), ((3.3, 0.42, 0.3), (4.6, 0.5, 0.24),
                                                               (2.6, 0.75, 0.24), (5.6, 0.72, 0.24))),
            ((-0.8, 8.62, 1.2), 0.76, (-0.16, 1, 0.1), ((3.2, 0.36, 0.26), (1.4, 0.45, 0.2),
                                                         (4.3, 0.74, 0.22), (2.4, 0.7, 0.2)))):
        place = shape.small_cap(top, radius, up, 12, CAP)
        shape.glow(add(top, unit(up), -0.8), 4.0, 0.9)
        for angle, share, size in spots:
            shape.spot(place, angle, share, size, sides=6 if share < 0.6 else 5)


def ring(shape, path, radii, share):
    """The collar around the stem of a mushroom: a short skirt that opens downwards."""
    at, ahead = along(path, share), along(path, share + 0.02)
    axis = unit(add(ahead, at, -1))
    radius = radii[min(round(share * (len(radii) - 1)), len(radii) - 1)]
    shape.tube([add(at, axis, 0.28 * radius + 0.1), add(at, axis, -0.8 * radius)],
               (radius * 1.08, radius * 1.85), 8, BARK, light=(0.7, 0.55))


def under_side(shape, place, stem):
    """The gills of a cap. Only for the picture of Home: in play nobody sees a cap from below."""
    count = place.sectors * 4
    inner, middle, outer = ([place(math.tau * (k + 0.5) / count, share, lift * place.radius)
                             for k in range(count)]
                            for share, lift in ((0.16, -0.36), (0.6, -0.16), (1.0, 0.0)))
    rings = [shape.add(points, 1.0, light) for points, light in
             ((inner, 0.35), (middle, 0.5), (outer, 0.6))]
    for one, other in zip(rings, rings[1:]):
        shape.band(one, other, lambda side: GLOW if side % 2 else CAP, towards=(0, -1, 0))
    top = place(0, 0, -0.3 * place.radius)
    shape.fan(shape.add([top], 0.5, 0.2)[0], rings[0], CAP, towards=(0, -1, 0))


# The fallen trunk leans across the valley, from its roots up to its broken end.
TRUNK = [(0.42, 2.3, 5.15), (0.55, 3.95, 3.85), (0.75, 5.65, 2.6), (0.8, 7.25, 1.35),
         (0.68, 8.8, 0.15), (0.53, 10.2, -1.15), (0.34, 11.55, -2.4), (0.24, 12.85, -3.5),
         (0.22, 14.0, -4.6), (0.18, 15.0, -5.45)]
TRUNK_RADII = (1.66, 1.62, 1.54, 1.5, 1.45, 1.4, 1.36, 1.32, 1.3, 1.28)
ROOTS = (
    ([(-0.6, 2.6, 5.2), (-1.09, 2.97, 5.4), (-1.5, 3.16, 5.45), (-2.24, 2.9, 5.97)], 0.52),
    ([(1.1, 2.7, 5.6), (1.53, 3.25, 6.26), (1.85, 3.54, 6.7), (2.37, 3.48, 7.9)], 0.56),
    ([(0.05, 2.9, 5.7), (-0.16, 3.57, 6.5), (-0.4, 3.95, 7.05), (-0.88, 4.03, 8.42)], 0.56),
    ([(0.1, 1.9, 4.3), (0.0, 1.55, 3.6), (-0.1, 1.05, 3.1), (-0.3, 0.05, 2.7)], 0.5),
    ([(1.3, 2.1, 4.8), (1.87, 2.0, 4.4), (2.4, 1.65, 4.17), (3.17, 0.81, 4.18)], 0.5),
    ([(1.4, 2.5, 5.4), (2.0, 2.72, 5.35), (2.55, 2.77, 5.45), (3.28, 2.28, 6.0)], 0.46),
    ([(-0.4, 2.0, 4.6), (-1.1, 2.2, 4.3), (-1.8, 2.15, 4.3), (-2.7, 1.62, 4.75)], 0.44))
BRANCHES = (([(-0.3, 9.5, 0.25), (-0.95, 9.85, 0.6), (-1.65, 10.12, 0.82), (-2.9, 11.12, 0.8)], 0.34),
            ([(1.7, 7.9, 0.4), (2.3, 7.98, 0.65), (2.9, 8.2, 0.9), (3.7, 8.75, 1.3)], 0.3))
# Shelves on both sides: (top, radius, where it points, in radians).
SHELVES = (((1.72, 7.49, 2.3), 0.97, 0.0), ((2.0, 8.8, 0.85), 1.1, -0.15),
           ((1.62, 10.22, -0.2), 0.88, 0.0), ((-0.42, 10.93, -0.45), 1.12, 2.85),
           ((-0.68, 12.04, -1.9), 0.92, 3.25), ((1.35, 13.06, -2.8), 1.2, -0.1),
           ((1.32, 14.07, -4.2), 0.92, -0.25))
# Mushrooms on its back: (foot, top, radius, where the top points).
RIDERS = (((0.72, 6.2, 3.95), (0.82, 8.2, 3.95), 0.75, (0.1, 1, 0.25)),
          ((0.2, 7.2, 3.2), (0.28, 8.54, 3.28), 0.5, (-0.05, 1, 0.2)),
          ((0.9, 12.7, -1.9), (0.76, 14.95, -1.68), 0.82, (-0.05, 1, 0.2)),
          ((0.05, 13.4, -2.65), (-0.06, 14.86, -2.54), 0.5, (-0.1, 1, 0.1)))


def fallen_trunk(shape):
    sides = 14
    shape.glow((0.2, 14.9, -5.8), 3.2, 0.9)
    foot = [add(TRUNK[0], unit(add(TRUNK[0], TRUNK[1], -1)), 0.45), *TRUNK]
    rings = shape.tube(foot, (2.02, *TRUNK_RADII), sides, BARK, bumps=0.05,
                       shade=(0.6, 0.65, *[0.7 + 0.02 * n for n in range(9)]))
    # The broken end: long and short splinters around a hollow that glows from inside.
    axis = unit(add(TRUNK[-1], TRUNK[-2], -1))
    rim = [shape.points[i] for i in rings[-1]]
    tips = shape.add([add(p, axis, shape.random.uniform(1.05, 1.45) if k % 2 else 0.12)
                      for k, p in enumerate(rim)], 1.0, 0.28)
    shape.band(rings[-1], tips, BARK, away_from=TRUNK[-1])
    end = TRUNK[-1]
    lip = shape.add([shape.points[i] for i in tips], 0.9, 0.3)
    deep = shape.add([between(p, add(end, axis, -0.55), 0.16) for p in rim], 0.55, 0.55)
    inside = add(end, axis, 9)
    shape.band(lip, deep, CAP, towards=axis)
    heart = shape.add([add(end, axis, -1.1)], 0.6, 0.8)[0]
    shape.fan(heart, deep, CAP, away_from=add(inside, axis, -20))

    for path, thick in ROOTS:
        shape.tube(curve(path, 5), [thick * s for s in (1, 0.8, 0.56, 0.32, 0.12)], 5, BARK,
                   shade=(0.7, 0.8, 0.95, 1.0, 1.0), tip=True)
    for path, thick in BRANCHES:
        shape.tube(curve(path, 5), [thick * s for s in (1, 0.85, 0.68, 0.5, 0.25)], 4, BARK,
                   light=0.1, tip=True)
    for top, radius, facing in SHELVES:
        shape.shelf(top, radius, facing, 3.9, 12, CAP)
    moss_blanket(shape, 0.14, 0.5)
    moss_blanket(shape, 0.62, 0.92)
    for foot, top, radius, up in RIDERS:
        bend = add(between(foot, top, 0.55), (0.06, 0.0, -0.08))
        shape.tube([foot, bend, add(top, up, -0.22 * radius)],
                   [radius * s for s in (0.2, 0.17, 0.15)], 3, BARK, light=0.03)
        place = shape.small_cap(top, radius, up, 14, CAP)
        for angle, share, size in ((0.6, 0.42, 0.3), (3.4, 0.46, 0.26), (1.9, 0.72, 0.24),
                                   (5.0, 0.66, 0.24)):
            shape.spot(place, angle, share, size * radius / 0.75, sides=6 if share < 0.5 else 5)


def moss_blanket(shape, start, end, long=6, wide=5):
    """Moss that lies on the back of the trunk, thicker in its middle and ragged at its edges."""
    grid = []
    for i in range(long):
        share = start + (end - start) * i / (long - 1)
        at = along(TRUNK, share)
        axis = unit(add(along(TRUNK, share + 0.02), along(TRUNK, share - 0.02), -1))
        up = unit(add((0.0, 1.0, 0.0), axis, -axis[1]))
        side = (up[1] * axis[2] - up[2] * axis[1], up[2] * axis[0] - up[0] * axis[2],
                up[0] * axis[1] - up[1] * axis[0])
        radius = TRUNK_RADII[round(share * (len(TRUNK) - 1))]
        for j in range(wide):
            edge = i in (0, long - 1) or j in (0, wide - 1)
            angle = (j / (wide - 1) - 0.5) * 1.75 + shape.random.uniform(-0.12, 0.12)
            high = radius * (0.985 if edge else 1.0) + (0 if edge else shape.vary(0.16, 0.3))
            place = add(add(at, up, high * math.cos(angle)), side, high * math.sin(angle))
            slide = shape.random.uniform(-0.45, 0.45) if edge else 0
            grid += shape.add([add(place, axis, slide)], 0.8 if edge else 1.0, 0.05)
    middle = along(TRUNK, (start + end) / 2)
    for i in range(long - 1):
        for j in range(wide - 1):
            a, b = grid[i * wide + j], grid[i * wide + j + 1]
            c, d = grid[(i + 1) * wide + j], grid[(i + 1) * wide + j + 1]
            shape.face((a, b, d), MOSS, away_from=add(middle, (0, -4, 0)))
            shape.face((a, d, c), MOSS, away_from=add(middle, (0, -4, 0)))


FERN_STEM = [(0.2, 0.0, 0.9), (0.25, 1.17, 0.87), (0.28, 2.3, 0.85), (0.34, 3.52, 0.81),
             (0.5, 5.0, 0.7), (0.78, 6.83, 0.5), (1.14, 8.9, 0.25), (1.52, 11.08, -0.03),
             (1.9, 13.2, -0.3)]
FERN_RADII = (0.59, 0.66, 0.53, 0.6, 0.48, 0.55, 0.43, 0.49, 0.39)
FERN_CROWN = (1.9, 13.2, -0.3)
FRONDS = ((6.66, 11.5, -0.3), (5.57, 11.79, -3.13), (3.05, 11.51, -4.7), (0.5, 11.94, -4.52),
          (-1.36, 11.67, -2.55), (-1.9, 12.0, -0.5), (-0.92, 11.8, 2.54), (0.9, 11.4, 3.95),
          (3.38, 11.83, 4.5), (5.88, 11.91, 2.42))
SMALL_FRONDS = ((4.2, 13.27, -1.44), (1.48, 13.27, -3.0), (-0.3, 13.28, -1.39), (-0.43, 13.27, 1.25),
                (1.74, 13.28, 2.2), (4.38, 13.27, 1.02))


def fern_crown(shape):
    shape.glow((1.9, 14.9, -0.35), 3.2, 1.0)
    shape.tube(FERN_STEM, FERN_RADII, 8, BARK, bumps=0.03,
               shade=[0.5 + 0.055 * n for n in range(9)])
    for n in range(12):  # Scales: what is left of old leaves.
        at = along(FERN_STEM, 0.06 + n * 0.076)
        radius = 0.6 - 0.015 * n
        angle = n * 2.4
        out = (math.cos(angle), 0.0, math.sin(angle))
        side = (-out[2], 0.0, out[0])
        foot = add(at, out, radius * 0.72)
        scale_ = shape.add([add(foot, side, -0.24), add(foot, side, 0.24)], 0.7)
        tip = shape.add([add(add(at, out, radius + 0.42), (0.0, 0.58, 0.0))], 0.9)
        shape.face((*scale_, *tip), BARK, towards=add(out, (0, 0.2, 0)))
    for number, end in enumerate(FRONDS):
        frond(shape, end, 1.5 if number % 2 else 1.7, 12, 1.32, (0.36, 0.56, 0.74, 0.9))
    for end in SMALL_FRONDS:
        frond(shape, end, 0.95, 8, 0.66, (0.5, 0.8) if end[0] > 1 else (0.55,), first=False)
    # Young leaves, still rolled up. They stand at the light in the middle.
    for turn, lean, high, size in ((0.3, 0.85, 2.0, 0.62), (3.9, 0.8, 2.25, 0.58),
                                   (1.9, 0.7, 2.5, 0.54)):
        fiddle(shape, FERN_CROWN, turn, lean, high, size, 14, 3, 0.17, MOSS)


def frond(shape, end, arch, pairs, wide, dots, first=True):
    """A leaf of the fern: a thin rib that arches from the crown to `end`, leaflets on both sides
    that get shorter towards the tip, and dots of light along the rib."""
    start = add(FERN_CROWN, (0.0, 0.06 if first else 0.2, 0.0))
    high = arch
    ahead = unit((end[0] - start[0], 0.0, end[2] - start[2]))
    side = (-ahead[2], 0.0, ahead[0])

    def rib(share):
        x, y, z = between(start, end, share)
        return (x, y + high * 4 * share * (1 - share) * (1 - 0.25 * share), z)
    light = 0.08 if first else 0.2
    rows = []
    for n in range(7):
        half = 0.095 * (1 - n / 6) + 0.015
        at = add(rib(n / 6), (0.0, 0.035, 0.0))
        rows.append(shape.add([add(at, side, -half), add(at, side, half)],
                              min(1, 0.35 + 0.15 * n), light))
    for one, other in zip(rows, rows[1:]):
        shape.face((one[0], one[1], other[1]), BARK, towards=(0, 1, 0))
        shape.face((one[0], other[1], other[0]), BARK, towards=(0, 1, 0))
    from_ = 0.13 if first else 0.2
    step = (0.97 - from_) / pairs
    for n in range(pairs):
        share = from_ + n * step
        here, there = rib(share), rib(share + step * 1.02)
        long = wide * math.sin(math.pi * (0.16 + 0.8 * share)) ** 0.8
        shade = min(1.0, 0.3 + 1.1 * share)
        top = shape.add([here, there], shade, light)
        for way in (-1, 1):
            tip = add(add(add(there, side, way * long), ahead, 0.34 * long),
                      (0.0, -0.3 * long, 0.0))
            back = add(add(here, side, way * long * 0.45), (0.0, -0.1 * long, 0.0))
            far = shape.add([tip, back], min(1.0, shade + 0.15), light)
            shape.face((top[0], top[1], far[0]), MOSS, towards=(0, 1, 0))
            shape.face((top[0], far[0], far[1]), MOSS, towards=(0, 1, 0))
    last = rib(0.96)
    tip = shape.add([add(last, side, -0.2), add(last, side, 0.2), add(rib(1.0), ahead, 0.3)], 1.0,
                    light)
    shape.face(tip, MOSS, towards=(0, 1, 0))
    for share in dots:
        at, size = add(rib(share), (0.0, 0.09, 0.0)), 0.11
        slope = unit(add(rib(share + 0.02), rib(share - 0.02), -1))
        points = shape.add([add(at, slope, 1.5 * size), add(at, side, size), add(at, slope,
                            -1.5 * size), add(at, side, -size)])
        shape.face(points[:3], GLOW, towards=(0, 1, 0))
        shape.face((points[0], points[2], points[3]), GLOW, towards=(0, 1, 0))


def fiddle(shape, foot, turn, lean, high, size, rings, sides, thick, slot):
    """A rolled-up young leaf: it rises from `foot` and curls in at the top."""
    out = (math.cos(turn), 0.0, math.sin(turn))
    hub = add(add(foot, out, lean), (0.0, high - size, 0.0))
    # The curl leans to the side, so that it also shows from above.
    rise = (-0.75 * out[2], 0.66, 0.75 * out[0])
    path, straight = [], 3
    for n in range(rings):
        if n < straight:
            path.append(add(add(foot, out, lean * 0.12 * n), (0.0, (high - size) * n / straight, 0)))
        else:
            share = (n - straight) / (rings - 1 - straight)
            angle = math.radians(190) - share * math.radians(500)
            far = size * (1 - 0.72 * share)
            path.append(add(add(hub, out, far * math.cos(angle)), rise, far * math.sin(angle)))
    side = (-out[2], 0.0, out[0])
    path = [add(p, side, 0.05 * n / rings) for n, p in enumerate(path)]
    shape.tube(path, [thick * (1 - 0.72 * n / (rings - 1)) for n in range(rings)], sides, slot,
               shade=0.95, turn=math.pi / 2)
    return hub


# --- Frame of a pane ---------------------------------------------------------------------

# The vine goes around this much of the rim, and leaves +x open. A third of a circle is 120 degrees.
VINE_FROM = math.radians(66)
VINE_M, VINE_BELOW_M = 3.155, 0.2


def vine_frame(shape):
    def around(share):
        return VINE_FROM + (math.tau - 2 * VINE_FROM) * share

    def at(angle, reach, y):
        return (reach * math.cos(angle), y, reach * math.sin(angle))
    # The vine is a ridge with an inner and an outer side. Its lower side is never seen.
    rows, count = [], 21
    for n in range(count):
        angle = around(n / (count - 1))
        y = -VINE_BELOW_M + 0.035 * math.sin(n * 1.35) + 0.015 * math.cos(n * 2.3)
        half = 0.112 - 0.05 * abs(2 * n / (count - 1) - 1) ** 3
        rows.append(shape.add([at(angle, VINE_M - 0.6 * half, y - 0.15), at(angle, VINE_M, y),
                               at(angle, VINE_M + half, y - 0.15)], (0.75, 1.0, 0.75), (0, 0.1, 0)))
        if n:
            middle = at(angle, VINE_M, y - 0.6)
            shape.band(rows[-2], rows[-1], BARK, closed=False, away_from=middle)
    # A thinner one winds around it.
    before = None
    for n in range(14):
        angle = around(0.015 + 0.97 * n / 13)
        reach = VINE_M + 0.055 + 0.035 * math.sin(n * 2.1)
        y = -VINE_BELOW_M + 0.025 + 0.03 * math.cos(n * 2.1)
        pair = shape.add([at(angle, reach, y - 0.01), at(angle, reach + 0.075, y - 0.03)], 0.9)
        if before:
            shape.band(before, pair, MOSS, closed=False, towards=(0, 1, 0))
        before = pair
    for n in range(15):  # Leaves, folded along the middle, that lie along the vine and a little out.
        angle = around(0.03 + 0.94 * n / 14) + shape.random.uniform(-0.02, 0.02)
        way = 1 if n % 2 else -1
        leaf(shape, at(angle, VINE_M, -0.17),
             unit(add(scale3(at(angle, 1.0, 0), 0.42), scale3(at(angle + math.pi / 2, 1.0, 0), way))),
             shape.vary(0.62, 0.08), 0.3, 0.12)
    # It is tied to the stems of two mushrooms, which stand well outside the rim.
    for (x, z), top, radius, up in (((-2.4, -4.5), 1.36, 0.88, (-0.12, 1, -0.1)),
                                    ((-2.52, 4.2), 0.9, 0.8, (-0.05, 1, 0.14))):
        foot, head = (x * 0.92, top - 4.65, z * 0.92), (x, top - 0.2, z)
        shape.tube([foot, add(between(foot, head, 0.5), (-0.04, 0, 0)), head], (0.05, 0.14, 0.12), 3,
                   BARK, shade=(0.4, 0.8, 1.0))
        place = shape.small_cap((x, top, z), radius, up, 14, CAP, crown=False)
        for angle, share, size in ((0.4, 0.2, 0.14), (2.7, 0.35, 0.145), (4.6, 0.6, 0.13)):
            shape.spot(place, angle, share, size, sides=6 if share < 0.3 else 5, lift=0.015)
        rim = math.atan2(z, x) + (0.12 if z < 0 else -0.12)
        start, end = at(rim, VINE_M + 0.02, -0.2), add(head, (0.0, -0.55, 0.0))
        side = scale3(unit((end[2] - start[2], 0.0, start[0] - end[0])), 0.055)
        before = None
        for n in range(4):
            middle = add(between(start, end, n / 3), (0.0, -0.5 * (n / 3) * (1 - n / 3), 0.0))
            pair = shape.add([add(middle, side, -1), add(middle, side)], (0.8, 1.0, 1.0, 0.8)[n], 0.06)
            if before:
                shape.band(before, pair, MOSS, closed=False, towards=(0, 1, 0))
            before = pair


def scale3(a, times):
    return tuple(v * times for v in a)


def leaf(shape, foot, way, long, wide, light, droop=0.09, slot=MOSS):
    """Two triangles, folded along the middle: a point at both ends, widest near its foot."""
    side = unit((-way[2], 0.0, way[0]))
    middle = add(foot, way, long * 0.42)
    points = shape.add([foot, add(add(foot, way, long), (0.0, -0.4 * droop, 0.0)),
                        add(add(middle, side, wide / 2), (0.0, -droop, 0.0)),
                        add(add(middle, side, -wide / 2), (0.0, -droop, 0.0))],
                       (0.65, 1.0, 1.0, 0.9), light)
    shape.face((points[0], points[1], points[2]), slot, towards=(0, 1, 0))
    shape.face((points[0], points[3], points[1]), slot, towards=(0, 1, 0))


# --- Props -------------------------------------------------------------------------------

def small_mushrooms(shape, spot=GLOW, light=0.0):
    shape.dome((-0.05, 0.0, -0.1), (1.42, 1.42), 0.45, 8, MOSS, shades=(1.0, 0.55), bumps=0.14,
               shoulder=(0.6, 0.73), foot=0.05)
    for foot, top, radius, up, sides, spots in (
            ((0.03, 0.2, 0.13), (-0.18, 3.07, -0.18), 1.06, (0.06, 1, 0.16), 18,
             ((4.2, 0.18, 0.3), (0.9, 0.42, 0.26), (3.0, 0.46, 0.3), (5.6, 0.68, 0.28),
              (2.0, 0.7, 0.26))),
            ((0.75, 0.2, 0.42), (0.93, 2.05, 0.52), 0.71, (0.12, 1, 0.08), 16,
             ((0.5, 0.35, 0.22), (3.6, 0.36, 0.18), (5.3, 0.6, 0.2))),
            ((-0.75, 0.2, 0.65), (-0.93, 1.52, 0.75), 0.56, (-0.1, 1, 0.1), 14,
             ((3.4, 0.34, 0.18), (0.4, 0.5, 0.16)))):
        bend = add(between(foot, top, 0.5), (0.06, 0.0, 0.05))
        shape.tube([foot, bend, add(top, up, -0.25 * radius)], [radius * s for s in (0.2, 0.17, 0.13)],
                   3, BARK, light=0.02)
        place = shape.small_cap(top, radius, up, sides, CAP, crown=False)
        for angle, share, size in spots:
            shape.spot(place, angle, share, size, spot, 5 if share > 0.3 else 6, light)


def curled_fern(shape):
    # Two young leaves. The spiral leans, so that it shows from above.
    for foot, hub, turn, size, rings, sides, thick in (
            ((-0.55, 0.0, 1.08), (0.35, 1.65, -0.15), (-0.1, -0.99), 1.02, 20, 4, 0.24),
            ((0.05, 0.0, 0.92), (1.4, 0.62, 1.3), (0.55, -0.83), 0.52, 17, 3, 0.1)):
        curl(shape, foot, hub, turn, size, rings, sides, thick)
    for n in range(7):
        angle = 0.35 + n * math.tau / 7 + shape.random.uniform(-0.15, 0.15)
        way = (math.cos(angle), 0.0, math.sin(angle))
        foot = add((-0.3, 0.08, 0.72), way, 0.12)
        leaf(shape, foot, way, shape.vary(1.25, 0.12), 0.52, 0.02, droop=0.1)


def curl(shape, foot, hub, turn, size, rings, sides, thick):
    """A stem that rises from `foot` and flows into a flat spiral around `hub`, one and a half
    turns that lean back, with small leaves on the outer turn and a point of light in the middle.
    `turn` is where the spiral leans to, x and z, and `size` its outer radius."""
    ahead = unit((turn[0], 0.0, turn[1]))
    right = (-ahead[2], 0.0, ahead[0])
    # The plane of the spiral: across, and forward and a little up. The player looks down on it.
    rise = unit(add((0.0, 0.5, 0.0), ahead, 0.87))
    face = unit((right[1] * rise[2] - right[2] * rise[1], right[2] * rise[0] - right[0] * rise[2],
                 right[0] * rise[1] - right[1] * rise[0]))
    if face[1] < 0:
        face = scale3(face, -1)
    straight = 5
    # The spiral begins at its lowest point, where it goes to the right. The stem gets there in
    # the same direction, along a curve with two handles.
    join = add(hub, rise, -size)
    handles = (foot, (foot[0], 0.75 * join[1], foot[2]), add(join, right, -0.75 * size), join)
    path = []
    for n in range(straight):
        t = n / straight
        shares = ((1 - t) ** 3, 3 * t * (1 - t) ** 2, 3 * t * t * (1 - t), t ** 3)
        path.append(tuple(sum(s * p[k] for s, p in zip(shares, handles)) for k in range(3)))
    angles = [math.radians(540 * n / (rings - straight - 1) - 90) for n in range(rings - straight)]
    for n, angle in enumerate(angles):  # One turn further in there is clear space between them.
        far = size * (1 - 0.8 * n / (len(angles) - 1))
        path.append(add(add(hub, right, far * math.cos(angle)), rise, far * math.sin(angle)))
    radii = [thick * (1 - 0.68 * n / (rings - 1)) for n in range(rings)]
    shape.tube(path, radii, sides, MOSS, shade=1.0)
    shape.glow(add(hub, face, 0.3), 1.1, 0.5)
    heart = add(hub, face, radii[-1])
    ring_ = shape.add([add(add(heart, right, 0.13 * size * math.cos(math.tau * k / 5)), rise,
                           0.13 * size * math.sin(math.tau * k / 5)) for k in range(5)])
    shape.fan(shape.add([add(heart, face, 0.1 * size)])[0], ring_, GLOW, towards=face)
    for n, angle in enumerate(angles):
        if not -1.2 < angle < 3.6:  # Not where the stem is.
            continue
        n += straight
        out = unit(add(path[n], hub, -1))
        step = unit(add(path[n + 1], path[n - 1], -1))
        foot = add(path[n], out, radii[n] * 0.7)
        long = size * 0.34
        points = shape.add([add(foot, step, -0.3 * long), add(foot, step, 0.5 * long),
                            add(add(foot, out, long), step, -0.25 * long)], (0.6, 0.6, 1.0), 0.03)
        shape.face(points, MOSS, towards=face)


def moss_stone(shape):
    for (x, z), radii, high, sides, moss in (((-0.25, -0.1), (1.12, 1.16), 0.86, 12, 1.43),
                                             ((1.24, 0.76), (0.57, 0.57), 0.42, 8, 0.74)):
        rings = []
        for share, up, shade in ((0.86, 0.0, 0.4), (1.0, 0.57, 0.8), (0.84, 0.97, 0.6)):
            rings.append(shape.add([(x + radii[0] * share * f * math.cos(math.tau * k / sides),
                                     up * high + shape.random.uniform(-0.06, 0.06) * high,
                                     z + radii[1] * share * f * math.sin(math.tau * k / sides))
                                    for k, f in enumerate(shape.random.uniform(0.95, 1.05)
                                                          for _ in range(sides))], shade))
        for one, other in zip(rings, rings[1:]):
            shape.band(one, other, BARK, away_from=(x, high / 2, z))
        # The moss hangs over the edge, in and out.
        edge, top = [], []
        for k in range(sides):
            angle = math.tau * k / sides
            reach, low = ((1.0, high * 1.1) if k % 2 == 0 else (1.08, high * 0.78))
            edge.append((x + radii[0] * reach * math.cos(angle), low,
                         z + radii[1] * reach * math.sin(angle)))
            top.append((x + radii[0] * 0.62 * math.cos(angle), moss * shape.vary(0.9, 0.03),
                        z + radii[1] * 0.62 * math.sin(angle)))
        edge, top = shape.add(edge, 0.75, 0.02), shape.add(top, 1.0, 0.07)
        shape.band(top, edge, MOSS, away_from=(x, 0, z))
        shape.fan(shape.add([(x, moss, z)], 1.0, 0.1)[0], top, MOSS, away_from=(x, 0, z))
    shape.tube([(0.7, 0.57, -0.7), (0.74, 0.96, -0.81), (0.87, 1.42, -0.86)], (0.1, 0.09, 0.07), 3,
               BARK)
    place = shape.small_cap((0.86, 1.62, -0.88), 0.49, (0.1, 1, -0.12), 14, CAP, crown=False)
    for angle, share, size in ((0.3, 0.34, 0.15), (2.2, 0.36, 0.13), (4.2, 0.45, 0.14),
                               (5.4, 0.74, 0.12)):
        shape.spot(place, angle, share, size, sides=5)
    # Thin stalks with a spark of light, on the large cushion.
    for x, z, y in ((0.05, -0.26, 1.75), (-0.49, -0.27, 1.65), (0.01, 0.19, 1.61),
                    (-0.06, -0.62, 1.57), (-0.7, 0.1, 1.67), (-0.24, 0.61, 1.52), (-0.66, -0.6, 1.58)):
        feet = shape.add([(x * 0.9 - 0.035, 1.24, z * 0.9 + 0.02), (x * 0.9 + 0.035, 1.24,
                                                                    z * 0.9 + 0.02)], 0.8)
        shape.face((*feet, *shape.add([(x, y + 0.02, z)], 1.0, 0.1)), MOSS, towards=(0, 0.2, 1))
        around = shape.add([(x + 0.075, y, z), (x, y, z - 0.075), (x - 0.075, y, z),
                            (x, y, z + 0.075)])
        shape.fan(shape.add([(x, y + 0.1, z)])[0], around, GLOW, away_from=(x, y - 0.1, z))


def seed_pod(shape):
    # The open pod: an outer and an inner skin, both pointed at the ends, and seeds in a row.
    long, count = 1.7, 11
    ends = [shape.add([(way * long, 0.25, 0.12)], shade, light)[0]
            for shade, light in ((0.8, 0.0), (0.95, 0.4)) for way in (-1, 1)]
    skins = {(way, part): [] for way in (-1, 1) for part in ("outer", "inner")}
    for n in range(1, count):
        x = long * (2 * n / count - 1)
        full = math.sin(math.pi * n / count) ** 0.8
        bow = 0.28 - 0.36 * full
        z = -0.2 * full + 0.1
        for way in (-1, 1):
            rim = (x, bow, z + way * 0.37 * full)
            belly = (x, bow - 0.4 * full, z + way * 0.6 * full)
            keel = (x, bow - 0.52 * full, z)
            skins[way, "outer"].append(shape.add([rim, belly], (1.0, 0.8), (0.25, 0.02)))
            skins[way, "inner"].append(shape.add([rim, keel], (0.95, 0.6), (0.35, 0.45)))
    for (way, part), rows in skins.items():
        slot = MOSS if part == "outer" else CAP
        left, right = ends[:2] if part == "outer" else ends[2:]
        towards = (0, 0.6, way) if part == "outer" else (0, 1, -0.5 * way)
        for one, other in zip(rows, rows[1:]):
            shape.band(one, other, slot, closed=False, towards=towards)
        shape.face((left, *rows[0]), slot, towards=towards)
        shape.face((right, *rows[-1]), slot, towards=towards)
    for n in range(7):
        x = 1.12 * (n - 3) / 3
        full = math.cos(x / long * math.pi / 2)
        size = 0.09 + 0.05 * full
        y, z = 0.21 - 0.62 * full + 0.03, 0.1 - 0.23 * full
        around = shape.add([(x + size * math.cos(math.tau * k / 6), y,
                             z + size * math.sin(math.tau * k / 6)) for k in range(6)])
        shape.fan(shape.add([(x, y + 0.7 * size, z)])[0], around, GLOW, away_from=(x, y - 1, z))
    # Its stalk ends in a hook, by which it hung.
    stalk = curve([(-1.55, 0.27, 0.14), (-1.85, 0.4, 0.02), (-2.15, 0.56, -0.14), (-2.31, 0.77, -0.46),
                   (-2.35, 0.95, -0.8), (-2.15, 1.0, -0.95), (-1.9, 1.0, -1.04)], 9)
    shape.tube(stalk, [0.1 - 0.0075 * n for n in range(9)], 4, BARK, light=0.01, tip=True)
    for way, wide in (((-0.92, 0.12, -0.37), 0.34), ((-0.7, 0.16, 0.7), 0.3)):
        leaf(shape, (-1.62, 0.28, 0.1), unit(way), 0.82, wide, 0.02, droop=0.06)


PARTS = {"ground_01": ground, "mark_01": giant_mushroom, "mark_02": fallen_trunk,
         "mark_03": fern_crown, "frame_01": vine_frame, "thing_01": small_mushrooms,
         "thing_02": curled_fern, "thing_03": moss_stone, "thing_04": seed_pod}
# How far the parts of a model throw shadow on each other, in metres. The others have 0.75.
SHADOW_M = {"ground_01": 30.0, "mark_01": 1.6, "mark_02": 1.2, "mark_03": 1.4}

GOES_ON = [1]  # Numbers of the landmarks that join themselves above and below.
# Where the renderer puts a soft glow, below what glows: middle and radius, in metres.
HALOS = {
    "mark_01": [{"x": 0.6, "y": 18.2, "z": 3.3, "radius": 5.2},
                {"x": 1.7, "y": 11.2, "z": -3.3, "radius": 4.4},
                {"x": -1.0, "y": 5.6, "z": 2.7, "radius": 3.6}],
    "mark_02": [{"x": 0.2, "y": 14.8, "z": -5.9, "radius": 3.0}],
    "thing_01": [{"x": 0.1, "y": 1.2, "z": 0.1, "radius": 2.8}],
    "thing_04": [{"x": 0, "y": -0.6, "z": 0, "radius": 2.4}],
}


# --- Picture of Home ---------------------------------------------------------------------

def darker_down(share):
    """The shade of a stem from its foot, at 0, up to where the light of the caps reaches it, at 1.
    It changes slowly at both ends, so no edge shows. The buttons lie before the dark part."""
    share = min(1.0, share)
    return 0.45 + 0.55 * share * share * (3 - 2 * share)


# The lower of its two side caps in the picture of Home, as in GREAT_CAPS. Seen from there its stem
# leaves the great one to the left, so that it grows out of the side.
HOME_LOWER = ((-2.28, 10.27, 1.48), 1.72, None, 12, 2,
              [(-0.09, 4.2, 0.04), (-0.65, 5.0, 0.37), (-1.13, 6.1, 0.65), (-1.71, 8.0, 1.04),
               (-2.21, 9.3, 1.39)], (0.51, 0.24), 0.76)


def whole_mushroom(shape):
    """The giant mushroom as Home shows it: from the side and whole, so the great cap is the top of
    the stem, and its gills are seen from below."""
    main = curve([(0.1, -1.5, 0.0), (0.0, 3.0, 0.0), (-0.3, 7.5, 0.1), (-0.35, 11.5, 0.1),
                  (0.2, 15.0, 0.0), (0.5, 18.0, 0.0)], 18)
    thick = [0.68 + 0.65 * (1 - n / 17) ** 1.5 for n in range(18)]
    shape.tube(main, thick, 18, BARK, light=[0.8 * (n / 17) ** 1.8 for n in range(18)], bumps=0.025,
               shade=[darker_down(n / 12) for n in range(18)])
    caps = [(shape.cap((0.55, 19.1, 0.0), 4.7, (-0.09, 1, -0.02), 24, CAP, 3, high=0.42), 0.68,
             main, thick, None)]
    top, *sizes, path, thickness, collar = GREAT_CAPS[1]
    lift = (0.0, 0.5, 0.0)
    upper = (add(top, lift), *sizes, [add(p, lift) for p in path], thickness, collar)
    for (top, radius, _, sectors, _, path, (wide, thin), collar), up in zip(
            (upper, HOME_LOWER), ((0.2, 1, -0.24), (-0.15, 1, 0.06))):
        points = curve(path, 12)
        radii = [thin + (wide - thin) * (1 - n / 11) ** 1.6 for n in range(12)]
        shape.tube(points, radii, 14, BARK, light=[0.8 * (n / 11) ** 3.2 for n in range(12)],
                   shade=[darker_down(n / 11) for n in range(12)])
        ring(shape, points, radii, collar)
        caps.append((shape.cap(top, radius * 1.1, up, sectors + 4, CAP, 2), thin, points, radii,
                     collar))
    for place, thin, *_ in caps:
        under_side(shape, place, thin)
        shape.glow(add(place.top, unit(place.up), -0.9 * place.radius), 2.0 * place.radius, 1.2)
    for place, spots in ((caps[1][0], ((0.9, 0.42, 1.7), (0.5, 0.75, 2.6), (0.7, 0.45, 5.4),
                                       (0.66, 0.35, 3.6), (0.6, 0.72, 0.6))),
                         (caps[2][0], ((0.6, 0.38, 3.4), (0.4, 0.7, 0.9), (0.42, 0.4, 5.0),
                                       (0.48, 0.72, 2.3), (0.5, 0.36, 0.3)))):
        for size, share, angle in spots:
            shape.spot(place, angle, share, size, BARK, 12, 0.8)


def home(scene):
    rng = scene.random
    scene.look(height=12.0, away=22.0, turn=0.445, fov=66)
    scene.put(whole_mushroom)

    def cushion(right, behind, wide, high, slot=MOSS):
        def build(shape):
            rings, before, sides = 7, None, 28
            for n in range(rings + 1):
                angle = math.pi / 2 * n / rings
                far, up = wide * math.sin(angle), high * math.cos(angle)
                points = [(far * math.cos(math.tau * k / sides), up,
                           0.8 * far * math.sin(math.tau * k / sides)) for k in range(sides)]
                ring_ = shape.add(points if n else points[:1], 1 - 0.75 * (n / rings) ** 2)
                if before and len(before) == 1:
                    shape.fan(before[0], ring_, slot, away_from=(0, -high, 0))
                elif before:
                    shape.band(before, ring_, slot, away_from=(0, -high, 0))
                before = ring_
        scene.put(build, scene.at(right, -0.6, behind), size=1.0)

    def floor(shape):
        ring_ = shape.add([(300 * math.cos(math.tau * k / 24), 0, 300 * math.sin(math.tau * k / 24))
                           for k in range(24)], 0.6)
        shape.fan(shape.add([(0, 0, 0)], 0.6)[0], ring_, MOSS, towards=(0, 1, 0))
    scene.put(floor, (0.0, -0.8, 0.0))

    # The stream comes from far away and passes on the left.
    line = curve([scene.at(*p) for p in ((14, -0.5, 60), (9, -0.5, 34), (4.5, -0.5, 18), (3.5, -0.5, 9),
                                         (-1.5, -0.5, 1), (-6.5, -0.5, -7))], 40)

    def stream(shape):
        before = None
        for n, middle in enumerate(line):
            ahead = unit(add(line[min(n + 1, 39)], line[max(n - 1, 0)], -1))
            side = (-ahead[2], 0.0, ahead[0])
            pair = shape.add([add(middle, side, -1.7), add(middle, side, 1.7)], 0.85, 0.05)
            if before:
                shape.band(before, pair, CAP, closed=False, towards=(0, 1, 0))
            before = pair
    scene.put(stream)

    # Cushions of moss, larger and closer together far away. None stands in the stream.
    for behind, count, wide in ((-7, 6, 2.6), (-2.5, 7, 3.0), (3, 8, 3.6), (10, 9, 4.6), (20, 11, 6.5),
                                (34, 12, 9.0)):
        across_ = 0.62 * (22 + behind)
        for n in range(count):
            right = across_ * (2 * (n + rng.uniform(0.2, 0.8)) / count - 1)
            place = scene.at(right, -0.5, behind)
            if min(math.dist(place, p) for p in line) < 1.7 + 0.8 * wide * 0.7:
                continue
            cushion(right, behind + rng.uniform(-1.5, 1.5), wide * rng.uniform(0.75, 1.2),
                    wide * rng.uniform(0.5, 0.75))

    # Moss all around its foot: one heap that it grows out of, and smaller ones in front.
    for right, behind, wide, high in ((0.0, 0.0, 2.4, 1.35), (-1.0, -1.4, 1.5, 2.0),
                                      (1.05, -1.3, 1.6, 1.85), (0.1, -1.7, 1.5, 1.4),
                                      (-2.0, -3.2, 2.3, 1.4), (1.4, -3.8, 2.0, 1.2),
                                      (-0.2, -4.6, 1.7, 1.05)):
        cushion(right, behind, wide, high)

    # Other mushrooms, paler with the distance.
    for right, y, behind, turn, size, second in (
            (-4.6, -5.0, 24, 2.0, 0.92, False), (6.6, -9.0, 30, 0.4, 1.0, False),
            (-10.5, -3.4, 12, 4.0, 0.9, False), (15.0, -2.0, 24, 1.2, 1.0, False),
            (-9.0, -10.0, 44, 5.2, 1.1, False), (6.3, 1.8, 6.0, 2.6, 0.42, True),
            (9.5, 0.5, 12.0, 0.6, 0.62, True)):
        scene.put(whole_mushroom, scene.at(right, y, behind), turn,
                  size, second)

    def dim(shape):  # Behind the buttons nothing glows.
        small_mushrooms(shape, BARK, 0.15)
        shape.shades = [0.6 * shade for shade in shape.shades]
        shape.lights = [0.3 * light for light in shape.lights]
    for right, y, behind, turn, size in ((4.6, 0.9, -5.5, 0.8, 1.0), (-5.3, 1.3, -2.8, 2.4, 1.15),
                                         (6.8, 1.6, -1.0, 4.0, 1.1)):
        scene.put(dim, scene.at(right, y, behind), turn, size)

    for x, y, z, radius in ((0.5, 16.2, 0.0, 8.0), (1.7, 11.4, -3.3, 8.0), (-1.0, 9.8, 2.7, 6.5)):
        scene.halo(add((x, y, z), scene.back, -4.5), radius, 0.3)
    scene.halo(scene.at(-7, 9, 17), 9, 0.22)
    scene.halo(scene.at(9, 8, 22), 11, 0.24)
    scene.halo(scene.at(9.5, 6, 16), 6, 0.12, second=True)
    for n in range(26):  # Fireflies in the haze between the caps, none behind the name or buttons.
        down = 1
        while not 0.26 < down < 0.67:
            place = scene.at(rng.uniform(-5.5, 5.5), rng.gauss(9.5, 2.4), rng.uniform(-8, 8))
            down = scene.down(place)
        scene.spark(place, rng.uniform(0.045, 0.085), second=n % 3 > 0)
    scene.stars(38)
