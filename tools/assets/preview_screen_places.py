"""Draws the places behind the concept screens: Home of w01 and of w14 at phone size, and small sketches of
w02 to w05 for World select.

    blender --background --factory-startup --python-exit-code 1 \
        --python tools/assets/preview_screen_places.py -- --out build/screens/places

--only w01,w14,small renders some of them. The village is the scene of preview_valley.py with its effects,
because they would be baked into a picture of Home. The town of w14 is in lib/paper_town.py. All shapes are
stand-ins, except the pane, the gem and the ball, which are models of the game.
"""

import argparse
import math
import random
import sys
from pathlib import Path

import bpy
import numpy as np
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

sys.path[:0] = [str(Path(__file__).resolve().parent), str(Path(__file__).resolve().parent / "lib")]
import asset_config  # noqa: E402
import blender_tools as tools  # noqa: E402
import colours  # noqa: E402
import paper_town as town  # noqa: E402
import preview_places as places  # noqa: E402
import preview_valley as pv  # noqa: E402
import valley  # noqa: E402
from nodes import Shader  # noqa: E402

PANE_AT = 21.0


def tree_of(parts, without=()):
    points, faces = [], []
    for name, shape in parts:
        if name not in without:
            first = len(points)
            points += shape.points
            faces += [tuple(first + i for i in f) for f in shape.faces]
    return BVHTree.FromPolygons(points, faces)


def things_of_play(style, look, way, gem, ball):
    """One pane with a gem behind it and a ball in front, to say what the game is about."""
    for obj in pv.place_model("glass_flat_whole", look.pane(), way, way(PANE_AT)):
        obj["pane"] = True
    rim = (look.rim(), style["daylight"]["play"]["rim"]["widthM"])
    pv.place_model("gem_amber_whole", look.gem(style["gems"]["amber"]["colour"]), way, way(*gem), 0.5, -0.5,
                   scale=1.35, rim=rim)
    pv.place_model("item_ball_01", look.ball(), way, way(*ball), scale=1.6)


def village(style, args):
    world = style["daylight"]["worlds"]["w01"]
    way = pv.Way(math.radians(world["slope"]))
    tools.clear_scene()
    look = pv.Look(style, world, way, True)
    camera = pv.set_up(style, look, args.samples)
    bpy.context.scene.render.resolution_percentage = args.scale
    pv.stand(camera, way, 0.0)
    look.sky()
    pv.PANES = (PANE_AT,)
    parts, chimneys = pv.scenery(style, world, way)
    tree = tree_of(parts, ("peaks",))
    materials = [look.land(kind) for kind in pv.KINDS]
    for name, shape in parts:
        pv.build(name, shape, tree, materials)
    pv.smoke(look, chimneys, 0.0)
    things_of_play(style, look, way, (PANE_AT + 5, -0.75, 0.70), (9.0, 0.78, -1.02))
    pv.picture(args.out / "w01_home.png", True)


# --- The town of folded paper -------------------------------------------------------------

KINDS = ("paper", "lit", "river", "snow", "wood", "plain", "rope", "rock", "leaves", "window", "ice")


class NightLook(pv.Look):
    """Light of many lanterns, worked out for each corner, on colours that are blue in the shade."""

    def paper(self, kind):
        s = Shader("night " + kind)
        own, is_open = s.attribute("paint"), s.attribute("open", "Fac")
        glow = s.attribute("glow", "Fac")
        if kind == "lit":
            facing = s.clamp(s.dot(s.normal, s.to_camera))
            shown = s.mix(facing ** 1.5, own * (0.95, 0.66, 0.55), s.mix(0.38, own, "#FFF6DC"))
            return s.emit(s.mix(0.55, self.haze(s, shown)[0], shown))
        grain = s.noise(s.position, 5.0, 4.0, 0.65)
        own = own * (0.90 + 0.20 * grain)
        normal = s.bump(grain, 0.25, 0.05)
        up = 0.5 + 0.5 * s.split(normal)[2]
        shade = colours.between(self.world["shadow"], "#6A62B8", 0.5)
        shown = own * s.mix(up, colours.between(shade, "#000000", 0.25), shade) * (0.45 + 0.55 * is_open) * 1.25
        warm = s.vector(1.35, 0.92, 0.62)
        shown = shown + own * warm * glow * (0.55 + 0.45 * is_open) * 1.30
        if kind == "river":
            x, y, z = s.split(s.position)
            shine = s.step(0.55, 0.75, s.noise(s.vector(x * 1.4, y * 0.16, 0), 1.0, 3.0))
            shown = shown + s.vector(1.0, 0.66, 0.40) * shine * 0.18
        return s.emit(self.haze(s, shown)[0])

    def sky(self):
        super().sky()  # Three colours and thin clouds. The clouds are for the day, so no effects here.


def light_of(shape, lamps):
    """How much light of the lanterns reaches each corner of each face."""
    points = np.array(shape.points)
    lamps = np.array(lamps)
    result = []
    for face in shape.faces:
        corners = points[list(face)]
        a, b = corners[1] - corners[0], corners[2] - corners[0]
        normal = np.cross(a, b)
        normal /= np.linalg.norm(normal) + 1e-9
        to = lamps[None, :, :3] - corners[:, None]
        away = np.linalg.norm(to, axis=-1) + 1e-6
        facing = np.clip((to @ normal) / away * 0.75 + 0.25, 0, 1)
        result += list(np.minimum((lamps[None, :, 3] * facing * 5.5 / (3.0 + away ** 2)).sum(1), 1.1))
    return result


def make_town(paint, way, rng):
    parts, lamps = [], []
    # The street in folded strips, with a river of blue paper in its middle.
    street = valley.Shape()
    for row in range(120):
        y0, y1 = -6 + row * 1.6, -4.4 + row * 1.6
        bend = lambda y: 1.5 * math.sin(y * 0.05 + 0.4)  # noqa: E731
        for column in range(-14, 14):
            x0, x1 = column * 1.4, column * 1.4 + 1.4
            up = [0.10 * ((column + n + row) % 2) for n in (0, 1)]
            river = abs(column + 0.5) < 2
            low = -0.35 if river else 0.0
            p = [(x + bend(y), y, town.floor(x, y) + low + h) for x, y, h in (
                (x0, y0, up[0]), (x1, y0, up[1]), (x1, y1, up[0]), (x0, y1, up[1]))]
            colour = paint["river"] if river else valley.tone(paint["street"], 0.35)
            street.add(p, [(0, 1, 2), (0, 2, 3)], [valley.tone(colour, 0.10), valley.tone(colour, -0.10)],
                       "river" if river else "paper")
        for side in (-1, 1):  # A low golden edge beside the river.
            x = side * 2.85
            street.box((x + bend(y0) - 0.10, y0, town.floor(0, y0) - 0.3),
                       (x + bend(y0) + 0.10, y0 + 1.3, town.floor(0, y0) + 0.28), paint["gold"], "paper", 0.02)
    parts.append(("street", street))

    towers = valley.Shape()
    spots = [(-10.4, 17, 3, 5.4, 0.2), (10.6, 21, 3, 5.6, -0.25), (-9.6, 32, 4, 5.4, 0.1),
             (10.0, 36, 4, 5.2, -0.1), (-9.8, 47, 3, 5.4, 0.3), (9.7, 51, 5, 5.4, 0.15), (-9.6, 62, 5, 5.6, 0.0),
             (10.0, 67, 4, 5.4, 0.3), (-10.2, 79, 4, 5.8, 0.2), (10.2, 84, 5, 5.8, 0.0)]
    for _ in range(46):
        y = rng.uniform(40, 175)
        spots.append((rng.choice((-1, 1)) * rng.uniform(17, 22 + 0.36 * y), y, rng.choice((3, 4, 5, 6)),
                      rng.uniform(5.0, 7.0), rng.uniform(-0.4, 0.4)))
    for x, y, tiers, wide, turn in spots:
        one, _ = town.tower(rng, paint, tiers, wide, 3.1)
        towers.join(one, turn, (x, y, float(town.floor(x, y)) - 0.1))
        if y < 95 and abs(x) < 12:
            lamps.append((x * 0.62, y - 2.5, float(town.floor(x, y)) + 2.4, 1.4))
    parts.append(("towers", towers))

    hung = valley.Shape()
    for y, up, sag in ((26.0, 6.4, 1.3), (38.0, 7.6, 1.6), (50.0, 6.9, 1.4), (63.0, 8.4, 1.6), (78.0, 7.6, 1.5)):
        z = float(town.floor(0, y)) + 6.0 + up
        town.string(hung, lamps, (-8.0, y - 1.0, z), (8.0, y + 1.5, z + 0.8), sag, 7, 0.62)
    for side in (-1, 1):  # Lanterns on poles beside the river.
        for y in (11.5, 19.5, 28.0, 37.0, 47.0, 58.0):
            x = side * 4.2 + 1.5 * math.sin(y * 0.05 + 0.4)
            z = float(town.floor(x, y))
            hung.rod((x, y, z), (x, y, z + 3.0), 0.07, (0.20, 0.12, 0.28), "paper", 6)
            hung.rod((x, y, z + 2.95), (x - side * 0.75, y, z + 3.05), 0.05, (0.20, 0.12, 0.28), "paper", 5)
            hung.join(town.lantern(0.50), 0, (x - side * 0.7, y, z + 3.0))
            lamps.append((x - side * 0.7, y, z + 2.4, 1.3))
    rising = random.Random(141)
    for _ in range(26):  # Lanterns that rise slowly over the town.
        y = rising.uniform(30, 150)
        x, z = rising.uniform(-0.42, 0.42) * y, rising.uniform(0.10, 0.62) * y + 2
        # None before the town, and none behind the name.
        if abs(x) < 0.17 * y and z < 0.15 * y or abs(x) < 0.27 * y and z > 0.24 * y:
            continue
        hung.join(town.lantern(rising.uniform(0.55, 0.85), rising.choice((town.LAMP, (1.0, 0.62, 0.42)))),
                  rising.uniform(0, 6), (x, y, z))
    for x, y, z, turn, size in ((-3.4, 13.0, 2.9, 0.35, 0.95), (4.9, 17.0, 1.5, 2.7, 0.9), (4.6, 26.0, 7.4, 2.9, 1.0)):
        hung.join(town.bird((0.95, 0.87, 0.90)), turn, (x, y, z), size)
    for _ in range(90):  # Snippets of paper in the air.
        y = rising.uniform(5, 40)
        x, z = rising.uniform(-0.4, 0.4) * y, rising.uniform(-0.5, 0.75) * y
        if math.hypot(x, z + math.tan(town.SLOPE) * y) < 3.4:
            continue
        a, b = rising.uniform(0, 6), rising.uniform(0.045, 0.085)
        tint = rising.choice(((0.95, 0.82, 0.78), (0.95, 0.72, 0.42), (0.80, 0.42, 0.56), (0.62, 0.62, 0.92)))
        hung.add([(x + b * math.cos(a + k * math.pi / 2), y, z + b * math.sin(a + k * math.pi / 2) * 0.7)
                  for k in range(4)], [(0, 1, 2), (0, 2, 3)], tint, "paper")
    parts.append(("hung", hung))

    holders = valley.Shape()
    bamboo = {"wood": (0.36, 0.22, 0.30), "snow": paint["gold"]}
    holders.join(valley.hold(0, bamboo, lambda d, x, u: way(PANE_AT + d, x, u), rng, town.floor))
    parts.append(("holders", holders))
    return parts, lamps


def bloom(pixels):
    """Soft light around the lanterns, as effect 10 would give it. Only for things that glow."""
    p = pixels.astype(float)
    light = np.clip((p[..., 0] - 0.80) / 0.2, 0, 1) * np.clip((p[..., 0] - p[..., 2]) / 0.2, 0, 1)
    source = p * light[..., None]
    out = p.copy()
    for width, much in ((0.006, 0.20), (0.022, 0.32), (0.06, 0.34)):
        size = max(1, round(width * p.shape[0] / 2))
        soft = source
        for _ in range(3):
            for axis in (0, 1):
                pad = [(size + 1, size) if a == axis else (0, 0) for a in range(3)]
                total = np.cumsum(np.pad(soft, pad), axis)
                many = total.shape[axis]
                soft = (np.take(total, range(2 * size + 1, many), axis)
                        - np.take(total, range(0, many - 2 * size - 1), axis)) / (2 * size + 1)
        out = 1 - (1 - out) * (1 - np.clip(soft * much, 0, 1))
    return np.clip(out, 0, 1)


def paper_town(style, args):
    world = style["daylight"]["worlds"]["w14"]
    way = pv.Way(math.radians(world["slope"]))
    tools.clear_scene()
    look = NightLook(style, world, way, False)
    camera = pv.set_up(style, look, args.samples)
    bpy.context.scene.render.resolution_percentage = args.scale
    pv.stand(camera, way, 0.0)
    look.sky()
    land = {one["what"]: pv.display(one["colour"]) for one in world["land"]}
    paint = {"roofs": land["Paper roofs"], "walls": land["Paper walls"], "street": land["Street"],
             "river": land["Paper river"], "accent": (0.52, 0.22, 0.38), "gold": (0.80, 0.55, 0.26)}
    parts, lamps = make_town(paint, way, random.Random(1401))
    tree = tree_of(parts)
    materials = [look.paper(kind) for kind in KINDS]
    pv.KINDS = KINDS
    for name, shape in parts:
        obj = pv.build(name, shape, tree, materials)
        glow = light_of(shape, lamps)
        obj.data.attributes.new("glow", "FLOAT", "CORNER").data.foreach_set("value", glow)
    stars(way)
    things_of_play(style, look, way, (PANE_AT + 5, -0.75, 0.70), (9.0, 0.78, -1.02))
    pixels = pv.picture(args.out / "w14_home.png")
    pv.save(args.out / "w14_home.png", bloom(pixels))


def stars(way):
    rng = random.Random(9)
    s = Shader("star")
    material, points, faces = s.emit("#E8E4FF"), [], []
    for _ in range(110):
        side, up = rng.uniform(-0.5, 0.5), rng.uniform(0.28, 0.75)
        middle = Vector((math.sin(side), math.cos(side) * math.cos(up), math.sin(up))) * 900
        r = rng.uniform(0.6, 1.5)
        first = len(points)
        points += [tuple(middle + Vector((r * math.cos(k * math.tau / 6), 0, r * math.sin(k * math.tau / 6))))
                   for k in range(6)]
        faces.append(tuple(range(first, first + 6)))
    tools.mesh_object("stars", points, faces).data.materials.append(material)


# --- Small sketches for World select --------------------------------------------------------

def small(style, args):
    """The sketches of preview_places.py without their pane, one file for each world."""
    places.play = lambda *_: None
    for key in ("w02", "w03", "w04", "w05"):
        tools.clear_scene()
        sheet = places.Sheet()
        places.sketch(sheet, style, key, style["daylight"]["worlds"][key], (0, 0))
        mesh = tools.mesh_object("sketch", sheet.points, sheet.faces)
        paint = mesh.data.attributes.new("paint", "FLOAT_COLOR", "CORNER")
        paint.data.foreach_set("color", [v for face in sheet.paint for corner in face for v in corner])
        s = Shader("flat")
        mesh.data.materials.append(s.emit(s.attribute("paint"), s.attribute("paint", "Alpha")))
        look = pv.Look(style, style["daylight"]["worlds"][key], pv.Way(0), False)
        camera = pv.set_up(style, look, 16)
        scene = bpy.context.scene
        scene.cycles.transparent_max_bounces = 128
        scene.render.resolution_x, scene.render.resolution_y = 400, 400
        camera.data.type, camera.data.ortho_scale = "ORTHO", 9.6
        camera.matrix_world = Matrix.Translation((5, 8.2, 60))
        world = bpy.data.worlds.new("none")
        scene.world = world
        pv.picture(args.out / f"{key}_small.png")


def main():
    parser = argparse.ArgumentParser(prog="preview_screen_places.py")
    parser.add_argument("--out", type=tools.folder, default=asset_config.REPO / "build/screens/places")
    parser.add_argument("--samples", type=int, default=64)
    parser.add_argument("--scale", type=int, default=100, help="percent, for a quick look")
    parser.add_argument("--only", default="w01,w14,small")
    args = parser.parse_args(tools.script_args())
    style, manifest = asset_config.load()
    asset_config.require_blender(manifest)
    args.out.mkdir(parents=True, exist_ok=True)
    for key in args.only.split(","):
        {"w01": village, "w14": paper_town, "small": small}[key](style, args)
        print(f"place: {key}")


if __name__ == "__main__":
    main()
