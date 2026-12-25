"""The picture of Home: the first landmark of an open world, seen from the side.

The module of the world puts everything in place with its function `home(scene)`:

    scene.look(height, away, turn, fov)      the camera, which looks level at the axis
    scene.put(build, place, turn, size)      build(shape) draws with a kit_shapes.Shape
    scene.halo(place, radius, strength)      soft light around something that glows
    scene.spark(place, size, second)         a small light with a halo of its own
    scene.at(right, y, behind)               a place as the camera sees it, from the axis
    scene.down(place)                        how far down in the picture it is, 0 to 1

Cycles renders it on the processor with a fixed seed, and nothing in it is lit by chance, so two
builds give the same bytes. "Kit of an open world" in docs/assets.md has the size, the calm parts
and what may be near the edge. kit_rules.py measures them.
"""

import math
import random

import bpy
import numpy as np
from mathutils import Matrix, Vector

import blender_tools as tools
import colours
import kit_render
import looks
import preview
from kit_shapes import Shape

SIZE = (1080, 2340)
SAMPLES = 64
QUALITY = 88
# The sky and the haze, from the top of the picture down: (share of the height, share of the light
# of the world in its second ground colour). Below zero is a share of its haze colour.
SKY = ((0.0, -0.9), (0.14, -0.95), (0.23, -0.75), (0.34, 0.04), (0.46, 0.26), (0.53, 0.26),
       (0.6, 0.1), (0.67, -0.1), (0.75, -0.6), (1.0, -0.8))


def turned(p):  # Blender's z is up.
    return Vector((p[0], -p[2], p[1]))


class Scene:
    def __init__(self, job):
        self.job, self.random = job, job.random
        self.style, self.world = job.style, job.args.world
        self.own = self.style["openWorlds"]["worlds"][self.world]
        self.count, self.looks = 0, {}
        self.right, self.back = (1.0, 0.0, 0.0), (0.0, 0.0, 1.0)
        tools.clear_scene()
        preview.set_up_render(SAMPLES, see_through=True)
        scene = bpy.context.scene
        scene.render.engine = "CYCLES"
        cycles = scene.cycles
        cycles.device, cycles.samples, cycles.seed = "CPU", SAMPLES, 0
        cycles.use_adaptive_sampling = cycles.use_denoising = False
        cycles.max_bounces, cycles.transparent_max_bounces = 0, 64
        sky = bpy.data.worlds.new("sky")
        scene.world = sky
        sky.use_nodes = True
        nodes, links = sky.node_tree.nodes, sky.node_tree.links
        nodes.clear()
        light = nodes.new("ShaderNodeBackground")
        links.new(self.haze(nodes, links), light.inputs["Color"])
        links.new(light.outputs[0], nodes.new("ShaderNodeOutputWorld").inputs[0])

    def haze(self, nodes, links):
        """The colour of the air at this height of the picture."""
        split = nodes.new("ShaderNodeSeparateXYZ")
        links.new(nodes.new("ShaderNodeTexCoord").outputs["Window"], split.inputs[0])
        ramp = nodes.new("ShaderNodeValToRGB")
        ramp.color_ramp.interpolation = "EASE"
        stops = ramp.color_ramp.elements
        while len(stops) < len(SKY):
            stops.new(0.5)
        for stop, (down, share) in zip(stops, reversed(SKY)):
            other = self.own["light"] if share > 0 else self.own["haze"]
            stop.position = 1 - down
            stop.color = (*(a + (b - a) * abs(share) for a, b in zip(
                kit_render.screen(self.own["groundColour2"]), kit_render.screen(other))), 1)
        links.new(split.outputs["Y"], ramp.inputs[0])
        return ramp.outputs[0]

    def look(self, height, away, turn, fov):
        self.back = (math.sin(turn), 0.0, math.cos(turn))
        self.right = (math.cos(turn), 0.0, -math.sin(turn))
        camera = preview.add_camera()
        camera.data.sensor_fit = "VERTICAL"
        camera.data.angle_y = math.radians(fov)
        camera.data.clip_end = 2000
        way = turned(self.back)
        camera.location = way * away + Vector((0, 0, height))
        camera.rotation_euler = way.to_track_quat("Z", "Y").to_euler()
        self.camera = camera
        bpy.context.scene.camera = camera

    def at(self, right, y, behind):
        return tuple(self.right[k] * right - self.back[k] * behind + (y if k == 1 else 0)
                     for k in range(3))

    def down(self, place):
        """How far down in the picture this place is, as a share of its height."""
        way = self.camera.matrix_basis.inverted() @ turned(place)
        return 0.5 + way.y / way.z / (2 * math.tan(self.camera.data.angle_y / 2))

    def put(self, build, place=(0, 0, 0), turn=0.0, size=1.0, second=False, reach=1.6):
        self.count += 1
        shape = Shape(random.Random(self.random.random()))
        build(shape)
        obj = shape.build(f"{self.job.name} {self.count}", reach=reach, whole=True)
        if second not in self.looks:
            light = self.own["second"] if second else None
            self.looks[second] = kit_render.surface(
                self.style, self.world, self.job.name, self.haze, light, most=0.86, over=28.0,
                clear=17.0, gain=1.15)
        tools.set_material(obj, self.looks[second])
        obj.matrix_world = (Matrix.Translation(turned(place)) @ Matrix.Rotation(turn, 4, "Z")
                            @ Matrix.Scale(size, 4))

    def disc(self, place, radius, colour, strength, power):
        """A round light that faces the camera, added to what is behind it."""
        mesh = bpy.data.meshes.new("light")
        mesh.from_pydata([(-1, -1, 0), (1, -1, 0), (1, 1, 0), (-1, 1, 0)], [], [(0, 1, 2, 3)])
        obj = bpy.data.objects.new("light", mesh)
        bpy.context.scene.collection.objects.link(obj)
        obj.location, obj.scale = turned(place), (radius,) * 3
        obj.rotation_euler = self.camera.rotation_euler
        material = bpy.data.materials.new("light")
        material.use_nodes = True
        nodes, links = material.node_tree.nodes, material.node_tree.links
        nodes.clear()
        calculate, vector, _ = preview.node_maths(nodes, links)
        away = nodes.new("ShaderNodeVectorMath")
        away.operation = "LENGTH"
        links.new(nodes.new("ShaderNodeTexCoord").outputs["Object"], away.inputs[0])
        share = calculate("MAXIMUM", calculate("SUBTRACT", 1.0, away.outputs["Value"]), 0.0)
        share = calculate("MULTIPLY", calculate("POWER", share, power), strength)
        light, both = nodes.new("ShaderNodeEmission"), nodes.new("ShaderNodeAddShader")
        light.inputs["Color"].default_value = (*kit_render.screen(colour), 1)
        links.new(share, light.inputs["Strength"])
        links.new(light.outputs[0], both.inputs[0])
        links.new(nodes.new("ShaderNodeBsdfTransparent").outputs[0], both.inputs[1])
        links.new(both.outputs[0], nodes.new("ShaderNodeOutputMaterial").inputs[0])
        tools.set_material(obj, material)

    def halo(self, place, radius, strength=0.3, second=False):
        self.disc(place, radius, self.own["second" if second else "light"], strength, 2.0)

    def spark(self, place, size, second=False):
        colour = looks.glow_seen(self.style, self.own["second" if second else "light"], True)
        self.disc(place, size, colours.between(colour, "#FFFFFF", 0.55), 3.0, 0.7)
        self.disc(place, size * 4.5, colour, 0.4, 2.5)

    def stars(self, count):
        """Faint points in the upper part, none of them bright enough to disturb the name."""
        for _ in range(count):
            place = self.at(self.random.uniform(-190, 190), self.random.uniform(120, 262), 400)
            self.disc(place, self.random.uniform(0.35, 0.75), colours.between("#FFFFFF",
                      self.own["light"], 0.4), self.random.uniform(0.25, 0.4), 0.6)


def make(job, module):
    scene = Scene(job)
    module.home(scene)
    path = job.output(".webp")
    settings = bpy.context.scene.render
    raw = path.with_suffix(".exr")
    settings.image_settings.file_format = "OPEN_EXR"
    settings.image_settings.color_depth = "32"
    preview.render(raw, SIZE)
    image = bpy.data.images.load(str(raw))
    image.colorspace_settings.name = "Non-Color"
    values = np.array(image.pixels[:], np.float64).reshape(SIZE[1], SIZE[0], -1)[:, :, :3]
    bpy.data.images.remove(image)
    raw.unlink()
    # Half a step of noise hides the edges between the 256 steps of the dark sky.
    noise = np.random.default_rng(job.random.getrandbits(32)).uniform(-0.5, 0.5, SIZE[::-1])
    values = np.clip(np.round(values * 255 + noise[:, :, None]) / 255, 0, 1)
    done = bpy.data.images.new("home", *SIZE, alpha=False)
    done.colorspace_settings.name = "Non-Color"
    pixels = np.ones((SIZE[1], SIZE[0], 4), np.float32)
    pixels[:, :, :3] = values
    done.pixels.foreach_set(pixels.ravel())
    done.file_format = "WEBP"
    done.save(filepath=str(path), quality=QUALITY)
    print(f"Wrote {path}: {path.stat().st_size} bytes")
