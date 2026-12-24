"""Builds the models of the open kits. Each world has a module in lib/kits that uses this.

    shape = Shape(random)
    ring = shape.ring((0, 0, 1), 2.0, 12)
    shape.fan((0, 0, 1.4), ring, PLANT)
    shape.lamp((0, 0, 0.5), 1.0, reach=3)
    model = shape.finish()          # points, triangles, normals, open, light, slots

Blender's axes: z up, metres. List every ring anticlockwise seen from above, or from outside its
end. A face has one of four slots, which the game colours: three own colours and the light of the
world. Corners also hold the baked shadow and how much light of glowing things falls on them
("Kit of an open world" in docs/assets.md). Lamps are only used to bake that light.
"""

import math
from dataclasses import dataclass, field

from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

import geometry
import kit_rules
import shadow

MAIN, PLANT, PALE, GLOW = 0, 1, 2, 3  # Slots. In a ground, PALE is the water.
LAYOUT_BLUE = (0.0, 1 / 3, 2 / 3, 1.0)  # The blue channel of each slot.
MOST_LIGHT = 0.8  # Received light. All of it would look like a glowing face.
PLACES = 5  # Decimals of a point, so that the last digit of a sine changes nothing.
SECTION_M = 24.0  # Of a landmark that goes on through the world.


@dataclass
class Model:
    points: list
    triangles: list
    slots: list  # One for each triangle.
    normals: list  # One for each corner of each triangle, like open and light.
    open: list
    light: list

    def colours(self):
        """COLOR_0 for each corner: the shadow, the light received, the slot, and 1."""
        return [(self.open[3 * n + k], self.light[3 * n + k], LAYOUT_BLUE[slot], 1.0)
                for n, slot in enumerate(self.slots) for k in range(3)]


@dataclass
class Shape:
    random: object = None
    points: list = field(default_factory=list)
    tone: list = field(default_factory=list)  # The shadow of a point is multiplied by this.
    lit: list = field(default_factory=list)  # Light of a point, at least.
    faces: list = field(default_factory=list)  # (corners, slot, smoothing group)
    lamps: list = field(default_factory=list)  # (place, strength, reach)
    fixed: dict = field(default_factory=dict)  # Point: its normal.
    group: int = 0

    # --- Points ---
    def point(self, place, tone=1.0, lit=0.0):
        self.points.append(Vector(place))
        self.tone.append(tone)
        self.lit.append(lit)
        return len(self.points) - 1

    def loop(self, places, tone=1.0, lit=0.0):
        return [self.point(p, tone, lit) for p in places]

    def ring(self, middle, radius, sides, tone=1.0, lit=0.0, turn=0.0, matrix=None):
        """A level circle. radius may be a function of the angle."""
        matrix, result = matrix or Matrix(), []
        for i in range(sides):
            angle = turn + 2 * math.pi * i / sides
            far = radius(angle) if callable(radius) else radius
            result.append(self.point(matrix @ Vector((
                middle[0] + far * math.cos(angle), middle[1] + far * math.sin(angle),
                middle[2])), tone, lit))
        return result

    def smooth(self):
        """Starts a new smoothing group: edges to earlier faces are sharp."""
        self.group += 1
        return self.group

    # --- Faces ---
    def face(self, corners, slot=MAIN):
        """Anticlockwise seen from outside. Faces with 4 corners split along the shorter way."""
        if len(corners) == 4:
            a, b, c, d = corners
            p = self.points
            if (p[a] - p[c]).length <= (p[b] - p[d]).length + 1e-6:
                parts = [(a, b, c), (a, c, d)]
            else:
                parts = [(a, b, d), (b, c, d)]
        else:
            parts = [(corners[0], corners[i], corners[i + 1]) for i in range(1, len(corners) - 1)]
        self.faces += [(part, slot, self.group) for part in parts]

    def fan(self, middle, ring, slot=MAIN, tone=1.0, lit=0.0):
        top = self.point(middle, tone, lit)
        for a, b in zip(ring, ring[1:] + ring[:1]):
            self.face((top, a, b), slot)
        return top

    def band(self, upper, lower, slot=MAIN, closed=True):
        """Joins two rings with the same number of points. slot may be a function of the side."""
        count = len(upper)
        for i in range(count if closed else count - 1):
            k = (i + 1) % count
            self.face((upper[i], lower[i], lower[k], upper[k]), slot(i) if callable(slot) else slot)

    def stitch(self, inner, outer, slot=MAIN):
        """Joins two rings that start at the same angle and have any number of points."""
        a, b, i, k = len(inner), len(outer), 0, 0
        while i < a or k < b:
            if k * a <= i * b and k < b:
                self.face((inner[i % a], outer[k % b], outer[(k + 1) % b]), slot)
                k += 1
            else:
                self.face((inner[i % a], outer[k % b], inner[(i + 1) % a]), slot)
                i += 1

    def tube(self, path, radii, sides, slot=MAIN, tones=None, cap=True, wave=None, up=None,
             part=None):
        """A bent pipe along path, a list of points. cap closes its last end with a point.

        wave(row, angle) changes the radius. part = (first side, sides) leaves out the others,
        for sides that nobody sees; side 0 then looks along `up`, and they are counted evenly
        around it. Returns its rings."""
        path = [Vector(p) for p in path]
        side, rings = Vector(up or (0, 0, 1)), []
        for row, place in enumerate(path):
            along = (path[min(row + 1, len(path) - 1)] - path[max(row - 1, 0)]).normalized()
            x = side - along * side.dot(along)
            if x.length < 1e-4:
                x = Vector((1, 0, 0)) - along * along.x
            x.normalize()
            if up is None:
                side = x
            y = along.cross(x)
            span = range(sides) if part is None else range(part[0], part[0] + part[1] + 1)
            ring = []
            for i in span:
                angle = 2 * math.pi * i / sides
                far = radii[row] * (wave(row, angle) if wave else 1)
                ring.append(self.point(place + (x * math.cos(angle) + y * math.sin(angle)) * far,
                                       tones[row] if tones else 1.0))
            rings.append(ring)
        for lower, upper in zip(rings, rings[1:]):
            self.band(upper, lower, slot, closed=part is None)
        if cap:
            end = path[-1] + (path[-1] - path[-2]).normalized() * radii[-1] * 0.6
            top = self.point(end, tones[-1] if tones else 1.0)
            last = rings[-1]
            pairs = zip(last, last[1:] + last[:1]) if part is None else zip(last, last[1:])
            for a, b in pairs:
                self.face((top, a, b), slot(0) if callable(slot) else slot)
        return rings

    def add(self, other, matrix=None):
        """Puts another shape into this one."""
        matrix, first, group = matrix or Matrix(), len(self.points), self.group + 1
        turn = matrix.to_3x3()
        flip = turn.determinant() < 0
        self.points += [matrix @ p for p in other.points]
        self.tone += other.tone
        self.lit += other.lit
        self.faces += [(tuple(first + i for i in (reversed(c) if flip else c)), slot, group + g)
                       for c, slot, g in other.faces]
        size = abs(turn.determinant()) ** (1 / 3)
        self.lamps += [(matrix @ Vector(p), power, reach * size) for p, power, reach in other.lamps]
        self.fixed.update({first + i: (turn @ n).normalized() for i, n in other.fixed.items()})
        self.group = group + other.group

    def lamp(self, place, strength, reach):
        """Light from a glowing thing, for baking. At `reach` metres it has a quarter left."""
        self.lamps.append((Vector(place), strength, reach))

    # --- The finished model ---
    def finish(self, reach=1.5, strength=1.2, step=0.45, floor=0.0, repeat=None, soft=0.35):
        """Works out normals, shadow and received light.

        reach: how far a thing gives shadow. step: the most that shadow and light change inside a
        triangle. floor: the least shadow value. repeat: the height after which the model comes
        again, so that its ends get the same shade. soft: how far light wraps around a corner."""
        points = [Vector([round(v, PLACES) + 0.0 for v in p]) for p in self.points]
        kept = [(t, slot, group) for t, slot, group in self.faces
                if (points[t[1]] - points[t[0]]).cross(points[t[2]] - points[t[0]]).length > 1e-7]
        triangles, slots = [f[0] for f in kept], [f[1] for f in kept]

        sums = {}
        for t, _, group in kept:
            a, b, c = (points[i] for i in t)
            normal = (b - a).cross(c - a)
            for i, p, q, r in ((t[0], a, b, c), (t[1], b, c, a), (t[2], c, a, b)):
                angle = (q - p).angle(r - p, 0.0)
                key = (group, tuple(p))
                sums[key] = sums.get(key, Vector()) + normal.normalized() * angle
        normals = []
        for t, _, group in kept:
            a, b, c = (points[i] for i in t)
            flat = (b - a).cross(c - a).normalized()
            for i in t:
                normal = self.fixed.get(i) or sums[group, tuple(points[i])]
                normal = normal.normalized() if normal.length > 1e-6 else flat
                # A normal may not look away from its own face.
                if normal.dot(flat) < 0.05:
                    normal = (normal + flat * (0.1 - normal.dot(flat))).normalized()
                normals.append(tuple(round(v, 4) for v in normal))

        plain = [tuple(p) for p in points]
        around = [([(x, y, z + up) for x, y, z in plain], triangles)
                  for up in ((-repeat, repeat) if repeat else ())]
        opened = shadow.bake(plain, triangles, normals, around, strength, reach)
        corners = [i for t in triangles for i in t]
        opened = [max(floor, shade * self.tone[i]) for i, shade in zip(corners, opened)]
        opened = shadow.soften(triangles, opened, step)
        light = self._received(plain, triangles, normals, around, corners, repeat, soft)
        light = shadow.soften(triangles, light, step)
        for n, slot in enumerate(slots):
            if slot == GLOW:
                opened[3 * n:3 * n + 3], light[3 * n:3 * n + 3] = [1.0] * 3, [0.0] * 3
        if repeat:
            self._match_ends(plain, corners, normals, repeat, opened, light)
        used = sorted(set(corners))
        index = {old: new for new, old in enumerate(used)}
        return Model([plain[i] for i in used], [tuple(index[i] for i in t) for t in triangles],
                     slots, normals, [round(v, 2) for v in opened], [round(v, 2) for v in light])

    @staticmethod
    def _match_ends(points, corners, normals, repeat, *shares):
        """Gives both ends of a piece that joins itself the same shadow and light."""
        ends = {}
        for corner, i in enumerate(corners):
            x, y, z = points[i]
            if z in (0, repeat):
                ends.setdefault((x, y, normals[corner]), []).append(corner)
        for same in ends.values():
            for share in shares:
                mean = sum(share[c] for c in same) / len(same)
                for c in same:
                    share[c] = mean

    def _received(self, points, triangles, normals, around, corners, repeat, soft):
        all_points, all_triangles = list(points), list(triangles)
        for more, same in around:
            first = len(all_points)
            all_points += more
            all_triangles += [tuple(first + i for i in t) for t in same]
        tree = BVHTree.FromPolygons(all_points, all_triangles, all_triangles=True)
        lamps = [(place + Vector((0, 0, up)), strength, reach)
                 for place, strength, reach in self.lamps
                 for up in ((-repeat, 0, repeat) if repeat else (0,))]
        known, result = {}, []
        for corner, i in enumerate(corners):
            key = (i, normals[corner])
            if key not in known:
                normal, total = Vector(key[1]), 0.0
                start = Vector(points[i]) + normal * 0.02
                for place, strength, reach in lamps:
                    to_lamp = place - start
                    away = to_lamp.length
                    if away > 4 * reach or away < 1e-6:
                        continue
                    facing = (normal.dot(to_lamp / away) + soft) / (1 + soft)
                    if facing <= 0:
                        continue
                    if tree.ray_cast(start, to_lamp / away, max(away - 0.05, 0.001))[3] is not None:
                        facing *= 0.15  # A soft rest, as light comes from more than one point.
                    total += strength * facing / (1 + 3 * (away / reach) ** 2)
                known[key] = total
            result.append(min(MOST_LIGHT, max(self.lit[i], known[key])))
        return result


# --- Curves and small helpers -----------------------------------------------------------

def curve(points, steps):
    """A smooth line through points (Catmull-Rom), with `steps` pieces between two of them."""
    points = [Vector(p) for p in points]
    ends = [2 * points[0] - points[1], *points, 2 * points[-1] - points[-2]]
    result = []
    for a, b, c, d in zip(ends, ends[1:], ends[2:], ends[3:]):
        for k in range(steps):
            t = k / steps
            result.append(0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t
                                 + (3 * b - a - 3 * c + d) * t ** 3))
    return [*result, points[-1]]


def mix(a, b, share):
    return a + (b - a) * share


def place(position, towards=(0, 0, 1), turn=0.0, size=1.0):
    """A matrix that moves a shape made at the origin, with its z axis along `towards`."""
    return (Matrix.Translation(position) @ Vector(towards).to_track_quat("Z", "Y").to_matrix()
            .to_4x4() @ Matrix.Rotation(turn, 4, "Z") @ Matrix.Scale(size, 4))


def leaning(position, degrees, direction=0.0, turn=0.0, size=1.0):
    """The same, leaning by some degrees from upright towards an angle in the plan."""
    tilt = math.radians(degrees)
    return place(position, (math.sin(tilt) * math.cos(direction),
                            math.sin(tilt) * math.sin(direction), math.cos(tilt)), turn, size)


def seen_from_above(model):
    """The model without the faces that look so far down that the camera in the well never sees
    them. The picture of Home needs them, so take them away last."""
    keep = []
    for n, (a, b, c) in enumerate(model.triangles):
        a, b, c = (Vector(model.points[i]) for i in (a, b, c))
        if (b - a).cross(c - a).normalized().z >= kit_rules.UNSEEN_UP + 0.005:
            keep.append(n)

    def corners(values):
        return [values[3 * n + k] for n in keep for k in range(3)]
    used = sorted({i for n in keep for i in model.triangles[n]})
    index = {old: new for new, old in enumerate(used)}
    return Model([model.points[i] for i in used],
                 [tuple(index[i] for i in model.triangles[n]) for n in keep],
                 [model.slots[n] for n in keep], corners(model.normals), corners(model.open),
                 corners(model.light))


def problems(model):
    """Faults of a surface that may be open: no edge twice in one direction or on 3 faces."""
    edges = {}
    points, triangles = geometry.weld(model.points, model.triangles)
    for a, b, c in triangles:
        for edge in ((a, b), (b, c), (c, a)):
            edges[edge] = edges.get(edge, 0) + 1
    twice = sum(count > 1 for count in edges.values())
    return [f"{twice} edges are used twice in the same direction"] if twice else []
