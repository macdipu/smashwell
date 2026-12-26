"""The shapes of the ball and the power-ups, in plain Python, for make_item.py, make_mech.py and
check.py. z is up."""

import math

from geometry import volume_and_centre

BARBS = 9  # On each side of the quill. Each is one blade with a crease, so that the light shows it.
QUILL_STEPS = 8
ROOTS = (0.2, 0.9)  # Where the barbs start on the quill. Below is the bare quill.
ENDS = (0.3, 1.0)  # Which part of the quill their outer ends lie beside. They lean to the tip.
WIDE, NARROW = 0.29, 0.2  # A feather has a wide and a narrow side, as shares of its length.
SPLITS = {WIDE: (3, 6), NARROW: (4,)}  # Barbs with an open gap before them. A leaf has none.
BEND = 0.17  # How far the quill bends, as a share of its length.
TURN_DEGREES = 52  # It lies across the screen, not along an edge.

# Shares of the radius that the rules hit.
BURST_CORE = 0.56
SPIKE_WIDE, SPIKE_SIDES = 0.21, 5  # Half the width of a spike at its foot.
SPIKE_FOOT = 0.42  # Inside the core.
SPIKES_DOWN = (-3, 12, 52)  # Degrees below level: beside the axis of rocking, across it, and below.

DROP_SIDES = 10
DROP_TIP = 2.1
# From the tip to the round end: how far along, and how wide, if the round part has a radius of 1.
# The neck is a little hollow and runs on into the round part, or the light would show a ring.
DROP_NECK = ((1.9, 0.09), (1.68, 0.2), (1.46, 0.32), (1.24, 0.442), (1.02, 0.565), (0.8, 0.692))
DROP_ROUND = (31, 15, -1, -17, -34, -51, -70)  # Degrees on the round part.


def ball(radius, squares):
    """A cube whose sides are split into squares and pushed out to a sphere.

    Its triangles are more even than on a ball with poles, so the outline stays round.
    """
    n = squares
    steps = [math.tan(math.pi / 4 * (2 * i / n - 1)) for i in range(n + 1)]  # Equal angles.
    points, index, faces = [], {}, []

    def point(side, sign, i, j):
        cube = [0, 0, 0]
        cube[side], cube[(side + 1) % 3], cube[(side + 2) % 3] = sign * n, 2 * i - n, 2 * j - n
        if tuple(cube) not in index:
            index[tuple(cube)] = len(points)
            place = [0, 0, 0]
            place[side], place[(side + 1) % 3], place[(side + 2) % 3] = sign, steps[i], steps[j]
            points.append(tuple(radius * v / math.hypot(*place) for v in place))
        return index[tuple(cube)]

    for side in range(3):
        for sign in (1, -1):
            for i in range(n):
                for j in range(n):
                    corners = [(i, j), (i + 1, j), (i + 1, j + 1), (i, j + 1)][::sign]
                    faces.append(tuple(point(side, sign, *c) for c in corners))
    return points, faces


def _sized(points, faces, radius):
    """Puts the centre of volume at 0 and the furthest point at `radius`."""
    _, centre = volume_and_centre(points, [(f[0], f[n], f[n + 1]) for f in faces
                                           for n in range(1, len(f) - 1)])
    points = [tuple(v - m for v, m in zip(p, centre)) for p in points]
    size = radius / max(math.hypot(*p) for p in points)
    return [tuple(v * size for v in p) for p in points], faces


def spikes():
    """The directions of the spikes: a ring of 8 around the middle and 4 below it. None is above,
    because a spike that points at the camera looks like a hole in the core. The lower ones come
    into view when the game rocks power-ups."""
    def direction(turn, down):
        turn, down = math.radians(turn), math.radians(down)
        return math.cos(down) * math.cos(turn), math.cos(down) * math.sin(turn), -math.sin(down)
    return [*(direction(45 * i + 22.5, SPIKES_DOWN[i % 4 in (1, 2)]) for i in range(8)),
            *(direction(90 * i, SPIKES_DOWN[2]) for i in range(4))]


def burst(radius):
    """A round core with 12 spikes that reach into it. Returns (points, faces). Its centre of
    volume is at 0, and its furthest point at `radius`."""
    points, faces = ball(BURST_CORE, 4)
    for direction in spikes():
        flat = math.hypot(direction[0], direction[1])
        side = (-direction[1] / flat, direction[0] / flat, 0.0)
        other = (direction[1] * side[2] - direction[2] * side[1],
                 direction[2] * side[0] - direction[0] * side[2],
                 direction[0] * side[1] - direction[1] * side[0])
        first = len(points)
        for i in range(SPIKE_SIDES):
            turn = math.tau * i / SPIKE_SIDES
            points.append(tuple(SPIKE_FOOT * d + SPIKE_WIDE * (a * math.cos(turn) + b * math.sin(turn))
                                for d, a, b in zip(direction, side, other)))
        points.append(direction)
        foot = [first + i for i in range(SPIKE_SIDES)]
        faces.append(tuple(foot[::-1]))
        faces += [(foot[i], foot[(i + 1) % SPIKE_SIDES], first + SPIKE_SIDES)
                  for i in range(SPIKE_SIDES)]
    return _sized(points, faces, radius)


def rain(radius):
    """A drop that lies flat, because the game sees it from above. Its tip points up the screen,
    which is Blender's +y. Returns (points, faces)."""
    rings = [*DROP_NECK, *((math.sin(math.radians(a)), math.cos(math.radians(a)))
                           for a in DROP_ROUND)]
    points = [(wide * math.cos(math.tau * i / DROP_SIDES), along,
               wide * math.sin(math.tau * i / DROP_SIDES))
              for along, wide in rings for i in range(DROP_SIDES)]
    faces = [(n + i, n + (i + 1) % DROP_SIDES, n + DROP_SIDES + (i + 1) % DROP_SIDES,
              n + DROP_SIDES + i)
             for n in range(0, len(points) - DROP_SIDES, DROP_SIDES) for i in range(DROP_SIDES)]
    last, tip, end = len(points) - DROP_SIDES, len(points), len(points) + 1
    points += [(0.0, DROP_TIP, 0.0), (0.0, -1.0, 0.0)]
    faces += [(tip, (i + 1) % DROP_SIDES, i) for i in range(DROP_SIDES)]
    faces += [(end, last + i, last + (i + 1) % DROP_SIDES) for i in range(DROP_SIDES)]
    _, centre = volume_and_centre(points, [(f[0], f[n], f[n + 1]) for f in faces
                                           for n in range(1, len(f) - 1)])
    size = radius / (DROP_TIP - centre[1])
    return [(size * x, size * (y - centre[1]), size * z) for x, y, z in points], faces


def _quill(t):
    """A point on the middle of the quill, at the share t of its length."""
    return (t - 0.5, -BEND * (2 * t - 0.8) ** 2, 0.06 * math.sin(math.pi * t))


def _beside(t, away, drop):
    """A point `away` from the quill, at a right angle to it, and lower by `drop`."""
    x, y, z = _quill(t)
    slope = -4 * BEND * (2 * t - 0.8)
    length = math.hypot(1, slope)
    return x - away * slope / length, y + away / length, z - drop


def _outline(share):
    """The width of the vane from its foot at 0 to its tip at 1: round below, pointed above."""
    return (0.6 + 0.4 * math.sin(math.pi / 2 * min(share / 0.4, 1))) * (1 - share ** 2.4) ** 0.8


def feather_place(t, side, share):
    """A point of the feather seen from above, for its menu icon, with y up the screen and a length
    of about 1. t runs from the foot at 0 to the tip at 1: along the quill if share is 0, and along
    the vane if not. side is 1 for the wide side and -1 for the narrow one. share is how far out the
    point lies, up to 1 on the edge of the vane."""
    along, away = t, 0.0
    if share:
        along = ENDS[0] + (ENDS[1] - ENDS[0]) * t
        away = side * (WIDE if side > 0 else NARROW) * _outline(min(t, 1)) * share
    x, y, _ = _beside(along, away, 0.0)
    turn = math.radians(TURN_DEGREES)
    return x * math.cos(turn) - y * math.sin(turn), x * math.sin(turn) + y * math.cos(turn)


def feather(radius):
    """A curved quill with creased barbs on both sides. Returns (points, faces).

    It lies flat, because the game sees it from above. It is made of closed pieces that reach into
    each other. Its centre of volume is at 0, and its furthest point at `radius`.
    """
    points, faces = [], []

    def add(corners, sides):
        first = len(points)
        points.extend(corners)
        # Triangles, because these sides are not flat and Blender could split them another way.
        faces.extend((first + side[0], first + side[n], first + side[n + 1])
                     for side in sides for n in range(1, len(side) - 1))

    def between(ends, share):
        return ends[0] + (ends[1] - ends[0]) * share

    for side, wide in ((1, WIDE), (-1, NARROW)):
        for number in range(BARBS):
            first, last = number / BARBS, (number + 1) / BARBS
            root, end = between(ROOTS, first), between(ROOTS, last + 0.02)
            split = 0.045 if number in SPLITS[wide] else 0.0
            # The roots of both sides cross under the quill, so that no gap shows there.
            corners = [_beside(root, -side * 0.006, 0.012),
                       _beside(between(ENDS, first + split),
                               side * wide * 0.94 * _outline(first), 0.03),
                       _beside(between(ENDS, last), side * wide * _outline(last), 0.036),
                       _beside(end, -side * 0.006, 0.012),
                       _beside((root + end) / 2, side * 0.004, -0.02)]
            sides = [(0, 1, 4), (1, 2, 4), (2, 3, 4), (3, 0, 4), (3, 2, 1, 0)]
            add(corners, sides if side < 0 else [face[::-1] for face in sides])

    # The quill: four sides, thick at the foot and pointed at the tip.
    rings = []
    for number in range(QUILL_STEPS):
        t = 0.02 + 0.9 * number / (QUILL_STEPS - 1)
        x, y, z = _quill(t)
        thick = 0.02 * (1 - 0.7 * t)
        rings += [(x, y - thick, z + 0.03), (x, y, z + 0.03 + 1.3 * thick),
                  (x, y + thick, z + 0.03), (x, y, z - thick)]
    foot, tip = _quill(0.0), _quill(1.0)
    last = 4 * (QUILL_STEPS - 1)
    sides = [(i + j, i + (j + 1) % 4, i + 4 + (j + 1) % 4, i + 4 + j)
             for i in range(0, last, 4) for j in range(4)]
    start, end = len(rings), len(rings) + 1
    sides += [(start, (j + 1) % 4, j) for j in range(4)]
    sides += [(last + j, last + (j + 1) % 4, end) for j in range(4)]
    add([*rings, (foot[0], foot[1], foot[2] + 0.03), tip], [face[::-1] for face in sides])

    _, centre = volume_and_centre(points, faces)
    turn = math.radians(TURN_DEGREES)
    points = [tuple(v - m for v, m in zip(p, centre)) for p in points]
    size = radius / max(math.hypot(*p) for p in points)
    return [(size * (x * math.cos(turn) - y * math.sin(turn)),
             size * (x * math.sin(turn) + y * math.cos(turn)), size * z)
            for x, y, z in points], faces
