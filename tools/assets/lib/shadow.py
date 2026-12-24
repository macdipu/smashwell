"""Works out how open each corner of a model is, for the shadow baked into its vertex colour.

    shades = shadow.bake(points, triangles, normals, around=[(points, triangles)])

1 is fully open and 0 is as dark as it gets. The game keeps this in the red channel of COLOR_0.
Needs Blender, for its ray casting. The rays are always the same ones, so the same model always
gives the same shadow.
"""

import math

from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

RAYS = 128
REACH_M = 0.75  # Things further away give no shadow.
LIFT_M = 0.004  # Rays start this far off the surface, so that they do not hit it at once.
OPEN = 0.03  # Hidden by the curve of the shaft alone.
STRENGTH = 1.5  # Relief is shallow, so the true shadow would hardly show.
STEPS = 100  # Shades are rounded, so that a last-digit difference in a ray changes nothing.


def _directions():
    """Even directions around +z, more of them near it, as soft light falls on a surface."""
    golden = math.pi * (3 - math.sqrt(5))
    result = []
    for n in range(RAYS):
        out = math.sqrt((n + 0.5) / RAYS)
        result.append(Vector((out * math.cos(n * golden), out * math.sin(n * golden),
                              math.sqrt(1 - out * out))))
    return result


def bake(points, triangles, normals, around=(), strength=STRENGTH, reach=REACH_M):
    """One shade for each corner of each triangle. normals has one entry for each too.

    around: other models that give shadow, as (points, triangles).
    """
    all_points, all_triangles = list(points), list(triangles)
    for more_points, more_triangles in around:
        first = len(all_points)
        all_points += more_points
        all_triangles += [tuple(first + i for i in t) for t in more_triangles]
    tree = BVHTree.FromPolygons(all_points, all_triangles, all_triangles=True)
    directions, known, shades = _directions(), {}, []
    for n, triangle in enumerate(triangles):
        for k, i in enumerate(triangle):
            key = (i, tuple(round(v, 4) for v in normals[3 * n + k]))
            if key not in known:
                normal = Vector(key[1]).normalized()
                start = Vector(points[i]) + normal * LIFT_M
                turn = normal.to_track_quat("Z", "Y").to_matrix()
                hidden = 0.0
                for direction in directions:
                    distance = tree.ray_cast(start, turn @ direction, reach)[3]
                    if distance is not None:
                        hidden += 1 - distance / reach
                open_share = max(0.0, 1 - strength * max(0.0, hidden / RAYS - OPEN))
                known[key] = round(open_share * STEPS) / STEPS
            shades.append(known[key])
    return shades


def soften(triangles, shades, most):
    """Lightens dark corners until no triangle goes from light to dark by more than `most`.

    Where two shapes pass through each other, corners hidden inside one of them are black, and
    the triangles between them and the open ones would show as ragged dark teeth.
    """
    corners = [i for t in triangles for i in t]
    best = {}
    for i, shade in zip(corners, shades, strict=True):
        best[i] = max(shade, best.get(i, 0.0))
    changed = True
    while changed:
        changed = False
        for triangle in triangles:
            least = max(best[i] for i in triangle) - most
            for i in triangle:
                if best[i] < least - 1e-9:
                    best[i], changed = least, True
    return [round(best[i], 3) for i in corners]


def turned(points, degrees, up):
    """Points turned around z and moved up, for the section next to this one."""
    matrix = Matrix.Translation((0, 0, up)) @ Matrix.Rotation(math.radians(degrees), 4, "Z")
    return [tuple(matrix @ Vector(p)) for p in points]
