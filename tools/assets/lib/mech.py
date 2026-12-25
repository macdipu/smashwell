"""The shapes of the door, its button and the rods, in plain Python, for make_mech.py, check.py and
their tests. z is up.

Each function returns {name of the object: (points, faces, position)}, in the order of the file.
Points are measured from the object's own origin, which lies at `position`. The rules in
packages/smashwell_core decide the sizes, so these come from the style and the balance.
"""

import math

DOOR_PARTS = ("half_left", "half_right")
BUTTON_PARTS = ("glass", "sign")
GLASS_SIDES = 36  # Around the glass ball, whose outline is what the player sees.
GLASS_RINGS = (70, 50, 32, 15, 0, -20, -50)  # Degrees up. Few below, where the camera never looks.
RIM_STEP = 5  # Degrees. The rim of a door has the 72 sides of a pane.
SEAM = (0.04, 0.1)  # The groove along the seam: its width in each half, and its depth in metres.
EDGE = (0.03, 0.03)  # The same for the bevel at the rim.
SPOKE = 0.17  # Half the width of a beam.
HUB, RING = 0.8, 2.66  # The panels lie between these distances from the axis.
PANEL = (0.07, 0.13)  # How far the sides of a panel slope in, and how deep it lies.
PILLOW = 0.1  # How far the middle of a panel rises again, so that its sides differ in light.
ROD_SIDES = 12
GROOVES = (0.3, 1.75)  # Metres from the hinge.
GROOVE = (0.05, 0.04)  # Half the width of a groove, and its depth.


def _size(style, name):
    return style["sharedSizes"][name]["value"]


def _polar(reach, degrees):
    return reach * math.cos(math.radians(degrees)), reach * math.sin(math.radians(degrees))


def _panel(low, high):
    """The outline of a panel between the beams at two angles, anticlockwise."""
    def along(reach, step):
        """Points on a circle, up to half a beam from the middle lines of both beams."""
        aside = math.degrees(math.asin(SPOKE / reach))
        return [_polar(reach, low + aside + (high - low - 2 * aside) * i / step)
                for i in range(step + 1)]
    return along(RING, 7) + along(HUB, 3)[::-1]


def _inset(outline, amount):
    """Moves every side of an anticlockwise outline inwards."""
    result = []
    for i, (x, y) in enumerate(outline):
        (ax, ay), (bx, by) = outline[i - 1], outline[(i + 1) % len(outline)]
        first, second = (x - ax, y - ay), (bx - x, by - y)
        first = [v / math.hypot(*first) for v in first]
        second = [v / math.hypot(*second) for v in second]
        # Both normals point to the left, which is inside.
        nx, ny = -first[1] - second[1], first[0] + second[0]
        share = amount / (1 + first[0] * second[0] + first[1] * second[1])
        result.append((x + nx * share, y + ny * share))
    return result


def _flat(outlines, z):
    """Triangles, facing up, that fill the first outline and leave out the others."""
    from mathutils import Vector  # Only Blender has it, and check.py also runs without.
    from mathutils.geometry import tessellate_polygon
    points = [(x, y, z) for outline in outlines for x, y in outline]
    faces = []
    for a, b, c in tessellate_polygon([[Vector((x, y, 0)) for x, y in o] for o in outlines]):
        (ax, ay, _), (bx, by, _), (cx, cy, _) = points[a], points[b], points[c]
        turn = (bx - ax) * (cy - ay) - (by - ay) * (cx - ax)
        if abs(turn) > 1e-9:
            faces.append((a, b, c) if turn > 0 else (a, c, b))
    return points, faces


def _door_half(radius, thickness):
    """The half on the side of +x: a rim, half a hub and beams, with three panels between them."""
    points, faces = [], []

    def add(corners, sides):
        first = len(points)
        points.extend(corners)
        faces.extend(tuple(first + i for i in side) for side in sides)

    def band(lower, upper):
        """Joins two closed outlines of (x, y, z) that have as many points."""
        n = len(lower)
        add([*lower, *upper], [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)])

    high = thickness / 2
    rim = [_polar(radius, a) for a in range(-90, 91, RIM_STEP)]
    rim[0], rim[-1] = (0.0, -radius), (0.0, radius)
    top_reach = radius - EDGE[0]
    lowest = math.degrees(math.asin(SEAM[0] / top_reach))
    top = [_polar(top_reach, a) for a in range(-90, 91, RIM_STEP)]
    top[0], top[-1] = _polar(top_reach, lowest - 90), _polar(top_reach, 90 - lowest)
    # The seam falls to the middle of the thickness. The rim has only a small bevel.
    foot = [(*p, high - (SEAM[1] if i in (0, len(rim) - 1) else EDGE[1]))
            for i, p in enumerate(rim)]
    band([(x, y, -high) for x, y in rim], foot)
    band(foot, [(*p, high) for p in top])
    under, sides = _flat([rim], -high)
    add(under, [side[::-1] for side in sides])
    panels = [_panel(low, low + 60) for low in (-90, -30, 30)]
    add(*_flat([top, *panels], high))
    for panel in panels:
        floor = _inset(panel, PANEL[0])
        band([(*p, high) for p in panel], [(*p, high - PANEL[1]) for p in floor])
        n = len(floor)
        middle = tuple(sum(p[axis] for p in floor) / n for axis in (0, 1))
        add([*((*p, high - PANEL[1]) for p in floor), (*middle, high - PANEL[1] + PILLOW)],
            [(i, (i + 1) % n, n) for i in range(n)])
    return points, faces


def door(style, balance):
    """Two halves that meet along the screen's long side. Both have their origin on the axis, in
    the middle of the thickness, so that a half that slides only needs its new x."""
    points, faces = _door_half(_size(style, "shaftRadiusM"), _size(style, "doorThicknessM"))
    # Half a turn, not a mirror picture, so that the light treats both alike.
    turned = [(0.0 - x, 0.0 - y, z) for x, y, z in points]
    return {"half_left": (turned, faces, (0, 0, 0)), "half_right": (points, faces, (0, 0, 0))}


def _glass_ball(radius):
    """Its poles are above and below, so that its widest place has the most corners."""
    points = []
    for up in GLASS_RINGS:
        reach, z = _polar(radius, up)
        points += [(*_polar(reach, 360 * i / GLASS_SIDES), z) for i in range(GLASS_SIDES)]
    faces = [(n + i, n + GLASS_SIDES + i, n + GLASS_SIDES + (i + 1) % GLASS_SIDES,
              n + (i + 1) % GLASS_SIDES)
             for n in range(0, len(points) - GLASS_SIDES, GLASS_SIDES) for i in range(GLASS_SIDES)]
    last, top = len(points) - GLASS_SIDES, len(points)
    points += [(0.0, 0.0, radius), (0.0, 0.0, -radius)]
    faces += [(top, i, (i + 1) % GLASS_SIDES) for i in range(GLASS_SIDES)]
    faces += [(top + 1, last + (i + 1) % GLASS_SIDES, last + i) for i in range(GLASS_SIDES)]
    return points, faces


def button(style, balance):
    """A glass ball, and a sign in it: two arrows for the way the halves go, and four pieces of a
    ring at its widest place. The ring is open, because only a gap has a closed one."""
    radius = _size(style, "buttonRadiusM")
    points, faces = [], []

    def add(corners, sides):
        first = len(points)
        points.extend(corners)
        faces.extend(tuple(first + i for i in side) for side in sides)

    for side in (1, -1):  # Arrows, with sides that slope.
        def arrow(grow, z):
            return [(side * x * radius, side * y * radius, z * radius) for x, y in (
                (0.1 - grow, -0.46 - 2 * grow), (0.76 + 1.4 * grow, 0.0),
                (0.1 - grow, 0.46 + 2 * grow))]
        add([*arrow(0.0, -0.06), *arrow(0.0, 0.0), *arrow(-0.04, 0.08)],
            [(2, 1, 0), (6, 7, 8), *((n + i, n + (i + 1) % 3, n + 3 + (i + 1) % 3, n + 3 + i)
                                     for n in (0, 3) for i in range(3))])
    steps = 8
    for quarter in range(4):
        corners = []
        for i in range(steps + 1):
            turn = 90 * quarter + 9 + 72 * i / steps
            for reach, z in ((0.9, 0.0), (1.0, 0.0), (0.95, 0.06)):
                corners.append((*_polar(reach * radius, turn), z * radius))
        sides = [(3 * i + j, 3 * i + (j + 1) % 3, 3 * i + 3 + (j + 1) % 3, 3 * i + 3 + j)
                 for i in range(steps) for j in range(3)]
        add(corners, [side[::-1] for side in sides]
            + [(0, 1, 2), tuple(3 * steps + i for i in (2, 1, 0))])
    return {"glass": (*_glass_ball(radius), (0, 0, 0)),
            "sign": (points, faces, (0, 0, 0))}


def rods(style, balance):
    """The rods for `turn` 0, each with its origin at its hinge. They hang still."""
    radius, length = _size(style, "rodRadiusM"), _size(style, "rodLengthM")
    hinge, count = _size(style, "shaftRadiusM"), balance["rods"]["count"]
    slant = math.sqrt(0.5)
    rings = [(-slant * radius, slant * radius), (0.0, radius)]
    for middle in GROOVES:
        rings += [(middle - GROOVE[0], radius), (middle, radius - GROOVE[1]),
                  (middle + GROOVE[0], radius)]
    rings += [(length, radius), *((length + radius * math.sin(a), radius * math.cos(a))
                                  for a in (math.pi / 6, math.pi / 3))]
    # Along +x for now: `along` from the hinge to the inner end.
    points = [(along, *_polar(reach, 360 * i / ROD_SIDES))
              for along, reach in rings for i in range(ROD_SIDES)]
    faces = [(n + i, n + ROD_SIDES + i, n + ROD_SIDES + (i + 1) % ROD_SIDES,
              n + (i + 1) % ROD_SIDES)
             for n in range(0, len(points) - ROD_SIDES, ROD_SIDES) for i in range(ROD_SIDES)]
    last = len(points) - ROD_SIDES
    start, end = len(points), len(points) + 1
    points += [(-radius, 0.0, 0.0), (length + radius, 0.0, 0.0)]
    faces += [(start, i, (i + 1) % ROD_SIDES) for i in range(ROD_SIDES)]
    faces += [(end, last + (i + 1) % ROD_SIDES, last + i) for i in range(ROD_SIDES)]
    faces = [face[::-1] for face in faces]
    result = {}
    for number in range(count):
        # The rules turn from +x towards +z, which is Blender's -y.
        x, y = _polar(1, -360 * number / count)
        result[f"rod_{number}"] = (
            [(-(a * x - b * y), -(a * y + b * x), c) for a, b, c in points], faces,
            (hinge * x, hinge * y, 0.0))
    return result


PARTS = {"door": door, "button": button, "rods": rods}
