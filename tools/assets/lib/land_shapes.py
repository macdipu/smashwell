"""Shapes for the lands of the turned world, in the coordinates of the game: metres, +y up, -z ahead.

    land = Land(rng)
    land.box((-1, 0, -1), (1, 2, 1), WOOD, (0.6, 1))
    land.cone((0, 2, 0), 1.6, 1.2, 7, SNOW)
    obj = land.build(name)              # a Blender object, ready for export

Every face has a slot, one of the four colours that the list of facts gives its model. The first
three take the light of the place, the last one is shown as it is. Every corner has a shade, 1 for
open to 0 for dark, and a sway, 1 where the wind may move it one day and 0 where it stands still.
`build` multiplies the shade by the shadow that the model throws on itself and writes slot, shade
and sway to COLOR_0: see "Land of the turned world" in docs/assets.md.

Faces are flat unless they get normals. The camera is always on the +z side and above, so the
builders leave out what it never sees.
"""

import math

from kit_shapes import add, cross, dot, scale, unit

SLOTS = 4
DIGITS = 4  # Of a metre. A last-digit difference in a sine then changes nothing.


def tuple_of(value, count):
    return tuple(value) if isinstance(value, (tuple, list)) else (value,) * count


class Land:
    def __init__(self, rng):
        self.random = rng
        self.faces = []  # (3 points, slot, 3 shades, 3 sways, 3 normals or None)

    def triangles(self):
        return len(self.faces)

    def vary(self, value, share):
        return value * self.random.uniform(1 - share, 1 + share)

    # --- Faces ---------------------------------------------------------------------------

    def poly(self, points, slot, shade=1.0, out=None, away=None, sway=0.0, normals=None):
        """A flat face with 3 or more corners, turned towards the direction `out` or away from the
        point `away`. Without either, its corners go anticlockwise as seen from outside."""
        points = [tuple(map(float, p)) for p in points]
        shades, sways = tuple_of(shade, len(points)), tuple_of(sway, len(points))
        for n in range(1, len(points) - 1):
            pick = (0, n, n + 1)
            a, b, c = (points[i] for i in pick)
            face = cross(add(b, a, -1), add(c, a, -1))
            towards = out if away is None else add(scale(add(add(a, b), c), 1 / 3), away, -1)
            if towards is not None and dot(face, towards) < 0:
                pick = (0, n + 1, n)
            self.faces.append((tuple(points[i] for i in pick), slot, tuple(shades[i] for i in pick),
                               tuple(sways[i] for i in pick),
                               normals and tuple(normals[i] for i in pick)))

    def join(self, other, at=(0, 0, 0), turn=0.0, size=1.0):
        """Adds another shape, turned around +y as the game turns things."""
        c, s = math.cos(turn), math.sin(turn)

        def turned(p):
            return (c * p[0] + s * p[2], p[1], -s * p[0] + c * p[2])
        for points, slot, shades, sways, normals in other.faces:
            self.faces.append((tuple(add(scale(turned(p), size), at) for p in points), slot, shades,
                               sways, normals and tuple(turned(n) for n in normals)))

    # --- Solids --------------------------------------------------------------------------

    def box(self, low, high, slot, shade=1.0, sides="flrt", taper=0.0, top=None):
        """`sides`: front (+z), back, left (-x), right and top. `shade` is one value or that of the
        lower and the upper corners. `top` may be a slot of its own. `taper` pulls the top in."""
        (a, b, c), (d, e, f) = low, high
        t, (dark, light) = taper, tuple_of(shade, 2)
        p = [(a, b, c), (d, b, c), (d, b, f), (a, b, f),
             (a + t, e, c + t), (d - t, e, c + t), (d - t, e, f - t), (a + t, e, f - t)]
        for side, corners, out in (("f", (3, 2, 6, 7), (0, 0, 1)), ("b", (1, 0, 4, 5), (0, 0, -1)),
                                   ("l", (0, 3, 7, 4), (-1, 0, 0)), ("r", (2, 1, 5, 6), (1, 0, 0))):
            if side in sides:
                self.poly([p[i] for i in corners], slot, (dark, dark, light, light), out=out)
        if "t" in sides:
            self.poly([p[i] for i in (7, 6, 5, 4)], slot if top is None else top, light, out=(0, 1, 0))

    def ring(self, middle, radius, sides, turn=0.0, rough=0.0, wave=0.0, star=0.0):
        """Points around `middle`, from +x towards +z. Every second one is `wave` higher and by the
        share `star` nearer, like the tips of branches and what is between them."""
        points = []
        for k in range(sides):
            r, angle = self.vary(radius, rough) if rough else radius, turn + math.tau * k / sides
            r *= 1 - star if k % 2 else 1
            points.append((middle[0] + r * math.cos(angle), middle[1] + (wave if k % 2 else 0),
                           middle[2] + r * math.sin(angle)))
        return points

    def cone(self, foot, radius, high, sides, slot, shade=(0.7, 1.0), turn=0.0, rough=0.0, wave=0.0,
             star=0.0):
        ring = self.ring(foot, radius, sides, turn, rough, wave, star)
        self.fan((foot[0], foot[1] + high, foot[2]), ring, slot, shade)

    def fan(self, tip, ring, slot, shade=(1.0, 1.0)):
        inside = (tip[0], min(p[1] for p in ring) - 1.0, tip[2])
        for n in range(len(ring)):
            self.poly([ring[n], ring[(n + 1) % len(ring)], tip], slot, (shade[0], shade[0], shade[1]),
                      away=inside)

    def lathe(self, at, outline, sides, slots, turn=0.0, shades=None, sway=0.0, tip=True):
        """A round thing from (radius, height, shade) points, bottom to top. `slots` is one slot or
        one for each band. A last radius of 0 makes a point."""
        rings = [self.ring((at[0], at[1] + y, at[2]), r, sides, turn) if r else None
                 for r, y, *_ in outline]
        for n in range(len(outline) - 1):
            slot = slots[n] if isinstance(slots, (tuple, list)) else slots
            low, high = outline[n], outline[n + 1]
            dark, light = low[2] if len(low) > 2 else 1.0, high[2] if len(high) > 2 else 1.0
            inside = (at[0], at[1] + (low[1] + high[1]) / 2, at[2])
            for k in range(sides):
                m = (k + 1) % sides
                if rings[n + 1] is None:
                    tip = (at[0], at[1] + high[1], at[2])
                    self.poly([rings[n][k], rings[n][m], tip], slot, (dark, dark, light), away=inside,
                              sway=sway)
                elif rings[n] is None:
                    continue
                else:
                    self.poly([rings[n][k], rings[n][m], rings[n + 1][m], rings[n + 1][k]], slot,
                              (dark, dark, light, light), away=inside, sway=sway)

    def bar(self, start, end, radius, slot, sides=4, thin=None, shade=1.0, turn=0.0, end_face=False):
        """A straight rod with `sides` faces, `thin` at its end."""
        dark, light = tuple_of(shade, 2)
        axis = unit(add(end, start, -1))
        first = (0.0, 0.0, 1.0) if abs(axis[2]) < 0.9 else (1.0, 0.0, 0.0)
        first = unit(add(first, axis, -dot(first, axis)))
        second = cross(axis, first)
        rings = []
        for middle, r in ((start, radius), (end, radius if thin is None else thin)):
            rings.append([add(add(middle, first, r * math.cos(turn + math.tau * k / sides)), second,
                              r * math.sin(turn + math.tau * k / sides)) for k in range(sides)])
        half = scale(add(start, end), 0.5)
        for k in range(sides):
            m = (k + 1) % sides
            self.poly([rings[0][k], rings[0][m], rings[1][m], rings[1][k]], slot,
                      (dark, dark, light, light), away=half)
        if end_face:
            self.poly(rings[1], slot, light, out=axis)

    # --- Finishing -------------------------------------------------------------------------

    def build(self, name, reach=1.2, strength=0.9, most=0.4, floor=None, shadow_on=True):
        """The Blender object, with normals and COLOR_0. `reach`: how far its parts throw shadow on
        each other, in metres. `floor`: the height of the ground, which throws shadow too. `most`:
        how much the shadow may change within a face, so that it never shows as ragged teeth."""
        import blender_tools as tools
        import shadow

        def turned(p):  # Blender's z is up.
            return (p[0], -p[2], p[1])
        index, triangles, normals, colours = {}, [], [], []
        for points, slot, shades, sways, own in self.faces:
            points = [tuple(round(v, DIGITS) + 0.0 for v in p) for p in points]
            flat = unit(cross(add(points[1], points[0], -1), add(points[2], points[0], -1)))
            triangles.append(tuple(index.setdefault(turned(p), len(index)) for p in points))
            for k in range(3):
                normals.append(turned(own[k] if own else flat))
                colours.append((shades[k], sways[k], slot / (SLOTS - 1), 1.0))
        points = list(index)
        dark = [1.0] * len(normals)
        if shadow_on:
            around = [] if floor is None else [(
                [turned((x, floor, z)) for x, z in ((-60, -60), (60, -60), (60, 60), (-60, 60))],
                [(0, 1, 2), (0, 2, 3)])]
            dark = shadow.bake(points, triangles, normals, around, strength, reach)
            dark = shadow.soften(triangles, dark, most)
        obj = tools.mesh_object(name, points, triangles)
        tools.finish(obj, centre=(0, 0, 0), is_open=True)
        tools.set_colours(obj, [(round(max(0.2, c[0] * d), 2), round(c[1], 2), *c[2:])
                                for c, d in zip(colours, dark, strict=True)])
        # Kept as they are. `normals_split_custom_set` rounds them differently in each face, so that
        # grounds would not join and no corner could be shared in the file.
        layer = obj.data.attributes.new("custom_normal", "FLOAT_VECTOR", "CORNER")
        layer.data.foreach_set("vector", [v for normal in normals for v in normal])
        obj.data.update()
        return obj
