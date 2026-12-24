"""Paints the picture of Home of a world. Each module in lib/kits uses this in its home(job).

    view = HomeView(job, camera=(0, -27, 11), look_at=(0, 0, 10), fov=48, sky=[(-10, "#..."), ...])
    view.put(model, matrix)
    view.halo(place, 3.0)
    view.save()

The shapes are those of the kit, made finer. On Home the lights have their full colours. Everything
fades into the sky behind it, whose colour depends only on how high one looks. The limits of the
picture are in docs/assets.md and check.py. Same seed and same computer, same bytes.
"""

import math
import sys

import bpy
import numpy as np
from mathutils import Matrix, Vector

import blender_tools as tools
import looks
import preview
import preview_kit

SIZE = (1080, 2340)
MOST_BYTES = 300_000
QUALITIES = (90, 84, 78, 70, 60)  # WebP. The first that gives a small enough file.
FAR_M = 900.0


class HomeView:
    def __init__(self, job, camera, look_at, fov, sky, fog=(18.0, 70.0), samples=64,
                 floor_light=0.45):
        """sky: (degrees above the horizon, colour), from low to high. fog: where it starts, and
        after how many more metres 63% of a thing is hidden. floor_light: how much of the light
        is left behind the buttons."""
        self.job, self.sky, self.fog, self.floor_light = job, sky, fog, floor_light
        self.world = job.style["openWorlds"]["worlds"][job.args.world]
        preview.set_up_render(samples, see_through=True)
        self.camera = preview.add_camera()
        self.camera.location = camera
        self.camera.rotation_euler = (Vector(look_at) - Vector(camera)).to_track_quat(
            "-Z", "Y").to_euler()
        data = self.camera.data
        data.sensor_fit, data.lens_unit, data.angle = "VERTICAL", "FOV", math.radians(fov)
        data.clip_start, data.clip_end = 0.1, 2 * FAR_M
        backdrop = preview_kit.Maths("sky")
        dome = tools.mesh_object("sky", *self._dome())
        tools.set_material(dome, backdrop.show(self._sky(backdrop)))
        self.materials = {second: self._material(second) for second in (False, True)}
        self.halos = {}

    def _dome(self):
        """A square across the whole view, far away."""
        turn, at = self.camera.rotation_euler.to_matrix(), self.camera.location
        return ([at + turn @ Vector((x, y, -FAR_M)) for x, y in
                 ((-FAR_M, -FAR_M), (FAR_M, -FAR_M), (FAR_M, FAR_M), (-FAR_M, FAR_M))],
                [(0, 1, 2, 3)])

    def _sky(self, m):
        """The colour of the sky behind a point."""
        geometry = m.nodes.new("ShaderNodeNewGeometry")
        up = m.number("MULTIPLY", m.split(geometry.outputs["Incoming"])[2], -1.0)
        colour = preview_kit.screen(self.sky[0][1])
        for (low, _), (high, after) in zip(self.sky, self.sky[1:]):
            colour = m.mix(colour, preview_kit.screen(after), m.smoothstep(
                up, math.sin(math.radians(low)), math.sin(math.radians(high))))
        return colour

    def _material(self, second):
        """As `land` in preview_kit.py, with a soft edge of light, and fog in the sky's colour."""
        own, _ = looks.kit_colours(self.job.style, self.world, "mark", second)
        bright = self.world["second" if second else "light"]
        light, strength, hue = looks.oklch(bright)
        soft = looks.from_oklch(min(light, 0.68), min(strength, 0.13), hue)
        m = preview_kit.Maths("home")
        number = m.number
        geometry = m.nodes.new("ShaderNodeNewGeometry")
        is_open, received, blue = m.split(m.attribute(preview_kit.KIT).outputs["Vector"])
        steps = [number("GREATER_THAN", blue, (n + 0.5) / 3) for n in range(3)]
        colours = [preview_kit.screen(c) for c in own]
        mine = m.mix(m.mix(colours[0], colours[1], steps[0]), colours[2], steps[1])
        normal = geometry.outputs["Normal"]
        wrap = number("MULTIPLY_ADD", m.dot(normal, tuple(Vector((-0.4, -0.25, 0.88)).normalized())),
                      0.5, 0.5)
        shade = m.vector("SCALE", mine, scale=number("MULTIPLY_ADD", number(
            "MULTIPLY", number("MULTIPLY", wrap, wrap), is_open), 0.95, 0.22))
        rgb = m.mix(shade, preview_kit.screen(soft), received)
        side = number("SUBTRACT", 1.0, number("ABSOLUTE", m.dot(normal, geometry.outputs["Incoming"])))
        edge = number("MULTIPLY", number("POWER", side, 3.0), number("MULTIPLY", is_open, 0.3))
        rgb = m.mix(rgb, preview_kit.screen(soft), edge)
        rgb = m.mix(rgb, preview_kit.screen(bright), steps[2])
        past = number("MAXIMUM", number("SUBTRACT", m.distance(), self.fog[0]), 0.0)
        hidden = number("SUBTRACT", 1.0, number("EXPONENT", number("DIVIDE", past, -self.fog[1])))
        rgb = m.mix(rgb, self._sky(m), hidden)
        # Dark where the buttons are, whatever stands there.
        low = m.split(m.nodes.new("ShaderNodeTexCoord").outputs["Window"])[1]
        return m.show(m.vector("SCALE", rgb, scale=number(
            "MULTIPLY_ADD", m.smoothstep(low, 0.26, 0.40), 1 - self.floor_light, self.floor_light)))

    def put(self, model, matrix=None, second=False):
        """model: what Shape.finish() gives."""
        obj = tools.mesh_object("home", model.points, model.triangles, smooth=True)
        obj.data.normals_split_custom_set(model.normals)
        layer = obj.data.attributes.new(preview_kit.KIT, "FLOAT_VECTOR", "CORNER")
        for item, colour in zip(layer.data, model.colours()):
            item.vector = colour[:3]
        tools.set_material(obj, self.materials[second])
        obj.matrix_world = matrix or Matrix()
        return obj

    def halo(self, place, wide, second=False, strength=0.35):
        """Soft light around a place, painted over what is behind it. It is round on the picture."""
        key = (second, strength)
        if key not in self.halos:
            m = preview_kit.Maths("halo", blended=True)
            spot = m.nodes.new("ShaderNodeTexCoord").outputs["Object"]
            share = m.number("MAXIMUM", m.number("SUBTRACT", 1.0, m.number(
                "SQRT", m.dot(spot, spot))), 0.0)
            share = m.number("MULTIPLY", m.number("POWER", share, 2.0), strength)
            glow, total = m.nodes.new("ShaderNodeEmission"), m.nodes.new("ShaderNodeAddShader")
            glow.inputs["Color"].default_value = (
                *preview_kit.screen(self.world["second" if second else "light"]), 1)
            m.links.new(share, glow.inputs["Strength"])
            m.links.new(m.nodes.new("ShaderNodeBsdfTransparent").outputs[0], total.inputs[0])
            m.links.new(glow.outputs[0], total.inputs[1])
            m.links.new(total.outputs[0], m.nodes.new("ShaderNodeOutputMaterial").inputs[0])
            self.halos[key] = m.material
        square = tools.mesh_object("halo", [(-1, -1, 0), (1, -1, 0), (1, 1, 0), (-1, 1, 0)],
                                   [(0, 1, 2, 3)])
        tools.set_material(square, self.halos[key])
        towards = self.camera.rotation_euler.to_matrix().to_4x4()
        square.matrix_world = Matrix.Translation(place) @ towards @ Matrix.Scale(wide, 4)

    def spark(self, place, size, second=True, strength=0.5):
        """A firefly: a small round light with a halo."""
        ring = [(math.cos(math.pi * i / 6), math.sin(math.pi * i / 6), 0) for i in range(12)]
        dot = tools.mesh_object("spark", ring, [tuple(range(12))])
        m = preview_kit.Maths("spark")
        lit = looks.between(self.world["second" if second else "light"], "#FFFFFF", 0.35)
        colour = m.nodes.new("ShaderNodeRGB")
        colour.outputs[0].default_value = (*preview_kit.screen(lit), 1)
        tools.set_material(dot, m.show(colour.outputs[0]))
        towards = self.camera.rotation_euler.to_matrix().to_4x4()
        dot.matrix_world = Matrix.Translation(place) @ towards @ Matrix.Scale(size, 4)
        self.halo(place, size * 6, second, strength)

    def height_of(self, place):
        """Where a place is on the picture: 0 at the top, 1 at the bottom."""
        bpy.context.view_layer.update()
        spot = self.camera.matrix_world.inverted() @ Vector(place)
        return 0.5 - spot.y / -spot.z / (2 * math.tan(self.camera.data.angle / 2))

    def star(self, place, size):
        """A dim point in the sky, dark enough to lie behind the name."""
        ring = [(math.cos(math.pi * i / 3), math.sin(math.pi * i / 3), 0) for i in range(6)]
        dot = tools.mesh_object("star", ring, [tuple(range(6))])
        if "star" not in self.halos:
            m = preview_kit.Maths("star")
            colour = m.nodes.new("ShaderNodeRGB")
            pale = looks.from_oklch(0.42, 0.03, looks.oklch(self.world["light"])[2])
            colour.outputs[0].default_value = (*preview_kit.screen(pale), 1)
            self.halos["star"] = m.show(colour.outputs[0])
        tools.set_material(dot, self.halos["star"])
        towards = self.camera.rotation_euler.to_matrix().to_4x4()
        dot.matrix_world = Matrix.Translation(place) @ towards @ Matrix.Scale(size, 4)

    def save(self):
        """Renders once and writes the WebP with the best quality that is small enough."""
        settings = bpy.context.scene.render
        settings.resolution_x, settings.resolution_y = SIZE
        settings.image_settings.file_format = "WEBP"
        path = self.job.output(".webp")
        settings.filepath = str(path)
        bpy.ops.render.render()
        result = bpy.data.images["Render Result"]
        for quality in QUALITIES:
            settings.image_settings.quality = quality
            result.save_render(str(path))
            size = path.stat().st_size
            if size <= MOST_BYTES:
                print(f"Wrote {path}: quality {quality}, {size} bytes")
                return
        sys.exit(f"ERROR: {self.job.name}: {size} bytes, at most {MOST_BYTES}")


def lightness(path):
    """OKLCH light of every pixel of a picture, as rows from the top down."""
    image = bpy.data.images.load(str(path), check_existing=False)
    try:
        width, height = image.size
        if not width or not height:
            raise ValueError("cannot be read as a picture")
        image.colorspace_settings.name = "Non-Color"
        values = np.empty(width * height * 4, dtype=np.float32)
        image.pixels.foreach_get(values)
    finally:
        bpy.data.images.remove(image)
    rgb = values.reshape(height, width, 4)[::-1, :, :3].astype(np.float64)
    linear = np.where(rgb <= 0.04045, rgb / 12.92, ((rgb + 0.055) / 1.055) ** 2.4)
    # einsum: the matrix product of numpy on a Mac warns of errors that did not happen.
    cones = np.einsum("yxc,ck->yxk", linear, np.array([[0.4122214708, 0.2119034982, 0.0883024619],
                               [0.5363325363, 0.6806995451, 0.2817188376],
                               [0.0514459929, 0.1073969566, 0.6299787005]]))
    return np.einsum("yxk,k->yx", np.cbrt(cones),
                     np.array([0.2104542553, 0.7936177850, -0.0040720468]))
