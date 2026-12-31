"""Shows a land of the turned world as the game places it, from its finished files.

    blender --background --factory-startup --python-exit-code 1 \
        --python tools/assets/preview_land.py -- --world w01 --out build/previews --at 330 1500

--at N ...   metres along the way. One picture of 1080 x 2340 for each, with the place of every ground,
             piece and holder worked out as the game does it (lib/land_place.py).
--sheet      also a sheet with all models and their triangles.
--measure    also measures glass, gems, balls and power-ups in each picture, and stops with an error if
             one breaks a limit of `daylight` in style.json.

Light and haze are those of the finish `scenery` in shaders/smashwell/surface_color.glsl, so change them
together. Sky, glass, gems and balls are drawn as in preview_valley.py: how they look by day after T063.
"""

import argparse
import json
import math
import sys
from dataclasses import replace
from pathlib import Path

import bpy
from mathutils import Matrix, Vector

sys.path.insert(0, str(Path(__file__).resolve().parent / "lib"))
sys.path.insert(0, str(Path(__file__).resolve().parent))
import asset_config  # noqa: E402
import blender_tools as tools  # noqa: E402
import glb  # noqa: E402
import land_facts  # noqa: E402
import land_place  # noqa: E402
import lands  # noqa: E402
import preview_valley as view  # noqa: E402
from nodes import Shader  # noqa: E402

ABOVE_M = 12.0  # From the flight down to the snow: TurnedStyle.metresAbove.
CALM = 0.6  # TurnedStyle.calm.
PANES = (12.5, 27.5, 42.5, 57.5)  # Metres ahead of the camera.
THINGS = ((17.5, -0.95, 1.15, "amber"), (33.0, 1.25, 0.75, "jade"), (47.0, -1.0, -0.6, "star"))
BALL = (6.4, 0.62, -0.78)


class Kit:
    def __init__(self, world, folder, style):
        self.world, self.folder = world, folder
        self.facts = json.loads((folder / f"{world}_{lands.FACTS}.json").read_text(encoding="utf-8"))
        self.meshes, self.counts, self.bytes = {}, {}, {}
        for part in lands.models(world):
            path = folder / f"{world}_{part}.glb"
            model = glb.read(path).parts[0]
            self.meshes[part] = model
            self.counts[part], self.bytes[part] = len(model.triangles), path.stat().st_size
        self.own, self.style = style["daylight"]["worlds"][world], style
        self.materials, self.data = {}, {}

    def places(self):
        def mesh(part):
            return land_place.Mesh(self.meshes[part].points, self.meshes[part].triangles)
        kinds = self.facts["pieces"]
        return land_place.Places([mesh(f"ground_{n:02d}") for n in range(1, self.facts["grounds"] + 1)],
                                 [mesh(kind["model"]) for kind in kinds], kinds,
                                 math.radians(self.own["slope"]), ABOVE_M)

    def material(self, part, way, plain=False):
        """The finish `scenery`. `plain` leaves out the haze, for the sheet."""
        name = land_facts.paint_name(part)
        if (name, plain) in self.materials:
            return self.materials[name, plain]
        s, paints, light = Shader(name), self.facts["paints"][name], self.facts["light"]
        shade, _, slot = s.split(s.attribute("paint"))
        slot = slot * 3.0
        own = s.mix(s.maths("GREATER_THAN", slot, 0.5), paints[0], paints[1])
        own = s.mix(s.maths("GREATER_THAN", slot, 1.5), own, paints[2])
        side, up = (math.radians(self.own["sun"][k]) for k in ("azimuth", "elevation"))
        sun = (math.sin(side) * math.cos(up), math.cos(side) * math.cos(up), math.sin(up))
        direct = s.maths("MAXIMUM", s.dot(s.normal, sun), 0.0)
        above = 0.7 + 0.3 * s.split(s.normal)[2]
        lit = own * shade * (view.display(light["shade"]) * above + view.display(light["sunlight"]) * direct)
        lit = s.vector(*(s.maths("MINIMUM", part_, 1.0) for part_ in s.split(lit)))
        shown = s.mix(s.maths("GREATER_THAN", slot, 2.5), lit, paints[3])
        if not plain:
            back = next((b for b in self.facts["backdrops"] if b["model"] == part), None)
            if back is None:
                haze = s.step(0.0, land_place.HAZE_END_M, s.far)
            else:
                haze = s.mix(s.step(0.05, 0.24, -s.split(s.to_camera)[2]), 1.0, back["leastHaze"])
            ahead = s.dot(s.to_camera, tuple(way.ahead))
            middle = s.maths("EXPONENT", (1.0 - ahead * ahead) * -30.0)
            haze = 1.0 - (1.0 - haze) * (1.0 - CALM * middle)
            shown = s.mix(haze, shown, self.own["haze"]["colour"])
        # The game draws no face from behind.
        self.materials[name, plain] = s.emit(shown, 1.0 - s.is_back)
        return self.materials[name, plain]

    def put(self, part, matrix, way, plain=False):
        """One copy of a model. `matrix` is for its points in the axes of Blender."""
        if (part, plain) not in self.data:
            model = self.meshes[part]
            points = [(x, -z, y) for x, y, z in model.points]
            obj = tools.mesh_object(part, points, model.triangles, smooth=True)
            corners = [i for t in model.triangles for i in t]
            layer = obj.data.color_attributes.new("paint", "FLOAT_COLOR", "CORNER")
            layer.data.foreach_set("color", [v for i in corners for v in model.colours[i]])
            obj.data.normals_split_custom_set([(n[0], -n[2], n[1]) for n in
                                               (model.normals[i] for i in corners)])
            obj.data.materials.append(self.material(part, way, plain))
            self.data[part, plain] = obj.data
            bpy.data.objects.remove(obj)
        obj = bpy.data.objects.new(part, self.data[part, plain])
        obj.matrix_world = matrix
        bpy.context.scene.collection.objects.link(obj)
        return obj


def set_scene(kit, places, way, here):
    """Everything of the land that the game would draw from here. Gives its cost."""
    leaning = way.turn() @ Matrix.Rotation(-math.pi / 2, 4, "X")
    drawn = {"backdrops": [0, 0], "ground": [0, 0], "pieces": [0, 0], "holders": [0, 0]}

    def count(what, part, copies=1):
        drawn[what][0] += 1
        drawn[what][1] += kit.counts[part] * copies
    sway = math.sin(here * math.tau / land_place.SWAY_M)
    for own in kit.facts["backdrops"]:
        kit.put(own["model"], Matrix.Translation(way(here)) @ Matrix.Rotation(own["sway"] * sway, 4, "Z"),
                way)
        count("backdrops", own["model"])
    for number, variant, turned in places.grounds_from(here):
        part = f"ground_{variant + 1:02d}"
        middle = way((number + 0.5) * land_place.GROUND_M, 0, -ABOVE_M)
        kit.put(part, Matrix.Translation(middle) @ leaning
                @ Matrix.Rotation(math.pi if turned else 0.0, 4, "Z"), way)
        count("ground", part)
    for kind, own in enumerate(kit.facts["pieces"]):
        for site in places.pieces_from(here, kind):
            at = way(site["depth"], site["x"], site["foot"] - ABOVE_M)
            kit.put(own["model"], Matrix.Translation(at) @ Matrix.Rotation(site["turn"], 4, "Z")
                    @ Matrix.Scale(site["size"], 4), way)
        count("pieces", own["model"], own["copies"])
    for n, away in enumerate(PANES):
        part = f"hold_{(n + int(here)) % kit.facts['holders'] + 1:02d}"
        kit.put(part, Matrix.Translation(way(here + away)) @ leaning, way)
        count("holders", part)
    return drawn


def label(text, at, size, camera):
    curve = bpy.data.curves.new(text, "FONT")
    curve.body, curve.size, curve.align_x = text, size, "CENTER"
    obj = bpy.data.objects.new(text, curve)
    obj.matrix_world = Matrix.Translation(at) @ camera.matrix_world.to_3x3().to_4x4()
    if "ink" not in bpy.data.materials:
        Shader("ink").emit("#16283C")
    curve.materials.append(bpy.data.materials["ink"])
    bpy.context.scene.collection.objects.link(obj)


def sheet(kit, way, path):
    """All models side by side, from the front and a little above, each as large as its place."""
    scene, camera = bpy.context.scene, bpy.context.scene.camera
    camera.data.type, camera.data.sensor_fit = "ORTHO", "VERTICAL"
    look = Vector((-0.35, 1.0, -0.42)).normalized()
    camera.matrix_world = look.to_track_quat("-Z", "Y").to_matrix().to_4x4()
    right, up = (camera.matrix_world.to_3x3() @ Vector(v) for v in ((1, 0, 0), (0, 1, 0)))
    parts, across = lands.models(kit.world), 4
    rows = math.ceil(len(parts) / across)
    camera.data.ortho_scale = rows
    camera.matrix_world.translation = look * -400
    scene.render.resolution_x, scene.render.resolution_y = 1600, round(1600 * rows / across)
    world = bpy.data.worlds.new("paper")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[0].default_value = (*view.display("#A9C4E0"), 1)
    scene.world = world
    copies = {own["model"]: own["copies"] for own in kit.facts["pieces"]}
    for n, part in enumerate(parts):
        lean = Matrix()
        if part.startswith("ground"):  # Only the middle, from higher up, or its things are too small.
            model, lean = kit.meshes[part], Matrix.Rotation(math.radians(25), 4, "X")
            kit.meshes[part] = replace(model, triangles=[
                t for t in model.triangles if all(abs(model.points[i][0]) < 24 for i in t)])
        used = {i for t in kit.meshes[part].triangles for i in t}
        points = [lean @ Vector((x, -z, y)) for x, y, z in (kit.meshes[part].points[i] for i in used)]
        flat = [(p.dot(right), p.dot(up)) for p in points]
        low, high = ([f(p[k] for p in flat) for k in (0, 1)] for f in (min, max))
        size = min(0.92 / (high[0] - low[0]), 0.80 / (high[1] - low[1]))
        x, y = (n % across) - across / 2 + 0.5, rows / 2 - (n // across) - 0.44
        at = right * (x - size * (low[0] + high[0]) / 2) + up * (y - size * (low[1] + high[1]) / 2)
        kit.put(part, Matrix.Translation(at) @ Matrix.Scale(size, 4) @ lean, way, plain=True)
        name = next((o["name"] for o in kit.facts["pieces"] if o["model"] == part), "")
        many = f" x {copies[part]} = {copies[part] * kit.counts[part]}" if part in copies else ""
        label(f"{part} {name}", right * x + up * (y - 0.475) - look * 200, 0.055, camera)
        label(f"{kit.counts[part]}{many} triangles, {kit.bytes[part] / 1000:.0f} KB",
              right * x + up * (y - 0.535) - look * 200, 0.045, camera)
    view.picture(path)
    print(f"picture: {path}")


def main():
    parser = argparse.ArgumentParser(prog="preview_land.py")
    parser.add_argument("--world", choices=list(lands.LANDS), required=True)
    parser.add_argument("--dir", type=tools.folder, default=asset_config.REPO / "build" / "assets")
    parser.add_argument("--out", type=tools.folder, default=asset_config.REPO / "build" / "previews")
    parser.add_argument("--at", type=float, nargs="*", default=[330, 1500, 3300])
    parser.add_argument("--samples", type=int, default=32)
    parser.add_argument("--scale", type=int, default=100, help="percent, for a quick look")
    parser.add_argument("--sheet", action="store_true")
    parser.add_argument("--empty", action="store_true", help="without panes, gems and ball")
    parser.add_argument("--measure", action="store_true")
    args = parser.parse_args(tools.script_args())
    style, manifest = asset_config.load()
    asset_config.require_blender(manifest)
    args.out.mkdir(parents=True, exist_ok=True)
    kit, faults = Kit(args.world, args.dir, style), []
    way = view.Way(math.radians(kit.own["slope"]))
    places = kit.places()

    def fresh():
        tools.clear_scene()
        kit.materials, kit.data = {}, {}
        look = view.Look(style, kit.own, way, False)
        camera = view.set_up(style, look, args.samples)
        bpy.context.scene.cycles.device = "CPU"  # Others may be measuring on the GPU.
        bpy.context.scene.render.resolution_percentage = args.scale
        return look, camera

    for number, here in enumerate(args.at, 1):
        look, camera = fresh()
        view.stand(camera, way, here)
        look.sky()
        cost = set_scene(kit, places, way, here)
        print(f"at {here:g} m: " + ", ".join(f"{what} {calls} calls {triangles} triangles"
                                             for what, (calls, triangles) in cost.items()))
        if not args.empty:
            glass, rim = look.pane(), (look.rim(), style["daylight"]["play"]["rim"]["widthM"])
            for away in PANES:
                for obj in view.place_model("glass_flat_whole", glass, way, way(here + away)):
                    obj["pane"] = True
            for n, (s, x, u, gem) in enumerate(THINGS):
                view.place_model(f"gem_{gem}_whole", look.gem(style["gems"][gem]["colour"]), way,
                                 way(here + s, x, u), 0.5 + n, -0.5, rim=rim)
            s, x, u = BALL
            view.place_model("item_ball_01", look.ball(), way, way(here + s, x, u))
        path = args.out / f"{args.world}_village_{number}.png"
        view.picture(path)
        print(f"picture: {path}")
        if args.measure:
            view.PANES = tuple(here + away for away in PANES)
            args.look, args.moment = "village", number
            args.moment = number if number != 2 else 20  # 2 is the broken pane of preview_valley.py.
            faults += [f"at {here:g} m, {fault}" for fault in view.measure(style, look, camera, way, here,
                                                                          args)]
    if args.sheet:
        _, camera = fresh()
        sheet(kit, way, args.out / f"{args.world}_parts.png")
    if faults:
        sys.exit("\n".join(f"TOO FAINT: {fault}" for fault in faults))


if __name__ == "__main__":
    main()
