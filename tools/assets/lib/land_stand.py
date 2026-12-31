"""How the pieces of a land stand: on the snow, beside each other, and closed. Plain Python, for
land_rules.py, except `seen_from_behind`, `loose_ropes` and what they need, which use Blender.
"""

import math

LOW_M, HIGH_M = -0.3, 3.2  # Between these heights things are in each other's way.
TOUCH_M = 0.09  # From the middle of the end of a rope to the skin of the next one.
FOOT_M, UNDER_M = 0.3, 0.35  # The lowest part of a thing, and how near to a thing its support is.


def bodies(points, triangles):
    """[(corners, triangles)] of the parts that hang together. A file has one corner several times."""
    first = {}
    same = [first.setdefault(tuple(round(v, 3) for v in p), i) for i, p in enumerate(points)]
    parent = list(range(len(points)))

    def root(i):
        while parent[i] != i:
            parent[i] = parent[parent[i]]
            i = parent[i]
        return i
    for a, b, c in triangles:
        parent[root(same[b])] = root(same[a])
        parent[root(same[c])] = root(same[a])
    found = {}
    for triangle in triangles:
        found.setdefault(root(same[triangle[0]]), []).append(tuple(same[i] for i in triangle))
    return [(sorted({i for t in own for i in t}), own) for own in found.values()]


def feet(points, triangles):
    """The lowest corners of each part that stands on the snow, and not on or at another part."""
    parts = []
    for corners, _ in bodies(points, triangles):
        own = [points[i] for i in corners]
        parts.append((own, [min(p[k] for p in own) for k in range(3)], [max(p[k] for p in own)
                                                                       for k in range(3)]))
    found = []
    for own, low, high in parts:
        held = any(below[1] < low[1] - 0.05 and all(below[k] - UNDER_M < high[k] and above[k] + UNDER_M > low[k]
                                                    for k in range(3))
                   for _, below, above in parts)
        if low[1] < 1.0 and not held:  # What is higher is a roof.
            found += [p for p in own if p[1] < low[1] + FOOT_M]
    return found


def hull(points):
    """The corners around some points of a plane, in order."""
    points = sorted(set(points))
    if len(points) < 3:
        return points
    ends = []
    for line in (points, points[::-1]):
        chain = []
        for p in line:
            while len(chain) > 1 and ((chain[-1][0] - chain[-2][0]) * (p[1] - chain[-2][1])
                                      - (chain[-1][1] - chain[-2][1]) * (p[0] - chain[-2][0])) <= 0:
                chain.pop()
            chain.append(p)
        ends += chain[:-1]
    return ends


def outlines(points, triangles):
    """Seen from above, the parts of a model that are near the snow: lists of its own points."""
    found = []
    for corners, _ in bodies(points, triangles):
        own = [points[i] for i in corners if LOW_M <= points[i][1] <= HIGH_M]
        ring = hull([(p[0], p[2]) for p in own])
        if len(ring) > 2:
            found.append([(x, 0.0, z) for x, z in ring])
    return found


def overlap(one, other):
    """How far two outlines reach into each other, 0 if a line fits between them."""
    least = math.inf
    for ring in (one, other):
        for (a, b), (c, d) in zip(ring, ring[1:] + ring[:1]):
            long = math.hypot(c - a, d - b)
            if long < 1e-6:
                continue
            nx, ny = (d - b) / long, (a - c) / long
            first, second = ([x * nx + y * ny for x, y in r] for r in (one, other))
            least = min(least, max(first) - min(second), max(second) - min(first))
            if least <= 0:
                return 0.0
    return least


def tree(points, triangles):
    from mathutils.bvhtree import BVHTree
    return BVHTree.FromPolygons([tuple(p) for p in points], [tuple(t) for t in triangles])


def seen_from_behind(points, triangles, turns, steps=44):
    """The largest share of a model through which one looks, over some views of the camera: it shows
    only insides of faces there, so it has a hole. `turns`: degrees around it, 0 from the front."""
    from mathutils import Vector
    net, worst = tree(points, triangles), 0.0
    middle = Vector([(min(p[k] for p in points) + max(p[k] for p in points)) / 2 for k in range(3)])
    reach = max((Vector(p) - middle).length for p in points)
    for turn in turns:
        for up in (20, 40):  # As one sees it from 12 m up, nearer than 35 m.
            a, b = math.radians(turn), math.radians(up)
            out = Vector((math.sin(a) * math.cos(b), math.sin(b), math.cos(a) * math.cos(b)))
            right = Vector((math.cos(a), 0, -math.sin(a)))
            over, hits, holes = out.cross(right), 0, 0
            for r in range(steps):
                for c in range(steps):
                    start = middle + out * reach * 2 + right * reach * (2 * (c + 0.5) / steps - 1) + (
                        over * reach * (2 * (r + 0.5) / steps - 1))
                    place, normal, _, _ = net.ray_cast(start, -out)
                    # What is under the snow does not show.
                    if place is None or place.y < 0.1:
                        continue
                    hits += 1
                    # The game does not draw a face from behind, so it shows what comes after it.
                    while place is not None and normal.dot(out) < 0:
                        place, normal, _, _ = net.ray_cast(place - out * 0.002, -out)
                    holes += place is None
            worst = max(worst, holes / max(hits, 1))
    return worst


def loose_ropes(points, triangles, slots, slot, rim):
    """How far each end of a rope is from the rim of the pane or from what holds it, if that is more
    than nothing: [(metres, end)]. A rope is a part of the colour `slot` with three sides and open ends."""
    from mathutils import Vector
    parts, found = bodies(points, triangles), []
    for number, (_, own) in enumerate(parts):
        if slots[own[0][0]] != slot:
            continue
        others = [t for n, (_, part) in enumerate(parts) if n != number for t in part]
        net, edges = tree(points, others), {}
        for t in own:
            for k in range(3):
                edges.setdefault(frozenset((t[k], t[(k + 1) % 3])), []).append(1)
        rings, ends = {}, []
        for a, b in (tuple(e) for e, faces in edges.items() if len(faces) == 1):
            rings.setdefault(a, set()).add(b)
            rings.setdefault(b, set()).add(a)
        while rings:
            loop, todo = set(), [next(iter(rings))]
            while todo:
                i = todo.pop()
                if i in rings:
                    loop.add(i)
                    todo += rings.pop(i)
            end = sum((Vector(points[i]) for i in loop), Vector()) / len(loop)
            if len(loop) == 3:  # More if two lengths of the rope share a corner.
                ends.append(end)
        for end in ends:
            if any(other is not end and (other - end).length < TOUCH_M for other in ends):
                continue  # Two lengths of the same rope meet here.
            place, normal, _, away = net.find_nearest(end)
            to_rim = abs(math.hypot(end.x, end.y) - rim)
            gap = min(to_rim if to_rim > 0.06 else 0.0,
                      0.0 if (end - place).dot(normal) < 0 or away < TOUCH_M else away)
            if gap:
                found.append((gap, tuple(round(v, 2) for v in end)))
    return found
