"""The shape of the Feather, in plain Python, for make_item.py and check.py. z is up."""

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
