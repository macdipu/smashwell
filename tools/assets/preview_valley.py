"""Draws the concept picture of w01, the snow village, as the player will see it.

    blender --background --factory-startup --python-exit-code 1 \
        --python tools/assets/preview_valley.py -- --out build/previews --look plain --moment 1

--look plain     what the engine can show after T063: plain sky and haze, light by the formula of the
                 game, and only the shade that is baked into the vertex colours.
--look effects   with the effects T070 to T081 that suit this place.
--moment 1 or 2  two moments, 3.5 s apart at the speed of world 1.
--measure        also measures glass, gems, balls and power-ups, and stops with an error if one breaks a
                 limit of `daylight` in style.json.

The shapes come from lib/valley.py and are only stand-ins. The pane, gems and balls are the real
models. All colours are display colours and are blended as on the phone, so the numbers count for
the game too, if it uses the same values.
"""

import argparse
import json
import math
import random
import sys
from pathlib import Path

import bpy
import numpy as np
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

sys.path.insert(0, str(Path(__file__).resolve().parent / "lib"))
import asset_config  # noqa: E402
import blender_tools as tools  # noqa: E402
import colours  # noqa: E402
import daylight  # noqa: E402
import kit_rules  # noqa: E402
import valley  # noqa: E402
from nodes import Shader  # noqa: E402

SIZE = (1080, 2340)
MODELS = asset_config.REPO / "assets" / "models"
STEP_M = 14.0  # Between the two moments.
PANES = (12.5, 27.5, 42.5, 57.5, 72.5)  # Metres along the way.
GEMS = {1: ((17.5, -0.95, 1.15, "amber"), (33.0, 1.25, 0.75, "amber"), (47.0, -1.0, -0.6, "amber")),
        2: ((22.0, 1.15, 0.80, "amber"), (47.0, -1.0, -0.6, "amber"), (61.0, 0.9, 1.0, "amber"))}
BALLS = {1: (6.4, 0.62, -0.78), 2: (20.4, 0.55, 0.05)}  # Along the way, right, up.
RINGS = 720
BALL_KINDS = ("ball", "freeBall")
CLEAR_M = 34.0  # levels.clearView in balance.json: from here on a pane has to be clear.


def display(colour):
    return tuple(colours.rgb(colour)) if isinstance(colour, str) else tuple(colour)


class Way:
    """The way of the player: s metres along it, x to the right of it, u above it."""

    def __init__(self, slope):
        self.ahead = Vector((0, math.cos(slope), -math.sin(slope)))
        self.up = Vector((0, math.sin(slope), math.cos(slope)))

    def __call__(self, s, x=0.0, u=0.0):
        return self.ahead * s + Vector((x, 0, 0)) + self.up * u

    def turn(self):
        """For models of the game: their +y looks at the player and -z is up in the picture."""
        return Matrix((Vector((1, 0, 0)), self.up, -self.ahead)).transposed().to_4x4()


# --- Scene -------------------------------------------------------------------------

def scenery(style, world, way):
    """[(name, Shape)] and the tops of chimneys."""
    land = {one["what"]: display(one["colour"]) for one in world["land"]}
    paint = {"snow": land["Snow"], "firs": land["Firs"], "rock": land["Rock"], "wood": land["Wood"],
             "cream": (0.90, 0.86, 0.79)}
    rng, made, smoke = random.Random(60101), [], []
    made.append(("ground", valley.ground(paint)))
    made.append(("peaks", valley.peaks(paint)))

    houses = [(6.5, 22.5, -0.30, 1.0, "#3E6473", {}), (-7.6, 31, 0.34, 1.0, "#7C3440", {}),
              (9.6, 41, -0.42, 1.08, "#7C3440", {"width": 6.0, "depth": 7.0}),
              (-10.8, 50, 0.30, 1.0, "#3E6473", {}), (9.6, 61, -0.25, 1.0, "#3E6473", {}),
              (-15.5, 66, 0.5, 1.1, "#54607A", {"width": 6.2}), (17.5, 75, -0.5, 1.1, "#7C3440", {}),
              (-9.5, 86, 0.2, 1.0, "#7C3440", {}), (12.5, 95, -0.2, 1.1, "#54607A", {}),
              (-20, 104, 0.4, 1.2, "#3E6473", {}), (24, 116, -0.4, 1.2, "#3E6473", {}),
              (-4.4, 44.5, 0.12, 0.72, "#54607A", {"wall": 2.5}), (5.0, 79, -0.1, 0.72, "#7C3440", {}),
              (-13, 125, 0.1, 1.1, "#54607A", {})]
    built = valley.Shape()
    for x, y, turn, size, trim, more in houses:
        shape, top = valley.house(rng, paint, trim=trim, balcony=y < 60, **more)
        z = float(valley.floor(x, y)) - 0.25
        built.join(shape, turn, (x, y, z), size)
        c, s = math.cos(turn), math.sin(turn)
        smoke.append((x + size * (c * top[0] - s * top[1]), y + size * (s * top[0] + c * top[1]),
                      z + size * top[2]))
    x, y = 14.5, 84
    built.join(valley.tower(rng, paint), 0.35, (x, y, float(valley.floor(x, y)) + 0.6), 1.05)
    made.append(("houses", built))

    small = valley.Shape()
    for side, start, count in ((1, 9.0, 9), (1, 36.0, 8), (-1, 44.0, 7)):
        points = [(float(valley.lane(start + 2.1 * n)) + side * 2.15, start + 2.1 * n)
                  for n in range(count)]
        small.join(valley.fence(paint, points))
    for x, y, turn in ((-1.9, 12.7, 0.0), (3.9, 34, math.pi), (-3.4, 57, 0.0), (4.6, 72, math.pi)):
        small.join(valley.lamp(paint), turn, (x, y, float(valley.floor(x, y))))
    small.join(valley.snowman(paint), 0.2, (-3.4, 25.9, float(valley.floor(-3.4, 25.9)) - 0.08), 0.9)
    small.join(valley.woodpile(rng, paint), -0.3, (2.9, 17.6, float(valley.floor(2.9, 17.6)) - 0.05),
               0.72)
    for _ in range(26):  # Stones with a cap of snow.
        y = rng.uniform(9, 90)
        x = rng.choice((-1, 1)) * rng.uniform(3.2, 6 + 0.25 * y)
        r, z = rng.uniform(0.16, 0.42), float(valley.floor(x, y))
        if valley.on_pond(x, y, 1.3):
            continue
        small.lathe([(r, -0.2), (r * 1.05, 0.2 * r), (r * 0.7, 0.75 * r)],
                    valley.tone(paint["rock"], rng.uniform(-0.2, 0.05)), "rock", 6, (x, y, z), False)
        small.lathe([(r * 0.88, 0.60 * r), (r * 0.6, 1.0 * r), (0, 1.12 * r)], paint["snow"], "snow", 6,
                    (x, y, z))
    small.join(valley.pond())
    small.join(valley.sledge(paint), -0.5, (-0.35, 12.0, float(valley.floor(-0.35, 12.0)) + 0.02), 1.1)
    made.append(("small things", small))

    # Firs: a few near ones, groups behind the houses, and woods up the slopes.
    taken = [(h[0], h[1], 5.2) for h in houses] + [(14.5, 84, 4.0)]
    near, woods = valley.Shape(), valley.Shape()
    spots = [(-6.4, 14.2, 6.0), (-8.6, 20.5, 8.6), (9.7, 27.5, 9.6), (7.6, 31.0, 6.4),
             (-11.8, 39.5, 10.0), (-7.4, 41.0, 6.2), (6.6, 50.5, 6.6), (12.6, 50.0, 10.4),
             (-7.0, 58.5, 8.6), (-13.2, 58.0, 11.0), (7.4, 70.0, 9.0), (-8.2, 73.5, 9.6)]
    for x, y, high in spots:
        near.join(valley.fir(rng, paint, high, 5 if y < 45 else 4, 8), rng.uniform(0, 6),
                  (x, y, float(valley.floor(x, y))))
        taken.append((x, y, 1.6))
    count = 0
    while count < 330:
        y = 34 + 235 * rng.random() ** 0.8
        x = rng.choice((-1, 1)) * (rng.uniform(0.0, 1) ** 0.7 * (0.46 * y + 4) + 0.085 * y + 5.5)
        if any((x - a) ** 2 + (y - b) ** 2 < r * r for a, b, r in taken):
            continue
        if math.sin(x * 0.09 + 1.3) * math.cos(y * 0.05) + rng.uniform(-0.5, 0.5) < -0.35:
            continue  # Clearings.
        high = rng.uniform(6.0, 12.5) * (0.85 if y < 60 else 1.05)
        woods.join(valley.fir(rng, paint, high, 3, 6 if y < 110 else 5, 0.95), rng.uniform(0, 6),
                   (x, y, float(valley.floor(x, y)) - 0.2))
        taken.append((x, y, 1.9 if y < 90 else 1.4))
        count += 1
    made += [("firs", near), ("woods", woods)]

    holders = valley.Shape()
    for n, s in enumerate(PANES):
        holders.join(valley.hold(n % 3, paint, lambda d, x, u, s=s: way(s + d, x, u), rng,
                                 valley.floor))
    made.append(("holders", holders))
    return made, smoke


KINDS = ("snow", "wood", "rock", "leaves", "plain", "window", "ice", "rope", "far")


def build(name, shape, tree, materials):
    """The Blender object of a shape, with its colours and how open each corner is."""
    obj = tools.mesh_object(name, shape.points, shape.faces)
    mesh = obj.data
    for material in materials:
        mesh.materials.append(material)
    mesh.polygons.foreach_set("material_index", [KINDS.index(k) for k in shape.kinds])
    mesh.polygons.foreach_set("use_smooth", shape.smooth)
    mesh.update()
    rays = [Vector(v) for v in directions(28)]
    known, colour_of, open_of = {}, [], []
    far = name == "peaks"
    normals = [tuple(n.vector) for n in mesh.corner_normals]
    for polygon in mesh.polygons:
        colour = (*shape.colours[polygon.index], 1.0)
        for corner in polygon.loop_indices:
            colour_of += colour
            if far:
                open_of.append(1.0)
                continue
            at, normal = mesh.loops[corner].vertex_index, normals[corner]
            key = (at, tuple(round(v, 2) for v in normal))
            if key not in known:
                known[key] = openness(tree, mesh.vertices[at].co, Vector(normal), rays)
            open_of.append(known[key])
    # One after the other: a new attribute can move the ones before it.
    mesh.attributes.new("paint", "FLOAT_COLOR", "CORNER").data.foreach_set("color", colour_of)
    mesh.attributes.new("open", "FLOAT", "CORNER").data.foreach_set("value", open_of)
    return obj


def directions(count):
    golden, result = math.pi * (3 - math.sqrt(5)), []
    for n in range(count):
        out = math.sqrt((n + 0.5) / count)
        result.append((out * math.cos(n * golden), out * math.sin(n * golden), math.sqrt(1 - out * out)))
    return result


def openness(tree, point, normal, rays, reach=2.2):
    turn = normal.to_track_quat("Z", "Y").to_matrix()
    start, hidden = point + normal * 0.03, 0.0
    for ray in rays:
        away = tree.ray_cast(start, turn @ ray, reach)[3]
        if away is not None:
            hidden += 1 - away / reach
    return max(0.0, 1 - 1.35 * hidden / len(rays))


# --- Surfaces ----------------------------------------------------------------------

class Look:
    def __init__(self, style, world, way, effects):
        self.style, self.world, self.way, self.effects = style, world, way, effects
        side, up = (math.radians(world["sun"][k]) for k in ("azimuth", "elevation"))
        self.sun = Vector((math.sin(side) * math.cos(up), math.cos(side) * math.cos(up), math.sin(up)))
        self.play = style["daylight"]["play"]
        self.made = {}

    def haze(self, s, colour, least=0.0):
        """Haze by distance, thinner high up, so that valleys are soft and peaks are clear."""
        air = self.world["haze"]
        near = s.clamp((s.far - air["start"]) / float(air["end"] - air["start"]))
        thick = 1.0 - (1.0 - near) * (1.0 - near)
        up = -s.split(s.to_camera)[2]
        thick = thick * s.mix(s.step(0.0, 0.30, up), 0.96, 0.30)
        return s.mix(thick, colour, air["colour"]), thick

    def land(self, kind):
        s = Shader(kind)
        own, is_open = s.attribute("paint"), s.attribute("open", "Fac")
        sunlit, shadow = colours.between("#FFFFFF", self.world["sun"]["colour"], 0.26), self.world["shadow"]
        strength = self.world["sun"]["strength"]
        normal = s.normal
        if not self.effects:
            # The light of the game wraps around, and nothing throws a shadow.
            wrap = 0.5 + 0.5 * s.dot(normal, tuple(self.sun))
            lit = s.step(0.34, 0.80, wrap) * strength
            shown = own * s.mix(lit, shadow, sunlit) * (0.58 + 0.42 * is_open)
            if kind in ("window", "ice"):
                shown = shown + self.mirror(s, normal, 0.35 if kind == "window" else 0.10)
            return s.emit(self.haze(s, shown)[0])

        place = s.position
        near = 1.0 - s.step(14.0, 60.0, s.far)
        fine = 1.0 - s.step(6.0, 26.0, s.far)
        x, y, z = s.split(place)
        gloss = 0.0
        if kind == "snow":
            wind = s.vector(x * 0.55, y * 0.22, z * 0.9)
            drifts = s.noise(wind, 1.7, 3.0)
            grain = s.noise(place, 34.0, 2.0, 0.7)
            dents = s.step(0.42, 0.70, s.noise(place, 2.1, 2.0))
            own = own * (0.955 + 0.075 * drifts)
            # Two runners of a sledge along the lane, as grooves.
            middle = 1.6 * s.maths("SINE", y * 0.075 + 0.6) + y * 0.02 * s.maths("SINE", y * 0.021)
            beside = s.maths("ABSOLUTE", s.maths("ABSOLUTE", x - middle) - 0.30)
            runner = (1.0 - s.step(0.035, 0.085, beside)) * near
            own = own * (1.0 - 0.10 * runner)
            normal = s.bump(drifts * 0.45 + dents * 0.13 * near + grain * 0.012 * fine - runner * 0.10,
                            0.60, 0.55)
        elif kind == "far":
            crags = s.noise(s.vector(x, y, z * 0.35), 0.11, 6.0, 0.62)
            own = own * (0.90 + 0.20 * crags)
            normal = s.bump(crags, 0.85, 9.0)
        elif kind == "wood":
            # Grain runs along the wood: long across, short upwards.
            grain = s.noise(s.vector(x * 1.2, y * 1.2, z * 17.0), 1.6, 4.0, 0.62)
            marks = s.noise(place, 2.3, 2.0)
            own = own * (0.70 + 0.42 * grain + 0.20 * marks)
            normal = s.bump(grain * near, 0.55, 0.05)
        elif kind == "rock":
            lumps = s.noise(place, 3.6, 5.0, 0.6)
            own = own * (0.72 + 0.56 * lumps)
            normal = s.bump(lumps, 0.7, 0.16)
        elif kind == "leaves":
            needles = s.noise(s.vector(x, y, z * 0.5), 9.0, 3.0, 0.7)
            own = own * (0.62 + 0.78 * needles)
            normal = s.bump(needles * near, 0.6, 0.12)
        elif kind == "rope":
            strands = s.noise(place, 22.0, 1.0)
            own = own * (0.70 + 0.6 * strands)
        elif kind == "ice":
            lines = s.noise(s.vector(x * 0.6 + y * 0.35, y * 0.25 - x * 0.3, z), 3.4, 5.0, 0.7)
            cracks = 1.0 - s.step(0.0, 0.014, s.maths("ABSOLUTE", lines - 0.5))
            own = own * (0.84 + 0.2 * lines) + s.vector(1, 1, 1) * cracks * 0.16
            normal = s.bump(lines, 0.10, 0.02)
        elif kind == "plain":
            own = own * (0.93 + 0.14 * s.noise(place, 3.0, 4.0))
        # The shade of the sky from above, light from the snow below, and baked shade in corners.
        up = 0.5 + 0.5 * s.split(normal)[2]
        shaded = own * s.mix(up, colours.between(shadow, "#FFFFFF", 0.10), shadow)
        corners = 0.42 + 0.58 * is_open
        glow = 0.0
        if kind == "snow":
            # Light that goes into snow comes out again beside it: soft where sun turns to shade, and
            # bright along thin edges that have the sun behind them.
            facing = s.dot(normal, tuple(self.sun))
            band = s.clamp(1.0 - s.maths("ABSOLUTE", facing - 0.02) * 3.2)
            rim = s.clamp(1.0 - s.dot(s.normal, s.to_camera)) ** 3.0
            through = s.clamp(-s.dot(s.to_camera, tuple(self.sun)) * 0.8 + 0.35)
            glow = band * 0.055 + rim * through * 0.16 * near
        shown = shaded * corners
        if kind == "snow":
            shown = shown + s.vector(1.0, 0.86, 0.80) * glow
            sparks = s.step(0.795, 0.82, s.noise(place, 60.0, 0.0)) * fine
            shown = shown + s.vector(1, 1, 1) * sparks * 0.30
        if kind == "window":
            shown = shown + self.mirror(s, normal, 0.55)
        # Sun on top, by the lamp of Blender, which also gives the soft shadows.
        gain = {"snow": 1.38, "far": 1.35, "ice": 0.9}.get(kind, 1.45) * strength
        extra = own * tuple(a - b * 0.92 for a, b in zip(colours.rgb(sunlit), colours.rgb(shadow)))
        if kind in ("snow", "far"):  # Or steep snow in full sun would turn yellow.
            extra = extra * 0.55 + s.dot(extra, (0.33, 0.33, 0.34)) * s.vector(0.45, 0.45, 0.45)
        colour, thick = self.haze(s, shown)
        return s.emit(colour, sun=extra * gain * corners * (1.0 - thick), sun_normal=normal,
                      shine=0.42 if kind == "ice" else None)

    def mirror(self, s, normal, share):
        """The sky in a flat shiny thing."""
        facing = s.dot(normal, s.to_camera)
        up = s.split(normal * (2.0 * facing) - s.to_camera)[2]
        sky = self.world["sky"]
        shine = share * (0.35 + 0.65 * s.clamp(1.0 - facing) ** 2.0)
        return s.mix(s.step(-0.1, 0.7, up), sky["horizon"], sky["top"]) * shine

    def pane(self, broken=False):
        """The game's glass by day. The rim is a dark line outside and a white one inside it."""
        s, glass = Shader("broken" if broken else "pane"), self.play["glass"]
        x, y, z = s.split(s.own_place)
        r = s.length(s.vector(x, y, 0.0))
        facing = s.clamp(s.maths("ABSOLUTE", s.dot(s.normal, s.to_camera)))
        slant = 1.0 - facing
        body = glass["bodies"]["glass"]
        far = s.clamp(s.far * 0.1 - 0.4)
        outer = s.clamp(r * r / 8.4)
        opacity = body["opacity"] * s.mix(far, 0.95, 0.35 + 0.65 * outer * outer)
        colour = s.mix(s.step(0.5, 3.0, y * 0.8 + 1.4 - x * 0.5), body["colour"], "#D9F1FB")
        # Thick glass at the edge has more of its own colour.
        deep = s.step(2.25, 2.87, r)
        colour, opacity = s.mix(deep * 0.75, colour, "#3E93B5"), opacity + deep * 0.24
        # Two soft stripes, like the light of a window.
        along = x * 0.80 + y * -0.60
        cut = 1.0 - s.step(2.2, 2.75, r)
        for middle, half, strong in ((-0.95, 0.42, 0.26), (-0.12, 0.10, 0.20)):
            stripe = 1.0 - s.step(half * 0.55, half, s.maths("ABSOLUTE", along - middle))
            stripe = stripe * cut * strong * (1.0 - 0.75 * far)
            colour, opacity = s.mix(stripe * 1.8, colour, "#FFFFFF"), opacity + stripe
        shine = slant * (0.25 + 0.6 * slant)
        colour, opacity = s.mix(shine, colour, "#FFFFFF"), s.mix(shine, opacity, 1.0)
        if broken:  # The sides of a hole are bright, with a dark line where they meet the flat glass.
            side = s.maths("LESS_THAN", s.attribute("flat", "Fac"), 0.5)
            colour, opacity = s.mix(side, colour, "#FFFFFF"), s.mix(side, opacity, 0.95)
        # The two lines get wider far away, so that each keeps about 2 pixels.
        wider = 1.0 + 0.55 * s.step(14.0, 40.0, s.far)
        dark = s.step(-0.006, 0.006, r - (3.0 - glass["darkLineM"] * wider))
        line = s.step(-0.006, 0.006, r - (3.0 - (glass["darkLineM"] + glass["lineM"]) * wider))
        colour, opacity = s.mix(line, colour, glass["line"]), s.mix(line, opacity, 0.98)
        colour = s.mix(dark, colour, glass["darkLine"])
        # Panes that are not yet to be hit stay in the haze, so that rims do not line up into a tube.
        thick = s.step(34.0, 62.0, s.far)
        return s.emit(s.mix(0.65 * thick, colour, self.world["haze"]["colour"]),
                      opacity * (1.0 - 0.72 * thick))

    def shard(self):
        s, glass = Shader("shard"), self.play["glass"]
        facing = s.clamp(s.maths("ABSOLUTE", s.dot(s.normal, s.to_camera)))
        edge = s.maths("LESS_THAN", s.maths("ABSOLUTE", s.attribute("flat", "Fac")), 0.5)
        shine = (1.0 - facing) * 0.7
        colour = s.mix(edge, s.mix(shine, glass["bodies"]["glass"]["colour"], "#FFFFFF"), "#FFFFFF")
        return s.emit(colour, s.mix(edge, 0.30 + shine * 0.6, 0.95))

    def gem(self, colour):
        s, own = Shader("gem"), display(colour)
        up = self.way.up
        lamp_a = Vector((0.62, 0, 0)) + up * 0.62 - self.way.ahead * 0.48
        lamp_b = Vector((-0.75, 0, 0)) - up * 0.28 - self.way.ahead * 0.60
        bright = s.clamp(0.20 + 0.62 * s.clamp(s.dot(s.normal, tuple(lamp_a.normalized())))
                         + 0.42 * s.clamp(s.dot(s.normal, tuple(lamp_b.normalized()))) + 0.10)
        deep = tuple(v * v * 0.60 for v in own)
        shown = s.mix(bright, deep, own)
        facing = s.dot(s.normal, s.to_camera)
        mirrored = s.normal * (2.0 * facing) - s.to_camera
        flash = s.step(0.80, 0.97, s.dot(mirrored, tuple(lamp_a.normalized())))
        shown = shown + tuple(0.4 * v + 0.6 for v in own) * (0.60 * flash)
        if self.effects:  # Light inside the crystal.
            shown = shown + own * (0.16 * s.clamp(facing) ** 2.0)
        return s.emit(shown)

    def rim(self):
        """A larger dark copy of the gem of which only the far side is drawn."""
        s = Shader("rim")
        return s.emit(self.play["rim"][self.world["finish"]], s.is_back)

    def ball(self, name="ball"):
        """Polished steel: the bright sky above, a dark line, and dark land below."""
        s, own = Shader(name), self.play[name]
        facing = s.dot(s.normal, s.to_camera)
        mirrored = s.normal * (2.0 * facing) - s.to_camera
        if name == "freeBall":
            # The ring covers darkShare of the disc.
            inner = own["darkShare"] ** 0.5
            ring = 1.0 - s.step(inner - 0.04, inner + 0.04, s.clamp(facing))
            return s.emit(s.mix(ring, own["bright"], own["dark"]))
        up = s.dot(s.normal, tuple(self.way.up)) + 0.25 * s.split(mirrored)[2]
        sky = s.mix(s.step(0.05, 0.9, up), own["bright"], colours.between(own["bright"], "#8FB4DA", 0.55))
        land = s.mix(s.step(0.0, -0.85, up), own["dark"], colours.between(own["dark"], "#6E8FB5", 0.55))
        shown = s.mix(s.step(-0.05, 0.03, up), land, sky)
        lamp = s.step(0.95, 0.985, s.dot(s.normal, tuple(
            (self.way.up * 0.72 - self.way.ahead * 0.55 - Vector((0.42, 0, 0))).normalized())))
        shown = s.mix(lamp, shown, "#FFFFFF")
        edge = s.step(0.42, 0.26, s.clamp(facing))
        return s.emit(s.mix(edge, shown, own["dark"]))

    def sky(self):
        world = bpy.data.worlds.new("sky")
        bpy.context.scene.world = world
        world.use_nodes = True
        s = Shader("sky", world.node_tree)
        towards = Shader._from(s, "way", "TexCoord", "Generated")
        x, y, z = s.split(towards)
        sky = self.world["sky"]
        shown = s.mix(s.step(0.02, 0.26, z), sky["horizon"], sky["middle"])
        shown = s.mix(s.step(0.16, 0.72, z), shown, sky["top"])
        shown = s.mix(1.0 - s.step(-0.02, 0.10, z), shown, self.world["haze"]["colour"])
        if self.effects:  # A painted sky: thin clouds, and more light on the side of the sun.
            side = s.clamp(s.dot(towards, tuple(self.sun)) * 0.5 + 0.5)
            shown = s.mix(side ** 3.0 * 0.45, shown, "#F4F1EA")
            place = s.vector(x / (z + 0.22), y / (z + 0.22) * 0.55, 0.0)
            puffs = s.noise(place + (3.4, 1.0, 0.0), 1.15, 7.0, 0.56)
            wisps = s.noise(place + (9.1, 4.0, 2.0), 0.55, 4.0, 0.5)
            cloud = s.step(0.53, 0.76, puffs * 0.72 + wisps * 0.34) * s.step(0.02, 0.16, z)
            body = s.mix(s.step(0.5, 0.85, puffs), "#DCE8F5", "#FFFFFF")
            shown = s.mix(cloud * 0.80, shown, body)
        path, back, none, mix = (s.node(k) for k in ("LightPath", "Background", "Background",
                                                    "MixShader"))
        s.put(shown, back.inputs[0])
        none.inputs[0].default_value = (0, 0, 0, 1)
        link = s.tree.links.new
        see = s.maths("MAXIMUM", Value_of(s, path.outputs["Is Camera Ray"]),
                      Value_of(s, path.outputs["Is Glossy Ray"]))
        s.put(see, mix.inputs[0])
        link(none.outputs[0], mix.inputs[1])
        link(back.outputs[0], mix.inputs[2])
        link(mix.outputs[0], s.node("OutputWorld").inputs[0])

    def puff(self):
        s = Shader("smoke")
        soft = s.clamp(s.dot(s.normal, s.to_camera))
        ragged = s.noise(s.position, 1.1, 4.0, 0.6)
        fade = s.attribute("fade", "Fac")
        return s.emit("#F1F3F8", soft ** 1.6 * s.step(0.15, 0.75, ragged) * fade)


def Value_of(shader, socket):
    from nodes import Value
    return Value(shader, socket)


# --- Things of play ------------------------------------------------------------------

def load(name):
    """The mesh objects of a model of the game, with their own transforms."""
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=str(MODELS / f"{name}.glb"))
    new = [o for o in bpy.data.objects if o not in before]
    for obj in new:
        if obj.type != "MESH":
            bpy.data.objects.remove(obj)
    return [o for o in bpy.data.objects if o not in before]


def place_model(name, material, way, at, turn=0.0, tilt=0.0, scale=1.0, rim=None):
    placed = Matrix.Translation(at) @ way.turn() @ Matrix.Rotation(tilt, 4, "X") @ Matrix.Rotation(
        turn, 4, "Z") @ Matrix.Scale(scale, 4)
    made = []
    for obj in load(name):
        obj.data.materials.clear()
        obj.data.materials.append(material)
        own = obj.matrix_world.copy()
        obj.matrix_world = placed @ own
        obj["play"] = True
        made.append(obj)
        if rim:
            copy = obj.copy()
            copy.data = obj.data.copy()
            copy.data.materials[0] = rim[0]
            for corner in copy.data.vertices:  # Moves out by the width of the rim.
                corner.co = corner.co * (1 + rim[1] / max(corner.co.length, 0.2))
            copy["play"] = True
            bpy.context.scene.collection.objects.link(copy)
            copy.visible_shadow = False
            made.append(copy)
    return made


def broken_pane(look, way, s, hit, radius):
    """A pane that a ball has just gone through: the shards by the hit fly on and fall."""
    rng, material = random.Random(77), look.pane(broken=True)
    pieces = load("glass_flat_break_01")
    base = Matrix.Translation(way(s)) @ way.turn()
    count = 0
    for obj in pieces:
        obj.data.materials.clear()
        obj["play"] = True
        flat = obj.data.attributes.new("flat", "FLOAT", "FACE")
        flat.data.foreach_set("value", [float(abs(p.normal.z) > 0.99) for p in obj.data.polygons])
        own = obj.matrix_world.copy()
        middle = own.translation
        # By the rules every shard comes loose that touches the circle around the hit.
        if min(math.hypot(p.x - hit[0], p.y - hit[1])
               for p in (own @ v.co for v in obj.data.vertices)) > radius:
            # Still held. Its rim is found from the middle of the whole pane.
            obj.data.transform(own)
            obj.data.materials.append(material)
            obj.matrix_world = base
            obj["pane"] = obj["broken"] = True
            continue
        obj.data.materials.append(look.shard())
        out = Vector((middle.x - hit[0], middle.y - hit[1], 0))
        move = Vector((middle.x + out.x * rng.uniform(0.25, 0.7), middle.y + out.y * 0.4
                       - rng.uniform(0.3, 1.5), -rng.uniform(0.2, 1.5)))
        turn = Matrix.Rotation(rng.uniform(0.5, 2.2), 4, Vector(
            (rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(-0.4, 0.4))).normalized())
        obj.matrix_world = base @ Matrix.Translation(move) @ turn @ own.to_3x3().to_4x4()
        count += 1
    return count


# --- Picture -------------------------------------------------------------------------

def set_up(style, look, samples):
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.samples = samples
    scene.cycles.use_adaptive_sampling = False
    scene.cycles.use_denoising = False
    scene.cycles.max_bounces = scene.cycles.glossy_bounces = 1  # Only for the ice of the pond.
    scene.cycles.diffuse_bounces = 0
    scene.cycles.transparent_max_bounces = 40
    scene.cycles.sample_clamp_direct = 0
    scene.cycles.seed = 60
    try:
        devices = bpy.context.preferences.addons["cycles"].preferences
        devices.compute_device_type = "METAL"
        devices.get_devices()
        for device in devices.devices:
            device.use = device.type == "METAL"
        scene.cycles.device = "GPU"
    except (KeyError, TypeError):
        print("no GPU, slower")
    scene.display_settings.display_device = "sRGB"
    scene.view_settings.view_transform = "Raw"
    scene.view_settings.look = "None"
    scene.render.dither_intensity = 0
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGB"
    scene.render.resolution_x, scene.render.resolution_y = SIZE
    camera = bpy.data.cameras.new("player")
    camera.sensor_fit = "VERTICAL"
    camera.angle_y = math.radians(style["sharedSizes"]["verticalFovDegrees"]["value"])
    camera.clip_start, camera.clip_end = 0.05, 2000
    obj = bpy.data.objects.new("player", camera)
    scene.collection.objects.link(obj)
    scene.camera = obj
    if look.effects:
        lamp = bpy.data.lights.new("sun", "SUN")
        lamp.energy, lamp.angle = math.pi, math.radians(3.0)
        sun = bpy.data.objects.new("sun", lamp)
        sun.rotation_euler = look.sun.to_track_quat("Z", "Y").to_euler()
        scene.collection.objects.link(sun)
    return obj


def stand(camera, way, s):
    camera.matrix_world = Matrix.Translation(way(s)) @ way.turn()


def picture(path, effects=False):
    """Renders and gives the pixels from the top, as display colours from 0 to 1."""
    scene = bpy.context.scene
    scene.render.filepath = str(path)
    bpy.ops.render.render(write_still=True)
    pixels = kit_rules.read_picture(path)[..., :3]
    if effects:
        pixels = grade(pixels)
        save(path, pixels)
    return pixels


def grade(pixels):
    """T081: one gentle curve, a little more colour, warm light and cool shade."""
    p = np.clip(pixels, 0, 1)
    light = p @ np.array([0.2126, 0.7152, 0.0722])
    p = p + 0.10 * (p * p * (3 - 2 * p) - p)
    p = light[..., None] + (p - light[..., None]) * 1.10
    warm = np.clip((light - 0.55) / 0.45, 0, 1)[..., None]
    p = p + warm * np.array([0.010, 0.003, -0.010]) + (1 - warm) * np.array([-0.006, 0.0, 0.010])
    return np.clip(p, 0, 1)


def save(path, pixels):
    high, wide = pixels.shape[:2]
    image = bpy.data.images.new("out", wide, high)
    image.colorspace_settings.name = "Non-Color"
    data = np.ones((high, wide, 4), np.float32)
    data[..., :3] = pixels[::-1]
    image.pixels.foreach_set(data.ravel())
    image.filepath_raw, image.file_format = str(path), "PNG"
    image.save()
    bpy.data.images.remove(image)


# --- Measuring -------------------------------------------------------------------------

def lab(pixels):
    p = np.asarray(pixels, float)
    line = np.where(p <= 0.04045, p / 12.92, ((np.maximum(p, 0) + 0.055) / 1.055) ** 2.4)
    lms = np.cbrt(np.dot(line, np.array([[0.4122214708, 0.2119034982, 0.0883024619],
                                   [0.5363325363, 0.6806995451, 0.2817188376],
                                   [0.0514459929, 0.1073969566, 0.6299787005]])))
    return np.dot(lms, np.array([[0.2104542553, 1.9779984951, 0.0259040371],
                           [0.7936177850, -2.4285922050, 0.7827717662],
                           [-0.0040720468, 0.4505937099, -0.8086757660]]))


def on_screen(camera, point):
    """(x, y) in pixels from the top left, and metres ahead."""
    p = camera.matrix_world.inverted() @ Vector(point)
    zoom = SIZE[1] / 2 / math.tan(camera.data.angle_y / 2)
    return SIZE[0] / 2 + p.x / -p.z * zoom, SIZE[1] / 2 - p.y / -p.z * zoom, -p.z


def rim_contrast(pixels, camera, way, s):
    """At 720 places around a pane: how far the clearer of its two lines is from what lies beside it."""
    colour, found = lab(pixels), []
    for k in range(RINGS):
        a = k * math.tau / RINGS

        def at(r):
            x, y, away = on_screen(camera, way(s, r * math.sin(a), r * math.cos(a)))
            return int(round(x - 0.5)), int(round(y - 0.5)), away
        inside = [at(r) for r in np.linspace(2.78, 3.0, 23)]
        gap = 6 * inside[0][2] / (SIZE[1] / 2 / math.tan(camera.data.angle_y / 2))  # 6 pixels.
        around = [at(3.02 + gap * n / 4) for n in range(1, 6)]
        if not all(0 <= x < SIZE[0] and 0 <= y < SIZE[1] for x, y, _ in inside + around):
            continue
        beside = np.median([colour[y, x] for x, y, _ in around], axis=0)
        found.append(max(np.linalg.norm(colour[y, x] - beside) for x, y, _ in inside))
    return np.array(found)


def spot_contrast(with_it, without, middle, reach, faint=0.012):
    """How far a thing is from what was behind it. Its pixels are those that differ from the picture
    without it. Gives the middle of all its pixels inside the rim, the mean of the clearest third of
    all, because a dark or bright part that covers a third is enough to see a thing by, and the mean
    of the clearest tenth, which for a gem is its rim."""
    there = np.abs(with_it - without).max(-1) > faint
    behind = lab(without[there]).mean(0)
    away = np.linalg.norm(lab(with_it) - behind, axis=-1)
    y, x = np.mgrid[:there.shape[0], :there.shape[1]]
    inside = there & (np.hypot(x - middle[0], y - middle[1]) < reach)
    best = np.sort(away[there])[::-1]
    return (float(np.median(away[inside])), *(float(best[:max(1, len(best) // n)].mean())
                                              for n in (3, 10)))


# --- Main ------------------------------------------------------------------------------

def main():
    parser = argparse.ArgumentParser(prog="preview_valley.py")
    parser.add_argument("--look", choices=("plain", "effects"), default="plain")
    parser.add_argument("--moment", type=int, choices=(1, 2), default=1)
    parser.add_argument("--out", type=tools.folder, default=asset_config.REPO / "build" / "previews")
    parser.add_argument("--samples", type=int, default=64)
    parser.add_argument("--scale", type=int, default=100, help="percent, for a quick look")
    parser.add_argument("--measure", action="store_true")
    args = parser.parse_args(tools.script_args())
    style, manifest = asset_config.load()
    asset_config.require_blender(manifest)
    world, effects = style["daylight"]["worlds"]["w01"], args.look == "effects"
    way = Way(math.radians(world["slope"]))
    tools.clear_scene()
    look = Look(style, world, way, effects)
    camera = set_up(style, look, args.samples)
    bpy.context.scene.render.resolution_percentage = args.scale
    stand(camera, way, STEP_M * (args.moment - 1))
    look.sky()

    parts, chimneys = scenery(style, world, way)
    points, faces = [], []
    for name, shape in parts:
        if name != "peaks":
            first = len(points)
            points += shape.points
            faces += [tuple(first + i for i in f) for f in shape.faces]
    tree = BVHTree.FromPolygons(points, faces)
    materials, total = [look.land(kind) for kind in KINDS], 0
    for name, shape in parts:
        build(name, shape, tree, materials)
        total += shape.triangles()
        print(f"{name:14}{shape.triangles():7} triangles")
    print(f"{'land together':14}{total:7} triangles")

    glass, here = look.pane(), STEP_M * (args.moment - 1)
    if effects:
        smoke(look, chimneys, here)
    for s in PANES:
        if s < here + 1:
            continue
        if args.moment == 2 and s == PANES[1]:
            broken_pane(look, way, s, (0.25, -0.1),
                        style["sharedSizes"]["breakRadiusM"]["value"])
        else:
            for obj in place_model("glass_flat_whole", glass, way, way(s)):
                obj["pane"] = True
    rim = (look.rim(), style["daylight"]["play"]["rim"]["widthM"])
    for n, (s, x, u, kind) in enumerate(GEMS[args.moment]):
        place_model(f"gem_{kind}_whole", look.gem(style["gems"][kind]["colour"]), way, way(s, x, u),
                    0.5 + n, -0.5, rim=rim)
    s, x, u = BALLS[args.moment]
    place_model("item_ball_01", look.ball(), way, way(s, x, u))
    args.out.mkdir(parents=True, exist_ok=True)
    path = args.out / f"w01_{args.look}_{args.moment}.png"
    picture(path, effects)
    print(f"picture: {path}")
    if args.measure:
        faults = measure(style, look, camera, way, here, args)
        for fault in faults:
            print(f"TOO FAINT: {fault}")
        if faults:
            sys.exit(1)
        print("all limits are met")


def smoke(look, chimneys, here):
    """Soft puffs over the chimneys that lean with the air."""
    rng, material = random.Random(5), look.puff()
    for n, (x, y, z) in enumerate(chimneys[:6]):
        if y < here + 8 or n % 2:
            continue
        for k in range(9):
            r = 0.20 + 0.16 * k
            bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=3, radius=r, location=(
                x + 0.05 * k * k + rng.uniform(-0.1, 0.1), y + 0.1 * k, z + 0.1 + 0.62 * k))
            obj = bpy.context.object
            bpy.ops.object.shade_smooth()
            obj.data.materials.append(material)
            fade = obj.data.attributes.new("fade", "FLOAT", "POINT")
            fade.data.foreach_set("value", [0.62 * (1 - k / 9.5)] * len(obj.data.vertices))
            obj.visible_shadow = False


def measure(style, look, camera, way, here, args):
    """Glass in the picture, seen through the panes before it. Gems, balls and power-ups one by one in
    front of the empty view, at the places where they can be, so that all kinds are measured and not
    only those of the picture. Gives what is too faint by the limits of daylight.py."""
    np.seterr(invalid="ignore", divide="ignore", over="ignore")  # False alarms of numpy on a Mac.
    limits, result = style["daylight"]["limits"], {}
    # Rims without what flies in front of them: balls, gems, and the loose pieces of the broken pane.
    for obj in [o for o in bpy.data.objects if o.get("play") and not o.get("pane")]:
        bpy.data.objects.remove(obj)
    pixels = whole = picture(args.out / "measure_rims.png", look.effects)
    broken = [o for o in bpy.data.objects if o.get("broken")]
    if broken:  # Its white edges cover small parts of the rims behind it. That is no faint colour.
        for obj in broken:
            obj.hide_render = True
        whole = picture(args.out / "measure_whole.png", look.effects)
    for s in PANES:
        away = s - here
        if not 6 < away < CLEAR_M:
            continue
        is_broken = args.moment == 2 and s == PANES[1]
        name, found = "broken glass" if is_broken else "glass", rim_contrast(pixels, camera, way, s)
        hidden = 0.0
        if broken and not is_broken:
            found, before = rim_contrast(whole, camera, way, s), found
            hidden = float((before < limits["glassInPicture"]).mean())
        result[f"{name} at {away:.1f} m"] = {
            "group": "glassInPicture", "places": len(found), "clear": float(found.min()),
            "middle": float(np.median(found)), "hidden": hidden}
        print(f"{name} at {away:5.1f} m: {len(found):4} places, least {found.min():.3f}, "
              f"middle {np.median(found):.3f}, hidden {hidden:.1%}")
    for obj in [o for o in bpy.data.objects if o.get("play")]:
        bpy.data.objects.remove(obj)
    empty = picture(args.out / "measure_empty.png", look.effects)
    rim = (look.rim(), style["daylight"]["play"]["rim"]["widthM"])
    things = [(f"gem_{g}_whole", look.gem(v["colour"]), "gems", g) for g, v in style["gems"].items()]
    things += [("item_ball_01", look.ball(), "ball", "ball"),
               ("item_ball_01", look.ball("freeBall"), "freeBall", "free ball")]
    things += [(f"item_{p}_01", look.gem(style["items"][p]["colour"]), "powerUps", p)
               for p in ("feather", "burst", "rain")]
    places = [(x, u) for x in (-1.4, 0.0, 1.4) for u in (-1.4, 0.0, 1.4)]
    for model, material, group, name in things:
        for away in (7.0, 15.0, 30.0):
            made = []
            for x, u in places:
                made += place_model(model, material, way, way(here + away, x, u), 0.4, -0.45,
                                    rim=None if group in BALL_KINDS else rim)
            shown = picture(args.out / "measure_one.png", look.effects)
            for obj in made:
                bpy.data.objects.remove(obj)
            values = []
            for x, u in places:
                cx, cy, _ = on_screen(camera, way(here + away, x, u))
                half = int(0.62 / away * SIZE[1] / 2 / math.tan(camera.data.angle_y / 2)) + 3
                box = (slice(max(0, int(cy) - half), int(cy) + half),
                       slice(max(0, int(cx) - half), int(cx) + half))
                values.append(spot_contrast(
                    shown[box], empty[box], (cx - box[1].start, cy - box[0].start),
                    0.75 * (0.15 if group in BALL_KINDS else 0.42) / 0.62 * (half - 3)))
            # The least of the 9 places, one by one: a rim must be clear in all of them.
            body, clear, edge = (float(v) for v in np.array(values).min(0))
            result[f"{name} at {away:.0f} m"] = {"group": group, "body": body, "clear": clear, "rim": edge}
            print(f"{name:10} at {away:4.0f} m: body {body:.3f}, clearest third {clear:.3f}, "
                  f"clearest tenth {edge:.3f}")
    (args.out / f"w01_{args.look}_{args.moment}.json").write_text(json.dumps(result, indent=1))
    return daylight.picture_faults(limits, result)


if __name__ == "__main__":
    main()
