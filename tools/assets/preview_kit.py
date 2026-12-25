"""Draws the kit of an open world: each model, and the view of the player with everything in it.

    blender --background --factory-startup --python-exit-code 1 \
        --python tools/assets/preview_kit.py -- --world w02 --compare docs/handoff/kit02

Writes kit_<model>.png for each model: from above as the player sees it, from the side and from
behind, kit_<world>_home.png, and kit_<world>_play.png: three moments of a fall. With --compare each
picture also has the same views of the models in another folder, below or on the right.

The light is that of kit_render.py, which is only like that of the game. Judge size, outline and
triangles here, and the finished look in the engine.
"""

import argparse
import math
import random
import sys
from pathlib import Path

import bpy
import numpy as np
from mathutils import Matrix, Vector

sys.path[:0] = [str(Path(__file__).resolve().parent), str(Path(__file__).resolve().parent / "lib")]
import asset_config  # noqa: E402
import blender_tools as tools  # noqa: E402
import kit_render  # noqa: E402
import kit_rules  # noqa: E402
import kits  # noqa: E402
import looks  # noqa: E402
import preview  # noqa: E402
import preview_gems  # noqa: E402

VIEWS = {"above": (20, 78), "side": (30, 14), "other side": (205, 30)}  # Turn and height, degrees.
SIZE = 620
PLAY = (600, 1300)
FREE_M = 3.35  # Nothing but a frame comes nearer to the middle.
PANES = (4.0, 11.0, 21.0, 33.0, 46.0)  # Metres below the camera.


def pixels_of(path, size):
    preview.render(path, size)
    return np.round(kit_rules.read_picture(path) * 255).astype(np.uint8)


def beside(images, gap=8):
    high = max(i.shape[0] for i in images)
    row = np.full((high, sum(i.shape[1] + gap for i in images) - gap, 3), 24, np.uint8)
    at = 0
    for image in images:
        row[:image.shape[0], at:at + image.shape[1]] = image
        at += image.shape[1] + gap
    return row


def set_haze(style, world):
    scene = bpy.context.scene
    scene.world = bpy.data.worlds.new("haze")
    scene.world.use_nodes = True
    haze = kit_render.screen(style["openWorlds"]["worlds"][world]["haze"])
    scene.world.node_tree.nodes["Background"].inputs[0].default_value = (*haze, 1)


def model_views(folder, name, style, args, frame_of):
    """The model from VIEWS. `frame_of` is the middle and radius to look at, the same for both."""
    images = []
    tools.clear_scene()
    preview.set_up_render(args.samples, see_through=True)
    world = args.world
    set_haze(style, world)
    ground = "ground" in name
    kit_render.put(kit_render.load(folder / f"{name}.glb"),
                   kit_render.surface(style, world, name, over=400 if ground else 200), Matrix())
    camera = preview.add_camera()
    camera.data.lens_unit, camera.data.angle = "FOV", math.radians(30)
    middle, radius = frame_of
    away = 0.92 * radius / math.sin(math.radians(15))
    camera.data.clip_start, camera.data.clip_end = away / 100, away * 10
    for turn, height in VIEWS.values():
        turn, height = math.radians(turn), math.radians(height)
        way = Vector((math.sin(turn) * math.cos(height), -math.cos(turn) * math.cos(height),
                      math.sin(height)))
        camera.location = middle + way * away
        camera.rotation_euler = (-way).to_track_quat("-Z", "Y").to_euler()
        images.append(pixels_of(args.out / "part.png", (SIZE, SIZE)))
    return beside(images)


def around(path):
    points = [Vector((x, -z, y)) for x, y, z in kit_render.glb.read(path).parts[0].points]
    low, high = (Vector(pick(p[k] for p in points) for k in range(3)) for pick in (min, max))
    middle = (low + high) / 2
    return middle, max((p - middle).length for p in points)


def outside(mesh, turn, direction):
    """The nearest place in this direction from the axis where nothing is within FREE_M."""
    spin = Matrix.Rotation(turn, 4, "Z")
    points = [spin @ v.co for v in mesh.vertices]
    away = 3.4
    while min(math.hypot(p.x + away * direction[0], p.y + away * direction[1])
              for p in points) < FREE_M:
        away += 0.1
    return away


def play_view(folder, style, args, moment):
    """What the player sees `moment` metres down. Everything is placed by its number, so that two
    folders give the same picture with other models."""
    tools.clear_scene()
    preview.set_up_render(args.samples, see_through=True)
    world, own = args.world, style["openWorlds"]["worlds"][args.world]
    set_haze(style, world)
    preview_gems.add_camera(style)
    bpy.context.scene.camera.data.clip_end = 900
    names = kits.models(world)
    meshes = {part: kit_render.load(folder / f"{world}_{part}.glb") for part in names}
    looks_of = {part: kit_render.surface(style, world, f"{world}_{part}") for part in names}

    def put(part, matrix):
        kit_render.put(meshes[part], looks_of[part], matrix)
    put("ground_01", Matrix.Translation((0, 0, -300 + moment / 3)) @ Matrix.Rotation(0.6, 4, "Z"))
    marks, things = ([p for p in names if p.startswith(kind)] for kind in ("mark", "thing"))
    first = int(moment // 12)
    for number in range(first - 2, first + 6):
        for side in (0, 1):
            rng = random.Random(number * 2 + side)
            goes_on = side == 0
            part = marks[0] if goes_on else marks[1 + number % (len(marks) - 1)]
            if goes_on and number % 2:
                continue
            place = math.radians(118) if goes_on else math.radians(-60 + 50 * (number % 3))
            turn = 1.9 if goes_on else rng.uniform(0, math.tau)
            way = (math.cos(place), math.sin(place))
            away = outside(meshes[part], turn, way) + rng.uniform(0, 0 if goes_on else 1.5)
            put(part, Matrix.Translation((way[0] * away, way[1] * away,
                                          moment - 24 - number * 12)) @ Matrix.Rotation(turn, 4, "Z"))
    for number in range(int(moment // 2.4), int(moment // 2.4) + 26):
        rng = random.Random(1000 + number)
        part, turn, place = things[number % len(things)], rng.uniform(0, 6.28), number * 2.4
        way = (math.cos(place), math.sin(place))
        away = outside(meshes[part], turn, way) + rng.uniform(0.2, 3.2)
        put(part, Matrix.Translation((way[0] * away, way[1] * away, moment - 4 - number * 2.4))
            @ Matrix.Rotation(turn, 4, "Z"))
    glass = preview.game_glass("glass", style["glass"]["glass"]["colour"],
                               style["glass"]["glass"]["opacity"],
                               style["glass"]["glass"]["edgeColour"])
    pane = preview.add_asset(preview_gems.find(folder, "glass_flat_whole"))[0][0]
    pane.location.z = -PANES[0]
    tools.set_material(pane, glass)
    for number, distance in enumerate(PANES):
        put("frame_01", Matrix.Translation((0, 0, -distance))
            @ Matrix.Rotation(1.2 + 2.1 * number + moment, 4, "Z"))
        if number:
            copy = pane.copy()
            copy.location.z = -distance
            bpy.context.scene.collection.objects.link(copy)
    rim = looks.open_rim(style, own)
    for number, (name, x, y, distance) in enumerate((
            ("gem_jade_whole", 1.5, 0.5, 7), ("gem_star_whole", -1.4, 1.2, 9),
            ("gem_amber_whole", -1.7, -1.6, 7.5), ("gem_jade_whole", -0.6, 0.6, 17),
            ("gem_amber_whole", 0.9, -0.8, 19), ("gem_star_whole", 1.2, 1.2, 28))):
        preview_gems.put(preview_gems.load(folder, name, style, rim),
                         Matrix.Translation((x, y, -distance)) @ Matrix.Rotation(number, 4, "Z"))
    second = preview_gems.flat("second", looks.glow_seen(style, own["second"], True))
    rng = random.Random(5)
    for _ in range(26):
        far, angle = rng.uniform(3.4, 9), rng.uniform(0, math.tau)
        bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=1, radius=0.04, location=(
            far * math.cos(angle), far * math.sin(angle), -rng.uniform(6, 40)))
        tools.set_material(bpy.context.object, second)
    return pixels_of(args.out / "part.png", PLAY)


def main():
    parser = argparse.ArgumentParser(prog="preview_kit.py")
    parser.add_argument("--world", required=True, choices=list(kits.KITS))
    parser.add_argument("--parts", nargs="*", help="such as mark_01, home or play, all if left out")
    parser.add_argument("--moments", type=float, nargs="+", default=[45, 61, 380])
    parser.add_argument("--compare", type=tools.folder)
    parser.add_argument("--samples", type=int, default=16)
    parser.add_argument("--dir", type=tools.folder, default=asset_config.REPO / "build" / "assets")
    parser.add_argument("--out", type=tools.folder,
                        default=asset_config.REPO / "build" / "previews")
    args = parser.parse_args(tools.script_args())
    style, manifest = asset_config.load()
    asset_config.require_blender(manifest)
    args.out.mkdir(parents=True, exist_ok=True)
    folders = [args.dir, *([args.compare] if args.compare else [])]
    for part in args.parts or [*kits.models(args.world), "home", "play"]:
        if part == "play":
            rows = [beside([play_view(folder, style, args, moment) for moment in args.moments])
                    for folder in folders]
            preview_gems.stack(rows, args.out / f"kit_{args.world}_play.png")
            continue
        if part == "home":  # At half its size, the one to compare on the right.
            whole = [kit_rules.read_picture(folder / f"{args.world}_{kits.HOME}.webp")
                     for folder in folders]
            half = [(p[::2, ::2] + p[1::2, ::2] + p[::2, 1::2] + p[1::2, 1::2]) / 4 for p in whole]
            preview_gems.stack([beside([np.round(p * 255).astype(np.uint8) for p in half])],
                               args.out / f"kit_{args.world}_home.png")
            continue
        name = f"{args.world}_{part}"
        seen = around(folders[-1] / f"{name}.glb")
        preview_gems.stack([model_views(folder, name, style, args, seen) for folder in folders],
                           args.out / f"kit_{name}.png")
    (args.out / "part.png").unlink(missing_ok=True)


if __name__ == "__main__":
    main()
