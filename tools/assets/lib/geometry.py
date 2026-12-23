"""Mesh measurements in plain Python, used on exported files and before export.

A mesh is a list of (x, y, z) points and a list of (a, b, c) triangles. Points in
exactly the same place count as one, because GLB files repeat a point for each
face normal. Closed, outward meshes have every edge used once in each direction.
"""

import math


def subtract(a, b):
    return (a[0] - b[0], a[1] - b[1], a[2] - b[2])


def dot(a, b):
    return a[0] * b[0] + a[1] * b[1] + a[2] * b[2]


def cross(a, b):
    return (a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0])


def face_normal(points, triangle):
    """Not unit length: the length is twice the triangle's area."""
    a, b, c = (points[i] for i in triangle)
    return cross(subtract(b, a), subtract(c, a))


def volume_and_centre(points, triangles):
    """Returns (volume, centre of the volume). Inside-out meshes have a negative volume."""
    volume, centre = 0.0, [0.0, 0.0, 0.0]
    for triangle in triangles:
        a, b, c = (points[i] for i in triangle)
        part = dot(a, cross(b, c)) / 6
        volume += part
        for axis in range(3):
            centre[axis] += part * (a[axis] + b[axis] + c[axis]) / 4
    if abs(volume) < 1e-12:
        return volume, (0.0, 0.0, 0.0)
    return volume, tuple(value / volume for value in centre)


def bounds(points):
    """Returns (lowest corner, highest corner)."""
    return (tuple(min(p[i] for p in points) for i in range(3)),
            tuple(max(p[i] for p in points) for i in range(3)))


def bad_points(points):
    """Returns a reason if any point holds NaN or infinity, which no comparison would notice."""
    bad = sum(not all(map(math.isfinite, p)) for p in points)
    return f"{bad} points are not a finite number" if bad else ""


def weld(points, triangles):
    """Joins points in exactly the same place. Returns (points, triangles)."""
    index, joined = {}, []
    for point in points:
        joined.append(index.setdefault(tuple(point), len(index)))
    return list(index), [tuple(joined[i] for i in t) for t in triangles]


def pieces(triangles):
    """Splits triangles into groups that share no point."""
    parent = {}

    def root(i):
        parent.setdefault(i, i)
        while parent[i] != i:
            parent[i] = parent[parent[i]]
            i = parent[i]
        return i

    for a, b, c in triangles:
        parent[root(a)] = root(b)
        parent[root(b)] = root(c)
    groups = {}
    for triangle in triangles:
        groups.setdefault(root(triangle[0]), []).append(triangle)
    return list(groups.values())


def bevelled(points, faces, width):
    """A convex solid with every edge and corner cut back by `width`. Returns (points, triangles).

    List each face anticlockwise seen from outside. This is worked out apart from Blender's
    bevel, so it can say what size a bevelled shape should be.
    """
    corners, index, across, loops = [], {}, {}, []
    for number, face in enumerate(faces):
        for before, here, after in zip(face[-1:] + face[:-1], face, face[1:] + face[:1]):
            sides = []
            for other in (before, after):
                side = subtract(points[other], points[here])
                sides.append([v / math.hypot(*side) for v in side])
            # Moves the corner inside its face, to `width` from both edges.
            step = width / math.hypot(*cross(*sides))
            index[number, here] = len(corners)
            corners.append(tuple(p + step * (a + b) for p, a, b in zip(points[here], *sides)))
            across[here, after] = number
        loops.append([index[number, i] for i in face])
    around = {}
    for (start, end), face in across.items():
        other = across[end, start]
        around.setdefault(start, {})[other] = face
        if start < end:
            loops.append([index[face, end], index[face, start],
                          index[other, start], index[other, end]])
    for corner, following in around.items():
        loop = [next(iter(following))]
        while following[loop[-1]] != loop[0]:
            loop.append(following[loop[-1]])
        loops.append([index[face, corner] for face in loop])
    return corners, [(loop[0], loop[i], loop[i + 1])
                     for loop in loops for i in range(1, len(loop) - 1)]


def bevelled_pyramid(sides, radius, width):
    """A bevelled pyramid pointing up (+Y), centred, reaching `radius` from its centre."""
    size = radius
    for _ in range(10):
        base = size * math.sqrt(8) / 3
        turns = [2 * math.pi * i / sides for i in range(sides)]
        points = [(base * math.cos(t), -size / 3, -base * math.sin(t)) for t in turns]
        points.append((0, size, 0))
        faces = [tuple(reversed(range(sides)))]
        faces += [(i, (i + 1) % sides, sides) for i in range(sides)]
        points, triangles = bevelled(points, faces, width)
        centre = volume_and_centre(points, triangles)[1]
        points = [subtract(p, centre) for p in points]
        size += radius - max(math.hypot(*p) for p in points)
    return points, triangles


def surface_problems(points, triangles):
    """Returns a list of reasons the mesh is not closed with all faces outward."""
    if not triangles:
        return ["has no triangles"]
    bad = bad_points(points)
    if bad:
        return [bad]
    points, triangles = weld(points, triangles)
    problems = []

    flat = sum(math.hypot(*face_normal(points, t)) < 1e-9 for t in triangles)
    if flat:
        problems.append(f"{flat} triangles have no area")

    edges = {}
    for a, b, c in triangles:
        for start, end in ((a, b), (b, c), (c, a)):
            forward_back = edges.setdefault((min(start, end), max(start, end)), [0, 0])
            forward_back[start > end] += 1
    holes = sum(sum(uses) == 1 for uses in edges.values())
    crowded = sum(sum(uses) > 2 for uses in edges.values())
    flipped = sum(uses in ([2, 0], [0, 2]) for uses in edges.values())
    if holes:
        problems.append(f"not closed: {holes} edges belong to only one face")
    if crowded:
        problems.append(f"{crowded} edges belong to more than two faces")
    if flipped:
        problems.append(f"inside-out faces: they disagree across {flipped} edges")
    if not (holes or crowded or flipped):
        inside_out = sum(volume_and_centre(points, piece)[0] <= 0 for piece in pieces(triangles))
        if inside_out:
            problems.append(f"inside-out faces: {inside_out} whole pieces face inwards")
    return problems
