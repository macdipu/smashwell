"""The shapes of cut gems and their pieces, in plain Python, for make_gem.py and check.py. z is up.

The three gems differ in outline, because from far away only that shows: amber is a square, jade a
long pointed diamond and star has five arms.
"""

import math

from geometry import dot, face_normal, subtract, volume_and_centre

# How far the two points at a corner of the square are to each side of it, in degrees. Small
# enough that the outline stays a square with cropped corners, and does not become round.
GIRDLE_SPREAD, STEP_SPREAD = 13.0, 11.1

JADE_WIDTH = 0.66  # Of its length. A rounder one looks like amber from 30 m away.
STAR_NOTCH = 0.46  # From the middle to a notch, as a share of the way to a point.

PIECES = 8
SMALLEST_PIECE, LARGEST_PIECE = 0.06, 0.22  # Shares of the volume.
TRIES = 5000


def _sized(points, faces, radius):
    """Puts the centre of volume at 0 and the furthest point at `radius`."""
    _, centre = volume_and_centre(points, [(f[0], f[n], f[n + 1]) for f in faces
                                           for n in range(1, len(f) - 1)])
    points = [tuple(v - m for v, m in zip(p, centre)) for p in points]
    size = radius / max(math.hypot(*p) for p in points)
    return [tuple(v * size for v in p) for p in points], faces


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
    return _sized(points, faces, radius)


def cut_jade(sides, radius):
    """A diamond as on a playing card, with an extra corner in the middle of each of its sides.

    From the top down: a folded roof, two rings of triangles, a thin girdle and the pavilion. Every
    facet is a triangle, while amber has wide steps.
    """
    if sides != 8:
        raise ValueError(f"the jade gem has 8 sides, not {sides}")
    quarter = [(1.0, 0.0), (0.56, 0.42), (0.0, JADE_WIDTH), (-0.56, 0.42)]
    outline = [*quarter, *((-x, -y) for x, y in quarter)]
    middles = [((a + c) / 2, (b + d) / 2)
               for (a, b), (c, d) in zip(outline, outline[1:] + outline[:1])]
    # Every second corner of the roof is lower, which folds it.
    roof = [(0.4 * x, 0.4 * y, 0.66) if i % 2 == 0 else (0.42 * x, 0.42 * y, 0.3)
            for i, (x, y) in enumerate(outline)]
    points = [*((x, y, 0.03) for x, y in outline),
              *((0.88 * x, 0.88 * y, 0.28) for x, y in middles), *roof,
              *((x, y, -0.03) for x, y in outline), (0.0, 0.0, 0.66), (0.0, 0.0, -0.62)]
    ring, top, under = sides, 2 * sides, 3 * sides
    peak, low = 4 * sides, 4 * sides + 1
    faces = []
    for i in range(sides):
        j, before = (i + 1) % sides, (i - 1) % sides
        faces += [(i, j, ring + i), (ring + before, i, ring + i),
                  (ring + before, ring + i, top + i), (ring + i, top + j, top + i),
                  (top + i, top + j, peak),
                  (under + i, under + j, j, i), (under + j, under + i, low)]
    return _sized(points, faces, radius)


def cut_star(arms, radius):
    """A star with a ridge along every arm and a valley to every notch, thick in the middle."""
    count = 2 * arms
    outline = [(reach * math.cos(math.pi * i / arms), reach * math.sin(math.pi * i / arms))
               for i in range(count) for reach in ((1.0, STAR_NOTCH)[i % 2],)]
    ring = [(0.62 * x, 0.62 * y, 0.3) if i % 2 == 0 else (0.44 * x, 0.44 * y, 0.16)
            for i, (x, y) in enumerate(outline)]
    points = [*((x, y, 0.05) for x, y in outline), *ring, *((x, y, -0.05) for x, y in outline),
              (0.0, 0.0, 0.52), (0.0, 0.0, -0.5)]
    peak, low = 3 * count, 3 * count + 1
    faces = []
    for i in range(count):
        j = (i + 1) % count
        a, b = count + i, count + j
        faces += [(i, j, a), (j, b, a)] if i % 2 == 0 else [(i, j, b), (i, b, a)]
        faces += [(a, b, peak), (2 * count + i, 2 * count + j, j, i),
                  (2 * count + j, 2 * count + i, low)]
    return _sized(points, faces, radius)


def cut(style, kind):
    """The whole gem of a kind, as style.json describes it."""
    gem, radius = style["gems"][kind], style["sharedSizes"]["gemRadiusM"]["value"]
    if kind == "star":
        return cut_star(gem["points"], radius)
    return {"amber": cut_amber, "jade": cut_jade}[kind](gem["sides"], radius)


# --- Broken gems ------------------------------------------------------------------

def triangles_of(faces):
    return [(f[0], f[n], f[n + 1]) for f in faces for n in range(1, len(f) - 1)]


def break_up(points, faces, radius, rng):
    """Breaks a gem along the edges of its facets into 8 pieces that meet at one place inside it.

    Together the pieces are exactly the whole gem, so nothing moves when it breaks. Tries places
    and directions from `rng` until every piece is in one part and none is tiny or huge. Returns a
    list of (points, faces).
    """
    for _ in range(TRIES):
        middle = tuple(rng.uniform(-0.15, 0.15) * radius for _ in range(3))
        if not _sees_all(points, faces, middle):
            continue
        groups = _grouped(points, faces, middle, _directions(rng))
        rims = [_rim(group) for group in groups]
        if len(groups) != PIECES or None in rims:
            continue
        pieces = [_piece(points, group, rim, middle) for group, rim in zip(groups, rims)]
        volumes = [volume_and_centre(p, triangles_of(f))[0] for p, f in pieces]
        whole = sum(volumes)
        if min(volumes) >= SMALLEST_PIECE * whole and max(volumes) <= LARGEST_PIECE * whole:
            return pieces
    raise ValueError(f"no good pieces in {TRIES} tries")


def _sees_all(points, faces, middle):
    """Whether every face can be seen from the middle, so that no two pieces overlap."""
    return all(dot(face_normal(points, face[:3]), subtract(points[face[0]], middle)) > 0
               for face in faces)


def _directions(rng):
    """4 upward and 4 downward, moved a little and turned at random. The lower ones lie between the
    upper ones, so that from above no piece flies off behind another."""
    turn, result = rng.uniform(0, math.tau), []
    for number in range(PIECES):
        around = turn + math.tau * number / PIECES + rng.uniform(-0.2, 0.2)
        up = (0.7 if number % 2 else -0.7) + rng.uniform(-0.25, 0.25)
        result.append((math.cos(around), math.sin(around), up))
    return result


def _grouped(points, faces, middle, directions):
    """Gives each face to the direction that its centre lies in. Leaves out empty groups."""
    groups = [[] for _ in directions]
    for face in faces:
        centre = [sum(points[i][axis] for i in face) / len(face) - middle[axis]
                  for axis in range(3)]
        near = [dot(centre, d) / math.hypot(*d) for d in directions]
        groups[near.index(max(near))].append(face)
    return [group for group in groups if group]


def _rim(group):
    """The edges around a group of faces, in order, or None if it is not one patch without holes."""
    edges = {edge for face in group for edge in zip(face, face[1:] + face[:1])}
    after = {i: j for i, j in edges if (j, i) not in edges}
    if len(after) != sum((j, i) not in edges for i, j in edges):
        return None  # The rim touches itself at a corner.
    start = min(after)
    rim = [(start, after[start])]
    while rim[-1][1] != start:
        rim.append((rim[-1][1], after[rim[-1][1]]))
    if len(rim) != len(after):
        return None
    # One patch without holes, by counting corners, edges and faces.
    corners = len({i for face in group for i in face})
    lines = len({frozenset(edge) for edge in edges})
    return rim if corners - lines + len(group) == 1 else None


def _piece(points, group, rim, middle):
    """The solid between a patch of the surface and the middle."""
    used = sorted({i for face in group for i in face})
    index = {i: n for n, i in enumerate(used)}
    return ([*(points[i] for i in used), middle],
            [*(tuple(index[i] for i in face) for face in group),
             *((index[j], index[i], len(used)) for i, j in rim)])
