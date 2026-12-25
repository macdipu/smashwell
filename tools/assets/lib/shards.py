"""Cuts a round glass pane into convex shards. Pure Python: no bpy, no numpy.

    style, manifest = asset_config.load()
    pane = shards.pane_settings(style)
    pieces = shards.cut_pane(pane, seed=5001, pattern=1)
    vertices, faces = shards.shard_prism(pieces[0], pane)
    text = shards.to_json_text(shards.to_data(pieces, pane, "glass_flat_break_01", "flat", 1, 5001))

The same seed and pattern always give the same shards. The seed drives trial layouts, and the
first one with no `problems()`, no tiny edges and a bevel on every shard is used.

Patterns (each has its own look, and the seed varies it):
    1 web      straight spokes crossed by two rings
    2 burst    long daggers meeting at one point, between shorter wedges
    3 mosaic   uneven Voronoi cells
    4 slabs    long cracks running side by side, with cross cracks

Panes with an opening
    `pane_settings(style, "gap")` and `pane_settings(style, "rotating")` give a pane with one round
    opening. Everything here then works as for a flat pane. The opening is always in the same
    place, on the +x side, and the game turns the whole pane to put it elsewhere: a gap pane about
    the shaft's axis, and a rotating pane about its own middle, which lies inside its opening.
    Shards must be convex, and the edge of a round hole is hollow. So in the shard data the
    opening is a polygon, with a crack at each of its corners, and each pattern has its own. The
    models have the true circle instead, `round_opening`, the same one in the whole pane and all
    patterns. The two are never more than OPENING_SLACK_M apart.
    The sides of the opening are drawn, because the camera sees them.

Iris panes
    `pane_settings(style, "iris")` gives a closed pane with 8 blades. Every shard lies in one of
    them, and the whole pane is made of `whole_blades`, one object for each, called `blade_name(3)`:
    "blade_3". The game slides each blade by itself.

Coordinates in this module (Blender)
    Metres. The pane is centred on the origin and lies flat in the X-Y plane, with Z up.
    Outlines run counter-clockwise seen from above (+Z, the side the player falls from).
    The bevel starts at Z = 0 in every pane, and the flat top is as high as the bevel. The shader
    needs that: it finds the bright and dark lines of an edge by the height of its corners. Flat
    glass has a bevel of half its thickness, so its mesh runs from -thickness/2 to +thickness/2.
    Thick glass runs from -0.12 to 0.03 m. The bevel of a Heart pane is its top layer, so it runs
    from -0.18 to 0.06 m.
    Shard mesh points are relative to the shard's own centre, so place the object at
    (centre x, centre y, 0) and it spins about its centre.
    The pane edge in the shard data is a regular polygon with RIM_SIDES corners on the pane
    radius. The models have a rounder one, `round_rim`, with ROUND_STEPS sides for each of those.
    The whole pane and all four patterns share it, so swapping one for the other does not move
    the edge. Only rim edges differ from the data: see `rounded`.

Coordinates in the JSON (game)
    Points are [x, z] in metres on the pane's plane, measured from the pane's centre, before the
    game rotates the pattern. They match a GLB exported with +Y up: x = Blender x and
    z = -Blender y. Outlines are reordered so that the sum of (x1 * z2 - x2 * z1) over the edges
    is positive. Level files use x and z from -1 to 1 instead, so multiply those by `radius`.

JSON format, version 1
    {
      "version": 1,
      "name": "glass_flat_break_01",   asset name, same as the GLB file
      "type": "flat",                  pane type
      "pattern": 1,                    1 to 4
      "seed": 5001,                    manifest seed
      "radius": 3.0,                   pane radius, metres
      "thickness": 0.05,               pane thickness, metres
      "shards": [
        {
          "id": 0,                     equals its place in the list; 0 is nearest the middle
          "centre": [x, z],            area centre of the outline, and the GLB object's origin
          "outline": [[x, z], ...],    3 or more corners of a convex polygon, not closed
          "neighbours": [1, 4],        ids sharing an edge, ascending; a shared corner is not enough
          "touchesRim": false          true if an edge lies on the pane's outer edge
        }
      ]
    }
    Measurements are never written as whole numbers: 3.0, or 1e-05 for a very small one. Ids
    and counts always are.
    The GLB object for shard 7 is named by `object_name(7)`: "shard_07".
"""

import json
import math
import random
from collections import namedtuple

VERSION = 1
PATTERNS = {1: "web", 2: "burst", 3: "mosaic", 4: "slabs"}

# Limits from docs/assets.md and .claude/agents/glass-maker.md.
MIN_SHARDS, MAX_SHARDS = 12, 24
MAX_SHARD_TRIANGLES = 76
MAX_PANE_TRIANGLES = 220
MIN_FILL = 0.98
MIN_WIDTH_M = 0.08

# Shape choices, not limits.
RIM_SIDES = 24         # In the shard data, so changing it changes the rules. Fills 98.9%.
ROUND_STEPS = 3       # Model sides for each of those. 72 sides stay within half a pixel at 10 m.
MAX_CORNERS = 7       # In the shard data. More make a shard with too many triangles.
MIN_EDGE_M = 0.06     # Shorter edges look like chips and make thin triangles.
MIN_CONTACT_M = 0.06  # Shorter shared edges would make "neighbour" hard to see or test.
MIN_GROWTH = 1.4      # How much bigger outer shards are than inner ones, on average.
MAX_TRIES = 20000

DIGITS = 5            # Points are rounded to 0.01 mm, so the mesh and JSON hold equal numbers.
CENTRE_SLACK_M = 2e-5  # A centre may differ from the exact area centre by its rounding only.
NEAR = 1e-4           # Points this close to a line count as on it. Must exceed the rounding.
MERGE_M = 1e-3        # A rim corner this close to a crack is left out. It moves the rim 0.1 mm.

# The openings, as shares of the pane's radius: how far the middle is from the pane's own, and the
# size. They are `gapPane` and `rotatingPane` in assets/config/balance.json.
# That of a gap pane ends 0.75 m from the axis, so the camera's circle of 0.6 m is all glass, and
# leaves 0.45 m of glass at the rim. That of a rotating pane swings over the axis.
OPENINGS = {"gap": (0.55, 0.3), "rotating": (0.15, 0.3)}
# How many blades an iris pane has: `irisPane.blades` in the balance. They meet in the middle, and
# the first cut between two of them runs along +x. The rim has a corner at every cut.
BLADES = {"iris": 8}
OPENING_SIDES = 40     # Of the models. As round as the rim: 0.4 pixels off at 10 m.
OPENING_SLACK_M = 0.04  # Between the opening in the shard data and the round one.
MAX_GAP_PANE_TRIANGLES = 420  # The opening's edge adds 200 to a flat pane.
MAX_IRIS_PANE_TRIANGLES = 300  # 8 blades of 35.

Pane = namedtuple("Pane", "radius thickness bevel opening blades", defaults=(None, 0))
Opening = namedtuple("Opening", "distance radius")  # Metres. Its middle is at (distance, 0).
Shard = namedtuple("Shard", "id centre outline neighbours touches_rim")


class ShardError(Exception):
    """The settings cannot be used, or no acceptable layout was found."""


def pane_settings(style, pane_type="flat"):
    """Sizes of a round pane of this type. Those without glass of their own in style.json, flat,
    gap and rotating ones, have the plain kind."""
    glass = style["glass"].get(pane_type, style["glass"]["glass"])
    thickness = glass["thicknessM"]
    radius = float(style["sharedSizes"]["shaftRadiusM"]["value"])
    # In layered glass the bevel is the whole top layer, so its bright edge is wider.
    bevel = (thickness / glass["layers"] if "layers" in glass
             else min(style["choices"]["bevelWidthM"], thickness / 2))
    return Pane(radius, thickness, bevel,
                Opening(*(radius * share for share in OPENINGS[pane_type]))
                if pane_type in OPENINGS else None, BLADES.get(pane_type, 0))


def heights(pane):
    """(bottom, foot of the bevel, top) of the glass in the models. See the module notes."""
    return pane.bevel - pane.thickness, 0.0, pane.bevel


def _check_pane(pane):
    sizes = pane._asdict()
    opening, blades = sizes.pop("opening"), sizes.pop("blades")
    if type(blades) is not int or blades < 0 or blades and (opening or RIM_SIDES % blades):
        raise ShardError(f"pane blades: {blades!r} do not fit the {RIM_SIDES} sides of the rim, "
                         "or there is an opening")
    if opening is not None:
        if not isinstance(opening, Opening):
            raise ShardError(f"pane opening: {opening!r} is not an Opening")
        sizes.update(opening=opening.radius, distance=opening.distance)
    for field, value in sizes.items():
        if not (math.isfinite(value) and value > 0):
            raise ShardError(f"pane {field}: {value!r} is not a finite number above 0")
    if pane.bevel >= pane.thickness:
        raise ShardError("pane bevel must be smaller than the thickness")


# --- 2D geometry -----------------------------------------------------------

def area(outline):
    """Signed area. Counter-clockwise is positive."""
    return sum(a[0] * b[1] - b[0] * a[1] for a, b in _edges(outline)) / 2


def centroid(outline):
    x = y = 0.0
    for a, b in _edges(outline):
        cross = a[0] * b[1] - b[0] * a[1]
        x += (a[0] + b[0]) * cross
        y += (a[1] + b[1]) * cross
    return x / (6 * area(outline)), y / (6 * area(outline))


def width(outline):
    """Narrowest distance between two parallel lines that hold a convex outline."""
    return min(max(_side(a, b, p) for p in outline) for a, b in _edges(outline))


def is_convex(outline):
    """True for a counter-clockwise convex outline that goes round once."""
    corners = len(outline)
    turns = [_side(outline[i - 2], outline[i - 1], outline[i]) for i in range(corners)]
    inside = all(_side(a, b, p) > -NEAR for a, b in _edges(outline) for p in outline)
    return corners >= 3 and min(turns) > 0 and inside


def _opens_the_middle(pane):
    """Whether the pane's own middle is inside its opening, as in a rotating pane."""
    return pane.opening is not None and pane.opening.distance < pane.opening.radius


def rim_outline(pane, sides=RIM_SIDES):
    return [_round((pane.radius * math.cos(a), pane.radius * math.sin(a)))
            for a in (math.tau * i / sides for i in range(sides))]


def round_rim(pane):
    """The edge of the models. It has every corner of `rim_outline`, and more between them."""
    return rim_outline(pane, RIM_SIDES * ROUND_STEPS)


def blade_outline(pane, blade, sides=RIM_SIDES):
    """One blade of a closed iris pane, anticlockwise from the middle of the pane.

    The game counts blades from +x towards +z, which is -y here.
    """
    rim, wide = rim_outline(pane, sides), sides // pane.blades
    first = sides - (blade + 1) * wide
    return [(0.0, 0.0), *(rim[(first + i) % sides] for i in range(wide + 1))]


def blade_at(point, pane):
    """The blade of a closed iris pane that holds this point."""
    angle = math.atan2(-point[1], point[0]) % math.tau
    return min(int(angle * pane.blades / math.tau), pane.blades - 1)


def round_opening(pane):
    """The edge of the opening in the models, anticlockwise like an outline."""
    middle, radius = pane.opening
    return [_round((middle + radius * math.cos(a), radius * math.sin(a)))
            for a in (math.tau * i / OPENING_SIDES for i in range(OPENING_SIDES))]


def on_opening(a, b, pane):
    """Whether the edge a-b of a shard's outline in the data is a side of the opening."""
    if not pane.opening:
        return False
    middle, radius = pane.opening
    places = (a, b, ((a[0] + b[0]) / 2, (a[1] + b[1]) / 2))
    return (all(abs(math.dist(p, (middle, 0.0)) - radius) <= OPENING_SLACK_M for p in places)
            and _side(a, b, (middle, 0.0)) < 0)


def rounded(outline, pane):
    """The outline with its rim edges bulging out to `round_rim`. Returns one chain of points for
    each edge, from its start to its end, so an inner edge gives two points.

    A crack that ends on the rim runs on in its own direction until it meets the rounder rim. Its
    two shards lie on the same line, so they still meet there without a gap. In the same way a
    crack that ends at an opening becomes longer or shorter, to end on `round_opening`.
    """
    rim, finer = rim_outline(pane), round_rim(pane)
    edges = list(_edges(outline))
    side = [next((n for n, (a, b) in enumerate(_edges(rim))
                  if abs(_side(a, b, p)) <= NEAR and abs(_side(a, b, q)) <= NEAR), None)
            for p, q in edges]

    def run_on(start, end):
        """Where the line from start through end leaves the rounder rim."""
        dx, dy = end[0] - start[0], end[1] - start[1]
        reach = []
        for a, b in _edges(finer):
            here, there = _side(a, b, start), _side(a, b, end)
            if there < here:
                reach.append(here / (here - there))
        return _round((start[0] + dx * min(reach), start[1] + dy * min(reach)))

    hole = round_opening(pane) if pane.opening else []
    open_edge = [on_opening(p, q, pane) for p, q in edges]

    def run_in(start, end):
        """Where the line from start towards end enters the round opening."""
        dx, dy = end[0] - start[0], end[1] - start[1]
        enters, leaves = -math.inf, math.inf
        for a, b in _edges(hole):
            here, there = _side(a, b, start), _side(a, b, end)
            if there > here:
                enters = max(enters, here / (here - there))
            elif there < here:
                leaves = min(leaves, here / (here - there))
        if not 0 < enters < leaves:
            raise ShardError(f"the crack from {start} to {end} misses the round opening")
        return _round((start[0] + dx * enters, start[1] + dy * enters))

    corners = []  # The new place of each edge's start.
    for i, (p, q) in enumerate(edges):
        before, here = side[i - 1] is not None, side[i] is not None
        if open_edge[i - 1] or open_edge[i]:
            corners.append(run_in(edges[i - 1][0] if open_edge[i] else q, p))
        else:
            corners.append(p if before == here else run_on(edges[i - 1][0], p) if here
                           else run_on(q, p))
    chains = []
    for i, n in enumerate(side):
        start, end = corners[i], corners[(i + 1) % len(corners)]
        between = [] if n is None else finer[n * ROUND_STEPS + 1:(n + 1) * ROUND_STEPS]
        if open_edge[i]:  # Clockwise round the opening, because the glass is on the outside.
            def before(p, end=end):
                """The angle still to go from p to the end of this edge."""
                return (math.atan2(p[1], p[0] - pane.opening.distance)
                        - math.atan2(end[1], end[0] - pane.opening.distance)) % math.tau
            between = sorted((p for p in hole if before(p) < before(start)), key=before,
                             reverse=True)
        dx, dy = end[0] - start[0], end[1] - start[1]
        chains.append([start, *(p for p in between
                                if (p[0] - start[0]) * dx + (p[1] - start[1]) * dy > 0
                                and (p[0] - end[0]) * dx + (p[1] - end[1]) * dy < 0
                                and min(math.dist(p, start), math.dist(p, end)) > MERGE_M), end])
    return chains


def overlap_area(a, b):
    """Area shared by two convex outlines."""
    for p, q in _edges(b):
        a = _split(a, p, q)[0]
        if len(a) < 3:
            return 0.0
    return area(a)


def distance_to(outline, point):
    """Distance from a point to a convex outline. 0 if the point is inside."""
    if all(_side(a, b, point) >= 0 for a, b in _edges(outline)):
        return 0.0
    return min(_distance_to_edge(a, b, point) for a, b in _edges(outline))


def _edges(outline):
    return zip(outline, outline[1:] + outline[:1])


def _side(a, b, p):
    """Distance of p from the line a-b. Positive on the left."""
    dx, dy = b[0] - a[0], b[1] - a[1]
    return (dx * (p[1] - a[1]) - dy * (p[0] - a[0])) / math.hypot(dx, dy)


def _distance_to_edge(a, b, p):
    dx, dy = b[0] - a[0], b[1] - a[1]
    t = ((p[0] - a[0]) * dx + (p[1] - a[1]) * dy) / (dx * dx + dy * dy)
    t = max(0.0, min(1.0, t))
    return math.dist(p, (a[0] + t * dx, a[1] + t * dy))


def _split(outline, a, b):
    """Cuts a convex outline along the line a-b. Returns (left part, right part)."""
    left, right = [], []
    sides = [_side(a, b, p) for p in outline]
    for i, (p, d) in enumerate(zip(outline, sides)):
        q, e = outline[(i + 1) % len(outline)], sides[(i + 1) % len(outline)]
        if d >= 0:
            left.append(p)
        if d <= 0:
            right.append(p)
        if d * e < 0:
            t = d / (d - e)
            cut = (p[0] + (q[0] - p[0]) * t, p[1] + (q[1] - p[1]) * t)
            left.append(cut)
            right.append(cut)
    return left, right


def _round(point):
    return round(point[0], DIGITS) + 0.0, round(point[1], DIGITS) + 0.0  # + 0.0 removes -0.0


def _tidy(outline):
    """Rounds the points, then drops repeated ones and ones along a straight edge."""
    points = [_round(p) for p in outline]
    i = 0
    while i < len(points) and len(points) > 2:
        a, p, b = points[i - 1], points[i], points[(i + 1) % len(points)]
        if math.dist(a, p) <= NEAR or math.dist(a, b) <= NEAR or abs(_side(a, b, p)) <= NEAR:
            # One at a time: two close corners would each look straight because of the other.
            del points[i]
            i = max(0, i - 1)
        else:
            i += 1
    return points


def _contact(first, second, same_way=False):
    """Length of edge that two outlines share. Neighbours run opposite ways along it.

    The longer edge of each pair is the ruler, so the answer is the same both ways round. A short
    ruler would also magnify the rounding of its own ends.
    """
    shared = []
    for one in _edges(first):
        for other in _edges(second):
            (a, b), (c, d) = sorted((one, other), key=lambda e: (-math.dist(*e), e))
            if max(abs(_side(a, b, c)), abs(_side(a, b, d))) > NEAR:
                continue
            length = math.dist(a, b)
            s, t = (((p[0] - a[0]) * (b[0] - a[0]) + (p[1] - a[1]) * (b[1] - a[1])) / length
                    for p in (c, d))
            if (t > s) == same_way:
                shared.append(max(0.0, min(length, max(s, t)) - max(0.0, min(s, t))))
    return math.fsum(shared)  # fsum does not depend on the order.


# --- Patterns --------------------------------------------------------------
# Each returns outlines that tile the rim outline. Lengths are shares of the pane radius.

def _polar(pane, share, angle):
    return pane.radius * share * math.cos(angle), pane.radius * share * math.sin(angle)


def _spokes(rng, count, jitter):
    turn = rng.random()
    return [math.tau * (i + turn + rng.uniform(-jitter, jitter)) / count for i in range(count)]


def _wedge(pane, rim, start, end, middle=(0.0, 0.0)):
    piece = _split(rim, middle, _polar(pane, 2, start))[0]
    return _split(piece, middle, _polar(pane, 2, end))[1]


def _web(rng, pane, rim):
    spokes = _spokes(rng, 7, 0.17)
    inner = [rng.uniform(0.15, 0.21) for _ in spokes]
    outer = [rng.uniform(0.40, 0.52) for _ in spokes]
    pieces = [[_polar(pane, r, a) for r, a in zip(inner, spokes)]]
    for i, start in enumerate(spokes):
        j = (i + 1) % len(spokes)
        wedge = _wedge(pane, rim, start, spokes[j])
        beyond, _ = _split(wedge, _polar(pane, inner[j], spokes[j]), _polar(pane, inner[i], start))
        far, near = _split(beyond, _polar(pane, outer[j], spokes[j]), _polar(pane, outer[i], start))
        gap = (spokes[j] - start) % math.tau
        half = start + gap * rng.uniform(0.38, 0.62)
        pieces += [near, *_split(far, (0.0, 0.0), _polar(pane, 1, half))]
    return pieces


def _burst(rng, pane, rim):
    spokes = _spokes(rng, 12, 0.2)
    middle = _polar(pane, rng.uniform(0.0, 0.03), rng.uniform(0, math.tau))
    pieces = []
    for i, start in enumerate(spokes):
        end = spokes[(i + 1) % len(spokes)]
        wedge = _wedge(pane, rim, start, end, middle)
        if i % 2:
            cut = [_polar(pane, rng.uniform(0.34, 0.56), a) for a in (start, end)]
            pieces += _split(wedge, *cut)
        else:
            pieces.append(wedge)
    return pieces


def _mosaic(rng, pane, rim):
    # The smallest cells gather a little to one side, so this never looks like a ringed web.
    hub = _polar(pane, 0.22, rng.uniform(0, math.tau))
    points = []
    for _ in range(400):
        point = _polar(pane, 0.9 * rng.random() ** 0.6, rng.uniform(0, math.tau))
        space = 0.17 * pane.radius + 0.2 * math.dist(point, hub)
        if len(points) < 23 and all(math.dist(point, p) > space for p in points):
            points.append(point)
    pieces = []
    for p in points:
        piece = rim
        for q in points:
            if q is not p and piece:
                mid = ((p[0] + q[0]) / 2, (p[1] + q[1]) / 2)
                piece, _ = _split(piece, mid, (mid[0] + p[1] - q[1], mid[1] + q[0] - p[0]))
        pieces.append(piece)
    return pieces


def _slabs(rng, pane, rim):
    turn = rng.uniform(0, math.tau)

    def cut(piece, along, across, angle):
        """Cuts through a point given along and across the slabs. Angle 0 runs along them."""
        x, y = _polar(pane, along, turn), _polar(pane, across, turn + math.pi / 2)
        start = (x[0] + y[0], x[1] + y[1])
        step = _polar(pane, 1, turn + angle)
        return _split(piece, start, (start[0] + step[0], start[1] + step[1]))

    # Each row: the slab's far edge, its middle, and where cross cracks cut it.
    rows = [(-0.52, -0.72, (-0.05,)), (-0.20, -0.36, (-0.42, 0.30)),
            (0.00, -0.10, (-0.52, -0.08, 0.36)), (0.20, 0.10, (-0.36, 0.06, 0.52)),
            (0.52, 0.36, (-0.30, 0.38)), (None, 0.72, (0.08,))]
    pieces, rest = [], rim
    for edge, middle, crossings in rows:
        slab = rest
        if edge is not None:
            rest, slab = cut(rest, 0, edge + rng.uniform(-0.03, 0.03), rng.uniform(-0.07, 0.07))
        for place in crossings:
            piece, slab = cut(slab, place + rng.uniform(-0.05, 0.05), middle,
                              math.pi / 2 + rng.uniform(-0.35, 0.35))
            pieces.append(piece)
        pieces.append(slab)
    return pieces


_MAKERS = {1: _web, 2: _burst, 3: _mosaic, 4: _slabs}


# The same four styles around the opening of a gap pane. Each returns outlines that tile the rim
# outline without the opening. A crack must leave the opening at every corner, or a shard would
# be hollow there.

def _opening_corners(rng, pane, count, turn, jitter=0.05):
    """Corners of a polygon that stays close to the round opening, anticlockwise from `turn`."""
    middle, radius = pane.opening
    radius *= 2 / (1 + math.cos(math.pi / count))  # As far outside the circle as inside it.
    angles = [turn + math.tau * (i + rng.uniform(-jitter, jitter)) / count for i in range(count)]
    return [(middle + radius * math.cos(a), radius * math.sin(a)) for a in angles]


def _ahead(point, angle):
    return point[0] + math.cos(angle), point[1] + math.sin(angle)


def _sectors(base, corners, angles):
    """One piece of `base` for each side of the opening, between the cracks that leave its corners
    at these angles."""
    pieces = []
    for (a, b), way, next_way in zip(_edges(corners), angles, angles[1:] + angles[:1]):
        piece = _split(base, a, _ahead(a, way))[0]
        piece = _split(piece, b, _ahead(b, next_way))[1]
        pieces.append(_split(piece, a, b)[1])
    return pieces


def _gap_web(rng, pane, rim):
    """Spokes and rings around the opening. The rings only fit on the side with more glass."""
    middle = pane.opening.distance
    corners = _opening_corners(rng, pane, 9, rng.uniform(0, math.tau))
    angles = [math.atan2(y, x - middle) for x, y in corners]
    rings = [[rng.uniform(low, high) for _ in corners]
             for low, high in ((0.50, 0.58), (0.86, 0.98))]
    pieces = []
    for i, piece in enumerate(_sectors(rim, corners, angles)):
        j = (i + 1) % len(corners)

        def across(ring, a=i, b=j):
            """Two places on the ring, on the spokes beside this piece."""
            places = [_polar(pane, ring[n], angles[n]) for n in (b, a)]
            return [(middle + x, y) for x, y in places]
        reach = max(math.dist(p, (middle, 0.0)) for p in piece) / pane.radius
        if reach < 0.75:
            pieces.append(piece)
            continue
        rest, near = _split(piece, *across(rings[0]))
        pieces.append(near)
        if reach > 1.25:
            rest, near = _split(rest, *across(rings[1]))
            pieces.append(near)
        if reach > 1.2:
            half = angles[i] + (angles[j] - angles[i]) % math.tau * rng.uniform(0.4, 0.6)
            pieces += _split(rest, (middle, 0.0), _ahead((middle, 0.0), half))
        else:
            pieces.append(rest)
    return pieces


def _gap_burst(rng, pane, rim):
    """Daggers from the middle of the pane. They run on behind the opening."""
    hub = _polar(pane, rng.uniform(0.0, 0.03), rng.uniform(0, math.tau))
    turn = math.pi * 10 / 9 + rng.uniform(-0.1, 0.1)
    corners = _opening_corners(rng, pane, 9, turn, 0.04)  # Two of them face the hub.
    from_hub = [math.atan2(y - hub[1], x - hub[0]) for x, y in corners]
    outwards = [math.atan2(y, x - pane.opening.distance) for x, y in corners]
    angles = []
    for i, (hubward, outward) in enumerate(zip(from_hub, outwards)):
        if i in (0, 8):  # Towards the hub.
            angles.append(hubward + math.pi)
        elif i in (1, 7):  # To the side, up to the dagger that passes the opening.
            angles.append(outward + rng.uniform(-0.15, 0.15))
        else:  # Away from the hub, spread out a little more than the rest of the daggers.
            angles.append(hubward + (outward - hubward) * rng.uniform(0.35, 0.65))
    edge = math.radians(rng.uniform(56, 62)), math.radians(rng.uniform(56, 62))
    pieces = _sectors(_wedge(pane, rim, -edge[0], edge[1], hub), corners, angles)
    count = 9
    left = math.tau - sum(edge)
    spokes = [edge[1] + left * (i + (rng.uniform(-0.2, 0.2) if 0 < i < count else 0)) / count
              for i in range(count + 1)]
    for i, (start, end) in enumerate(zip(spokes, spokes[1:])):
        wedge = _wedge(pane, rim, start, end, hub)
        if i % 2:
            cut = [_polar(pane, rng.uniform(0.34, 0.56), a) for a in (start, end)]
            pieces += _split(wedge, *cut)
        else:
            pieces.append(wedge)
    return pieces


def _gap_mosaic(rng, pane, rim):
    """Uneven Voronoi cells. The opening is a cell too, so cells around it are cut to fit."""
    middle, radius = pane.opening
    count = 9
    # A side lies halfway to the point beyond it. See _opening_corners for the size.
    reach = 2 * radius * 2 / (1 + 1 / math.cos(math.pi / count))
    turn = rng.uniform(0, math.tau)
    angles = [turn + math.tau * (i + rng.uniform(-0.05, 0.05)) / count for i in range(count)]
    points = [(middle + reach * math.cos(a), reach * math.sin(a)) for a in angles]
    hub = _polar(pane, 0.15, rng.uniform(math.pi / 2, math.pi * 3 / 2))
    for _ in range(400):
        point = _polar(pane, 0.92 * rng.random() ** 0.7, rng.uniform(0, math.tau))
        space = 0.11 * pane.radius + 0.28 * math.dist(point, hub)
        if (len(points) < 23 and math.dist(point, (middle, 0.0)) > reach
                and all(math.dist(point, p) > space for p in points)):
            points.append(point)
    pieces = []
    for p in points:
        piece = rim
        for q in [(middle, 0.0), *points]:
            if q is not p and piece:
                mid = ((p[0] + q[0]) / 2, (p[1] + q[1]) / 2)
                piece, _ = _split(piece, mid, (mid[0] + p[1] - q[1], mid[1] + q[0] - p[0]))
        pieces.append(piece)
    return [piece for piece in pieces if piece]


def _slab_cutter(pane, lean):
    """A function that cuts slabs leaning this much from the y axis, beside an opening."""
    along = math.pi / 2 + lean

    def cut(piece, place, across, angle):
        """Cuts through a point given along and across the slabs. Angle 0 runs along them."""
        x, y = _polar(pane, across, lean), _polar(pane, place, along)
        start = x[0] + y[0], x[1] + y[1]
        return _split(piece, start, _ahead(start, along + angle))
    return cut


def _gap_slabs(rng, pane, rim):
    """Long cracks side by side, on both sides of the opening, with cross cracks."""
    lean = rng.choice((-1, 1)) * rng.uniform(0.12, 0.3)
    along = math.pi / 2 + lean
    shift = pane.opening.distance / pane.radius * math.cos(lean)  # Of the opening, across.
    cut = _slab_cutter(pane, lean)

    def wobble(size):
        return rng.uniform(-size, size)

    left, rest = cut(rim, 0, shift - 0.42 + wobble(0.02), wobble(0.05))
    corners = _opening_corners(rng, pane, 10, along + math.pi / 10, 0.03)
    # Four cracks go each way along the slabs, and those at the two sides cross to the next one.
    ways = (0, 0, math.pi / 2, math.pi, math.pi, math.pi, math.pi, -math.pi / 2, 0, 0)
    pieces = []
    for i, piece in enumerate(_sectors(rest, corners, [along + way for way in ways])):
        if i in (1, 2):  # The long ones beside the camera's path.
            place = rng.uniform(0.34, 0.46) * (1 if i == 1 else -1)
            pieces += cut(piece, place, shift - 0.35, math.pi / 2 + wobble(0.3))
        else:
            pieces.append(piece)
    # Each row: the slab's far edge, its middle, and where cross cracks cut it.
    for edge, middle, crossings in ((-0.13, 0.0, (-0.42, 0.02, 0.40)),
                                    (-0.42, -0.27, (-0.22, 0.30)),
                                    (-0.76, -0.60, (0.05,)), (None, -0.85, (-0.05,))):
        slab = left
        if edge is not None:
            left, slab = cut(left, 0, edge + wobble(0.02), wobble(0.06))
        for place in crossings:
            piece, slab = cut(slab, place + wobble(0.05), middle, math.pi / 2 + wobble(0.35))
            pieces.append(piece)
        pieces.append(slab)
    return pieces


_GAP_MAKERS = {1: _gap_web, 2: _gap_burst, 3: _gap_mosaic, 4: _gap_slabs}


# And once more for an opening that holds the pane's own middle, so nothing can meet there.

def _ring_burst(rng, pane, rim):
    """Five long daggers from the opening, pointing outwards, between shorter wedges."""
    middle = pane.opening.distance, 0.0
    corners = _opening_corners(rng, pane, 10, rng.uniform(0, math.tau))
    angles = []
    for a, b in list(_edges(corners))[::2]:
        out = math.atan2(a[1] + b[1], a[0] + b[0] - 2 * middle[0]) + rng.uniform(-0.12, 0.12)
        # The dagger's point is on the rim, where this direction from the opening meets it.
        reach = pane.radius * (math.sqrt(1 - (middle[0] / pane.radius * math.sin(out)) ** 2)
                               - middle[0] / pane.radius * math.cos(out))
        tip = middle[0] + reach * math.cos(out), reach * math.sin(out)
        half = pane.radius * rng.uniform(0.03, 0.05)
        for corner, side in ((a, -half), (b, half)):
            angles.append(math.atan2(tip[1] + side * math.cos(out) - corner[1],
                                     tip[0] - side * math.sin(out) - corner[0]))
    pieces = []
    for i, piece in enumerate(_sectors(rim, corners, angles)):
        if i % 2 == 0:
            pieces.append(piece)
            continue
        a, b = corners[i], corners[(i + 1) % len(corners)]
        ends = []
        for corner, way in ((b, angles[(i + 1) % len(corners)]), (a, angles[i])):
            step = pane.radius * rng.uniform(0.10, 0.28)
            ends.append((corner[0] + step * math.cos(way), corner[1] + step * math.sin(way)))
        far, near = _split(piece, *ends)
        start = (a[0] + b[0]) / 2, (a[1] + b[1]) / 2
        half = math.atan2(start[1], start[0] - middle[0]) + rng.uniform(-0.12, 0.12)
        pieces += [near, *_split(far, start, _ahead(start, half))]
    return pieces


def _ring_mosaic(rng, pane, rim):
    """Uneven Voronoi cells. Those around the opening have weights, which keep its sides at the
    same distance although the cells are not."""
    middle, radius = pane.opening
    count = 9
    side = radius * 2 / (1 + 1 / math.cos(math.pi / count))  # See _opening_corners.
    usual = 0.38 * pane.radius
    turn = rng.uniform(0, math.tau)
    points = [((middle, 0.0), 2 * usual * side - usual ** 2)]  # Each with its weight.
    for i in range(count):
        angle = turn + math.tau * (i + rng.uniform(-0.06, 0.06)) / count
        reach = pane.radius * rng.uniform(0.35, 0.42)
        points.append(((middle + reach * math.cos(angle), reach * math.sin(angle)),
                       reach ** 2 + points[0][1] - 2 * reach * side))
    for _ in range(400):
        point = _polar(pane, 0.95 * rng.random() ** 0.5, rng.uniform(0, math.tau))
        if (len(points) < 23 and math.dist(point, (middle, 0.0)) > 0.72 * pane.radius
                and all(math.dist(point, p) > 0.36 * pane.radius for p, _ in points)):
            points.append((point, 0.0))
    pieces = []
    for p, weight in points[1:]:
        piece = rim
        for q, other in points:
            if q is not p and piece:
                gap = math.dist(p, q)
                share = (1 + (weight - other) / gap ** 2) / 2
                at = p[0] + (q[0] - p[0]) * share, p[1] + (q[1] - p[1]) * share
                piece, _ = _split(piece, at, (at[0] + p[1] - q[1], at[1] + q[0] - p[0]))
        pieces.append(piece)
    return [piece for piece in pieces if piece]


def _ring_slabs(rng, pane, rim):
    """Long cracks side by side, past the opening on both sides, with cross cracks."""
    lean = rng.choice((-1, 1)) * rng.uniform(0.12, 0.3)
    along = math.pi / 2 + lean
    shift = pane.opening.distance / pane.radius * math.cos(lean)  # Of the opening, across.
    cut = _slab_cutter(pane, lean)

    def wobble(size):
        return rng.uniform(-size, size)

    left, rest = cut(rim, 0, shift - 0.42 + wobble(0.02), wobble(0.05))
    band, right = cut(rest, 0, shift + 0.43 + wobble(0.02), wobble(0.05))
    corners = _opening_corners(rng, pane, 10, along + math.pi / 10, 0.03)
    # As in _gap_slabs. The cracks at the two sides cross to the long ones beside the opening.
    ways = (0, 0, math.pi / 2, math.pi, math.pi, math.pi, math.pi, -math.pi / 2, 0, 0)
    pieces = _sectors(band, corners, [along + way for way in ways])
    # Each row: the slab's far edge, its middle, and where cross cracks cut it.
    rows = ((left, -0.60, -0.43, (-0.38, 0.30)), (None, None, -0.77, (-0.05,)),
            (right, None, 0.76, (0.08,)))
    for piece, edge, middle, crossings in rows:
        slab = left if piece is None else piece
        if edge is not None:
            left, slab = cut(slab, 0, edge + wobble(0.02), wobble(0.06))
        for place in crossings:
            piece, slab = cut(slab, place + wobble(0.05), middle, math.pi / 2 + wobble(0.35))
            pieces.append(piece)
        pieces.append(slab)
    return pieces


_RING_MAKERS = {1: _gap_web, 2: _ring_burst, 3: _ring_mosaic, 4: _ring_slabs}


# The same four styles for an iris pane. Its blades move, so each breaks by itself: its cracks stay
# inside it, and look right however far the pane is open. The 8 cuts between blades are in all four
# patterns, and with 24 shards at most, a blade has 3 at most.

def _along(outline, at):
    """A place on the first (at > 0) or last (at < 0) side of a blade, this far from its tip."""
    end = outline[1] if at > 0 else outline[-1]
    share = abs(at) / math.hypot(*end)
    return end[0] * share, end[1] * share


def _blade_web(rng, pane, rim):
    """Two rings, in line from blade to blade while the pane is closed."""
    rings = [[pane.radius * rng.uniform(low, high) for _ in range(pane.blades)]
             for low, high in ((0.17, 0.25), (0.46, 0.60))]
    pieces = []
    for blade in range(pane.blades):
        outline = rest = blade_outline(pane, blade)
        for ring in rings:  # Its first side here is the cut to the next blade.
            piece, rest = _split(rest, _along(outline, ring[(blade + 1) % pane.blades]),
                                 _along(outline, -ring[blade]))
            pieces.append(piece)
        pieces.append(rest)
    return pieces


def _blade_burst(rng, pane, rim):
    """Every blade is split from its tip to the rim: a long dagger beside a shorter wedge."""
    pieces = []
    for blade in range(pane.blades):
        middle = -math.tau * (blade + rng.uniform(0.4, 0.6)) / pane.blades
        halves = _split(blade_outline(pane, blade), (0.0, 0.0), _polar(pane, 1, middle))
        dagger, wedge = halves if rng.random() < 0.5 else halves[::-1]
        way = math.atan2(*centroid(wedge)[::-1])
        start = _polar(pane, rng.uniform(0.34, 0.60), way)
        pieces += [dagger, *_split(wedge, start, _ahead(
            start, way + math.pi / 2 + rng.uniform(-0.35, 0.35)))]
    return pieces


def _blade_mosaic(rng, pane, rim):
    """Two or three uneven Voronoi cells in every blade. Most of their cracks are slanted: they run
    neither out like the cuts nor around like the rings of a web."""
    def slanted(cells, cuts):
        """The share of the cracks inside a blade that is 20 to 65 degrees off the way out."""
        some = total = 0.0
        for a, b in (edge for cell in cells for edge in _edges(cell)):
            middle = (a[0] + b[0]) / 2, (a[1] + b[1]) / 2
            if any(abs(_side(p, q, middle)) <= NEAR for p, q in _edges(cuts)):
                continue
            off = abs((math.atan2(b[1] - a[1], b[0] - a[0]) - math.atan2(*middle[::-1])
                       + math.pi / 2) % math.pi - math.pi / 2)
            total += math.dist(a, b)
            some += math.dist(a, b) * (math.radians(20) < off < math.radians(65))
        return some / total if total else 0.0

    pieces = []
    for blade in range(pane.blades):
        outline = blade_outline(pane, blade)
        for _ in range(400):  # A bad blade does not spoil the others.
            points = [_polar(pane, rng.uniform(low, high),
                             -math.tau * (blade + rng.uniform(0.1, 0.9)) / pane.blades)
                      for low, high in ((0.15, 0.4), (0.45, 0.95), (0.45, 0.95))]
            points = points[:rng.choice((2, 3, 3, 3))]
            cells = []
            for p in points:
                cell = outline
                for q in points:
                    if q is not p and cell:
                        mid = (p[0] + q[0]) / 2, (p[1] + q[1]) / 2
                        cell = _split(cell, mid, (mid[0] + p[1] - q[1], mid[1] + q[0] - p[0]))[0]
                cells.append(_tidy(cell))
            if (not any(_has_chip(c) or width(c) < 0.25 for c in cells)
                    and slanted(cells, outline) > 0.7
                    and all(not 0 < _contact(c, other) < 2 * MIN_CONTACT_M
                            for c in cells for other in pieces)):
                break
        pieces += cells
    return pieces


def _blade_slabs(rng, pane, rim):
    """Four long cracks side by side, along two of the cuts. Blades slide without turning, so
    they stay side by side."""
    lines = []
    for low, high in ((-0.60, -0.48), (-0.24, -0.15), (0.15, 0.24), (0.48, 0.60)):
        start = 0.0, pane.radius * rng.uniform(low, high)
        lines.append((start, _ahead(start, rng.uniform(-0.05, 0.05))))
    pieces = []
    for blade in range(pane.blades):
        rest = blade_outline(pane, blade)
        for line in lines:
            if rest:
                rest, piece = _split(rest, *line)
                pieces.append(piece)
        pieces.append(rest)
    return [piece for piece in pieces if len(piece) > 2 and area(piece) > NEAR]


_BLADE_MAKERS = {1: _blade_web, 2: _blade_burst, 3: _blade_mosaic, 4: _blade_slabs}


# --- Cutting and checking --------------------------------------------------

def make_shards(outlines, pane):
    """Turns outlines into numbered shards with centres, neighbours and rim contact."""
    outlines = sorted((_tidy(o) for o in outlines), key=lambda o: math.hypot(*centroid(o)))
    rim = rim_outline(pane)
    return [Shard(i, _round(centroid(o)), o,
                  [j for j, other in enumerate(outlines) if j != i and _contact(o, other) > NEAR],
                  _contact(o, rim, same_way=True) > NEAR)
            for i, o in enumerate(outlines)]


def cut_pane(pane, seed, pattern):
    """Returns the shards of one pattern as a list of Shard."""
    if pattern not in _MAKERS:
        raise ShardError(f"pattern {pattern!r} is not one of {sorted(_MAKERS)}")
    _check_pane(pane)
    rng = random.Random(seed)
    rim = rim_outline(pane)
    makers = (_BLADE_MAKERS if pane.blades else _RING_MAKERS if _opens_the_middle(pane)
              else _GAP_MAKERS if pane.opening else _MAKERS)
    found = []
    for _ in range(MAX_TRIES):
        outlines = makers[pattern](rng, pane, rim)
        if any(_has_chip(_tidy(o)) for o in outlines):
            found = [f"an edge under {MIN_EDGE_M} m"]
            continue  # Checked first because it is quick and the most common.
        shards = make_shards(outlines, pane)
        found = problems(shards, pane) or _untidy(shards, pane)
        if not found:
            return shards
    raise ShardError(f"pattern {pattern}, seed {seed}: no good layout in {MAX_TRIES} tries. "
                     f"Last problems: {found}")


def _has_chip(outline):
    return len(outline) < 3 or min(math.dist(a, b) for a, b in _edges(outline)) < MIN_EDGE_M


def _untidy(shards, pane):
    """Looks, not rules: near-touching corners, missing bevels, sizes that do not grow."""
    found = []
    for s in shards:
        if any(_contact(s.outline, shards[n].outline) < MIN_CONTACT_M for n in s.neighbours):
            found.append(f"shard {s.id}: shares under {MIN_CONTACT_M} m with a neighbour")
    plain = [s.id for s in shards if not has_bevel(s, pane)]
    if plain:
        found.append(f"no room for a full bevel on {plain}")
    if size_growth(shards, pane) < MIN_GROWTH:
        found.append("shards near the middle are not clearly smaller")
    try:
        gap = rim_gap(shards, pane)
    except ShardError as error:
        return [*found, str(error)]
    if abs(gap) > NEAR:
        found.append("two cracks meet so close to the rim that the rounder one leaves a gap")
    if (not pane.opening or _opens_the_middle(pane)) and _drops_rim_corner(shards, pane):
        # check.py wants every corner of a full disc. Only the approved gap pattern 4 has such a
        # crack, so gap panes may.
        found.append("a crack ends so close to a corner of the rounder rim that it is left out")
    return found


def _drops_rim_corner(shards, pane):
    """Whether `rounded` leaves out a corner of the rim, because a crack ends beside it."""
    corners = {p for s in shards for chain in rounded(s.outline, pane) for p in chain}
    return any(min(math.dist(p, q) for q in corners) > NEAR for p in round_rim(pane))


def rim_gap(shards, pane):
    """Area of the models' pane that no shard covers. Below 0 if they overlap."""
    return area(round_rim(pane)) - (area(round_opening(pane)) if pane.opening else 0.0) - sum(
        area([p for chain in rounded(s.outline, pane) for p in chain[:-1]]) for s in shards)


def size_growth(shards, pane):
    """Mean area of shards centred in the outer half of the radius, over that of the rest.

    Those between the opening of a gap pane and the rim do not count: only a narrow strip of glass
    is there. If the middle is inside the opening, "outer" is nearer to the rim than to the opening.
    """
    groups = [], []
    for s in shards:
        out = math.hypot(*s.centre)
        if _opens_the_middle(pane):
            hole = math.dist(s.centre, (pane.opening.distance, 0.0)) - pane.opening.radius
            groups[hole > pane.radius - out].append(area(s.outline))
        elif not pane.opening or s.centre[0] <= pane.opening.distance:
            groups[out > pane.radius / 2].append(area(s.outline))
    inner, outer = (sum(g) / len(g) if g else 0.0 for g in groups)
    return outer / inner if inner else 0.0


def fill(shards, pane):
    """Share of the true circle, less the opening, that the shards cover. Overlaps count once."""
    covered = sum(abs(area(s.outline)) for s in shards)
    twice = sum(overlap_area(a.outline, b.outline)
                for i, a in enumerate(shards) for b in shards[:i])
    hole = pane.opening.radius if pane.opening else 0.0
    return (covered - twice) / (math.pi * (pane.radius ** 2 - hole ** 2))


def opening_outline(shards, pane):
    """The opening in the shard data, anticlockwise, or None if its sides do not close.

    Its sides are the edges of shards that `on_opening` accepts.
    """
    sides = {b: a for s in shards for a, b in _edges(s.outline) if on_opening(a, b, pane)}
    if not sides:
        return None
    outline = [min(sides)]
    while len(outline) <= len(sides) and outline[-1] in sides:
        outline.append(sides[outline[-1]])
    return outline[:-1] if len(outline) == len(sides) + 1 and outline[0] == outline[-1] else None


def opening_problems(shards, pane):
    """Whether the shards leave exactly one opening, close to the round one."""
    outline = opening_outline(shards, pane)
    if not outline:
        return ["the sides of the opening do not close"]
    # Nothing overlaps and the rim is known, so any other hole shows as missing area.
    missing = area(rim_outline(pane)) - area(outline) - math.fsum(area(s.outline) for s in shards)
    return [] if abs(missing) <= NEAR else [f"{missing:+.4f} m2 of glass is missing"]


def _across_blades(shards, pane):
    """Shards that reach over a cut between two blades. The game refuses such a file."""
    found = []
    for s in shards:
        blade = blade_at(centroid(s.outline), pane)
        high, low = (-math.tau * (blade + side) / pane.blades for side in (0, 1))
        inside = [min(p[1] * math.cos(low) - p[0] * math.sin(low),
                      p[0] * math.sin(high) - p[1] * math.cos(high)) for p in s.outline]
        if min(inside) < -NEAR:
            found.append(f"shard {s.id}: reaches over a cut between two blades by "
                         f"{-min(inside):.4f} m")
    return found


def _is_point(value):
    return (isinstance(value, (tuple, list)) and len(value) == 2
            and all(isinstance(v, (int, float)) and math.isfinite(v) for v in value))


def _malformed(shard):
    """Faults that would make the geometry checks fail to run."""
    outline = shard.outline
    if len(outline) < 3 or not all(_is_point(p) for p in outline):
        return f"shard {shard.id}: outline needs 3 or more points of two finite numbers"
    if min(math.dist(a, b) for a, b in _edges(outline)) <= NEAR:
        return f"shard {shard.id}: repeated corner"
    if not _is_point(shard.centre):
        return f"shard {shard.id}: centre is not two finite numbers"
    return None


def problems(shards, pane):
    """Every broken rule as text. An empty list means the shards are good.

    Malformed shards are reported first and alone, because nothing else can be measured then.
    """
    found = []
    if not MIN_SHARDS <= len(shards) <= MAX_SHARDS:
        found.append(f"{len(shards)} shards, needs {MIN_SHARDS} to {MAX_SHARDS}")
    if any(type(s.id) is not int or s.id != i for i, s in enumerate(shards)):
        return found + ["ids must count up from 0 as whole numbers"]
    malformed = [fault for fault in map(_malformed, shards) if fault]
    if malformed:
        return found + malformed
    rim = rim_outline(pane)
    for s in shards:
        if not is_convex(s.outline):
            found.append(f"shard {s.id}: not convex and counter-clockwise")
        else:
            if width(s.outline) < MIN_WIDTH_M:
                found.append(f"shard {s.id}: {width(s.outline):.3f} m wide, needs {MIN_WIDTH_M}")
            if math.dist(s.centre, centroid(s.outline)) > CENTRE_SLACK_M:
                found.append(f"shard {s.id}: centre is {s.centre}, "
                             f"but the area centre is {_round(centroid(s.outline))}")
            triangles = triangle_count(shard_prism(s, pane)[1])
            if triangles > MAX_SHARD_TRIANGLES:
                found.append(f"shard {s.id}: {triangles} triangles, limit {MAX_SHARD_TRIANGLES}")
        if max(math.hypot(*p) for p in s.outline) > pane.radius + NEAR:
            found.append(f"shard {s.id}: outside the pane")
        touching = [o.id for o in shards
                    if o is not s and _contact(s.outline, o.outline) > NEAR]
        if s.neighbours != touching:
            found.append(f"shard {s.id}: neighbours are {s.neighbours}, edges say {touching}")
        for o in shards:
            if o.id in s.neighbours and s.id not in o.neighbours:
                found.append(f"shard {s.id}: lists {o.id} as a neighbour, "
                             f"but {o.id} does not list {s.id}")
        if s.touches_rim is not (_contact(s.outline, rim, same_way=True) > NEAR):
            found.append(f"shard {s.id}: touches_rim is wrong")
    if any("not convex" in p for p in found):
        return found  # The checks below need convex outlines.
    for i, a in enumerate(shards):
        for b in shards[:i]:
            if overlap_area(a.outline, b.outline) > NEAR:
                found.append(f"shards {b.id} and {a.id} overlap")
    if fill(shards, pane) < MIN_FILL:
        found.append(f"fills {fill(shards, pane):.1%}, needs {MIN_FILL:.0%}")
    loose = [s.id for s in shards if s.id not in _held(shards, {s.id for s in shards})]
    if loose:
        found.append(f"no path to the rim: {loose}")
    if pane.blades:
        found += _across_blades(shards, pane)
    return found + (opening_problems(shards, pane) if pane.opening else [])


# --- Breaking --------------------------------------------------------------

def _held(shards, standing):
    """Ids in `standing` that reach the rim through neighbours in `standing`."""
    held = {i for i in standing if shards[i].touches_rim}
    queue = list(held)
    while queue:
        for n in shards[queue.pop()].neighbours:
            if n in standing and n not in held:
                held.add(n)
                queue.append(n)
    return held


def released_by(shards, hit, break_radius):
    """Ids that fall after a hit: those touching the filled circle, then the unsupported."""
    standing = {s.id for s in shards if distance_to(s.outline, hit) > break_radius}
    return sorted({s.id for s in shards} - _held(shards, standing))


def gap_radius(shards, released):
    """Radius of the clear circle at the pane's centre once `released` have gone."""
    return min((distance_to(s.outline, (0.0, 0.0)) for s in shards if s.id not in released),
               default=math.inf)


# --- Meshes ----------------------------------------------------------------

def _inset(outline, amount):
    """Moves every edge inwards. Returns (corners, starts): each edge's first corner in `corners`.

    A short edge can vanish. It then starts where the next one does.
    """
    lines = []
    for a, b in _edges(outline):
        dx, dy = (b[0] - a[0]) / math.dist(a, b), (b[1] - a[1]) / math.dist(a, b)
        lines.append(((a[0] - dy * amount, a[1] + dx * amount), (dx, dy)))
    kept = []
    for i, ((x, y), (dx, dy)) in enumerate(lines):
        low, high = -math.inf, math.inf
        for j, ((u, v), (ex, ey)) in enumerate(lines):
            if i == j:
                continue
            slope = ex * dy - ey * dx  # How fast this line moves into the other's inner side.
            inside = ex * (y - v) - ey * (x - u)
            if abs(slope) < 1e-9:
                if inside < 0:
                    high = -math.inf
            elif slope > 0:
                low = max(low, -inside / slope)
            else:
                high = min(high, -inside / slope)
        if high - low > NEAR:
            kept.append(i)
    if len(kept) < 3:
        raise ShardError(f"a bevel of {amount} m does not fit the outline")

    corners = []
    for i, j in zip(kept[-1:] + kept[:-1], kept):  # Where each kept line meets the one before.
        ((x, y), (dx, dy)), ((u, v), (ex, ey)) = lines[i], lines[j]
        t = (ex * (v - y) - ey * (u - x)) / (ex * dy - ey * dx)
        corners.append((x + dx * t, y + dy * t))
    return corners, [next((n for n, k in enumerate(kept) if k >= i), 0)
                     for i in range(len(outline))]


def _inset_hollow(ring, amount):
    """Like `_inset`, for an outline that may be hollow: a shard at the opening, or the opening
    itself, listed clockwise. The shortest side that would vanish goes first."""
    lines = []
    for a, b in _edges(ring):
        dx, dy = (b[0] - a[0]) / math.dist(a, b), (b[1] - a[1]) / math.dist(a, b)
        lines.append(((a[0] - dy * amount, a[1] + dx * amount), (dx, dy)))
    kept = list(range(len(ring)))
    while len(kept) > 2:
        corners = []
        for i, j in zip(kept[-1:] + kept[:-1], kept):  # Where each kept line meets the one before.
            ((x, y), (dx, dy)), ((u, v), (ex, ey)) = lines[i], lines[j]
            t = (ex * (v - y) - ey * (u - x)) / (ex * dy - ey * dx)
            corners.append((x + dx * t, y + dy * t))
        lengths = [(b[0] - a[0]) * lines[i][1][0] + (b[1] - a[1]) * lines[i][1][1]
                   for i, (a, b) in zip(kept, _edges(corners))]
        if min(lengths) > NEAR:
            return corners, [next((n for n, k in enumerate(kept) if k >= i), 0)
                             for i in range(len(ring))]
        del kept[lengths.index(min(lengths))]
    raise ShardError(f"a bevel of {amount} m does not fit the outline")


def _bevelled_top(ring, top_z, bevel, first, inset=_inset):
    """(vertices, faces) of a bevel and the flat top inside it. `first` is the index of ring[0]."""
    corners, starts = inset(ring, bevel)
    count = len(ring)
    inner = first + count
    vertices = [(x, y, top_z - bevel) for x, y in ring] + [(x, y, top_z) for x, y in corners]
    faces = [tuple(range(inner, inner + len(corners)))]
    for i in range(count):
        j = (i + 1) % count
        face = (first + i, first + j, inner + starts[j], inner + starts[i])
        faces.append(face if starts[i] != starts[j] else face[:3])
    return vertices, faces


def prism(outline, thickness, bevel, chains=None, inset=_inset):
    """Closed solid, bevelled along its top edge. Faces are flat polygons that point outwards.

    outline is the bottom face. chains, like those of `rounded`, are the points of each of its
    edges at the foot of the bevel. Without them the edges stay straight. A hollow outline needs
    inset=_inset_hollow. The bevel starts at height 0.
    """
    chains = chains or list(_edges(outline))
    corners = len(outline)
    ring = [p for chain in chains for p in chain[:-1]]
    above, faces = _bevelled_top(ring, bevel, bevel, corners, inset)
    vertices = [(x, y, bevel - thickness) for x, y in outline] + above
    faces.append(tuple(reversed(range(corners))))
    start = 0
    for low, chain in enumerate(chains):
        a, b = low, (low + 1) % corners
        points = [corners + (start + i) % len(ring) for i in range(len(chain))]
        start += len(chain) - 1
        way = [outline[b][axis] - outline[a][axis] for axis in (0, 1)]
        turns = [way[0] * (q[1] - p[1]) - way[1] * (q[0] - p[0]) for p, q in zip(chain, chain[1:])]
        if len(chain) == 2 and abs(turns[0]) <= NEAR * math.hypot(*way):  # The two are parallel.
            faces.append((a, b, points[1], points[0]))
            continue
        # The sides that lean towards a meet at a, and the others at b, so the shape is convex.
        turns = [turn < 0 for turn in turns]
        middle = turns.index(False) if False in turns else len(turns)
        for i in range(len(chain) - 1):
            faces.append((a if i < middle else b, points[i + 1], points[i]))
        faces.append((a, b, points[middle]))
    return vertices, faces


def shard_prism(shard, pane):
    """(vertices, faces) for one shard, relative to its centre. Faces are flat polygons.

    The bottom face is the outline in the shard data. From the foot of the bevel up, the rim is
    round, so the shard leans out there by up to 0.026 m. The sides of an opening are upright: the
    bottom face has its round edge too, because the camera sees it.
    """
    _check_pane(pane)

    def local(points):
        return [(x - shard.centre[0], y - shard.centre[1]) for x, y in points]
    chains = rounded(shard.outline, pane)
    outline, edges = shard.outline, list(_edges(shard.outline))
    hollow = [on_opening(a, b, pane) for a, b in edges]
    if any(hollow):
        outline, split = [], []
        for i, chain in enumerate(chains):
            outline += chain[:-1] if hollow[i] else [chain[0] if hollow[i - 1] else edges[i][0]]
            split += list(_edges(chain))[:-1] if hollow[i] else [chain]
        chains = split
    return prism(local(outline), pane.thickness, pane.bevel, [local(chain) for chain in chains],
                 _inset_hollow if any(hollow) else _inset)


def _ring_faces(vertices, outer, inner, middle):
    """Triangles that fill the flat glass between the rim and an opening around (middle, 0).

    outer and inner list corners anticlockwise. The triangles face up.
    """
    def by_angle(ring):
        turned = sorted((math.atan2(vertices[i][1], vertices[i][0] - middle), i) for i in ring)
        return [*turned, (turned[0][0] + math.tau, turned[0][1])]
    outer, inner = by_angle(outer), by_angle(inner)
    faces, i, j = [], 0, 0
    while i < len(outer) - 1 or j < len(inner) - 1:  # Goes round, and on where it is behind.
        a, b = outer[i][1], inner[j][1]
        if j == len(inner) - 1 or i < len(outer) - 1 and outer[i + 1][0] <= inner[j + 1][0]:
            i += 1
            faces.append((a, outer[i][1], b))
        else:
            j += 1
            faces.append((a, inner[j][1], b))
    return faces


def whole_pane(pane):
    """(vertices, faces) of the unbroken pane, centred on the origin: its bevel and flat top.

    The game always sees a whole pane from above, so its side and bottom would never show.
    `whole_pane_shell` has them, to look for holes. The camera does see the side of an opening,
    so that is here too.
    """
    _check_pane(pane)
    rim = round_rim(pane)
    low_z, _, top_z = heights(pane)
    if not pane.opening:
        return _bevelled_top(rim, top_z, pane.bevel, 0)
    hole = round_opening(pane)[::-1]  # Clockwise, with the glass on its left.
    vertices, faces = _bevelled_top(rim, top_z, pane.bevel, 0)
    first = len(vertices)
    more, bevels = _bevelled_top(hole, top_z, pane.bevel, first, _inset_hollow)
    count, low = len(hole), first + len(more)
    vertices += more + [(x, y, low_z) for x, y in hole]
    tops = _ring_faces(vertices, faces[0], bevels[0][::-1], pane.opening.distance)
    sides = [(low + i, low + (i + 1) % count, first + (i + 1) % count, first + i)
             for i in range(count)]
    return vertices, [*tops, *faces[1:], *bevels[1:], *sides]


def whole_pane_shell(pane):
    """(vertices, faces) of the side and bottom that `whole_pane` leaves out."""
    rim = round_rim(pane)
    count = len(rim)
    low_z, foot, _ = heights(pane)
    vertices = [(x, y, z) for z in (low_z, foot) for x, y in rim]
    faces = [tuple(reversed(range(count)))]
    faces += [(i, (i + 1) % count, count + (i + 1) % count, count + i) for i in range(count)]
    if pane.opening:
        hole = [(x, y, low_z) for x, y in round_opening(pane)]
        inner = range(len(vertices), len(vertices) + len(hole))
        vertices += hole
        faces[:1] = [f[::-1] for f in
                     _ring_faces(vertices, range(count), inner, pane.opening.distance)]
    return vertices, faces


def whole_blades(pane):
    """[(vertices, faces)] of the blades of an unbroken iris pane, each in its closed place.

    Every blade has its bevel, its flat top and a side along both cuts, which the camera sees when
    the pane is open. The side at the rim turns away from the axis, so it never shows.
    """
    _check_pane(pane)
    low_z, _, top_z = heights(pane)
    result = []
    for blade in range(pane.blades):
        ring = blade_outline(pane, blade, RIM_SIDES * ROUND_STEPS)
        vertices, faces = _bevelled_top(ring, top_z, pane.bevel, 0)
        first, last = 1, len(ring) - 1
        low = len(vertices)
        vertices += [(*ring[i], low_z) for i in (0, first, last)]
        faces += [(low, low + 1, first, 0), (low + 2, low, 0, last)]
        result.append((vertices, faces))
    return result


def blade_shell(pane, blade):
    """(vertices, faces) of the bottom and the side at the rim that `whole_blades` leaves out."""
    ring = blade_outline(pane, blade, RIM_SIDES * ROUND_STEPS)
    count, (low_z, foot, _) = len(ring), heights(pane)
    vertices = [(x, y, z) for z in (low_z, foot) for x, y in ring]
    return vertices, [tuple(reversed(range(count))), *(
        (i, i + 1, count + i + 1, count + i) for i in range(1, count - 1))]


def triangle_count(faces):
    return sum(len(f) - 2 for f in faces)


def has_bevel(shard, pane):
    """Whether the outline in the shard data has few enough corners, and room to keep them all."""
    return (len(shard.outline) <= MAX_CORNERS
            and len(_inset(shard.outline, pane.bevel)[0]) == len(shard.outline))


# --- JSON ------------------------------------------------------------------

def blade_name(blade):
    return f"blade_{blade}"


def object_name(shard_id):
    return f"shard_{shard_id:02d}"


def _to_game(point):
    return [point[0], -point[1] + 0.0]


def to_data(shards, pane, name, pane_type, pattern, seed):
    """The shard file as plain data, in game coordinates. See the module notes."""
    return {
        "version": VERSION, "name": name, "type": pane_type, "pattern": pattern, "seed": seed,
        "radius": pane.radius, "thickness": pane.thickness,
        "shards": [{"id": s.id, "centre": _to_game(s.centre),
                    "outline": [_to_game(p) for p in reversed(s.outline)],
                    "neighbours": list(s.neighbours), "touchesRim": s.touches_rim}
                   for s in shards],
    }


def from_data(data):
    """Turns a shard file back into shards, in Blender coordinates. The opposite of to_data.

    It stops on a missing or unknown field and on a value of the wrong type. Types are strict,
    so any reader can rely on them: a measurement is never a whole number like 3 (3.0 and 1e-05
    are fine), counts and ids always are, and true is not 1. Use problems() to check the values.
    """
    def typed(value, kind, where):
        if type(value) is not kind:
            raise ShardError(f"{where} is {value!r}, expected {kind.__name__}")

    def fields(item, wanted, where):
        if not isinstance(item, dict) or set(item) != set(wanted):
            found = sorted(item) if isinstance(item, dict) else item
            raise ShardError(f"{where} must have the fields {sorted(wanted)}, found {found}")

    def to_blender(point, where):
        if not _is_point(point) or any(type(v) is not float for v in point):
            raise ShardError(f"{where}: {point!r} is not a point of two numbers like 3.0")
        return point[0], -point[1] + 0.0

    fields(data, ("version", "name", "type", "pattern", "seed", "radius", "thickness", "shards"),
           "the shard file")
    for key, kind in (("version", int), ("name", str), ("type", str), ("pattern", int),
                      ("seed", int), ("radius", float), ("thickness", float)):
        typed(data[key], kind, key)
    if data["version"] != VERSION:
        raise ShardError(f"version is {data['version']!r}, expected {VERSION}")
    if not isinstance(data["shards"], list):
        raise ShardError("shards must be a list")
    result = []
    for number, s in enumerate(data["shards"]):
        where = f"shard entry {number}"
        fields(s, ("id", "centre", "outline", "neighbours", "touchesRim"), where)
        if not isinstance(s["outline"], list) or not isinstance(s["neighbours"], list):
            raise ShardError(f"{where}: outline and neighbours must be lists")
        typed(s["id"], int, f"{where}: id")
        typed(s["touchesRim"], bool, f"{where}: touchesRim")
        for n in s["neighbours"]:
            typed(n, int, f"{where}: neighbour")
        result.append(Shard(s["id"], to_blender(s["centre"], where),
                            [to_blender(p, where) for p in reversed(s["outline"])],
                            s["neighbours"], s["touchesRim"]))
    return result


def to_json_text(data):
    """JSON with one shard per line. The same data always gives the same text."""
    head = {k: v for k, v in data.items() if k != "shards"}
    try:
        lines = ",\n".join("  " + json.dumps(s, allow_nan=False) for s in data["shards"])
        start = json.dumps(head, allow_nan=False)[:-1]
    except ValueError as error:
        raise ShardError(f"NaN or infinity cannot be written: {error}") from None
    return start + ', "shards": [\n' + lines + "\n]}\n"
