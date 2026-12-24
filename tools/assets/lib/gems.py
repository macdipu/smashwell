"""The shapes of cut gems, in plain Python, for make_gem.py and check.py. z is up."""

import math

from geometry import volume_and_centre

# How far the two points at a corner of the square are to each side of it, in degrees. Small
# enough that the outline stays a square with cropped corners, and does not become round.
GIRDLE_SPREAD, STEP_SPREAD = 13.0, 14.0


def cut_amber(sides, radius):
    """A square crystal with cropped corners. The game sees it from above.

    From the top down: a small table, a star of triangles, a steep step, a thin girdle and the
    pavilion. Facets next to each other face different ways, so they never have one brightness.
    Returns (points, faces). Its centre of volume is at 0, and its furthest points are at
    `radius`, because that is the size the game rules hit.
    """
    def cropped(reach, z, spread):
        """Two points at each corner of a square."""
        turns = [math.tau * i / sides + part * math.radians(spread)
                 for i in range(sides) for part in (-1, 1)]
        return [(reach * math.cos(t), reach * math.sin(t), z) for t in turns]

    count = 2 * sides
    table = [(reach * math.cos(math.pi * i / sides), reach * math.sin(math.pi * i / sides), 0.5)
             for i in range(count) for reach in ((0.42, 0.36)[i % 2],)]
    points = [*cropped(1.0, 0.03, GIRDLE_SPREAD), *cropped(0.78, 0.31, STEP_SPREAD), *table,
              *cropped(1.0, -0.03, GIRDLE_SPREAD), (0.0, 0.0, -0.75)]
    girdle, step, top, under = (count * n for n in range(4))
    faces = [tuple(range(top, top + count))]
    for i in range(count):
        j, before = (i + 1) % count, (i - 1) % count
        faces += [(girdle + i, girdle + j, step + j, step + i),
                  (step + i, step + j, top + i), (top + before, step + i, top + i),
                  (under + i, under + j, girdle + j, girdle + i),
                  (under + j, under + i, len(points) - 1)]
    _, centre = volume_and_centre(points, [(f[0], f[n], f[n + 1]) for f in faces
                                           for n in range(1, len(f) - 1)])
    points = [tuple(v - m for v, m in zip(p, centre)) for p in points]
    size = radius / max(math.hypot(*p) for p in points)
    return [tuple(v * size for v in p) for p in points], faces
