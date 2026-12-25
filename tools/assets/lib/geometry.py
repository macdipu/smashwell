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


def joined(mesh, shell=None, near=1e-4):
    """The mesh with the triangles of `shell`, whose points move to those of the mesh if near."""
    points, triangles = mesh
    if not shell:
        return points, triangles
    first = len(points)
    moved = [min(points, key=lambda p: math.dist(p, q)) for q in shell[0]]
    return ([*points, *(p if math.dist(p, q) <= near else q for p, q in zip(moved, shell[0]))],
            [*triangles, *(tuple(first + i for i in t) for t in shell[1])])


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


def surface_problems(points, triangles, is_open=False):
    """Returns a list of reasons the mesh is not closed with all faces outward. With is_open=True it
    may have holes, where faces are left out that nobody sees, and only broken faces count."""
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
    if holes and not is_open:
        problems.append(f"not closed: {holes} edges belong to only one face")
    if crowded:
        problems.append(f"{crowded} edges belong to more than two faces")
    if flipped:
        problems.append(f"inside-out faces: they disagree across {flipped} edges")
    if not (is_open or holes or crowded or flipped):
        inside_out = sum(volume_and_centre(points, piece)[0] <= 0 for piece in pieces(triangles))
        if inside_out:
            problems.append(f"inside-out faces: {inside_out} whole pieces face inwards")
    return problems
