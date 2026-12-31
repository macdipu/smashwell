"""Draws gems and power-ups as the game's camera sees them, in front of an open world.

    blender --background --factory-startup --python-exit-code 1 \
        --python tools/assets/preview_gems.py -- --world w02 --out build/previews

preview.py shows one asset in its own light. This shows them side by side, in the game's gem and
matte light, to judge whether they can be told apart. Writes two pictures:

gems_play_<world>.png: a row for each of --distances. On the left the pixels of a screen 1080 wide,
on the right the same pixels enlarged. Each row has the whole gems and the power-ups at two turns.

gems_break_<world>.png: the whole gem, then its pieces in place, and flying 0.1 and 0.3 s after the
hit. Nothing in lib/render draws broken gems yet, so this motion is only like that of
flying_shards.dart.

The background is not the real kit: it has the ground colours and the glowing spots of the world,
at the light that docs/style-old.md allows. Fog is left out, because it starts at 34 m.
"""

import argparse
import math
import random
import sys
from pathlib import Path

import bpy
import numpy as np
from mathutils import Euler, Matrix, Vector

sys.path[:0] = [str(Path(__file__).resolve().parent), str(Path(__file__).resolve().parent / "lib")]
import asset_config  # noqa: E402
import blender_tools as tools  # noqa: E402
import looks  # noqa: E402
import png  # noqa: E402
import preview  # noqa: E402
import preview_well  # noqa: E402

SCREEN = (1080, 2340)
SPREAD_M = 1.15  # Between neighbours in a row.
RIM_M = 0.06  # _rimWidth in lib/render/well/world_look.dart.
ROCK = 0.6  # The most a power-up leans, from _drawPowerUps in lib/render/well/well_scene.dart.
ENLARGED_WIDTH = 1080
GROUND_BEHIND_M = 12.0
MODELS = asset_config.REPO / "assets" / "models"
GEMS = [f"gem_{kind}_whole" for kind in asset_config.GEMS]
POWER_UPS = [f"item_{kind}_01" for kind in asset_config.ITEMS if kind != "ball"]


def flat(name, colour):
    """A plain colour, whatever the light. preview.unlit wants it linear."""
    return preview.unlit(name, asset_config.linear(colour))


def matte(colour):
    """The game's matte finish: colour * (0.55 + 0.45 * max(normal . light, 0))."""
    material = bpy.data.materials.new("game matte")
    material.use_nodes = True
    material.use_backface_culling = True
    nodes, links = material.node_tree.nodes, material.node_tree.links
    nodes.clear()
    calculate, vector, dot = preview.node_maths(nodes, links)
    normal = nodes.new("ShaderNodeNewGeometry").outputs["Normal"]
    light = calculate("MAXIMUM", dot(normal, tuple(Vector(preview.GAME_LIGHT).normalized())), 0.0)
    light = calculate("MULTIPLY_ADD", light, preview.LIGHT_SHARE, preview.LIGHT_LEAST)
    surface = nodes.new("ShaderNodeEmission")
    links.new(vector("SCALE", preview_well.screen(colour), scale=light), surface.inputs["Color"])
    links.new(surface.outputs[0], nodes.new("ShaderNodeOutputMaterial").inputs[0])
    return material


def find(folder, name):
    path = folder / f"{name}.glb"
    return path if path.is_file() else MODELS / f"{name}.glb"


def load(folder, name, style, rim):
    """The parts of a model in the light of the game, taken out of the scene."""
    objects, _ = preview.add_asset(find(folder, name))
    group, kind = name.split("_")[:2]
    result = []
    for obj in objects:
        middle, radius = preview_well.heart_of(obj)
        colour = asset_config.material_values(style, name)["colour"]
        tools.set_material(obj, preview_well.game_gem(colour, middle, radius) if group == "gem"
                           else matte(colour))
        bpy.context.scene.collection.objects.unlink(obj)
        result.append((obj, None))
        if group == "gem" and kind == rim:  # The inside of a larger copy, as _drawRim does it.
            edge = obj.copy()
            edge.data = obj.data.copy()
            grow = Matrix.Translation(middle) @ Matrix.Scale(1 + RIM_M / radius, 4)
            edge.data.transform(grow @ Matrix.Translation(-middle))
            edge.data.flip_normals()
            tools.set_material(edge, flat("rim", style["gemRim"]["colour"]))
            edge.active_material.use_backface_culling = True
            result.append((edge, obj))
    return result


def put(parts, matrix):
    for obj, _ in parts:
        copy = obj.copy()
        copy.matrix_world = matrix @ obj.matrix_world
        bpy.context.scene.collection.objects.link(copy)


def fly(parts, matrix, seconds):
    """The pieces some time after a hit from above, moving apart and spinning."""
    for number, (obj, of) in enumerate(parts):
        if of:
            continue  # A rim on every piece would hide them.
        at, mix = obj.matrix_world.translation, (number * 0.618034) % 1
        away = Vector((at.x, at.y, 0)).normalized() * seconds
        down = Vector((0, 0, -(1.5 * seconds + 4.9 * seconds ** 2)))
        spin = Euler(((2 + 3 * mix) * (1 if number % 2 else -1) * seconds * 1.5,
                      (1.5 - 3 * mix) * seconds * 2, (1 - 2 * mix) * seconds)).to_matrix().to_4x4()
        put([(obj, None)], matrix @ Matrix.Translation(away + down + at) @ spin
            @ Matrix.Translation(-at))


def background(style, world, depth, wide):
    """The ground in its two colours, and spots of light on it."""
    rng = random.Random(3)
    ground = tools.mesh_object("ground", [(x * 60, y * 60, -depth - 1) for x, y in (
        (-1, -1), (1, -1), (1, 1), (-1, 1))], [(0, 1, 2, 3)])
    tools.set_material(ground, flat("ground", world["groundColour"]))

    def patch(x, y, size, up, material):
        turn, sides = rng.uniform(0, 6), rng.choice((5, 6, 7))
        points = [(x + size * math.cos(turn + math.tau * i / sides),
                   y + size * math.sin(turn + math.tau * i / sides), up) for i in range(sides)]
        tools.set_material(tools.mesh_object("patch", points, [tuple(range(sides))]), material)
    second = flat("second", world["groundColour2"])
    large = flat("large", looks.glow_seen(style, world["light"]))
    small = flat("small", looks.glow_seen(style, world["light"], True))
    for number in range(26):
        patch(rng.uniform(-wide, wide), rng.uniform(-wide / 3, wide / 3),
              rng.uniform(0.6, 2), -depth - 0.9 + number * 0.001,
              large if number % 5 == 0 else second)
    for _ in range(46):
        patch(rng.uniform(-wide, wide), rng.uniform(-wide / 3, wide / 3),
              rng.uniform(0.12, 0.3), -depth - 0.8, small)


def add_camera(style):
    result = preview.add_camera()
    result.data.sensor_fit, result.data.lens_unit = "VERTICAL", "FOV"
    result.data.angle = math.radians(style["sharedSizes"]["verticalFovDegrees"]["value"])
    result.data.clip_start, result.data.clip_end = 0.05, 300


def render(path, wide, high):
    """The middle of the screen, wide x high pixels, as rows from the top down."""
    settings = bpy.context.scene.render
    settings.use_border = settings.use_crop_to_border = True
    settings.border_min_x, settings.border_max_x = (0.5 + side * wide / SCREEN[0] / 2
                                                    for side in (-1, 1))
    settings.border_min_y, settings.border_max_y = (0.5 + side * high / SCREEN[1] / 2
                                                    for side in (-1, 1))
    preview.render(path, SCREEN)
    image = bpy.data.images.load(str(path))
    image.colorspace_settings.name = "Non-Color"
    values = np.array(image.pixels[:]).reshape(image.size[1], image.size[0], -1)
    bpy.data.images.remove(image)
    return np.round(values[::-1, :, :3] * 255).astype(np.uint8)


def scene(style, samples):
    tools.clear_scene()
    preview.set_up_render(samples, see_through=True)
    add_camera(style)


def pixels(metres, distance, style):
    angle = math.radians(style["sharedSizes"]["verticalFovDegrees"]["value"])
    return metres / distance * SCREEN[1] / 2 / math.tan(angle / 2)


def enlarge(image, times):
    return image.repeat(times, axis=0).repeat(times, axis=1)


def stack(rows, path, gap=8):
    wide = max(row.shape[1] for row in rows)
    high = sum(row.shape[0] + gap for row in rows) + gap
    whole = np.full((high, wide + 2 * gap, 3), 24, np.uint8)
    at = gap
    for row in rows:
        whole[at:at + row.shape[0], gap:gap + row.shape[1]] = row
        at += row.shape[0] + gap
    png.write_colour(path, whole)
    print(f"Wrote {path}")


def play_picture(args, style, world, rim, folder):
    names, rows = [*GEMS, *POWER_UPS], []
    names = [name for name in names if find(args.dir, name).is_file()]
    for distance in args.distances:
        scene(style, args.samples)
        models = {name: load(args.dir, name, style, rim) for name in names}
        span = SPREAD_M * len(names)
        background(style, world, distance + GROUND_BEHIND_M, 2.5 * span)
        for line, (turn, lean) in enumerate(((0.35, 0.0), (1.25, ROCK))):
            for number, name in enumerate(names):
                turned = (Matrix.Rotation(lean, 4, "X") if name in POWER_UPS
                          else Matrix.Rotation(turn + number, 4, "Z"))
                put(models[name], Matrix.Translation((
                    (number + 0.5) * SPREAD_M - span / 2, (0.5 - line) * SPREAD_M, -distance))
                    @ turned)
        wide = round(pixels(span, distance, style))
        high = round(pixels(2 * SPREAD_M, distance, style))
        part = render(folder / "part.png", wide, high)
        times = max(1, ENLARGED_WIDTH // part.shape[1])
        big = enlarge(part, times)
        row = np.full((big.shape[0], big.shape[1] + (part.shape[1] + 8 if times > 1 else 0), 3),
                      24, np.uint8)
        row[:, -big.shape[1]:] = big
        if times > 1:
            row[:part.shape[0], :part.shape[1]] = part
        rows.append(row)
    stack(rows, args.out / f"gems_play_{args.world}.png")


def break_picture(args, style, world, rim, folder):
    rows = []
    for kind in asset_config.GEMS:
        if not find(args.dir, f"gem_{kind}_break").is_file():
            continue
        distance = 10.0  # The row then just fits on the screen.
        scene(style, args.samples)
        whole, broken = (load(args.dir, f"gem_{kind}_{state}", style, rim if state == "whole"
                              else None) for state in ("whole", "break"))
        background(style, world, distance + GROUND_BEHIND_M, 20)
        for number in range(4):
            place = Matrix.Translation(((number - 1.5) * 1.7, 0, -distance))
            if number == 0:
                put(whole, place)
            else:
                fly(broken, place, (0, 0.1, 0.3)[number - 1])
        rows.append(render(folder / "part.png", 1080, round(pixels(1.9, distance, style))))
    if rows:
        stack(rows, args.out / f"gems_break_{args.world}.png")


def main():
    parser = argparse.ArgumentParser(prog="preview_gems.py")
    parser.add_argument("--world", choices=asset_config.WORLDS, default="w02")
    parser.add_argument("--distances", type=float, nargs="+", default=[10, 20, 35])
    parser.add_argument("--samples", type=int, default=16)
    parser.add_argument("--dir", type=tools.folder, default=asset_config.REPO / "build" / "assets")
    parser.add_argument("--out", type=tools.folder,
                        default=asset_config.REPO / "build" / "previews")
    args = parser.parse_args(tools.script_args())
    style, manifest = asset_config.load()
    asset_config.require_blender(manifest)
    if min(args.distances) < 10:
        parser.error("--distances must be at least 10, or a row is wider than the screen")
    args.out.mkdir(parents=True, exist_ok=True)
    world = style["openWorlds"]["worlds"][args.world]
    rim = looks.open_rim(style, world)
    play_picture(args, style, world, rim, args.out)
    break_picture(args, style, world, rim, args.out)
    (args.out / "part.png").unlink()


if __name__ == "__main__":
    main()
