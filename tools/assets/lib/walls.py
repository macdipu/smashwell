"""What the walls of every world share: the rules, the mesh and the measurements, in plain Python.

A section is a closed tube with relief on its inside. The shape is made elsewhere: each world has
a module in lib/worlds, which builds on blocks.py, stones.py or a builder of its own.

Two rules hold everywhere, and check.py measures both on the finished file:

1. Nothing is nearer to the middle than the shaft radius, because the game bounces balls off a
   plain cylinder there. All relief goes outwards. Flat triangles cut across the curve, so
   their corners stand a little further out: see NEAREST_M.
2. A pane can be at any height, and its rim is at the shaft radius. So at every height most of
   the wall is close behind the rim, and only narrow niches are deep: see the RIM values.

The sections of one world join in any order. The ends of all of them have the same outline, which
repeats three times around, so 120 degrees more or less makes no difference. The lower end is
turned by TWIST_DEGREES from the upper one, so that the joints there do not line up all the way
down the shaft. The turn of section n from the top must therefore be n * TWIST_DEGREES plus any
multiple of TURN_DEGREES. Blocks run across the ends, so there is no ring there. Never turn a
section upside down.

Axes here are Blender's: z is up and the middle of the shaft is x = y = 0. In the GLB and in
the game z is up as y, and depth into the screen is z = -y.
"""

import math
from dataclasses import dataclass, field, replace

from geometry import cross, dot, subtract

TURNS = 3  # How often the outline of the ends repeats around the shaft.
TURN_DEGREES = 360 / TURNS
TWIST_DEGREES = 60.0

# How far behind the shaft radius things are, in metres.
NEAREST_M = 0.022
JOINT_M = 0.17  # The joints between blocks. check.py wants them dark.
NICHE_M = 0.44  # The backs of niches. The wall is 0.5 m thick.

SHELL_SIDES = 12

# Rule 2, for any height: how much of the rim may be further than NEAR from the wall, and how
# wide one place that is DEEP may be.
RIM_NEAR_M, RIM_FAR_SHARE = 0.15, 0.5
RIM_DEEP_M, RIM_DEEP_SHARE, RIM_DEEP_WIDTH_M = 0.2, 0.2, 1.65

# Texture repeats around and up. A turn of 120 degrees is a whole number of repeats.
UV_AROUND, UV_UP = 6, 2

# The most room a prop takes: wide, high and deep. It stands in a niche, behind the shaft radius.
PROP_BOX_M = (1.2, 0.76, 0.32)
SPOT_TOLERANCE_M = 0.03  # Props have round corners, so their box may touch the niche.
PROP_FRONT_M = 0.055  # From the shaft radius to the front of that box, at its middle.


@dataclass(frozen=True)
class Size:
    radius: float
    height: float
    thickness: float


def size(style):
    """The size of every section, from style.json."""
    return Size(style["sharedSizes"]["shaftRadiusM"]["value"],
                style["choices"]["wallSectionHeightM"], style["choices"]["wallThicknessM"])


@dataclass
class Section:
    points: list
    triangles: list
    normals: list  # One for each corner of each triangle.
    uvs: list  # The same.
    light: list  # The same: the (least, most) shade it may have. Equal values fix the shade.
    spots: list = field(default_factory=list)  # Places for props, from prop_spot().
    shell: int = 0  # How many of the last triangles are the outside and the flat ends.

    @property
    def casting(self):
        """Whether each triangle gives and gets baked shadow. Those with a fixed shade do not."""
        return [any(least < most for least, most in self.light[n:n + 3])
                for n in range(0, len(self.light), 3)]


# --- The mesh ----------------------------------------------------------------------

def place(radius, turn, z):
    return (radius * math.cos(turn), radius * math.sin(turn), z)


def normal(turn, around, up):
    """Points to the middle of the shaft, leaning by the slopes `around` and `up`."""
    length = math.sqrt(1 + around * around + up * up)
    return ((-math.cos(turn) - around * math.sin(turn)) / length,
            (-math.sin(turn) + around * math.cos(turn)) / length, up / length)


def slope(degrees):
    return math.tan(math.radians(degrees))


def between(value, places, values):
    """Reads a line drawn through points. `places` go up, and outside them the line is level."""
    for (a, b), (x, y) in zip(zip(places, places[1:]), zip(values, values[1:])):
        if value <= b:
            return x + (y - x) * max(0.0, value - a) / (b - a)
    return values[-1]


def _facing(own, face):
    """A corner's normal, bent if it points to the back of its triangle, which would be black."""
    off = dot(own, face)
    if off > 0:
        return own
    bent = [a + (0.05 - off) * b for a, b in zip(own, face)]
    return tuple(v / math.hypot(*bent) for v in bent)


class Mesh:
    def __init__(self, height):
        self.height = height
        self.points, self.index = [], {}
        self.triangles, self.normals, self.uvs, self.light = [], [], [], []

    def corner(self, radius, turn, z, normal, least=0.0, most=1.0):
        """A corner knows its angle, so the texture can run past a full turn.

        least and most are the limits of its baked shade."""
        point = place(radius, turn % math.tau, z)
        key = tuple(round(v, 6) for v in point)
        if key not in self.index:
            self.index[key] = len(self.points)
            self.points.append(point)
        uv = (turn / math.tau * UV_AROUND, (z / self.height + 0.5) * UV_UP)
        return self.index[key], normal, uv, (least, most)

    def triangle(self, a, b, c, facing=None):
        """Adds it the way round that agrees with `facing`, or with its normals."""
        if len({a[0], b[0], c[0]}) < 3:
            return
        points = [self.points[i[0]] for i in (a, b, c)]
        face = cross(subtract(points[1], points[0]), subtract(points[2], points[0]))
        want = facing or tuple(sum(v) for v in zip(a[1], b[1], c[1]))
        corners = (a, b, c) if dot(face, want) > 0 else (a, c, b)
        self.triangles.append(tuple(i[0] for i in corners))
        length = math.hypot(*face)
        out = tuple(v / length if dot(face, want) > 0 else -v / length for v in face)
        self.normals += [facing or _facing(i[1], out) for i in corners]
        self.uvs += [i[2] for i in corners]
        self.light += [i[3] for i in corners]

    def between(self, first, second, facing=None):
        """Fills the strip between two rows of (position along, corner)."""
        i = j = 0
        while i < len(first) - 1 or j < len(second) - 1:
            if j == len(second) - 1 or (i < len(first) - 1
                                        and first[i + 1][0] <= second[j + 1][0]):
                self.triangle(first[i][1], first[i + 1][1], second[j][1], facing)
                i += 1
            else:
                self.triangle(first[i][1], second[j + 1][1], second[j][1], facing)
                j += 1


def close(mesh, size, spots, sides=SHELL_SIDES):
    """Adds the outside and the flat ends to the finished inside. Returns the whole Section.

    An outline with many steep edges needs more sides outside, or the flat ends fold over."""
    seen = len(mesh.triangles)
    shell = shell_radius(size, sides)
    rims = {}
    for up in (-1, 1):
        z, facing = up * size.height / 2, (0.0, 0.0, float(up))
        # Every point at an end is on its outline.
        outline = sorted((round(math.atan2(y, x), 9) % math.tau, math.hypot(x, y))
                         for x, y, at in mesh.points if abs(at - z) < 1e-9)
        rims[up] = [(turn, mesh.corner(shell, turn, z, None))
                    for turn in (i * math.tau / sides for i in range(sides + 1))]
        outline.append((outline[0][0] + math.tau, outline[0][1]))
        mesh.between(rims[up], [(t, mesh.corner(r, t, z, None)) for t, r in outline], facing)
    for i in range(sides):
        middle = (i + 0.5) * math.tau / sides
        mesh.between(rims[-1][i:i + 2], rims[1][i:i + 2], (math.cos(middle), math.sin(middle), 0.0))
    return Section(mesh.points, mesh.triangles, mesh.normals, mesh.uvs, mesh.light, spots,
                   len(mesh.triangles) - seen)


def shell_radius(size, sides):
    """The outside has few sides, and the middle of each is a wall's thickness behind the shaft."""
    return (size.radius + size.thickness) / math.cos(math.pi / sides)


def without_shell(made):
    """What the game draws, and the rest: (Section, (points, triangles)).

    Nobody sees the outside and the flat ends, so files leave them out. They are still made,
    because only a closed shape can be tested for holes.
    """
    kept = len(made.triangles) - made.shell
    triangles = made.triangles[:kept]
    count = max(i for t in triangles for i in t) + 1
    return (replace(made, points=made.points[:count], triangles=triangles,
                    normals=made.normals[:3 * kept], uvs=made.uvs[:3 * kept],
                    light=made.light[:3 * kept], shell=0),
            (made.points, made.triangles[kept:]))


def end_shade(end_shades, depth):
    """The shade at the ends of a section, by how far a point is behind the shaft radius.

    Every section of a world has these, so that no line shows between two of them. end_shades is
    the END_SHADES of the world: (depth, shade) pairs, going back, close to what shadow.py finds.
    """
    places, shades = zip(*end_shades)
    return round(between(depth, places, shades), 3)


def finish_shades(made, shades, end_shades, size):
    """Keeps every shade within its limits, and gives both ends the shades of every section."""
    result = [min(most, max(shade, least))
              for shade, (least, most) in zip(shades, made.light, strict=True)]
    for n, i in enumerate(i for t in made.triangles for i in t):
        x, y, z = made.points[i]
        if abs(abs(z) - size.height / 2) < 1e-6:
            result[n] = end_shade(end_shades, math.hypot(x, y) - size.radius)
    return result


# --- Places for props --------------------------------------------------------------

def prop_spot(size, turn, floor, width, height):
    """One place for a prop, in the axes of the GLB and the game.

    turn is the angle around the shaft of the middle of the niche, floor the height of its floor
    from the middle of the section, and width and height the size of its opening.

    x, y, z is where the middle of the prop's base goes, measured from the section's centre. The
    turn in the result is the prop's rotation around +y, in radians, that makes its front (+z)
    face the middle of the shaft. A section turned by t moves its spots by t around +y, and adds t.
    """
    at = size.radius + PROP_FRONT_M + PROP_BOX_M[2] / 2
    x, z = at * math.cos(turn), -at * math.sin(turn)
    return {"x": round(x, 4), "y": round(floor - 0.01, 4), "z": round(z, 4),
            "turn": round(math.atan2(-x, -z), 4),
            "width": round(width, 3), "height": round(height, 3)}


def spot_problems(spot, points, triangles, radius):
    """Checks that the box of a prop is free there and outside the shaft, and has a floor."""
    wide, tall, deep = PROP_BOX_M
    at, y = math.hypot(spot["x"], spot["z"]), spot["y"]
    front, back = at - deep / 2, at + deep / 2
    problems = []
    if front < radius:
        problems.append(f"a prop would stand {radius - front:.3f} m inside the shaft")
    facing = (math.sin(spot["turn"]) * spot["x"] + math.cos(spot["turn"]) * spot["z"]) / at
    if facing > -0.999:
        problems.append("a prop would not face the middle of the shaft")
    angles = 360
    middle = math.atan2(-spot["z"], spot["x"])
    blocked = 0.0
    for n in range(1, round(tall / 0.05) + 1):
        row = distances(points, triangles, y + n * 0.05, angles)
        for i, wall in enumerate(row):
            off = abs((i * math.tau / angles - middle + math.pi) % math.tau - math.pi)
            if off < math.atan2(wide / 2, front):
                # Where a line from the middle of the shaft leaves the box, at its back or side.
                leaves = min(back / math.cos(off), wide / 2 / max(math.sin(off), 1e-9))
                blocked = max(blocked, leaves - wall)
    if blocked > SPOT_TOLERANCE_M:
        problems.append(f"a prop would go {blocked:.3f} m into the wall")
    floor = distances(points, triangles, y - 0.05, angles)
    if floor[round(middle / math.tau * angles) % angles] > at:
        problems.append("there is no floor under a prop")
    return problems


# --- Measuring a finished section ----------------------------------------------------

def end_corners(points, triangles, normals, up, height, radius):
    """What the next section must match: the place and normal of each corner at one end.

    Leaves out the flat rim between the sections, which nobody sees. normals has one entry for
    each corner of each triangle.
    """
    found = set()
    for n, triangle in enumerate(triangles):
        for k, i in enumerate(triangle):
            x, y, z = points[i]
            normal = normals[3 * n + k]
            if (abs(z - up * height / 2) < 1e-4 and abs(normal[2]) < 0.99
                    and math.hypot(x, y) < radius + NICHE_M):
                found.add((*(round(v, 5) for v in (x, y)), *(round(v, 4) for v in normal)))
    return found


def most_closing(points, triangles, normals, radius):
    """How much the normals of blocks lean towards each other along the worst triangle edge.

    A block is rounded outwards, so along every edge its normals must open, or stay level. Where
    they close, the light shows a dent that is not in the shape. The curve of the shaft itself
    closes them a little, which is allowed for. Niches are hollow and are left out.
    Returns (the amount, where), with normals as in Section. 0 is right and 0.1 is easy to see.
    """
    worst = (0.0, None)
    for n, triangle in enumerate(triangles):
        corners = [points[i] for i in triangle]
        if max(math.hypot(x, y) for x, y, _ in corners) > radius + JOINT_M + 0.005:
            continue
        for k in range(3):
            j = (k + 1) % 3
            edge = subtract(corners[j], corners[k])
            length = math.hypot(*edge)
            opening = dot(subtract(normals[3 * n + j], normals[3 * n + k]), edge) / length
            worst = max(worst, (-opening - length / radius, corners[k]), key=lambda v: v[0])
    return worst


def nearest_distance(points, triangles):
    """How close any part of the mesh comes to the middle line, z being up."""
    best = math.inf
    for triangle in triangles:
        flat = [points[i][:2] for i in triangle]
        for (ax, ay), (bx, by) in zip(flat, flat[1:] + flat[:1]):
            dx, dy = bx - ax, by - ay
            length = dx * dx + dy * dy
            share = max(0.0, min(1.0, -(ax * dx + ay * dy) / length)) if length else 0.0
            best = min(best, math.hypot(ax + share * dx, ay + share * dy))
    return best


def distances(points, triangles, z, angles=144):
    """From the middle line to the wall at one height, in `angles` even directions."""
    result = [math.inf] * angles
    for triangle in triangles:
        corners = [points[i] for i in triangle]
        crossing = []
        for a, b in zip(corners, corners[1:] + corners[:1]):
            if (a[2] < z) != (b[2] < z):
                share = (z - a[2]) / (b[2] - a[2])
                crossing.append((a[0] + share * (b[0] - a[0]), a[1] + share * (b[1] - a[1])))
        if len(crossing) != 2:
            continue
        (ax, ay), (bx, by) = crossing
        start = math.atan2(ay, ax)
        sweep = (math.atan2(by, bx) - start + math.pi) % math.tau - math.pi
        if sweep < 0:
            (ax, ay), (bx, by), start, sweep = (bx, by), (ax, ay), start + sweep, -sweep
        for n in range(math.ceil(start / math.tau * angles),
                       math.floor((start + sweep) / math.tau * angles) + 1):
            turn = n * math.tau / angles
            c, s = math.cos(turn), math.sin(turn)
            under = c * (by - ay) - s * (bx - ax)
            if abs(under) > 1e-12:
                result[n % angles] = min(result[n % angles], (ax * by - ay * bx) / under)
    return result


def longest(cells, count, around):
    best = run = 0
    for i in range(count * (2 if around else 1)):
        run = run + 1 if i % count in cells else 0
        best = max(best, min(run, count))
    return best

def rim_problems(points, triangles, radius, height):
    """Checks rule 2 at heights 5 cm apart. Returns a list of reasons."""
    far = deep = wide = 0.0
    count = round(height / 0.05)
    for n in range(count):
        row = [d - radius for d in distances(points, triangles, (n + 0.5) * height / count
                                             - height / 2)]
        far = max(far, sum(d > RIM_NEAR_M for d in row) / len(row))
        holes = {i for i, d in enumerate(row) if d > RIM_DEEP_M}
        deep = max(deep, len(holes) / len(row))
        wide = max(wide, longest(holes, len(row), True) / len(row) * math.tau * radius)
    problems = []
    if far > RIM_FAR_SHARE:
        problems.append(f"at one height {far:.0%} of a pane's rim is over {RIM_NEAR_M} m from "
                        f"the wall, the limit is {RIM_FAR_SHARE:.0%}")
    if deep > RIM_DEEP_SHARE:
        problems.append(f"at one height {deep:.0%} of a pane's rim is over {RIM_DEEP_M} m from "
                        f"the wall, the limit is {RIM_DEEP_SHARE:.0%}")
    if wide > RIM_DEEP_WIDTH_M:
        problems.append(f"a deep place is {wide:.2f} m wide, the limit is {RIM_DEEP_WIDTH_M} m")
    return problems
