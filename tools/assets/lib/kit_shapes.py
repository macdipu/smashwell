"""Shapes for the kits of open worlds, in the coordinates of the game: metres, +y up.

    shape = Shape(rng)
    shape.tube(path, radii, 8, BARK)
    shape.cap((0, 18, 3), 3.4, (0.1, 1, 0.2), 20, CAP)
    obj = shape.build(name)              # a Blender object, ready for export

Every face has a slot: one of the three own colours of the kit, 0 to 2, or GLOW. Every point has a
shade, from 1 for open to 0 for dark, and a light, the share it gets from things that glow.
`build` multiplies the shade by the shadow of the model on itself, adds the light of `glow` and
writes all of it to COLOR_0, as docs/assets.md describes under "Kit of an open world".

The numbers only depend on the arguments and the seed, so the same script gives the same file.
"""

import math

GLOW = 3
SLOTS = 4
DIGITS = 5  # Of a metre. A last-digit difference in a sine then changes nothing.
# The height of the normal of a face that the camera cannot see. It looks straight down, and the
# corners of the screen are 46 degrees from there: tan 37.5 of half the height, and the width.
UNSEEN = -0.75


def add(a, b, times=1.0):
    return tuple(p + q * times for p, q in zip(a, b))


def scale(a, times):
    return tuple(v * times for v in a)


def dot(a, b):
    return sum(p * q for p, q in zip(a, b))


def cross(a, b):
    return (a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0])


def unit(a):
    length = math.hypot(*a)
    return scale(a, 1 / length)


def between(a, b, share):
    return tuple(p + (q - p) * share for p, q in zip(a, b))


def across(axis):
    """Two directions at right angles to the axis and to each other. For an axis that points up
    they are +x and +z, so that angles go from +x towards +z, as in the rest of the project."""
    axis = unit(axis)
    first = (1.0, 0.0, 0.0) if abs(axis[0]) < 0.9 else (0.0, 0.0, 1.0)
    first = unit(add(first, axis, -dot(first, axis)))
    return first, cross(first, axis)


def along(path, share):
    """The point at this share of a list of points, on a smooth curve through all of them."""
    at = min(max(share, 0.0), 1.0) * (len(path) - 1)
    n = min(int(at), len(path) - 2)
    t = at - n
    p1, p2 = path[n], path[n + 1]
    p0 = path[n - 1] if n else add(p1, add(p1, p2, -1))
    p3 = path[n + 2] if n + 2 < len(path) else add(p2, add(p2, p1, -1))
    return tuple(0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t
                        + (3 * b - a - 3 * c + d) * t ** 3) for a, b, c, d in zip(p0, p1, p2, p3))


def curve(path, count):
    return [along(path, n / (count - 1)) for n in range(count)]


class Shape:
    def __init__(self, rng):
        self.random = rng
        self.points, self.shades, self.lights = [], [], []
        self.faces, self.slots = [], []
        self.flat = set()  # Numbers of the faces of `disc`.
        self.lamps = []  # (place, reach, strength)
        self.same = {}  # Points that count as one for the normals, where a piece joins itself.

    # --- Building blocks ---------------------------------------------------------------

    def vary(self, value, share):
        return value * self.random.uniform(1 - share, 1 + share)

    def add(self, points, shade=1.0, light=0.0):
        """Adds points and returns their numbers. shade and light are one value or a list."""
        first = len(self.points)
        self.points += [tuple(p) for p in points]
        for values, given in ((self.shades, shade), (self.lights, light)):
            values += list(given) if isinstance(given, (list, tuple)) else [given] * len(points)
        return list(range(first, len(self.points)))

    def face(self, corners, slot, towards=None, away_from=None):
        """One triangle, turned so that it faces `towards` a direction or `away_from` a point.
        Without either, the corners must go anticlockwise as seen from outside."""
        a, b, c = (self.points[i] for i in corners)
        normal = cross(add(b, a, -1), add(c, a, -1))
        if away_from is not None:
            towards = add(scale(add(add(a, b), c), 1 / 3), away_from, -1)
        if towards is not None and dot(normal, towards) < 0:
            corners = (corners[0], corners[2], corners[1])
        self.faces.append(tuple(corners))
        self.slots.append(slot)

    def fan(self, middle, ring, slot, closed=True, **turned):
        for n in range(len(ring) if closed else len(ring) - 1):
            self.face((middle, ring[n], ring[(n + 1) % len(ring)]), slot, **turned)

    def band(self, inner, outer, slot, closed=True, **turned):
        """The strip between two rings of the same length, or where the outer one has twice as
        many points. `slot` may be a function of the number of the side."""
        double = len(outer) == 2 * len(inner) - (not closed)
        count = len(inner) if closed else len(inner) - 1
        for n in range(count):
            own = slot(n) if callable(slot) else slot
            a, b = inner[n], inner[(n + 1) % len(inner)]
            if double:
                c, d, e = (outer[(2 * n + k) % len(outer)] for k in range(3))
                self.face((a, c, d), own, **turned)
                self.face((a, d, b), own, **turned)
                self.face((b, d, e), own, **turned)
            else:
                c, d = outer[n], outer[(n + 1) % len(outer)]
                self.face((a, c, d), own, **turned)
                self.face((a, d, b), own, **turned)

    # --- Things ------------------------------------------------------------------------

    def tube(self, path, radii, sides, slot, shade=1.0, light=0.0, bumps=0.0, tip=False,
             flat_ends=False, turn=0.0):
        """A round tube along the points of `path`. Returns its rings. `bumps` is how much each
        corner may differ from the round. With tip=True it ends in a point. flat_ends keeps the
        first and last ring level and round, for a stem that joins itself."""
        rings, side = [], None
        for n, place in enumerate(path):
            before, after = path[max(n - 1, 0)], path[min(n + 1, len(path) - 1)]
            level = flat_ends and n in (0, len(path) - 1)
            axis = (0.0, 1.0, 0.0) if flat_ends else unit(add(after, before, -1))
            if side is None:
                side = across(axis)[0]
            side = unit(add(side, axis, -dot(side, axis)))  # So that the tube does not twist.
            other = cross(side, axis)
            points = []
            for k in range(sides):
                angle = turn + math.tau * k / sides
                reach = radii[n] * (1 if level or not bumps else
                                    self.random.uniform(1 - bumps, 1 + bumps))
                points.append(add(add(place, side, reach * math.cos(angle)), other,
                                  reach * math.sin(angle)))
            own = (values[n] if isinstance(values, (list, tuple)) else values
                   for values in (shade, light))
            rings.append(self.add(points, *own))
        for one, other in zip(rings, rings[1:]):  # Their corners already go the right way around.
            self.band(one, other, slot)
        if tip:
            end = self.add([add(path[-1], unit(add(path[-1], path[-2], -1)), radii[-1])],
                           self.shades[rings[-1][0]], self.lights[rings[-1][0]])[0]
            self.fan(end, rings[-1][::-1], slot)
        return rings

    def cap(self, top, radius, up, sectors, slot, streaks=3, flute=0.2, bumps=0.02, high=0.52):
        """The cap of a large mushroom, only its upper side. `top` is its highest point and `up`
        where that points. A glowing streak in each sector runs from the rim towards the top, over
        `streaks` bands, 2 or 3. With 3 every second streak is one band shorter. Returns a function
        that gives the place on the cap for an angle and a share of the radius."""
        up = unit(up)
        first, second = across(up)
        # Share of the radius, how far below the top as a share of the height, light, and half the
        # width of the streak as a share of the sector.
        rings = [(0.17, 0.05, 0.02, None), (0.42, 0.18, 0.1, None), (0.6, 0.36, 0.12, 0.03),
                 (0.78, 0.6, 0.22, 0.12), (0.965, 0.87, 0.42, 0.2), (1.0, 1.0, 0.5, 0.23)]
        if streaks == 2:
            rings = [(0.32, 0.12, 0.03, None), (0.62, 0.36, 0.1, None), (0.78, 0.6, 0.2, 0.06),
                     (0.965, 0.87, 0.42, 0.2), (1.0, 1.0, 0.5, 0.23)]
        rough = [1 + self.random.uniform(-bumps, bumps) for _ in range(sectors)]

        def place(angle, share, lift=0.0):
            steps = [(0.0, 0.0), *((r, d) for r, d, _, _ in rings)]
            n = max(k for k in range(len(rings)) if steps[k][0] <= share)
            (a, da), (b, db) = steps[n], steps[n + 1]
            drop = da + (db - da) * (share - a) / (b - a)
            at = (angle / math.tau * sectors) % sectors
            k = int(at)
            far = radius * share * (rough[k] + (rough[(k + 1) % sectors] - rough[k]) * (at - k))
            return add(add(add(top, up, lift - drop * high * radius), first, far * math.cos(angle)),
                       second, far * math.sin(angle))
        inside = add(top, up, -radius)
        crown = self.add([top], 0.45, 0.02)[0]
        before = None
        for step, (share, _, light, half) in enumerate(rings):
            if half is None:  # One point for each sector. Every second one is dark: a furrow.
                ring = self.add([place(math.tau * k / sectors, share) for k in range(sectors)],
                                [0.55 + 0.17 * step + flute * (k % 2 - 0.5)
                                 for k in range(sectors)], light)
                if step == 0:
                    self.fan(crown, ring, slot, away_from=inside)
                else:
                    self.band(before, ring, slot, away_from=inside)
            else:  # Two points for each sector, the sides of its streak.
                ring = self.add([place(math.tau * (k + side * half) / sectors, share)
                                 for k in range(sectors) for side in (-1, 1)], 1.0, light)
                if step == 2:
                    for k in range(sectors):
                        a, b = before[k], before[(k + 1) % sectors]
                        c, d, e = ring[2 * k], ring[2 * k + 1], ring[(2 * k + 2) % len(ring)]
                        for corners in ((a, c, d), (a, d, e), (a, e, b)):
                            self.face(corners, slot, away_from=inside)
                else:
                    short = streaks == 3 and step == 3
                    self.band(before, ring, lambda side, short=short: GLOW if side % 2 == 0
                              and not (short and side % 4) else slot, away_from=inside)
            before = ring
        place.up, place.radius, place.top, place.sectors = up, radius, top, sectors
        return place

    def small_cap(self, top, radius, up, sides, slot, high=0.62, bumps=0.03, crown=True):
        """A small cap with a round rim: half as many points around its middle as at the rim, so
        that the triangles go where the outline is. `crown` is its highest point. Without it the
        middle is flat. Returns the same function as `cap`."""
        up = unit(up)
        first, second = across(up)
        rings = ((0.5, 0.2, 0.6, 0.06), (0.93, 0.74, 1.0, 0.3), (1.0, 1.0, 1.0, 0.5))
        rough = [1 + self.random.uniform(-bumps, bumps) for _ in range(sides)]
        inside = add(top, up, -radius)

        def place(angle, share, lift=0.0):
            steps = [(0, 0), *((r, d) for r, d, _, _ in rings)]
            n = max(k for k in range(3) if steps[k][0] <= share)
            (a, da), (b, db) = steps[n], steps[n + 1]
            drop = da + (db - da) * (share - a) / (b - a)
            at = (angle / math.tau * sides) % sides
            k = int(at)
            far = radius * share * (rough[k] + (rough[(k + 1) % sides] - rough[k]) * (at - k))
            return add(add(add(top, up, lift - drop * high * radius), first, far * math.cos(angle)),
                       second, far * math.sin(angle))
        before = None
        for share, _, shade, light in rings:
            count = sides // 2 if before is None else sides
            ring = self.add([place(math.tau * k / count, share) for k in range(count)],
                            shade, light)
            if before is not None:
                self.band(before, ring, slot, away_from=inside)
            elif crown:
                self.fan(self.add([top], 0.45, 0.03)[0], ring, slot, away_from=inside)
            else:
                self.fan(ring[0], ring[1:], slot, closed=False, away_from=inside)
            before = ring
        place.up, place.radius, place.top = up, radius, top
        return place

    def shelf(self, top, radius, facing, spread, sides, slot, high=0.4, tilt=0.12):
        """A half cap that grows out of a trunk, open at the back. `facing` is the angle that it
        points to and `spread` how far it goes around, both in radians."""
        up = unit((tilt * math.cos(facing), 1.0, tilt * math.sin(facing)))
        first, second = across(up)
        inside = add(top, up, -radius)
        rings = []
        for share, drop, shade, light in ((0.52, 0.18, 0.8, 0.12), (0.84, 0.55, 1.0, 0.25),
                                          (1.0, 1.0, 1.0, 0.5)):
            count = sides // 2 + 1 if not rings else sides + 1
            points = []
            for k in range(count):
                angle = facing + spread * (k / (count - 1) - 0.5)
                far = radius * share * (1 + 0.04 * math.sin(5 * angle + radius * 40))
                points.append(add(add(add(top, up, -drop * high * radius), first,
                                      far * math.cos(angle)), second, far * math.sin(angle)))
            rings.append(self.add(points, shade, light))
        self.fan(self.add([top], 0.45, 0.03)[0], rings[0], slot, closed=False, away_from=inside)
        self.band(rings[0], rings[1], slot, closed=False, away_from=inside)
        middle = sides // 2
        self.band(rings[1], rings[2], lambda side: GLOW if side % 2 and abs(side - middle) < middle
                  - 1 else slot, closed=False, away_from=inside)

    def spot(self, place, angle, share, size, slot=GLOW, sides=6, light=0.0, lift=0.02, turn=0.0):
        """A flat round spot of `size` metres across that lies on a cap."""
        middle = place(angle, share)
        # The slope there, from three points of the cap.
        step = 0.04
        out = add(place(angle, min(share + step, 1)), place(angle, share - step), -1)
        around = add(place(angle + step, share), place(angle - step, share), -1)
        normal = unit(cross(out, around))
        if dot(normal, place.up) < 0:
            normal = scale(normal, -1)
        self.disc(add(middle, normal, lift), normal, size, slot, sides, light, turn)

    def disc(self, middle, normal, size, slot=GLOW, sides=6, light=0.0, turn=0.0, shade=1.0):
        first, second = across(normal)
        reach = [size / 2 * (1 if not turn else self.vary(1, 0.08)) for _ in range(sides)]
        ring = self.add([add(add(middle, first, r * math.cos(turn + math.tau * k / sides)), second,
                             r * math.sin(turn + math.tau * k / sides))
                         for k, r in enumerate(reach)], shade, light)
        first_face = len(self.faces)
        self.fan(ring[0], ring[1:], slot, closed=False, towards=normal)
        self.flat.update(range(first_face, len(self.faces)))

    def dome(self, middle, reach, high, sides, slot, shades=(1.0, 0.4), light=0.0, bumps=0.12,
             shoulder=(0.6, 0.8), foot=0.0):
        """A heap: a point on top, a ring at `shoulder` (shares of reach and height) and one at the
        ground, `foot` below the middle."""
        turn = self.random.uniform(0, math.tau)
        far = [self.vary(1, bumps) for _ in range(sides)]
        rings = []
        for share, up, shade in ((shoulder[0], shoulder[1] * high, shades[0]),
                                 (1.0, -foot, shades[1])):
            rings.append(self.add([(middle[0] + reach[0] * share * f * math.cos(turn + math.tau * k
                                                                                / sides),
                                    middle[1] + up,
                                    middle[2] + reach[1] * share * f * math.sin(turn + math.tau * k
                                                                                / sides))
                                   for k, f in enumerate(far)], shade, light))
        top = self.add([(middle[0], middle[1] + high, middle[2])], shades[0], light)[0]
        inside = (middle[0], middle[1] - high - foot, middle[2])
        self.fan(top, rings[0], slot, away_from=inside)
        self.band(rings[0], rings[1], slot, away_from=inside)

    def glow(self, place, reach, strength=1.0):
        """Something that glows at this place, and gives light to what is within reach."""
        self.lamps.append((place, reach, strength))

    # --- Finishing ---------------------------------------------------------------------

    def facing(self, face):
        a, b, c = (self.points[i] for i in face)
        return unit(cross(add(b, a, -1), add(c, a, -1)))

    def normals(self):
        """One normal for each point, the average of its faces by their angle at the point."""
        sums = [(0.0, 0.0, 0.0)] * len(self.points)
        for corners in self.faces:
            points = [self.points[i] for i in corners]
            normal = unit(cross(add(points[1], points[0], -1), add(points[2], points[0], -1)))
            for k, i in enumerate(corners):
                one, two = (unit(add(points[(k + n) % 3], points[k], -1)) for n in (1, 2))
                angle = math.acos(max(-1.0, min(1.0, dot(one, two))))
                i = self.same.get(i, i)
                sums[i] = add(sums[i], normal, angle)
        return [unit(sums[self.same.get(i, i)]) for i in range(len(self.points))]

    def light_at(self, number, normal):
        """The light of the point, or of the strongest lamp, by its distance and direction."""
        best = self.lights[number]
        for place, reach, strength in self.lamps:
            way = add(place, self.points[number], -1)
            away = math.hypot(*way)
            if 0 < away < reach:
                facing = 0.4 + 0.6 * max(0.0, dot(normal, way) / away)
                best = max(best, strength * (1 - away / reach) ** 1.5 * facing)
        return min(0.8, best)

    def build(self, name, reach=0.75, strength=1.2, whole=False):
        """The Blender object, with normals and COLOR_0. `reach` is how far its parts throw shadow
        on each other, in metres. Faces that point down are left out unless `whole`: the camera
        looks down on everything. Stops if the shape is broken."""
        import blender_tools as tools
        import shadow

        self.points = [tuple(round(v, DIGITS) + 0.0 for v in p) for p in self.points]
        if self.same:  # Points that count as one lie exactly above each other.
            for one, other in self.same.items():
                x, _, z = self.points[other]
                self.points[one] = (x, self.points[one][1], z)
        normals = self.normals()
        corners = [i for face in self.faces for i in face]

        def turned(p):  # Blender's z is up.
            return (p[0], -p[2], p[1])
        points = [turned(p) for p in self.points]
        each = []
        for face in self.faces:
            flat = self.facing(face)
            for i in face:  # At a sharp tip the average can point behind one of its faces.
                behind = min(0.0, dot(normals[i], flat) - 0.05)
                each.append(turned(unit(add(normals[i], flat, -behind))))
        # What glows and what lies flat on a cap throws no shadow, and is always open.
        casts = [n for n, slot in enumerate(self.slots) if slot != GLOW and n not in self.flat]
        baked = [1.0] * len(each)
        shades = shadow.bake(points, [self.faces[n] for n in casts],
                             [each[3 * n + k] for n in casts for k in range(3)],
                             strength=strength, reach=reach)
        for place, n in enumerate(casts):
            baked[3 * n:3 * n + 3] = shades[3 * place:3 * place + 3]
        dark = {}  # One shade for each point, so that a face never ends in a hard step.
        for i, shade in zip(corners, baked, strict=True):
            i = self.same.get(i, i)
            dark[i] = min(shade, dark.get(i, 1.0))
        colours = []
        for face, slot in zip(self.faces, self.slots, strict=True):
            for i in face:
                shade = max(0.1, self.shades[i] * dark[self.same.get(i, i)])
                light = self.light_at(self.same.get(i, i), normals[i])
                colours.append((1.0, 0.0, 1.0, 1.0) if slot == GLOW else
                               (round(shade, 2), round(light, 2), slot / (SLOTS - 1), 1.0))
        kept = [n for n, face in enumerate(self.faces) if whole or self.facing(face)[1] > UNSEEN]
        faces = [self.faces[n] for n in kept]
        each = [each[3 * n + k] for n in kept for k in range(3)]
        colours = [colours[3 * n + k] for n in kept for k in range(3)]
        used = {i: n for n, i in enumerate(sorted({i for face in faces for i in face}))}
        obj = tools.mesh_object(name, [points[i] for i in used],
                                [tuple(used[i] for i in face) for face in faces], smooth=True)
        tools.finish(obj, centre=(0, 0, 0), is_open=True)
        tools.set_colours(obj, colours)
        obj.data.normals_split_custom_set(each)
        obj.data.update()
        return obj
