"""Renders a whole shaft of wall sections as the game's camera sees it, with glass and gems.

    blender --background --factory-startup --python-exit-code 1 \
        --python tools/assets/preview_well.py -- --world w01 --out build/previews

`preview.py` shows one asset by itself, in a plain tube that would hide a wall. This shows the
walls and props at work. It copies the game's wall and gem formulas from shaders/smashwell/
surface_color.glsl (the WALL and GEM parts) and its fog end from lib/render/well/well_scene.dart,
and takes the glass from preview.py. Change them together; test_preview.py compares them. Gems have
no fog and no white rim here.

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
SECTIONS = 10
FILL_LIGHT = (-0.74, 0.66, 0.1)  # The second light, Z up.
GEM_LAMPS = ((0.62, -0.62, 0.48), (-0.75, -0.28, 0.6))  # They light the facets, Z up.
# fogBrightness and _accentInLight in lib/render/well/world_look.dart.
FOG_BRIGHTNESS, ACCENT_IN_LIGHT = 0.4, 0.85
SHADE = "shade"
MODELS = asset_config.REPO / "assets" / "models"


def screen(colour):
    return tuple(preview.shown(asset_config.linear(colour)))


def deep(dark):
    """The colour at the end of the fog, darker than the dark colour. In screen colours."""
    return tuple(FOG_BRIGHTNESS * v for v in screen(dark))


def add_shade(obj, shadow=True):
    """Copies the baked shadow of a model to where game_wall reads it. None counts as open."""
    mesh = obj.data
    if SHADE in mesh.attributes:
        return
    baked = mesh.color_attributes[0] if shadow and mesh.color_attributes else None
    shade = mesh.attributes.new(SHADE, "FLOAT", baked.domain if baked else "POINT")
    for i, item in enumerate(shade.data):
        item.value = mesh.color_attributes[0].data[i].color[0] if baked else 1.0


def game_wall(main, dark, accent, texture=None):
    """The game's walls, all in screen colours. Needs add_shade on the object.

        open = the baked shadow, from 0 in the shade to 1 in the open
        wrap = 0.5 + 0.5 * normal . light
        near = (1 - distance / fog end) squared
        sheen = max(normal . the middle between light and camera, 0) to the power of 4
        fill = max(normal . second light, 0)
        shine = white with 0.85 of the accent
        colour = mix(dark, main, (0.85 * wrap * wrap) * open) * (0.2 + 0.6 * open)
                 + shine * ((0.08 + 0.28 * sheen) * sheen + 0.12 * fill * fill) * open
        colour += (colour - its grey) * 0.35 * near
        colour = mix(deep, colour, near)

    The game has no texture yet. With one, the share of the main colour is multiplied by it."""
    material = bpy.data.materials.new("game wall")
    material.use_nodes = True
    material.use_backface_culling = True
    nodes, links = material.node_tree.nodes, material.node_tree.links
    nodes.clear()
    calculate, vector, dot = preview.node_maths(nodes, links)

    geometry = nodes.new("ShaderNodeNewGeometry")
    normal, light = geometry.outputs["Normal"], tuple(Vector(preview.GAME_LIGHT).normalized())
    shade = nodes.new("ShaderNodeAttribute")
    shade.attribute_name = SHADE
    is_open = shade.outputs["Fac"]
    wrap = calculate("MULTIPLY_ADD", dot(normal, light), 0.5, 0.5)
    near = calculate("SUBTRACT", 1.0, calculate("MINIMUM", calculate(
        "DIVIDE", nodes.new("ShaderNodeCameraData").outputs["View Distance"], FOG_END_M), 1.0))
    near = calculate("MULTIPLY", near, near)
    between = vector("NORMALIZE", vector("ADD", geometry.outputs["Incoming"], light))
    sheen = calculate("POWER", calculate("MAXIMUM", dot(normal, between), 0.0), 4.0)
    fill = calculate("MAXIMUM", dot(normal, FILL_LIGHT), 0.0)

    share = calculate("MULTIPLY", is_open, calculate(
        "MULTIPLY", calculate("MULTIPLY", wrap, wrap), 0.85))
    if texture:
        image = nodes.new("ShaderNodeTexImage")
        image.image = bpy.data.images.load(str(texture))
        image.image.colorspace_settings.name = "Non-Color"
        share = calculate("MULTIPLY", share, image.outputs["Color"])
    first, second = screen(dark), screen(main)
    rgb = vector("MULTIPLY_ADD", vector("SCALE", tuple(b - a for a, b in zip(first, second)),
                                        scale=share), (1.0, 1.0, 1.0), first)
    rgb = vector("SCALE", rgb, scale=calculate("MULTIPLY_ADD", is_open, 0.6, 0.2))
    shine = calculate("MULTIPLY_ADD", calculate("MULTIPLY_ADD", sheen, 0.28, 0.08), sheen,
                      calculate("MULTIPLY", 0.12, calculate("MULTIPLY", fill, fill)))
    warm = tuple(1 + (v - 1) * ACCENT_IN_LIGHT for v in screen(accent))
    rgb = vector("ADD", rgb, vector("SCALE", warm, scale=calculate("MULTIPLY", shine, is_open)))
    # This much of the colour, less this much of its grey.
    more = calculate("MULTIPLY", 0.35, near)
    grey = nodes.new("ShaderNodeCombineXYZ")
    for socket in grey.inputs:
        links.new(calculate("MULTIPLY", dot(rgb, (0.333, 0.333, 0.333)), more), socket)
    rgb = vector("SUBTRACT", vector("SCALE", rgb, scale=calculate("ADD", 1.0, more)),
                 grey.outputs[0])
    end = deep(dark)
    rgb = vector("ADD", vector("SCALE", vector("SUBTRACT", rgb, end), scale=near), end)
    surface = nodes.new("ShaderNodeEmission")
    links.new(rgb, surface.inputs["Color"])
    links.new(surface.outputs[0], nodes.new("ShaderNodeOutputMaterial").inputs[0])
    return material


def heart_of(obj):
    """The middle of the box around a model, and its furthest corner from there. ModelShape in
    lib/render/flame3d/scene_part.dart does the same."""
    corners = [vertex.co for vertex in obj.data.vertices]
    middle = Vector([(min(v[i] for v in corners) + max(v[i] for v in corners)) / 2
                     for i in range(3)])
    return middle, max((v - middle).length for v in corners)


def game_gem(colour, heart, radius):
    """The game's gems, all in screen colours, without fog.

        bent = the line of sight, refracted by the facet with ratio 0.6
        beside = from the bent line to the heart, at a right angle to the line
        glow = max(1 - 9 * (beside / radius) squared, 0)
        cut = beside . the level direction along the facet / (0.006 * distance), from -1 to 1
        tone = 0.16 + 0.55 * max(normal . lamp 1, 0) + 0.4 * max(normal . lamp 2, 0)
               + 0.12 * cut + 0.25 * glow + min(0.005 * distance, 0.2)
        mirrored = 2 * facing * normal - direction to the camera
        aside = the level part of mirrored / max(its length, 0.4)
        flash = smoothstep(0.65, 1, aside.x * (aside.x squared - 3 * aside.y squared))
        colour = mix(0.55 * colour * colour, colour, tone from 0 to 1) + 0.25 * glow cubed
                 + mix(colour, white, 0.6) * 0.55 * flash

    `heart` and `radius` come from heart_of(). The gem may only turn around the vertical."""
    material = bpy.data.materials.new("game gem")
    material.use_nodes = True
    material.use_backface_culling = True
    nodes, links = material.node_tree.nodes, material.node_tree.links
    nodes.clear()
    calculate, vector, dot = preview.node_maths(nodes, links)

    def above(value):
        return calculate("MAXIMUM", value, 0.0)

    def level(value):
        return vector("MULTIPLY", value, (1.0, 1.0, 0.0))

    geometry = nodes.new("ShaderNodeNewGeometry")
    normal, to_camera = geometry.outputs["Normal"], geometry.outputs["Incoming"]
    distance = nodes.new("ShaderNodeCameraData").outputs["View Distance"]
    own = screen(colour)
    facing = dot(normal, to_camera)

    # refract() of GLSL, with the line of sight as minus the direction to the camera.
    inward = calculate("SQRT", calculate("SUBTRACT", 1.0, calculate(
        "MULTIPLY", 0.6 * 0.6, calculate("SUBTRACT", 1.0, calculate("MULTIPLY", facing, facing)))))
    bent = vector("ADD", vector("MULTIPLY", to_camera, (-0.6, -0.6, -0.6)), vector(
        "SCALE", normal, scale=calculate("MULTIPLY_ADD", facing, 0.6,
                                         calculate("MULTIPLY", inward, -1.0))))
    middle = vector("ADD", nodes.new("ShaderNodeObjectInfo").outputs["Location"], tuple(heart))
    to_heart = vector("SUBTRACT", middle, geometry.outputs["Position"])
    beside = vector("SUBTRACT", to_heart, vector("SCALE", bent, scale=dot(to_heart, bent)))
    glow = above(calculate("MULTIPLY_ADD", dot(beside, beside), -9.0 / radius ** 2, 1.0))
    # The shader's (-normal.z, 0, normal.x), in Blender's axes.
    along = vector("CROSS_PRODUCT", (0.0, 0.0, -1.0), normal)
    cut = calculate("DIVIDE", dot(beside, along), calculate("MULTIPLY", 0.006, distance))
    cut = calculate("MINIMUM", calculate("MAXIMUM", cut, -1.0), 1.0)

    tone = calculate("MULTIPLY_ADD", above(dot(normal, GEM_LAMPS[0])), 0.55, 0.16)
    tone = calculate("MULTIPLY_ADD", above(dot(normal, GEM_LAMPS[1])), 0.4, tone)
    tone = calculate("MULTIPLY_ADD", cut, 0.12, tone)
    tone = calculate("MULTIPLY_ADD", glow, 0.25, tone)
    tone = calculate("ADD", tone, calculate("MINIMUM", calculate(
        "MULTIPLY", 0.005, distance), 0.2))
    tone = calculate("MINIMUM", above(tone), 1.0)

    mirrored = level(vector("SUBTRACT", vector("SCALE", normal, scale=calculate(
        "MULTIPLY", 2.0, facing)), to_camera))
    length = calculate("MAXIMUM", calculate("SQRT", dot(mirrored, mirrored)), 0.4)
    first = calculate("DIVIDE", dot(mirrored, (1.0, 0.0, 0.0)), length)
    second = calculate("DIVIDE", dot(mirrored, (0.0, 1.0, 0.0)), length)
    flash = nodes.new("ShaderNodeMapRange")
    flash.interpolation_type = "SMOOTHSTEP"
    links.new(calculate("MULTIPLY", first, calculate(
        "SUBTRACT", calculate("MULTIPLY", first, first),
        calculate("MULTIPLY", 3.0, calculate("MULTIPLY", second, second)))), flash.inputs["Value"])
    flash.inputs["From Min"].default_value, flash.inputs["From Max"].default_value = 0.65, 1.0

    dark = tuple(0.55 * v * v for v in own)
    rgb = vector("MULTIPLY_ADD", vector("SCALE", tuple(b - a for a, b in zip(dark, own)),
                                        scale=tone), (1.0, 1.0, 1.0), dark)
    white = nodes.new("ShaderNodeCombineXYZ")
    for socket in white.inputs:
        links.new(calculate("MULTIPLY", 0.25, calculate("POWER", glow, 3.0)), socket)
    rgb = vector("ADD", rgb, white.outputs[0])
    rgb = vector("ADD", rgb, vector("SCALE", tuple(0.55 * (v + (1 - v) * 0.6) for v in own),
                                    scale=flash.outputs["Result"]))
    surface = nodes.new("ShaderNodeEmission")
    links.new(vector("MINIMUM", rgb, (1.0, 1.0, 1.0)), surface.inputs["Color"])
    links.new(surface.outputs[0], nodes.new("ShaderNodeOutputMaterial").inputs[0])
    return material


def load(path, material, shadow=True):
    """The meshes of one file, taken out of the scene so that copies can be placed."""
    objects, _ = preview.add_asset(path)
    for obj in objects:
        tools.set_material(obj, material)
        add_shade(obj, shadow)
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
        *deep(colours["dark"]), 1)
    bpy.context.scene.world = world

    three = [colours[key] for key in ("main", "dark", "accent")]
    plain = game_wall(*three)
    wall = game_wall(*three, args.dir / f"{args.world}_tex_01.png") if args.texture else plain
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
            models[name] = load(folder / f"{name}.glb", wall, not args.no_shadow)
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
                models[prop] = load(args.dir / f"{prop}.glb", plain, not args.no_shadow)
            put(models[prop], place @ Matrix.Translation((spot["x"], -spot["z"], spot["y"]))
                @ Matrix.Rotation(spot["turn"], 4, "Z"))

    glass = style["glass"]["glass"]
    pane = load(MODELS / "glass_flat_whole.glb",
                preview.game_glass("glass", glass["colour"], glass["opacity"], glass["edgeColour"]))
    for number, depth in enumerate(args.panes):
        put(pane, Matrix.Translation((0, 0, -depth)) @ Matrix.Rotation(number * 0.7, 4, "Z"))
    if not args.no_gems:
        folder = args.dir if (args.dir / "gem_amber_whole.glb").is_file() else MODELS
        gem = load(folder / "gem_amber_whole.glb", plain)
        for obj in gem:
            tools.set_material(obj, game_gem(style["gems"]["amber"]["colour"], *heart_of(obj)))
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
