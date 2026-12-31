"""Renders the parts of the concept screens that would be pictures in the game: the sign of the main
button, caps of snow or folded paper, the name, a gem and a ball.

    blender --background --factory-startup --python-exit-code 1 \
        --python tools/assets/preview_screen_parts.py -- --out build/screens/parts

They are drafts for the owner to choose from, not assets. preview_screens.py puts the screens together.
--only a,b renders some of them. The measures are in dp, and one dp is 3 pixels.

The letters of the name are Roboto Black (Apache licence 2.0) from the Flutter SDK, made round by moving
their outline out by a little. --font names another file.
"""

import argparse
import math
import random
import sys
from pathlib import Path

import bpy
import numpy as np
from mathutils import Vector

sys.path.insert(0, str(Path(__file__).resolve().parent / "lib"))
import asset_config  # noqa: E402
import blender_tools as tools  # noqa: E402
import colours  # noqa: E402

PX = 3  # Pixels for each dp.
OUTLINE = "#0E2233"
LIGHTS = {  # Sun, its strength, light from around, and the shadow that a part throws.
    "w01": ("#FFF1D8", 3.0, "#A9C4F2", 0.62, "#3E5E9E"),
    "w14": ("#FFD2A0", 1.7, "#8E7FD0", 0.55, "#0E0A2A")}


# --- Surfaces ----------------------------------------------------------------------

def surface(name, colour, rough=0.6, metal=0.0, grain=None, glow=0.0, inside=0.0, second=None):
    """A Cycles material. grain is (scale along x, scale along y, how much). second is the colour at the
    lower end of the picture, for a run from top to bottom."""
    made = bpy.data.materials.new(name)
    made.use_nodes = True
    tree = made.node_tree
    body = tree.nodes["Principled BSDF"]
    body.inputs["Roughness"].default_value = rough
    body.inputs["Metallic"].default_value = metal
    body.inputs["Base Color"].default_value = (*colours.linear(colour), 1)
    if inside:
        body.inputs["Subsurface Weight"].default_value = inside
        body.inputs["Subsurface Radius"].default_value = (0.05, 0.07, 0.1)
        body.inputs["Subsurface Scale"].default_value = 1.0
    if glow:
        body.inputs["Emission Color"].default_value = (*colours.linear(colour), 1)
        body.inputs["Emission Strength"].default_value = glow
    link, node = tree.links.new, tree.nodes.new
    if second:
        place, split, run = node("ShaderNodeTexCoord"), node("ShaderNodeSeparateXYZ"), node(
            "ShaderNodeValToRGB")
        link(place.outputs["Generated"], split.inputs[0])
        link(split.outputs[1], run.inputs[0])
        run.color_ramp.elements[0].color = (*colours.linear(second), 1)
        run.color_ramp.elements[1].color = (*colours.linear(colour), 1)
        run.color_ramp.elements[0].position, run.color_ramp.elements[1].position = 0.12, 0.80
        link(run.outputs[0], body.inputs["Base Color"])
        if glow:
            link(run.outputs[0], body.inputs["Emission Color"])
    if grain:
        place, stretch, noise, bump = (node(f"ShaderNode{k}") for k in (
            "TexCoord", "Mapping", "TexNoise", "Bump"))
        stretch.inputs["Scale"].default_value = (grain[0], grain[1], 1)
        noise.inputs["Scale"].default_value, noise.inputs["Detail"].default_value = 1, 4
        link(place.outputs["Object"], stretch.inputs[0])
        link(stretch.outputs[0], noise.inputs[0])
        bump.inputs["Strength"].default_value, bump.inputs["Distance"].default_value = 0.35, 0.012
        link(noise.outputs[0], bump.inputs["Height"])
        link(bump.outputs[0], body.inputs["Normal"])
        shade = node("ShaderNodeMix")
        shade.data_type, shade.blend_type = "RGBA", "MULTIPLY"
        shade.inputs[0].default_value = 1
        run = node("ShaderNodeValToRGB")
        low = 1 - grain[2]
        run.color_ramp.elements[0].position, run.color_ramp.elements[1].position = 0.32, 0.68
        run.color_ramp.elements[0].color = (low, low, low, 1)
        link(noise.outputs[0], run.inputs[0])
        shade.inputs[6].default_value = (*colours.linear(colour), 1)
        link(run.outputs[0], shade.inputs[7])
        link(shade.outputs[2], body.inputs["Base Color"])
    return made


# --- Shapes, in dp / 100, seen from the front: x right, y up, z towards the eye. ----------------

def outline(wide, high, corner, steps=10):
    points = []
    for cx, cy, first in ((1, 1, 0), (-1, 1, 90), (-1, -1, 180), (1, -1, 270)):
        for k in range(steps + 1):
            a = math.radians(first + 90 * k / steps)
            points.append((cx * (wide / 2 - corner) + corner * math.cos(a),
                           cy * (high / 2 - corner) + corner * math.sin(a)))
    return points


def slab(name, points, thick, edge, material, at=(0, 0, 0), hole=None):
    """A flat plate with round edges. hole is a second outline that is cut out."""
    curve = bpy.data.curves.new(name, "CURVE")
    curve.dimensions, curve.fill_mode = "2D", "BOTH"
    for ring in (points, hole):
        if ring is None:
            continue
        line = curve.splines.new("POLY")
        line.points.add(len(ring) - 1)
        for point, (x, y) in zip(line.points, ring):
            point.co = (x, y, 0, 1)
        line.use_cyclic_u = True
    curve.extrude, curve.bevel_depth, curve.bevel_resolution = thick / 2, edge, 4
    curve.offset = -edge
    obj = bpy.data.objects.new(name, curve)
    obj.location = at
    curve.materials.append(material)
    bpy.context.scene.collection.objects.link(obj)
    return obj


def snow(material, line, seed, thick=0.10, drips=0.5, front=0.10, step=0.045):
    """Soft snow that lies along a line of points (x, y) and hangs a little over its front."""
    rng = random.Random(seed)
    ball = bpy.data.metaballs.new("snow")
    ball.resolution = ball.render_resolution = 0.011
    ball.threshold = 0.35
    where, total = [], 0.0
    for a, b in zip(line, line[1:]):
        long = math.dist(a, b)
        where += [(a[0] + (b[0] - a[0]) * t / long, a[1] + (b[1] - a[1]) * t / long)
                  for t in np.arange(0, long, step)]
        total += long
    wave = [rng.uniform(0, math.tau) for _ in range(3)]
    for n, (x, y) in enumerate(where):
        share = n / max(1, len(where) - 1)
        ends = min(1.0, 0.62 + 2.6 * min(share, 1 - share))
        swell = 1 + 0.16 * math.sin(x * 7.0 + wave[0]) + 0.10 * math.sin(x * 17.0 + wave[1])
        for depth in (-0.06, front):
            one = ball.elements.new()
            one.co = (x, y + thick * 0.30 * ends * swell, depth)
            one.radius = thick * 1.55 * ends * swell
        hang = max(0.0, math.sin(x * 11.0 + wave[2])) ** 2 * drips
        if hang > 0.12:
            for k in range(3):
                one = ball.elements.new()
                one.co = (x, y - thick * (0.1 + 0.42 * k) * hang * 1.6, front + 0.02)
                one.radius = thick * (1.0 - 0.17 * k)
    obj = bpy.data.objects.new("snow", ball)
    bpy.context.scene.collection.objects.link(obj)
    ball.materials.append(material)
    return obj


def icicle(material, x, y, long, thick, front):
    bpy.ops.mesh.primitive_cone_add(vertices=7, radius1=thick, radius2=0.004, depth=long,
                                    location=(x, y - long / 2, front), rotation=(math.pi / 2, 0, 0))
    obj = bpy.context.object
    obj.data.materials.append(material)
    return obj


def awning(front_colour, back_colour, gold, wide, high, folds, at, depth=0.10):
    """A strip of paper folded like a fan, with a golden lower edge."""
    points, faces, kinds = [], [], []
    for k in range(folds * 2 + 1):
        x = -wide / 2 + wide * k / (folds * 2)
        z, low = (depth, -high) if k % 2 else (0.0, -high * 0.74)
        points += [(x, 0.0, z * 0.45), (x, low * 0.80, z), (x, low, z)]
    for k in range(folds * 2):
        a, b = 3 * k, 3 * k + 3
        faces += [(a, a + 1, b + 1, b), (a + 1, a + 2, b + 2, b + 1)]
        kinds += [k // 2 % 2, 2]
    obj = tools.mesh_object("awning", points, faces)
    for one in (front_colour, back_colour, gold):
        obj.data.materials.append(one)
    obj.data.polygons.foreach_set("material_index", kinds)
    obj.location = at
    return obj


# --- Pictures ----------------------------------------------------------------------

def set_up(world, wide, high, samples, middle=(0, 0)):
    """An empty scene seen from the front, wide x high dp."""
    tools.clear_scene()
    for block in (bpy.data.materials, bpy.data.curves, bpy.data.metaballs, bpy.data.lights):
        for one in list(block):
            block.remove(one)
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.samples, scene.cycles.use_denoising = samples, True
    scene.cycles.device = "CPU"  # Small pictures. The graphics chip may be in use by tests.
    scene.render.film_transparent = True
    scene.view_settings.view_transform = "Standard"
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGBA"
    scene.render.resolution_x, scene.render.resolution_y = round(wide * PX), round(high * PX)
    camera = bpy.data.cameras.new("eye")
    camera.type, camera.ortho_scale = "ORTHO", max(wide, high) / 100
    obj = bpy.data.objects.new("eye", camera)
    obj.location = (middle[0], middle[1], 10)
    scene.collection.objects.link(obj)
    scene.camera = obj
    sun, strong, around, much, _ = LIGHTS[world]
    lamp = bpy.data.lights.new("sun", "SUN")
    lamp.color, lamp.energy, lamp.angle = colours.linear(sun), strong, math.radians(12)
    obj = bpy.data.objects.new("sun", lamp)
    obj.rotation_euler = Vector((-0.55, 0.85, 0.95)).to_track_quat("Z", "Y").to_euler()
    scene.collection.objects.link(obj)
    sky = scene.world or bpy.data.worlds.new("sky")
    scene.world = sky
    sky.use_nodes = True
    back = sky.node_tree.nodes["Background"]
    back.inputs[0].default_value = (*colours.linear(around), 1)
    back.inputs[1].default_value = much * 1.6


def blurred(alpha, width):
    """Three box blurs, which is close to a soft round one."""
    out = np.pad(alpha, 0)
    for _ in range(3):
        for axis in (0, 1):
            size = 2 * width + 1
            pad = [(width + 1, width) if a == axis else (0, 0) for a in (0, 1)]
            total = np.cumsum(np.pad(out, pad), axis)
            low = np.take(total, range(0, total.shape[axis] - size), axis)
            out = (np.take(total, range(size, total.shape[axis]), axis) - low) / size
    return out


def wider(alpha, reach):
    """Grows a shape by some pixels, with a soft edge."""
    out, steps = alpha.copy(), 40
    for r in (reach * 0.5, reach):
        for k in range(steps):
            a = k * math.tau / steps
            out = np.maximum(out, np.roll(alpha, (round(r * math.sin(a)), round(r * math.cos(a))), (0, 1)))
    return out


def finish(path, world, line=2.0, shadow=(5, 7, 0.42), light=0.0, inner=None):
    """Renders, and puts a dark line around the shape and a soft shadow under it. light is a warm
    glow around it, and inner the colour and width of one more line inside the dark one."""
    scene = bpy.context.scene
    scene.render.filepath = str(path)
    bpy.ops.render.render(write_still=True)
    pixels = load(path)
    colour, alpha = pixels[..., :3], pixels[..., 3]
    dark = np.array(colours.rgb(OUTLINE))
    if inner:
        more = np.clip(wider(alpha, inner[1] * PX), 0, 1)
        own = np.array(colours.rgb(inner[0]))
        colour = colour * alpha[..., None] + own * (1 - alpha[..., None])
        alpha = more
    around = np.clip(wider(alpha, line * PX), 0, 1) if line else alpha
    colour = colour * alpha[..., None] + dark * (1 - alpha[..., None])
    down, soft, strong = shadow
    move = round(down * PX)
    under = np.roll(blurred(around, round(soft * PX / 2)), move, 0) * strong
    under[:move] = 0  # What came round from the lower edge.
    ground = np.broadcast_to(np.array(colours.rgb(LIGHTS[world][4])), colour.shape)
    if light:
        glow = np.clip(blurred(around, round(9 * PX)) * light, 0, 1)
        total = np.clip(under + glow * (1 - under), 1e-6, 1)
        ground = (ground * under[..., None] + np.array(colours.rgb("#FFB566"))
                  * (glow * (1 - under))[..., None]) / total[..., None]
        under = total
    whole = around + under * (1 - around)
    colour = (colour * around[..., None] + ground * (under * (1 - around))[..., None]
              ) / np.maximum(whole, 1e-6)[..., None]
    save(path, np.dstack([colour, whole]))
    print(f"part: {path.name}")


def load(path):
    """Rows from the top, as display colours with alpha."""
    image = bpy.data.images.load(str(path), check_existing=False)
    image.colorspace_settings.name = "Non-Color"
    image.alpha_mode = "STRAIGHT"
    wide, high = image.size
    data = np.empty(wide * high * 4, np.float32)
    image.pixels.foreach_get(data)
    bpy.data.images.remove(image)
    return data.reshape(high, wide, 4)[::-1].astype(float)


def save(path, pixels):
    high, wide = pixels.shape[:2]
    image = bpy.data.images.new("out", wide, high, alpha=True)
    image.colorspace_settings.name = "Non-Color"
    image.alpha_mode = "STRAIGHT"
    image.pixels.foreach_set(np.clip(pixels[::-1], 0, 1).astype(np.float32).ravel())
    image.filepath_raw, image.file_format = str(path), "PNG"
    image.save()
    bpy.data.images.remove(image)


def snow_stuff():
    return surface("snow", "#F7FAFF", 0.75, inside=0.25)


def gold_stuff():
    return surface("gold", "#F5B52E", 0.28, 0.75)


def sign_snow(path, samples):
    """The main button of w01: a wooden sign with a golden edge under deep snow."""
    set_up("w01", 300, 136, samples, (0, 0.06))
    wood = surface("wood", "#B4500F", 0.65, grain=(1.6, 26, 0.34))
    frame = surface("frame", "#8A3A0C", 0.65, grain=(1.6, 26, 0.30))
    wide, high = 2.72, 0.86
    slab("frame", outline(wide, high, 0.26), 0.16, 0.035, frame)
    slab("gold", outline(wide - 0.13, high - 0.13, 0.205), 0.05, 0.012, gold_stuff(), (0, 0, 0.10),
         outline(wide - 0.20, high - 0.20, 0.17))
    slab("board", outline(wide - 0.18, high - 0.18, 0.18), 0.05, 0.010, wood, (0, 0, 0.075))
    top = high / 2 + 0.015
    snow(snow_stuff(), [(-wide / 2 + 0.05, top - 0.10), (-wide / 2 + 0.20, top), (wide / 2 - 0.20, top),
                        (wide / 2 - 0.05, top - 0.10)], 12, 0.105, 0.85, 0.13)
    finish(path, "w01", 2.2)


def cap_snow(path, samples, wide=1.5, seed=3, thick=0.062, bend=0.075, size=(172, 40)):
    """Snow for the upper edge of a pale button. bend: how far its ends go down."""
    set_up("w01", *size, samples, (0, 0))
    snow(snow_stuff(), [(-wide / 2, -bend), (-wide / 2 + 0.10, -0.01), (wide / 2 - 0.10, -0.01),
                        (wide / 2, -bend)], seed, thick, 0.75, 0.04, 0.03)
    finish(path, "w01", 1.6, (2.5, 3, 0.30))


def cap_snow_round(path, samples):
    """The same for a round button of 56 dp."""
    set_up("w01", 72, 40, samples, (0, 0.12))
    points = [(0.285 * math.sin(a), 0.285 * math.cos(a) - 0.17)
              for a in np.linspace(-0.95, 0.95, 14)]
    snow(snow_stuff(), points, 8, 0.058, 0.55, 0.04, 0.03)
    finish(path, "w01", 1.6, (2.5, 3, 0.30))


def sign_paper(path, samples):
    """The main button of w14: a long paper lantern with folds, dark lids and gold."""
    set_up("w14", 300, 136, samples, (0, 0.02))
    wide, high, folds = 2.56, 0.84, 32
    points, faces = [], []
    rows = 14
    for i in range(folds * 2 + 1):
        x = -wide / 2 + wide * i / (folds * 2)
        end = 1 - 0.10 * abs(2 * i / (folds * 2) - 1) ** 6
        for j in range(rows + 1):
            a = math.pi * j / rows
            r = (0.985 + (0.015 if i % 2 else 0)) * end
            points.append((x, -high / 2 * math.cos(a) * r, 0.30 * math.sin(a) * r))
    for i in range(folds * 2):
        for j in range(rows):
            a = i * (rows + 1) + j
            faces.append((a, a + rows + 1, a + rows + 2, a + 1))
    paper = surface("paper", "#FFD089", 0.8, glow=0.50, second="#FFA94F")
    obj = tools.mesh_object("lantern", points, faces)
    obj.data.materials.append(paper)
    lid, gold = surface("lid", "#3A1F4F", 0.45), gold_stuff()
    for side in (-1, 1):
        slab("lid", outline(0.15, high * 0.90, 0.05), 0.42, 0.02, lid, (side * (wide / 2 + 0.03), 0, 0.12))
        slab("ring", outline(0.035, high * 0.95, 0.015), 0.46, 0.008, gold,
             (side * (wide / 2 - 0.055), 0, 0.12))
    red, violet = surface("red", "#A63A5C", 0.7), surface("violet", "#5B3F94", 0.7)
    awning(red, violet, gold, wide * 0.93, 0.21, 17, (0, high / 2 + 0.05, 0.26), 0.07)
    slab("rail", outline(wide * 0.95, 0.055, 0.025), 0.10, 0.01, gold, (0, high / 2 + 0.05, 0.28))
    finish(path, "w14", 2.2, (5, 7, 0.55), 0.55)


def cap_paper(path, samples, wide=1.5, folds=13, size=(172, 40)):
    set_up("w14", *size, samples, (0, 0))
    gold = gold_stuff()
    red, violet = surface("red", "#A63A5C", 0.7), surface("violet", "#5B3F94", 0.7)
    awning(red, violet, gold, wide, 0.15, folds, (0, 0.06, 0.05), 0.05)
    slab("rail", outline(wide + 0.02, 0.045, 0.02), 0.08, 0.01, gold, (0, 0.06, 0.08))
    finish(path, "w14", 1.6, (2.5, 3, 0.45))


def cap_paper_round(path, samples):
    """A small fan over a round button."""
    set_up("w14", 72, 40, samples, (0, 0.12))
    gold = gold_stuff()
    red, violet = surface("red", "#A63A5C", 0.7), surface("violet", "#5B3F94", 0.7)
    points, faces, kinds, folds = [], [], [], 14
    for k in range(folds + 1):
        a = -1.0 + 2.0 * k / folds
        for r, z in ((0.235, 0.0), (0.325, 0.05 * (k % 2)), (0.35, 0.05 * (k % 2))):
            points.append((r * math.sin(a), r * math.cos(a) - 0.17, z + 0.05))
    for k in range(folds):
        i = 3 * k
        faces += [(i, i + 3, i + 4, i + 1), (i + 1, i + 4, i + 5, i + 2)]
        kinds += [k // 2 % 2, 2]
    obj = tools.mesh_object("fan", points, faces)
    for one in (red, violet, gold):
        obj.data.materials.append(one)
    obj.data.polygons.foreach_set("material_index", kinds)
    finish(path, "w14", 1.6, (2.5, 3, 0.45))


def name(path, samples, font, world):
    """SMASHWELL in two rows, as thick letters of glass: bright, blue below, with a light edge, and
    snow or a warm light on them."""
    set_up(world, 330, 190, samples, (0, 0.04))
    face = bpy.data.fonts.load(str(font))
    night = world == "w14"
    ice = (surface("ice", "#FFEFC4", 0.22, second="#FF9A30", glow=0.45) if night
           else surface("ice", "#CDEBFA", 0.20, second="#2F8FD6", glow=0.06))
    snowy, letters = snow_stuff(), []
    rows = (("SMASH", 0.36, 0.80, 0.085), ("WELL", -0.50, 0.94, 0.10))
    for text, low, size, gap in rows:
        shown = []
        for letter in text:
            curve = bpy.data.curves.new(letter, "FONT")
            curve.body, curve.font, curve.size = letter, face, size * 1.02
            curve.offset, curve.extrude = -0.008, 0.06
            curve.bevel_depth, curve.bevel_resolution = 0.026, 4
            obj = bpy.data.objects.new(letter, curve)
            curve.materials.append(ice)
            bpy.context.scene.collection.objects.link(obj)
            bpy.context.view_layer.update()
            box = [Vector(c) for c in obj.bound_box]
            shown.append((obj, min(c.x for c in box), max(c.x for c in box)))
        total = sum(b - a for _, a, b in shown) + gap * (len(shown) - 1)
        x = -total / 2
        for n, (obj, a, b) in enumerate(shown):
            middle = x + (b - a) / 2
            lean = (-0.05, 0.035)[n % 2]
            obj.location = (x - a, low - 0.05 * (middle / 1.4) ** 2 * 2, 0.10)
            obj.rotation_euler = (0, 0, lean * 0.7)
            x += b - a + gap
            letters.append(obj)
    bpy.context.view_layer.update()
    if not night:
        graph = bpy.context.evaluated_depsgraph_get()
        for obj in letters:
            top_snow(obj, obj.evaluated_get(graph), snowy)
    finish(path, world, 2.4, (5, 7, 0.45), 0.35 if night else 0.0, ("#8A3566" if night else "#1F5F9E", 1.6))


def top_snow(obj, shown, material):
    """Snow on every flat part of a letter that nothing covers."""
    turn = obj.matrix_world
    back = turn.inverted()
    box = [turn @ Vector(c) for c in obj.bound_box]
    left, right = min(c.x for c in box), max(c.x for c in box)
    runs, run = [], []
    for x in np.arange(left + 0.02, right - 0.01, 0.02):
        start = back @ Vector((x, max(c.y for c in box) + 0.2, 0.12))
        down = (back.to_3x3() @ Vector((0, -1, 0))).normalized()
        hit, point, normal, _ = shown.ray_cast(start, down)
        point = turn @ point if hit else None
        flat = hit and (turn.to_3x3() @ normal).normalized().y > 0.62
        if flat and (not run or abs(run[-1][1] - point.y) < 0.03):
            run.append((x, point.y - 0.005))
        else:
            runs.append(run)
            run = [(x, point.y - 0.005)] if flat else []
    runs.append(run)
    for n, one in enumerate(r for r in runs if len(r) >= 5):
        snow(material, one, n + len(obj.name), 0.052, 0.65, 0.09, 0.022)


def thing(path, samples, model, colour, tilt, turn, size, ball=False):
    """A gem or a ball of the game, for the counter."""
    set_up("w01", size, size, samples)
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=str(asset_config.REPO / "assets" / "models" / f"{model}.glb"))
    made = (surface("steel", "#E9EEF4", 0.10, 1.0) if ball
            else surface("gem", colour, 0.16, 0.0, glow=0.10))
    new = [o for o in bpy.data.objects if o not in before and o.type == "MESH"]
    far = max(max(v.co.length for v in o.data.vertices) for o in new)
    for obj in new:
        obj.data.materials.clear()
        obj.data.materials.append(made)
        obj.rotation_mode = "XYZ"
        obj.matrix_world = obj.matrix_world.copy()
        obj.rotation_euler = (tilt, 0, turn)
        obj.scale = [size / 100 * 0.44 / far] * 3
    if ball:  # A bright sky above and dark land below, as in style.md.
        tree = bpy.context.scene.world.node_tree
        place, split, run = (tree.nodes.new(f"ShaderNode{k}") for k in (
            "TexCoord", "SeparateXYZ", "ValToRGB"))
        tree.links.new(place.outputs["Generated"], split.inputs[0])
        tree.links.new(split.outputs[1], run.inputs[0])
        stops = run.color_ramp.elements
        stops[0].position, stops[0].color = 0.0, (*colours.linear("#1B2733"), 1)
        stops[1].position, stops[1].color = 0.10, (*colours.linear("#F4F8FC"), 1)
        run.color_ramp.interpolation = "LINEAR"
        tree.links.new(run.outputs[0], tree.nodes["Background"].inputs[0])
        tree.nodes["Background"].inputs[1].default_value = 1.0
    finish(path, "w01", 1.5, (1.5, 2, 0.30))


def main():
    parser = argparse.ArgumentParser(prog="preview_screen_parts.py")
    parser.add_argument("--out", type=tools.folder, default=asset_config.REPO / "build/screens/parts")
    parser.add_argument("--samples", type=int, default=48)
    parser.add_argument("--only", default="")
    parser.add_argument("--font", type=Path, required=True, help="Roboto-Black.ttf of the Flutter SDK")
    args = parser.parse_args(tools.script_args())
    asset_config.require_blender(asset_config.load()[1])
    args.out.mkdir(parents=True, exist_ok=True)
    gems = asset_config.load()[0]["gems"]
    parts = {
        "w01_sign": sign_snow, "w01_cap": cap_snow, "w01_cap_round": cap_snow_round,
        "w14_sign": sign_paper, "w14_cap": cap_paper, "w14_cap_round": cap_paper_round,
        "w01_cap_wide": lambda p, s: cap_snow(p, s, 3.24, 21, 0.085, 0.13, (350, 52)),
        "w14_cap_wide": lambda p, s: cap_paper(p, s, 3.24, 27, (350, 52)),
        "w01_name": lambda p, s: name(p, s, args.font, "w01"),
        "w14_name": lambda p, s: name(p, s, args.font, "w14"),
        "gem": lambda p, s: thing(p, s, "gem_amber_whole", gems["amber"]["colour"], 0.35, 0.3, 40),
        "ball": lambda p, s: thing(p, s, "item_ball_01", None, 0, 0, 40, True)}
    wanted = args.only.split(",") if args.only else list(parts)
    for key in wanted:
        parts[key](args.out / f"{key}.png", args.samples)


if __name__ == "__main__":
    main()
