"""Renders 5 images of each named asset: 4 angles, and one inside the shaft.

    blender --background --factory-startup --python-exit-code 1 \
        --python tools/assets/preview.py -- gem_amber_whole item_ball_01 --world w01

Output: build/previews/<name>_1_front.png, _2_side, _3_top, _4_below, _5_shaft_<world>.

The 4 angles show a square in the corner with the exact colour from style.json. The script
measures it in the saved image, and the wall colour too, and fails if either is off. The
brightest lit face of a dull asset matches the square. See-through assets look paler,
because the grey background shows through.

A see-through asset is drawn the way the game draws it: `game_glass` copies the formula in
shaders/smashwell/ (the GLASS part of surface_color.glsl, and surfaceDetail in vertex_inputs.glsl),
with only its near side drawn. Fog is left out, because it starts beyond the asset. Change both
together; test_preview.py compares them. The GLB itself has one plain material.

The shaft view looks straight down, as the game does. Its walls are unlit, so they show the
world's main colour exactly, with thin dark rings to judge glass against. A see-through
asset gets an amber ball 4 m behind it.
"""

import argparse
import math
import re
import sys
from pathlib import Path

import bpy
from mathutils import Vector

sys.path.insert(0, str(Path(__file__).resolve().parent / "lib"))
import asset_config  # noqa: E402
import blender_tools as tools  # noqa: E402

ANGLES = {"1_front": (0, 10), "2_side": (60, 30), "3_top": (0, 89.9), "4_below": (30, -40)}
ANGLE_SIZE = (480, 480)
SHAFT_SIZE = (540, 960)
SAMPLES = 32
BACKGROUND = "#55595E"
# 2.5 s of falling in world 1, the shortest time an obstacle is in view (rule R1).
SHAFT_DISTANCE_M = 10.0
SHAFT_DEPTH_M = 60.0
RING_EVERY_M = 1.5
SMALL_ASSET_OFFSET_M = 1.2  # Small assets sit beside the centre line, as gems do.
MARKER_BEHIND_M = 4.0
# The game's glass, used by game_glass.
GAME_LIGHT = (0.3, -0.3, 0.9)  # lightDirection in lib/render/flame3d/scene_batch.dart, Z up.
LIGHT_LEAST, LIGHT_SHARE = 0.55, 0.45
SLANT_LEAST, SLANT_SHARE = 0.25, 0.6
STRIPE_TOWARDS = (0.8, -0.6, 0.0)  # The shader's x and z, in Blender's x and y.
STRIPE_ALONG = (-0.6, -0.8, 0.0)
STRIPES = ((0.24, 14.0, 1.0), (0.36, 50.0, 0.6))  # Where, how sharp, how strong.
STRIPE_STRENGTH = 0.2
EDGE_BELOW = 0.99  # A face is an edge if its normal in the model points up or down less than this.
EDGE_HIGH_M = 0.025  # Of a bevel, and of a side below it, in all but thick glass.
EDGE_INSIDE = (0.3, 0.62, 0.72)
MIXED = ("mech_button_01",)  # Models with a glass part among solid ones.


def set_up_render(samples, see_through):
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_EEVEE_NEXT"
    scene.eevee.taa_render_samples = samples
    scene.eevee.use_raytracing = False
    scene.eevee.use_fast_gi = False
    # Blender's default view transform (AgX) dulls colours. Standard keeps them exact.
    # Raw does too, with the colours from shown(). See-through assets need it, because games
    # blend finished screen colours. Blender's own blending makes pale glass look too strong.
    scene.display_settings.display_device = "sRGB"
    scene.view_settings.view_transform = "Raw" if see_through else "Standard"
    scene.view_settings.look = "None"
    scene.view_settings.exposure, scene.view_settings.gamma = 0, 1
    scene.render.dither_intensity = 0
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGB"


def shown(colour):
    """Converts a linear colour to what the current view transform needs."""
    if bpy.context.scene.view_settings.view_transform != "Raw":
        return tuple(colour)
    return tuple(v * 12.92 if v <= 0.0031308 else 1.055 * v ** (1 / 2.4) - 0.055 for v in colour)


def set_up_light(glow, towards):
    """Light from the surroundings, stronger from above, plus a sun shining along `towards`.

    A dull face turned to the light gets about 1.0 in total with its own glow, so it shows
    its true colour and other faces are darker.
    """
    world = bpy.data.worlds.new("preview")
    bpy.context.scene.world = world
    world.use_nodes = True
    nodes, links = world.node_tree.nodes, world.node_tree.links
    nodes.clear()
    coordinates = nodes.new("ShaderNodeTexCoord")
    split = nodes.new("ShaderNodeSeparateXYZ")
    height = nodes.new("ShaderNodeMapRange")
    height.inputs["From Min"].default_value = -1
    height.inputs["To Min"].default_value = 0.25 * (1 - glow)
    height.inputs["To Max"].default_value = 0.85 * (1 - glow)
    light, backdrop = nodes.new("ShaderNodeBackground"), nodes.new("ShaderNodeBackground")
    backdrop.inputs["Color"].default_value = (*shown(asset_config.linear(BACKGROUND)), 1)
    path, mix = nodes.new("ShaderNodeLightPath"), nodes.new("ShaderNodeMixShader")
    links.new(coordinates.outputs["Generated"], split.inputs[0])
    links.new(split.outputs["Z"], height.inputs["Value"])
    links.new(height.outputs[0], light.inputs["Color"])
    links.new(path.outputs["Is Camera Ray"], mix.inputs[0])
    links.new(light.outputs[0], mix.inputs[1])
    links.new(backdrop.outputs[0], mix.inputs[2])
    links.new(mix.outputs[0], nodes.new("ShaderNodeOutputWorld").inputs[0])

    sun = bpy.data.lights.new("sun", "SUN")
    sun.energy = 0.3 * math.pi * (1 - glow)
    sun.angle = math.radians(10)
    obj = bpy.data.objects.new("sun", sun)
    obj.rotation_euler = Vector(towards).to_track_quat("-Z", "Y").to_euler()
    bpy.context.scene.collection.objects.link(obj)


def unlit(name, colour):
    """A material that shows the linear colour exactly, whatever the light."""
    material = bpy.data.materials.new(name)
    material.use_nodes = True
    nodes = material.node_tree.nodes
    nodes.clear()
    emission = nodes.new("ShaderNodeEmission")
    emission.inputs["Color"].default_value = (*shown(colour), 1)
    material.node_tree.links.new(emission.outputs[0],
                                 nodes.new("ShaderNodeOutputMaterial").inputs[0])
    return material


def node_maths(nodes, links):
    """Functions that add nodes for numbers, for vectors, and for the dot product of two."""
    def join(node, values):
        for value, socket in zip(values, node.inputs):
            if isinstance(value, (int, float, tuple)):
                socket.default_value = value
            else:
                links.new(value, socket)

    def calculate(operation, *values):
        node = nodes.new("ShaderNodeMath")
        node.operation = operation
        join(node, values)
        return node.outputs[0]

    def vector(operation, *values, scale=None):
        node = nodes.new("ShaderNodeVectorMath")
        node.operation = operation
        join(node, values)
        if scale is not None:
            links.new(scale, node.inputs["Scale"])
        return node.outputs["Vector"]

    def dot(first, second):
        node = nodes.new("ShaderNodeVectorMath")
        node.operation = "DOT_PRODUCT"
        join(node, (first, second))
        return node.outputs["Value"]

    return calculate, vector, dot


def game_glass(name, colour, opacity, edge_colour, high=EDGE_HIGH_M, deep=EDGE_HIGH_M,
               edges=True):
    """The game's own glass, only for looking at. Needs the Raw view, which blends as games do.

    edges=False is glass whose look has no edgeStrength: `edge` below is then 0 everywhere. A round
    thing needs it, or all of it would count as an edge.

        light = 0.55 + 0.45 * max(normal . light, 0), with the normal turned to the camera
        far = distance * 0.1 - 0.4, from 0 to 1
        outer = min(distance from the middle of the shaft squared / 5.8, 1)
        opacity = opacity * mix(1.05, 0.1 + 1.02 * outer * outer, far)
        colour = colour * light * mix(white, (0.75, 0.9, 1), far)
        slant = 1 - facing, where facing = normal . direction to the camera
        mirrored = 2 * facing * normal - direction to the camera
        across, along = mirrored . the direction across the stripes, and along them
        stripe = (max(1 - |across - 0.24| * 14, 0) + 0.6 * max(1 - |across - 0.36| * 50, 0))
                 * max(1 - 1.6 * along * along, 0)
        shine = slant * (0.25 + 0.6 * slant)
        colour = mix(colour, edge colour, shine), opacity = mix(opacity, 1, shine)

        edge = 1 if |model normal . up| < 0.99, otherwise 0
        band = min(|model height| / 0.025, 1) at each corner, and even between corners. So it runs
               from 0 at the foot of the bevel, at height 0, to 1 at the flat glass on both sides.
               `high` and `deep` say how far that is, up and down.
        line = max(smoothstep(0.5, 0.75, band), 0.6 * max(1 - 4 * band, 0)),
               then mix(line, 1, (distance - 4) / 8)
        On an edge, colour = mix(own colour * (0.3, 0.62, 0.72) * light, edge colour, line)
                and opacity = 0.65 + 0.35 * line
        added after blending = edge colour * 0.2 * stripe * (1 - edge)

    Only faces turned to the camera are drawn, as SceneBatch does for glass.

    The model normal and height are those before the object turns, so a shard keeps its edges as
    it spins. The middle of the shaft is the world's own Z axis.
    """
    material = bpy.data.materials.new(name)
    material.use_nodes = True
    material.surface_render_method = "BLENDED"
    material.use_transparency_overlap = True  # A far shard shows through a near one.
    material.use_backface_culling = True
    nodes, links = material.node_tree.nodes, material.node_tree.links
    nodes.clear()
    calculate, vector, dot = node_maths(nodes, links)

    def mix(first, second, share):
        return calculate("MULTIPLY_ADD", share, calculate("SUBTRACT", second, first), first)

    def above(value):
        return calculate("MAXIMUM", value, 0.0)

    # This normal is already turned to the camera.
    geometry = nodes.new("ShaderNodeNewGeometry")
    normal, to_camera = geometry.outputs["Normal"], geometry.outputs["Incoming"]
    distance = nodes.new("ShaderNodeCameraData").outputs["View Distance"]
    model = nodes.new("ShaderNodeTexCoord")
    own = shown(asset_config.linear(colour))
    white = shown(asset_config.linear(edge_colour))
    light = calculate("MULTIPLY_ADD", above(dot(normal, tuple(Vector(GAME_LIGHT).normalized()))),
                      LIGHT_SHARE, LIGHT_LEAST)

    far = calculate("MINIMUM", above(calculate("MULTIPLY_ADD", distance, 0.1, -0.4)), 1.0)
    aside = vector("MULTIPLY", geometry.outputs["Position"], (1.0, 1.0, 0.0))
    outer = calculate("MINIMUM", calculate("DIVIDE", dot(aside, aside), 5.8), 1.0)
    clear = calculate("MULTIPLY", opacity, mix(
        1.05, calculate("MULTIPLY_ADD", calculate("MULTIPLY", outer, outer), 1.02, 0.1), far))
    bluer = vector("MULTIPLY_ADD", vector("SCALE", (-0.25, -0.1, 0.0), scale=far), own, own)
    body = vector("SCALE", bluer, scale=light)

    facing = dot(normal, to_camera)
    slant = calculate("SUBTRACT", 1.0, facing)

    def mirrored(towards):
        """The mirrored direction along another, without working out the whole vector."""
        return calculate("SUBTRACT", calculate("MULTIPLY", calculate("MULTIPLY", 2.0, facing),
                                               dot(normal, towards)), dot(to_camera, towards))

    across, along = mirrored(STRIPE_TOWARDS), mirrored(STRIPE_ALONG)
    stripe = 0.0
    for at, sharpness, strength in STRIPES:
        off = calculate("ABSOLUTE", calculate("SUBTRACT", across, at))
        stripe = calculate("MULTIPLY_ADD", above(
            calculate("SUBTRACT", 1.0, calculate("MULTIPLY", off, sharpness))), strength, stripe)
    stripe = calculate("MULTIPLY", stripe, above(calculate(
        "SUBTRACT", 1.0, calculate("MULTIPLY", 1.6, calculate("MULTIPLY", along, along)))))
    shine = calculate("MULTIPLY", slant,
                      calculate("MULTIPLY_ADD", slant, SLANT_SHARE, SLANT_LEAST))

    edge = calculate("LESS_THAN", calculate("ABSOLUTE", dot(model.outputs["Normal"],
                                                            (0.0, 0.0, 1.0))), EDGE_BELOW)
    height = dot(model.outputs["Object"], (0.0, 0.0, 1.0))
    band = calculate("MINIMUM", calculate("MAXIMUM", calculate("DIVIDE", height, high),
                                          calculate("DIVIDE", height, -deep)), 1.0)
    inner = nodes.new("ShaderNodeMapRange")
    inner.interpolation_type = "SMOOTHSTEP"
    links.new(band, inner.inputs["Value"])
    inner.inputs["From Min"].default_value, inner.inputs["From Max"].default_value = 0.5, 0.75
    line = calculate("MAXIMUM", inner.outputs["Result"], calculate(
        "MULTIPLY", 0.6, above(calculate("SUBTRACT", 1.0, calculate("MULTIPLY", 4.0, band)))))
    line = mix(line, 1.0, calculate("MINIMUM", above(
        calculate("DIVIDE", calculate("SUBTRACT", distance, 4.0), 8.0)), 1.0))
    inside = vector("SCALE", tuple(a * b for a, b in zip(own, EDGE_INSIDE)), scale=light)

    def blend(first, second, share):
        """Colours, for which share + (1 - share) must stay exact."""
        node = nodes.new("ShaderNodeMix")
        node.data_type = "RGBA"
        for value, socket in ((first, "A"), (second, "B")):
            if isinstance(value, tuple):
                node.inputs[socket].default_value = (*value, 1)
            else:
                links.new(value, node.inputs[socket])
        links.new(share, node.inputs["Factor"])
        return node.outputs["Result"]

    final, hides = blend(body, white, shine), mix(clear, 1.0, shine)
    gleam = calculate("MULTIPLY", stripe, STRIPE_STRENGTH)
    if edges:
        final = blend(final, blend(inside, white, line), edge)
        hides = mix(hides, calculate("MULTIPLY_ADD", line, 0.35, 0.65), edge)
        gleam = calculate("MULTIPLY", gleam, calculate("SUBTRACT", 1.0, edge))

    surface, blended = nodes.new("ShaderNodeEmission"), nodes.new("ShaderNodeMixShader")
    links.new(final, surface.inputs["Color"])
    links.new(hides, blended.inputs[0])
    links.new(nodes.new("ShaderNodeBsdfTransparent").outputs[0], blended.inputs[1])
    links.new(surface.outputs[0], blended.inputs[2])
    added, total = nodes.new("ShaderNodeEmission"), nodes.new("ShaderNodeAddShader")
    added.inputs["Color"].default_value = (*white, 1)
    links.new(gleam, added.inputs["Strength"])
    links.new(blended.outputs[0], total.inputs[0])
    links.new(added.outputs[0], total.inputs[1])
    links.new(total.outputs[0], nodes.new("ShaderNodeOutputMaterial").inputs[0])
    return material


def add_camera():
    camera = bpy.data.objects.new("camera", bpy.data.cameras.new("camera"))
    bpy.context.scene.collection.objects.link(camera)
    bpy.context.scene.camera = camera
    return camera


def add_asset(path):
    """Imports the exported file. Returns (objects, radius around the world origin)."""
    if not path.is_file():
        sys.exit(f"ERROR: {path.stem}: {path} is missing")
    bpy.ops.import_scene.gltf(filepath=str(path))
    objects = [o for o in bpy.context.selected_objects if o.type == "MESH"]
    if not objects:
        sys.exit(f"ERROR: {path.stem}: has no meshes")
    # Dull surfaces also mirror about 4% white, which would pale their colour. Metal needs it.
    for material in {m for o in objects for m in o.data.materials if m}:
        shader = material.node_tree.nodes.get("Principled BSDF")
        if shader and shader.inputs["Metallic"].default_value == 0:
            shader.inputs["Specular IOR Level"].default_value = 0
        for name in ("Base Color", "Emission Color"):
            if shader:
                shader.inputs[name].default_value = (
                    *shown(shader.inputs[name].default_value[:3]), 1)
    bpy.context.view_layer.update()
    return objects, max((o.matrix_world @ v.co).length for o in objects for v in o.data.vertices)


def draw_as_game(objects, style, values):
    if values["opacity"] < 1:
        heights = [v.co.z for o in objects for v in o.data.vertices]
        glass = game_glass("game glass", values["colour"], values["opacity"],
                           style["glass"]["glass"]["edgeColour"],
                           max(EDGE_HIGH_M, *heights), max(EDGE_HIGH_M, -min(heights)))
        for obj in objects:
            tools.set_material(obj, glass)


def see_through_parts(style, name, objects):
    """The objects that are glass in a model whose other objects are not, with their values."""
    values = [(o, asset_config.material_values(style, name, o.name)) for o in objects]
    return [(o, v) for o, v in values if v["opacity"] < 1]


def round_glass(style, values):
    return game_glass("round glass", values["colour"], values["opacity"],
                      style["glass"]["glass"]["edgeColour"], edges=False)


def render(path, size):
    render_settings = bpy.context.scene.render
    render_settings.resolution_x, render_settings.resolution_y = size
    render_settings.filepath = str(path)
    bpy.ops.render.render(write_still=True)
    print(f"Wrote {path}")


def pixel(path, x, y):
    """Colour of one saved pixel as 0 to 255 values. y counts from the bottom."""
    image = bpy.data.images.load(str(path))
    image.colorspace_settings.name = "Non-Color"
    start = 4 * (y * image.size[0] + x)
    colour = [round(255 * v) for v in image.pixels[start:start + 3]]
    bpy.data.images.remove(image)
    return colour


def require_colour(path, x, y, colour):
    """Stops unless the pixel shows the #RRGGBB colour, to within 1 of 255."""
    found, wanted = pixel(path, x, y), [int(colour[i:i + 2], 16) for i in (1, 3, 5)]
    if any(abs(a - b) > 1 for a, b in zip(found, wanted)):
        sys.exit(f"ERROR: {path.name}: colours are not true. {colour} is {wanted}, "
                 f"but the image shows {found}")


def angle_views(name, source, out, style, values, samples):
    tools.clear_scene()
    set_up_render(samples, values["opacity"] < 1 or name in MIXED)
    set_up_light(values["glow"], (0.4, 0.6, -1))
    objects, radius = add_asset(source)
    draw_as_game(objects, style, values)
    if name in MIXED:
        for obj, own in see_through_parts(style, name, objects):
            tools.set_material(obj, round_glass(style, own))

    camera = add_camera()
    camera.data.lens_unit, camera.data.angle = "FOV", math.radians(30)
    distance = 1.15 * radius / math.sin(math.radians(15))
    camera.data.clip_start, camera.data.clip_end = distance / 100, distance * 10

    # The colour square, fixed to the camera's bottom left corner and in front of the asset.
    near = distance / 20
    half = near * math.tan(math.radians(15))
    low, high = -0.95 * half, -0.75 * half
    square = tools.mesh_object("colour square", [(low, low, -near), (high, low, -near),
                                                 (high, high, -near), (low, high, -near)],
                               [(0, 1, 2, 3)])
    tools.set_material(square, unlit("colour square", asset_config.linear(values["colour"])))
    square.visible_shadow = False
    square.parent = camera

    for label, (turn, height) in ANGLES.items():
        turn, height = math.radians(turn), math.radians(height)
        direction = Vector((math.sin(turn) * math.cos(height), -math.cos(turn) * math.cos(height),
                            math.sin(height)))
        camera.location = direction * distance
        camera.rotation_euler = (-direction).to_track_quat("-Z", "Y").to_euler()
        path = out / f"{name}_{label}.png"
        render(path, ANGLE_SIZE)
        require_colour(path, round(ANGLE_SIZE[0] * 0.075), round(ANGLE_SIZE[1] * 0.075),
                       values["colour"])


def add_shaft(style, world):
    """An open tube of rings below the camera. Fog turns it dark from 30 m, as in the game."""
    radius = style["sharedSizes"]["shaftRadiusM"]["value"]
    main = asset_config.linear(style["worlds"][world]["main"])
    dark = asset_config.linear(style["worlds"][world]["dark"])
    fog = asset_config.linear(style["worlds"][world][style["fog"]["colourFrom"]])
    fog = tuple(v * style["fog"]["brightness"] ** 2.2 for v in fog)  # Dimmed as seen on a screen.
    fog_start = style["fog"]["startBeyondM"]
    sides, seam = 48, 0.08

    def mix(a, b, share):
        return tuple(x + (y - x) * share for x, y in zip(a, b))

    def tube(name, top, bottom, colour):
        points = [(radius * math.cos(2 * math.pi * i / sides),
                   radius * math.sin(2 * math.pi * i / sides), z)
                  for z in (top, bottom) for i in range(sides)]
        faces = [(i, (i + 1) % sides, sides + (i + 1) % sides, sides + i) for i in range(sides)]
        if name == "end":
            faces = [tuple(range(sides))]
        obj = tools.mesh_object(name, points, faces)
        tools.set_material(obj, unlit(name, colour))
        obj.visible_shadow = False

    for ring in range(round(SHAFT_DEPTH_M / RING_EVERY_M)):
        depth = ring * RING_EVERY_M
        share = max(0, (depth - fog_start) / (SHAFT_DEPTH_M - fog_start))
        tube("wall", -depth, -depth - RING_EVERY_M + seam, mix(main, fog, share))
        tube("seam", -depth - RING_EVERY_M + seam, -depth - RING_EVERY_M,
             mix(mix(main, dark, 0.5), fog, share))
    tube("end", -SHAFT_DEPTH_M, -SHAFT_DEPTH_M - 1, fog)
    return radius


def shaft_view(name, source, out, style, values, world, distance, samples):
    tools.clear_scene()
    set_up_render(samples, values["opacity"] < 1 or name in MIXED)
    set_up_light(values["glow"], (0.3, 0.5, -1))
    shaft_radius = add_shaft(style, world)
    objects, radius = add_asset(source)
    draw_as_game(objects, style, values)
    if name in MIXED:
        for obj, own in see_through_parts(style, name, objects):
            tools.set_material(obj, round_glass(style, own))
    beside = SMALL_ASSET_OFFSET_M if radius < shaft_radius / 2 else 0
    for obj in objects:
        obj.location += Vector((beside, 0, -distance))
    if values["opacity"] < 1:
        amber = style["gems"]["amber"]["colour"]
        bpy.ops.mesh.primitive_uv_sphere_add(radius=style["sharedSizes"]["gemRadiusM"]["value"],
                                             location=(-1, 0.5, -distance - MARKER_BEHIND_M))
        tools.set_material(bpy.context.object, unlit("marker", asset_config.linear(amber)))

    camera = add_camera()  # Without rotation it looks straight down.
    camera.data.sensor_fit = "VERTICAL"
    camera.data.lens_unit = "FOV"
    camera.data.angle = math.radians(style["sharedSizes"]["verticalFovDegrees"]["value"])
    camera.data.clip_end = SHAFT_DEPTH_M * 2
    path = out / f"{name}_5_shaft_{world}.png"
    render(path, SHAFT_SIZE)
    if distance >= 5:  # The top edge of the image shows the wall 4 m down.
        require_colour(path, SHAFT_SIZE[0] // 2, SHAFT_SIZE[1] - 10,
                       style["worlds"][world]["main"])


def main():
    parser = argparse.ArgumentParser(prog="preview.py")
    parser.add_argument("names", nargs="+", metavar="name", help="asset names from manifest.json")
    parser.add_argument("--world", choices=asset_config.WORLDS,
                        help="walls of the shaft view, default the asset's own world or w01")
    parser.add_argument("--distance", type=float, default=SHAFT_DISTANCE_M,
                        help="metres from the camera to the asset in the shaft view")
    parser.add_argument("--shaft-only", action="store_true", help="skip the 4 angles")
    parser.add_argument("--samples", type=int, default=SAMPLES)
    parser.add_argument("--dir", type=tools.folder, default=asset_config.REPO / "build" / "assets")
    parser.add_argument("--out", type=tools.folder,
                        default=asset_config.REPO / "build" / "previews")
    args = parser.parse_args(tools.script_args())
    if not 0 < args.distance < SHAFT_DEPTH_M - MARKER_BEHIND_M:
        parser.error("--distance must be between 0 and 56")
    try:
        style, manifest = asset_config.load()
        asset_config.require_blender(manifest)
        assets = {name: asset_config.material_values(style, name) for name in args.names}
    except asset_config.ConfigError as error:
        sys.exit(f"ERROR: {error}")
    args.out.mkdir(parents=True, exist_ok=True)
    for name, values in assets.items():
        source = args.dir / f"{name}.glb"
        own_world = re.match(r"w\d\d(?=_)", name)
        world = args.world or (own_world[0] if own_world else "w01")
        if not args.shaft_only:
            angle_views(name, source, args.out, style, values, args.samples)
        shaft_view(name, source, args.out, style, values, world, args.distance, args.samples)


if __name__ == "__main__":
    main()
