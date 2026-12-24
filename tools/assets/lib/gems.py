"""The shapes of cut gems, in plain Python, for make_gem.py and check.py. z is up."""

import math

from geometry import volume_and_centre

# How far the two points at a corner of the square are to each side of it, in degrees. Small
# enough that the outline stays a square with cropped corners, and does not become round.
GIRDLE_SPREAD, STEP_SPREAD = 13.0, 11.1


def cut_amber(sides, radius):
    """A square crystal with cropped corners. The game sees it from above.

    From the top down: a small table, a star of triangles, a wide step, a thin girdle and the
    pavilion. The star is cut a little inwards: its facets tilt by turns about 22, 47 and 60
    degrees, so that neighbours never have one brightness, whichever way the gem is turned.
    Returns (points, faces). Its centre of volume is at 0, and its furthest points are at
    `radius`, because that is the size the game rules hit.
    """
    def cropped(reach, z, spread):
        """Two points at each corner of a square."""
        turns = [math.tau * i / sides + part * math.radians(spread)
                 for i in range(sides) for part in (-1, 1)]
        return [(reach * math.cos(t), reach * math.sin(t), z) for t in turns]

    count = 2 * sides
    # Points of the star. Every second one is a corner of the table and the others are lower.
    star = [(reach * math.cos(math.pi * i / sides), reach * math.sin(math.pi * i / sides), z)
            for i in range(count) for reach, z in (((0.32, 0.76), (0.34, 0.56))[i % 2],)]
    points = [*cropped(1.0, 0.03, GIRDLE_SPREAD), *cropped(0.726, 0.455, STEP_SPREAD), *star,
              *cropped(1.0, -0.03, GIRDLE_SPREAD), (0.0, 0.0, -0.75)]
    girdle, step, top, under = (count * n for n in range(4))
    faces = [tuple(range(top, top + count, 2)),
             *((top + i - 1, top + i, top + (i + 1) % count) for i in range(1, count, 2))]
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
