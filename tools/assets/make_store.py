"""Makes the store pictures. Only the app icon is written so far.

    blender --background --factory-startup --python-exit-code 1 \
        --python tools/assets/make_store.py -- --type icon --out build/assets

store_icon.png is the whole icon for the store. store_icon_foreground.png and
store_icon_background.png are the two layers of an Android adaptive icon: the phone lays one over
the other, moves them a little and cuts out its own shape. It may cut away everything outside the
middle circle, so the foreground stays inside it.

The picture is a scene of the game: our metal ball breaks a pane in the shaft, seen from above.
Every surface gives off a colour that is worked out like in the game's shader, so there is no
noise and the same script always gives the same pixels.
"""

import math
import sys
import tempfile
from pathlib import Path

import bpy
import numpy
from mathutils import Euler, Vector

sys.path.insert(0, str(Path(__file__).resolve().parent / "lib"))
import asset_config  # noqa: E402
import blender_tools as tools  # noqa: E402
import png  # noqa: E402
import shadow  # noqa: E402
import walls  # noqa: E402

FINER = 2  # Pictures are drawn this many times larger and averaged down.
SAMPLES = 48
CAMERA_M = 9.0  # Above the pane, which is 1 m in radius here.
LEAN = 16  # Degrees. The camera leans a little, so that the pane and the ball look solid.
BALL_M, BALL_UP_M = 0.46, 0.22
LIGHT = Vector((-0.45, 0.5, 0.75)).normalized()  # From the upper left.
STORE_WIDTH_M = 2.3  # How much of the scene the store icon shows across.
WELL_CAMERA_M, WELL_FOV = 1.6, 74  # Above the pane, for the picture of the shaft alone.

# Pieces of the pane: how many go around, and how far from the middle they start and end.
AROUND = 8
HOLE_M, SPLIT_M = 0.5, (0.93, 0.7, 0.82, 0.64)
THICK_M, BEVEL_M = 0.07, 0.028
SPARKS = 9
GLOW_M = 0.88


class Nodes:
    """Short names for the few shader nodes used here."""

    def __init__(self, name):
        self.material = bpy.data.materials.new(name)
        self.material.use_nodes = True
        self.nodes, self.links = self.material.node_tree.nodes, self.material.node_tree.links
        self.nodes.clear()

    def add(self, kind, output=0, inputs=(), **settings):
        node = self.nodes.new(kind)
        for key, value in settings.items():
            setattr(node, key, value)
        for value, socket in zip(inputs, node.inputs):
            if isinstance(value, bpy.types.NodeSocket):
                self.links.new(value, socket)
            elif value is not None:
                socket.default_value = value
        return node.outputs[output]

    def math(self, operation, *values):
        return self.add("ShaderNodeMath", 0, values, operation=operation)

    def dot(self, first, second):
        return self.add("ShaderNodeVectorMath", "Value", (first, second), operation="DOT_PRODUCT")

    def ramp(self, value, *stops):
        """A smooth change of colour. stops are (place, linear colour)."""
        node = self.nodes.new("ShaderNodeValToRGB")
        node.color_ramp.interpolation = "EASE"
        elements = node.color_ramp.elements
        while len(elements) < len(stops):
            elements.new(0.5)
        for element, (place, colour) in zip(elements, stops):
            element.position, element.color = place, (*colour, 1)
        self.links.new(value, node.inputs[0])
        return node.outputs[0]

    def finish(self, colour, opacity=1.0):
        glow = self.add("ShaderNodeEmission", 0, (colour,))
        clear = self.add("ShaderNodeBsdfTransparent")
        mixed = self.add("ShaderNodeMixShader", 0, (opacity, clear, glow))
        self.links.new(mixed, self.nodes.new("ShaderNodeOutputMaterial").inputs[0])
        return self.material


def mix(first, second, share):
    """A colour between two #RRGGBB colours, as linear values."""
    return tuple(a + (b - a) * share for a, b in zip(asset_config.linear(first),
                                                     asset_config.linear(second)))


def metal(style):
    """Polished metal: it mirrors a bright sky, a sharp dark band, and the blue of the shaft."""
    own, shaft = style["items"]["ball"]["colour"], style["choices"]["appIconShaftColour"]
    main = style["worlds"]["w01"]["main"]
    n = Nodes("metal")
    geometry = n.nodes.new("ShaderNodeNewGeometry")
    seen = n.add("ShaderNodeVectorMath", 0, (geometry.outputs["Incoming"], (-1, -1, -1)),
                 operation="MULTIPLY")
    mirrored = n.add("ShaderNodeVectorMath", 0, (seen, geometry.outputs["Normal"]),
                     operation="REFLECT")
    up = n.dot(mirrored, tuple(Vector((-0.45, 0.72, 0.53)).normalized()))
    place = n.math("MULTIPLY_ADD", up, 0.5, 0.5)
    white = (1.0, 1.0, 1.0)
    black = mix(shaft, "#000000", 0.6)
    colour = n.ramp(place, (0.0, mix(main, shaft, 0.1)), (0.1, mix(main, shaft, 0.5)),
                    (0.2, black), (0.28, black), (0.36, mix(own, shaft, 0.5)),
                    (0.55, mix(own, shaft, 0.12)), (0.8, asset_config.linear(own)), (0.97, white))
    shine = n.math("POWER", n.math("MAXIMUM", n.dot(mirrored, tuple(LIGHT)), 0.0), 60.0)
    lit = n.add("ShaderNodeMix", 2, data_type="RGBA")
    node = lit.node
    n.links.new(n.math("MINIMUM", n.math("MULTIPLY", shine, 1.6), 1.0), node.inputs[0])
    n.links.new(colour, node.inputs[6])
    node.inputs[7].default_value = (1, 1, 1, 1)
    # A thin light rim keeps the outline clear against the glass and the dark hole.
    facing = n.dot(geometry.outputs["Incoming"], geometry.outputs["Normal"])
    rim = n.add("ShaderNodeMix", 2, data_type="RGBA").node
    n.links.new(n.math("MULTIPLY", n.math("POWER", n.math("SUBTRACT", 1.0, facing), 3.0), 0.9),
                rim.inputs[0])
    n.links.new(lit, rim.inputs[6])
    rim.inputs[7].default_value = (*mix(main, "#FFFFFF", 0.6), 1)
    return n.finish(rim.outputs[2])


def glass(style):
    """Pale see-through faces that differ with their direction, and solid white edges."""
    look = style["glass"]["glass"]
    n = Nodes("glass")
    geometry, own = n.nodes.new("ShaderNodeNewGeometry"), n.nodes.new("ShaderNodeTexCoord")
    face = n.math("ABSOLUTE", n.dot(own.outputs["Normal"], (0, 0, 1)))
    edge = n.math("LESS_THAN", face, 0.99)
    light = n.math("MULTIPLY_ADD", n.dot(geometry.outputs["Normal"], tuple(LIGHT)), 0.5, 0.5)
    main = style["worlds"]["w01"]["main"]
    shaft = style["choices"]["appIconShaftColour"]
    colour = n.ramp(light, (0.5, mix(main, shaft, 0.55)), (0.86, asset_config.linear(main)),
                    (0.98, asset_config.linear(look["edgeColour"])))
    lit = n.add("ShaderNodeMix", 2, data_type="RGBA").node
    bright = n.math("MULTIPLY", edge, n.math("GREATER_THAN", light, 0.42))
    n.links.new(bright, lit.inputs[0])
    n.links.new(colour, lit.inputs[6])
    lit.inputs[7].default_value = (*asset_config.linear(look["edgeColour"]), 1)
    opacity = n.math("MAXIMUM", edge, n.math("MULTIPLY_ADD", light, 1.3, -0.62))
    return n.finish(lit.outputs[2], opacity)


def piece(outline, material, name):
    """A plate of glass with a bevel around its top. Its centre point is in its middle."""
    middle = [sum(p[axis] for p in outline) / len(outline) for axis in (0, 1)]
    count, points = len(outline), []
    for z, inset in ((-THICK_M / 2, 0.0), (THICK_M / 2 - BEVEL_M, 0.0), (THICK_M / 2, BEVEL_M)):
        for n, (x, y) in enumerate(outline):
            before, after = outline[n - 1], outline[(n + 1) % count]
            a = Vector((before[0] - x, before[1] - y)).normalized()
            b = Vector((after[0] - x, after[1] - y)).normalized()
            step = inset / max(abs(a.cross(b)), 0.35)
            points.append((x + step * (a + b).x - middle[0], y + step * (a + b).y - middle[1], z))
    faces = [tuple(reversed(range(count))), tuple(range(2 * count, 3 * count))]
    for ring in (0, count):
        faces += [(ring + n, ring + (n + 1) % count, ring + count + (n + 1) % count,
                   ring + count + n) for n in range(count)]
    obj = tools.mesh_object(name, points, faces)
    obj.location = (*middle, 0)
    tools.set_material(obj, material)
    return obj


def broken_pane(job, material):
    """Pieces around a hole. The inner ones are thrown up and outwards by the ball."""
    rng = job.random
    turns = [math.tau * (n + rng.uniform(-0.17, 0.17)) / AROUND for n in range(AROUND)]

    def place(turn, reach):
        return (reach * math.cos(turn), reach * math.sin(turn))
    splits = [SPLIT_M[n % len(SPLIT_M)] * rng.uniform(0.95, 1.05) for n in range(AROUND)]
    for n, turn in enumerate(turns):
        after = turns[(n + 1) % AROUND] + (math.tau if n == AROUND - 1 else 0)
        gap, other = 0.022, (n + 1) % AROUND
        first, last = turn + gap / splits[n], after - gap / splits[other]
        rim = [place(first + (last - first) * i / 6, 1.0) for i in range(7)]
        outer = piece([place(first, splits[n]), *rim, place(last, splits[other])], material,
                      f"outer {n}")
        middle = (first + last) / 2
        tilt = rng.uniform(3, 9)
        outer.rotation_euler = Euler((-math.sin(middle) * math.radians(tilt),
                                      math.cos(middle) * math.radians(tilt), 0))
        # A long point, thrown up and out by the ball.
        point = place(middle + rng.uniform(-0.15, 0.15), HOLE_M * rng.uniform(0.7, 1.0))
        inner = piece([point, place(last - 0.05, splits[other] - 0.04),
                       place(first + 0.05, splits[n] - 0.04)], material, f"inner {n}")
        tilt = math.radians(rng.uniform(25, 50))
        inner.rotation_euler = Euler((math.sin(middle) * tilt, -math.cos(middle) * tilt,
                                      rng.uniform(-0.25, 0.25)))
        inner.location += Vector((*place(middle, 0.02), 0.16))


def sparks(job):
    """Thin warm darts that fly away from the hit, like the glints in the game."""
    n = Nodes("spark")
    material = n.finish((*asset_config.linear(job.style["worlds"]["w01"]["accent"]), 1))
    for number in range(SPARKS):
        turn = math.tau * (number + job.random.uniform(-0.3, 0.3)) / SPARKS
        near, far = job.random.uniform(0.56, 0.66), job.random.uniform(0.8, 0.97)
        wide = 0.02
        across = Vector((-math.sin(turn), math.cos(turn), 0)) * wide
        along = Vector((math.cos(turn), math.sin(turn), 0))
        middle = along * (near * 0.35 + far * 0.65)
        lift = Vector((0, 0, 0.42))
        spark = tools.mesh_object(f"spark {number}", [tuple(p + lift) for p in (
            along * near, middle - across, along * far, middle + across)], [(0, 1, 2, 3)])
        tools.set_material(spark, material)


def glow(style):
    """Warm light from the gems further down, behind the ball. It fades out before the rim."""
    n = Nodes("glow")
    place = n.nodes.new("ShaderNodeNewGeometry").outputs["Position"]
    reach = n.math("DIVIDE", n.add("ShaderNodeVectorMath", "Value", (place,), operation="LENGTH"),
                   GLOW_M)
    left = n.math("MAXIMUM", n.math("SUBTRACT", 1.0, reach), 0.0)
    amber = style["gems"]["amber"]["colour"]
    colour = n.ramp(left, (0.1, mix(amber, "#D04000", 0.75)), (0.28, asset_config.linear(amber)),
                    (0.5, mix(amber, "#FFF3A0", 0.7)))
    bpy.ops.mesh.primitive_circle_add(vertices=64, radius=GLOW_M, fill_type="NGON")
    bpy.context.object.location.z = -0.06
    tools.set_material(bpy.context.object, n.finish(colour, n.ramp(
        left, (0.0, (0, 0, 0)), (0.3, (1, 1, 1)))))


def ball(job, material):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=96, ring_count=48, radius=BALL_M,
                                         location=(0, 0, BALL_UP_M))
    bpy.ops.object.shade_smooth()
    tools.set_material(bpy.context.object, material)


def shaft(style):
    """The real walls of world 1, around the pane, in the dark blue of the icon."""
    radius = style["sharedSizes"]["shaftRadiusM"]["value"]
    height, thickness = (style["choices"][key] for key in ("wallSectionHeightM", "wallThicknessM"))
    made = walls.section(walls.plain_layout(), radius, height, thickness)
    shades = walls.finish_shades(made, shadow.bake(made.points, made.triangles, made.normals),
                                 radius, height)
    colour = style["choices"]["appIconShaftColour"]
    n = Nodes("wall")
    light = n.math("MULTIPLY_ADD", n.dot(n.nodes.new("ShaderNodeNewGeometry").outputs["Normal"],
                                         tuple(LIGHT)), 0.5, 0.5)
    shade = n.add("ShaderNodeSeparateColor", 0, (n.add("ShaderNodeVertexColor"),))
    far = n.nodes.new("ShaderNodeCameraData").outputs["View Distance"]
    near = n.math("MAXIMUM", n.math("MULTIPLY_ADD", far, -1 / 7, 1.05), 0.0)
    share = n.math("MULTIPLY", n.math("MULTIPLY", light, shade), n.math("MULTIPLY", near, near))
    main = style["worlds"]["w01"]["main"]
    wall = n.finish(n.ramp(share, (0.0, mix(colour, "#000000", 0.55)),
                           (0.3, asset_config.linear(colour)), (0.85, mix(colour, main, 0.45))))
    size = 1 / radius
    for number in range(8):
        obj = tools.mesh_object(f"wall {number}", made.points, made.triangles, smooth=True)
        tools.set_surface(obj, made.triangles, made.normals, made.uvs, shades)
        tools.set_material(obj, wall)
        obj.scale = (size,) * 3
        obj.location.z = (0.5 - number) * height * size
        obj.rotation_euler.z = math.radians(number * walls.TWIST_DEGREES)


def picture(size, clear, width_m=None):
    """Draws the pane from above, `width_m` across, or the shaft from inside.

    Returns rows of pixels, from the top down, with values from 0 to 1."""
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device, scene.cycles.samples = "CPU", SAMPLES
    scene.cycles.use_denoising, scene.cycles.use_adaptive_sampling = False, False
    scene.cycles.seed, scene.cycles.transparent_max_bounces = 0, 32
    scene.render.film_transparent = clear
    scene.view_settings.view_transform, scene.render.dither_intensity = "Standard", 0
    scene.render.resolution_x = scene.render.resolution_y = size * FINER
    scene.render.image_settings.file_format = "OPEN_EXR"
    scene.render.image_settings.color_mode = "RGBA"
    scene.render.image_settings.color_depth = "32"
    if scene.camera is None:
        scene.camera = bpy.data.objects.new("camera", bpy.data.cameras.new("camera"))
        scene.collection.objects.link(scene.camera)
        scene.camera.data.lens_unit = "FOV"
    if width_m:
        lean = math.radians(LEAN)
        scene.camera.location = (0, -math.sin(lean) * CAMERA_M, math.cos(lean) * CAMERA_M)
        scene.camera.rotation_euler.x = lean
        scene.camera.data.angle = 2 * math.atan(width_m / 2 / CAMERA_M)
    else:  # Straight down from inside the shaft.
        scene.camera.location, scene.camera.rotation_euler.x = (0, 0, WELL_CAMERA_M), 0
        scene.camera.data.angle = math.radians(WELL_FOV)
    with tempfile.TemporaryDirectory() as folder:
        path = Path(folder).resolve() / "picture.exr"
        scene.render.filepath = str(path)
        bpy.ops.render.render(write_still=True)
        image = bpy.data.images.load(str(path))
        image.colorspace_settings.name = "Non-Color"
        pixels = numpy.empty(len(image.pixels), dtype=numpy.float32)
        image.pixels.foreach_get(pixels)
        bpy.data.images.remove(image)
    side = size * FINER
    pixels = pixels.reshape(side, side, 4)[::-1].reshape(size, FINER, size, FINER, 4).mean((1, 3))
    alpha = numpy.clip(pixels[..., 3:], 0, 1)
    colour = pixels[..., :3] / numpy.maximum(alpha, 1e-6)  # EXR colours are multiplied by it.
    colour = numpy.clip(colour, 0, 1)
    colour = numpy.where(colour <= 0.0031308, colour * 12.92, 1.055 * colour ** (1 / 2.4) - 0.055)
    return numpy.concatenate([colour, alpha], axis=2)


def save(path, pixels):
    png.write_colour(path, numpy.rint(pixels * 255).astype(numpy.uint8))
    print(f"Wrote {path}: {pixels.shape[1]} x {pixels.shape[0]}")


def show(front, back):
    for obj in bpy.context.scene.objects:
        if obj.type == "MESH":
            obj.hide_render = not (back if obj.name.startswith("wall") else front)


def icon(job):
    style = job.style
    sizes = style["imageSizes"]
    shaft(style)
    broken_pane(job, glass(style))
    sparks(job)
    glow(style)
    ball(job, metal(style))
    # The pane just fills the circle that every phone shows.
    layer, circle = sizes["adaptiveIconPx"], sizes["adaptiveIconCirclePx"]
    whole = sizes["storeIconWidthPx"]
    show(True, False)
    save(job.output("_foreground.png"), picture(layer, True, 2.1 * layer / circle))
    front = picture(whole, True, STORE_WIDTH_M)
    show(False, True)
    save(job.output("_background.png"), picture(layer, False)[..., :3])
    back = picture(whole, False)
    save(job.output(".png"), back[..., :3] * (1 - front[..., 3:]) + front[..., :3] * front[..., 3:])


def add_args(parser):
    parser.add_argument("--type", required=True, choices=("icon", "feature"))


def main():
    job = tools.start(__file__, add_args)
    if job.args.type != "icon":
        sys.exit(f"ERROR: {job.name}: make_store.py cannot make this picture yet")
    icon(job)


main()
