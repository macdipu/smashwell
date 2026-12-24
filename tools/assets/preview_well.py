"""Renders a whole shaft of wall sections as the game's camera sees it, with glass and gems.

    blender --background --factory-startup --python-exit-code 1 \
        --python tools/assets/preview_well.py -- --world w01 --out build/previews

`preview.py` shows one asset by itself, in a plain tube that would hide a wall. This shows the
walls and props at work. It copies the game's wall formula from shaders/smashwell/
surface_color.glsl (the WALL part) and its fog end from lib/render/well/well_scene.dart, and
takes the glass from preview.py. Change them together. Gems and the ball are only roughly right.

Sections are mixed the way the game may mix them: any order, but never the same one twice in
a row, with the turns that lib/walls.py allows. --model test_wall shows the stand-in instead.
"""

import argparse
import json
import math
import random
import sys
from pathlib import Path

import bpy
from mathutils import Matrix, Vector

sys.path[:0] = [str(Path(__file__).resolve().parent), str(Path(__file__).resolve().parent / "lib")]
import asset_config  # noqa: E402
import blender_tools as tools  # noqa: E402
import preview  # noqa: E402
import walls  # noqa: E402

SIZE = (540, 1200)  # The shape of a tall phone screen.
FOG_END_M = 64.0
SECTIONS = 12
LIGHT_LEAST, LIGHT_SHARE = 0.2, 0.65
MODELS = asset_config.REPO / "assets" / "models"


def game_wall(main, dark, texture=None, shade=False):
    """wrap = 0.5 + 0.5 * normal . light, light = 0.2 + 0.65 * wrap * wrap,
    near = 1 - distance / fog end,
    colour = mix(dark, main, light * near * near), all in screen colours.
    The game has no texture yet. With one, light * near * near is multiplied by it, so that the
    far end still fades to exactly the dark colour.

    shade: multiply the light by the baked shadow too, the red channel of the vertex colour."""
    material = bpy.data.materials.new("game wall")
    material.use_nodes = True
    material.use_backface_culling = True
    nodes, links = material.node_tree.nodes, material.node_tree.links
    nodes.clear()

    def calculate(operation, *values):
        node = nodes.new("ShaderNodeMath")
        node.operation = operation
        for value, socket in zip(values, node.inputs):
            if isinstance(value, (int, float)):
                socket.default_value = value
            else:
                links.new(value, socket)
        return node.outputs[0]

    towards = nodes.new("ShaderNodeVectorMath")
    towards.operation = "DOT_PRODUCT"
    links.new(nodes.new("ShaderNodeNewGeometry").outputs["Normal"], towards.inputs[0])
    towards.inputs[1].default_value = Vector(preview.GAME_LIGHT).normalized()
    wrap = calculate("MULTIPLY_ADD", towards.outputs["Value"], 0.5, 0.5)
    light = calculate("MULTIPLY_ADD", calculate("MULTIPLY", wrap, wrap),
                      LIGHT_SHARE, LIGHT_LEAST)
    near = calculate("SUBTRACT", 1.0, calculate("MINIMUM", calculate(
        "DIVIDE", nodes.new("ShaderNodeCameraData").outputs["View Distance"], FOG_END_M), 1.0))
    mixed = nodes.new("ShaderNodeMix")
    mixed.data_type, mixed.clamp_factor = "RGBA", False
    share = calculate("MULTIPLY", light, calculate("MULTIPLY", near, near))
    if texture:
        image = nodes.new("ShaderNodeTexImage")
        image.image = bpy.data.images.load(str(texture))
        image.image.colorspace_settings.name = "Non-Color"
        share = calculate("MULTIPLY", share, image.outputs["Color"])
    if shade:
        baked = nodes.new("ShaderNodeSeparateColor")
        links.new(nodes.new("ShaderNodeVertexColor").outputs["Color"], baked.inputs[0])
        share = calculate("MULTIPLY", share, baked.outputs["Red"])
    links.new(share, mixed.inputs["Factor"])
    mixed.inputs["A"].default_value = (*preview.shown(asset_config.linear(dark)), 1)
    mixed.inputs["B"].default_value = (*preview.shown(asset_config.linear(main)), 1)
    surface = nodes.new("ShaderNodeEmission")
    links.new(mixed.outputs["Result"], surface.inputs["Color"])
    links.new(surface.outputs[0], nodes.new("ShaderNodeOutputMaterial").inputs[0])
    return material


def game_gem(colour, radius):
    """light = 0.55 + 0.45 * max(normal . light, 0), as for glass,
    glow = max(1 - 2.2 * (distance from its middle to the line of sight / radius)^2, 0)^2,
    colour = colour * (0.1 + 0.9 * light + 0.3 * glow) + 0.4 * glow * glow, without fog.
    The GEM part of surface_color.glsl. Only for looking at."""
    material = bpy.data.materials.new("game gem")
    material.use_nodes = True
    nodes, links = material.node_tree.nodes, material.node_tree.links
    nodes.clear()

    def vector(operation, output, *values):
        node = nodes.new("ShaderNodeVectorMath")
        node.operation = operation
        for value, socket in zip(values, node.inputs):
            if isinstance(value, tuple):
                socket.default_value = value
            else:
                links.new(value, socket)
        return node.outputs[output]

    def number(operation, *values):
        node = nodes.new("ShaderNodeMath")
        node.operation = operation
        for value, socket in zip(values, node.inputs):
            if isinstance(value, (int, float)):
                socket.default_value = value
            else:
                links.new(value, socket)
        return node.outputs[0]

    geometry = nodes.new("ShaderNodeNewGeometry")
    light = number("MULTIPLY_ADD", number("MAXIMUM", vector(
        "DOT_PRODUCT", "Value", geometry.outputs["Normal"],
        tuple(Vector(preview.GAME_LIGHT).normalized())), 0.0),
        preview.LIGHT_SHARE, preview.LIGHT_LEAST)
    heart = vector("SUBTRACT", "Vector", nodes.new("ShaderNodeObjectInfo").outputs["Location"],
                   geometry.outputs["Position"])
    beside = vector("LENGTH", "Value", vector("CROSS_PRODUCT", "Vector", heart,
                                               geometry.outputs["Incoming"]))
    glow = number("MAXIMUM", number("MULTIPLY_ADD", number("MULTIPLY", beside, beside),
                                    -2.2 / radius ** 2, 1.0), 0.0)
    glow = number("MULTIPLY", glow, glow)
    strength = number("ADD", number("MULTIPLY_ADD", light, 0.9, 0.1), number("MULTIPLY", glow, 0.3))
    scaled = nodes.new("ShaderNodeVectorMath")
    scaled.operation = "SCALE"
    scaled.inputs[0].default_value = preview.shown(asset_config.linear(colour))
    links.new(strength, scaled.inputs["Scale"])
    white = nodes.new("ShaderNodeCombineXYZ")
    for socket in white.inputs:
        links.new(number("MULTIPLY", number("MULTIPLY", glow, glow), 0.4), socket)
    surface = nodes.new("ShaderNodeEmission")
    links.new(vector("ADD", "Vector", scaled.outputs[0], white.outputs[0]), surface.inputs["Color"])
    links.new(surface.outputs[0], nodes.new("ShaderNodeOutputMaterial").inputs[0])
    return material


def load(path, material):
    """The meshes of one file, taken out of the scene so that copies can be placed.

    material may be a function that is told whether the model has a baked shadow."""
    objects, _ = preview.add_asset(path)
    if callable(material):
        material = material(bool(objects[0].data.color_attributes))
    for obj in objects:
        tools.set_material(obj, material)
        bpy.context.scene.collection.objects.unlink(obj)
    return objects


def put(objects, matrix):
    for obj in objects:
        copy = obj.copy()
        copy.matrix_world = matrix @ obj.matrix_world
        bpy.context.scene.collection.objects.link(copy)


def main():
    parser = argparse.ArgumentParser(prog="preview_well.py")
    parser.add_argument("--world", choices=asset_config.WORLDS, default="w01")
    parser.add_argument("--model", help="one wall model for every section, such as test_wall")
    parser.add_argument("--mix", type=int, default=1, help="seed for the order of the sections")
    parser.add_argument("--order", type=int, nargs="+", help="variants from the top, repeated")
    parser.add_argument("--camera", type=float, default=0.0, help="metres below the first top")
    parser.add_argument("--panes", type=float, nargs="*", default=[10, 20, 30],
                        help="metres from the camera to each whole pane")
    parser.add_argument("--texture", action="store_true", help="also use the world's texture")
    parser.add_argument("--no-shadow", action="store_true",
                        help="leave out the shadow that is baked into the models")
    parser.add_argument("--no-props", action="store_true")
    parser.add_argument("--no-gems", action="store_true")
    parser.add_argument("--look", type=float, default=0.0,
                        help="degrees to look away from straight down, to see a wall better")
    parser.add_argument("--width", type=int, default=SIZE[0], help="of the picture, in pixels")
    parser.add_argument("--name", default="well")
    parser.add_argument("--samples", type=int, default=32)
    parser.add_argument("--dir", type=tools.folder, default=asset_config.REPO / "build" / "assets")
    parser.add_argument("--out", type=tools.folder,
                        default=asset_config.REPO / "build" / "previews")
    args = parser.parse_args(tools.script_args())
    style, manifest = asset_config.load()
    asset_config.require_blender(manifest)
    args.out.mkdir(parents=True, exist_ok=True)

    tools.clear_scene()
    preview.set_up_render(args.samples, see_through=True)
    colours = style["worlds"][args.world]
    world = bpy.data.worlds.new("dark")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[0].default_value = (
        *preview.shown(asset_config.linear(colours["dark"])), 1)
    bpy.context.scene.world = world

    def surface(texture=None):
        made = {}

        def pick(shade):
            shade = shade and not args.no_shadow
            if shade not in made:
                made[shade] = game_wall(colours["main"], colours["dark"], texture, shade)
            return made[shade]
        return pick
    plain = surface()
    wall = surface(args.dir / f"{args.world}_tex_01.png") if args.texture else plain
    height = style["choices"]["wallSectionHeightM"]
    rng, before = random.Random(args.mix), None
    models = {}
    for number in range(SECTIONS):
        if args.model:
            name, turn = args.model, 0
        else:
            variant = (args.order[number % len(args.order)] if args.order else
                       rng.choice([v for v in (1, 2, 3, 4) if v != before]))
            before, name, turn = variant, f"{args.world}_wall_{variant:02d}", (
                number * walls.TWIST_DEGREES + rng.randrange(walls.TURNS) * walls.TURN_DEGREES)
        if name not in models:
            folder = args.dir if (args.dir / f"{name}.glb").is_file() else MODELS
            models[name] = load(folder / f"{name}.glb", wall)
        place = (Matrix.Translation((0, 0, args.camera - (number + 0.5) * height))
                 @ Matrix.Rotation(math.radians(turn), 4, "Z"))
        put(models[name], place)
        spots = args.dir / f"{name}.json"
        if args.no_props or not spots.is_file():
            continue
        for spot in json.loads(spots.read_text(encoding="utf-8"))["propSpots"]:
            prop = f"{args.world}_prop_{rng.randint(1, 3):02d}"
            if not (args.dir / f"{prop}.glb").is_file():
                continue
            if prop not in models:
                models[prop] = load(args.dir / f"{prop}.glb", plain)
            put(models[prop], place @ Matrix.Translation((spot["x"], -spot["z"], spot["y"]))
                @ Matrix.Rotation(spot["turn"], 4, "Z"))

    glass = style["glass"]["glass"]
    pane = load(MODELS / "glass_flat_whole.glb",
                preview.game_glass("glass", glass["colour"], glass["opacity"], glass["edgeColour"]))
    for number, depth in enumerate(args.panes):
        put(pane, Matrix.Translation((0, 0, -depth)) @ Matrix.Rotation(number * 0.7, 4, "Z"))
    if not args.no_gems:
        amber = game_gem(style["gems"]["amber"]["colour"],
                         style["sharedSizes"]["gemRadiusM"]["value"])
        folder = args.dir if (args.dir / "gem_amber_whole.glb").is_file() else MODELS
        gem = load(folder / "gem_amber_whole.glb", amber)
        for x, y, depth, turn in ((-1.4, 0.8, 8, 0.4), (1.5, -0.9, 14, 1.1), (-0.6, -1.7, 24, 0.2),
                                  (1.2, 1.3, 33, 0.8)):
            put(gem, Matrix.Translation((x, y, -depth)) @ Matrix.Rotation(turn, 4, "Z"))

    camera = preview.add_camera()
    camera.rotation_euler.x = math.radians(args.look)
    camera.data.sensor_fit, camera.data.lens_unit = "VERTICAL", "FOV"
    camera.data.angle = math.radians(style["sharedSizes"]["verticalFovDegrees"]["value"])
    camera.data.clip_start, camera.data.clip_end = 0.05, 200
    preview.render(args.out / f"{args.name}.png",
                   (args.width, round(args.width * SIZE[1] / SIZE[0])))


if __name__ == "__main__":
    main()
