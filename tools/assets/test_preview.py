"""Tests for the glass in preview.py and the walls in preview_well.py: their pixels, and that
they still match the game's shader.

    blender --background --factory-startup --python-exit-code 1 \
        --python tools/assets/test_preview.py
"""

import math
import re
import sys
import tempfile
import unittest
from pathlib import Path

from mathutils import Euler, Vector

sys.path[:0] = [str(Path(__file__).resolve().parent), str(Path(__file__).resolve().parent / "lib")]
import asset_config  # noqa: E402
import blender_tools as tools  # noqa: E402
import preview  # noqa: E402
import preview_well  # noqa: E402
import shards  # noqa: E402

GLASS = asset_config.load()[0]["glass"]["glass"]
PIXELS = 600
VIEW_M = 1.2  # The picture shows this many metres, so the 25 mm bevel is 12 pixels wide.
HALF_M = 0.5  # The test glass is 1 m square and 0.05 m thick.


def rgb(colour):
    return [int(colour[i:i + 2], 16) for i in (1, 3, 5)]


def by_hand(normal):
    """A flat face over the grey background, worked out apart from preview.py.

    `normal` is already turned to the camera, which is straight above or below. Only the
    near side of glass is drawn, so there is one layer.
    """
    sun = [v / math.sqrt(0.3 ** 2 + 0.3 ** 2 + 0.9 ** 2) for v in (0.3, -0.3, 0.9)]
    light = 0.55 + 0.45 * max(sum(a * b for a, b in zip(normal, sun)), 0)
    facing = abs(normal[2])
    # In the game's axes, z is Blender's -y.
    mirrored = 2 * facing * (0.8 * normal[0] - 0.6 * normal[1])
    stripe = max(1 - abs(mirrored - 0.24) * 14, 0)
    shine = (1 - facing) * (0.25 + 0.6 * (1 - facing))
    opacity = GLASS["opacity"] + (1 - GLASS["opacity"]) * shine
    return [back * (1 - opacity) + (own * light * (1 - shine) + edge * shine) * opacity
            + edge * 0.2 * stripe
            for back, own, edge in zip(rgb(preview.BACKGROUND), rgb(GLASS["colour"]),
                                       rgb(GLASS["edgeColour"]))]


class Pixels(unittest.TestCase):
    def look(self, turn=(0, 0, 0), below=False):
        """Draws a square of glass from straight above or below. Returns colour(x, y) in metres."""
        tools.clear_scene()
        preview.set_up_render(8, True)
        preview.set_up_light(0, (0, 0, -1))
        square = [(-HALF_M, -HALF_M), (HALF_M, -HALF_M), (HALF_M, HALF_M), (-HALF_M, HALF_M)]
        obj = tools.mesh_object("glass", *shards.prism(square, 0.05, 0.025, 40))
        obj.rotation_euler = [math.radians(v) for v in turn]
        tools.set_material(obj, preview.game_glass("glass", GLASS["colour"], GLASS["opacity"],
                                                   GLASS["edgeColour"]))
        camera = preview.add_camera()
        camera.data.type, camera.data.ortho_scale = "ORTHO", VIEW_M
        camera.location = (0, 0, -5 if below else 5)
        camera.rotation_euler = (math.pi if below else 0, 0, 0)
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        path = Path(folder.name).resolve() / "glass.png"
        preview.render(path, (PIXELS, PIXELS))

        def colour(x, y):
            return preview.pixel(path, *(math.floor((v / VIEW_M + 0.5) * PIXELS) for v in (x, y)))
        return colour

    def assertColour(self, found, wanted):
        self.assertTrue(all(abs(a - b) <= 1 for a, b in zip(found, wanted)), (found, wanted))

    def test_flat_face(self):
        self.assertColour(self.look()(0, 0), by_hand((0, 0, 1)))

    def test_flat_face_from_below(self):
        """The normal turns to the camera, away from the light."""
        found = self.look(below=True)(0, 0)
        self.assertColour(found, by_hand((0, 0, -1)))
        self.assertNotEqual(found, self.look()(0, 0))

    def test_stripe(self):
        """A pane that leans a few degrees mirrors the bright stripe, and one leaning back not."""
        colours = {}
        for turn in (8.5, -8.5):
            normal = Euler((0, math.radians(turn), 0)).to_matrix() @ Vector((0, 0, 1))
            colours[turn] = self.look((0, turn, 0))(0, 0)
            self.assertColour(colours[turn], by_hand(normal))
        self.assertGreater(colours[8.5][0], colours[-8.5][0] + 25)  # About 43 of 255.

    def test_flat_angles_are_brighter(self):
        """The dark background shows less through a pane that is seen from the side.

        It leans towards the light, so that the light alone does not make it darker.
        """
        flat, steep = by_hand((0, 0, 1)), self.look((0, 60, 0))(0, 0)
        self.assertColour(steep, by_hand((math.sin(math.radians(60)), 0, 0.5)))
        self.assertGreater(steep[0], flat[0] + 15)

    def test_bevel_is_plain_white(self):
        colour = self.look()
        for x, y in ((0.4875, 0), (-0.4875, 0), (0, 0.4875), (0, -0.4875)):
            self.assertColour(colour(x, y), rgb(GLASS["edgeColour"]))
        self.assertColour(colour(0.46, 0), by_hand((0, 0, 1)))  # Just inside the bevel.
        self.assertColour(colour(0.55, 0), rgb(preview.BACKGROUND))

    def test_tilted_shard(self):
        """The flat faces stay glass and the sides stay white, whichever way it is turned."""
        for turn in ((40, 0, 0), (0, -35, 0), (25, 30, 70)):
            with self.subTest(turn=turn):
                rotation = Euler([math.radians(v) for v in turn]).to_matrix()
                normal = rotation @ Vector((0, 0, 1))
                self.assertLess(normal.z, 0.9)
                colour = self.look(turn)
                self.assertColour(colour(0, 0), by_hand(normal))
                # The middle of the lower half of whichever sides face the camera.
                for side in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                    if (rotation @ Vector((*side, 0))).z > 0.4:
                        place = rotation @ Vector((side[0] * HALF_M, side[1] * HALF_M, -0.0125))
                        self.assertColour(colour(place.x, place.y), rgb(GLASS["edgeColour"]))


class Walls(unittest.TestCase):
    def test_pixels(self):
        """A square 32 m away, half way to the end of the fog, turned to and from the light."""
        main, dark = "#A9D3EE", "#35566E"
        for turn in (0, 60, -80):
            with self.subTest(turn=turn):
                tools.clear_scene()
                preview.set_up_render(8, True)
                preview.set_up_light(0, (0, 0, -1))
                obj = tools.mesh_object("wall", [(-3, -3, 0), (3, -3, 0), (3, 3, 0), (-3, 3, 0)],
                                        [(0, 1, 2, 3)])
                obj.rotation_euler.y = math.radians(turn)
                tools.set_material(obj, preview_well.game_wall(main, dark))
                camera = preview.add_camera()
                camera.data.angle = math.radians(2)
                camera.location.z = 32
                with tempfile.TemporaryDirectory() as folder:
                    path = Path(folder).resolve() / "wall.png"
                    preview.render(path, (64, 64))
                    found = preview.pixel(path, 32, 32)
                angle = math.radians(turn)
                towards = (0.3 * math.sin(angle) + 0.9 * math.cos(angle)) / math.sqrt(0.99)
                share = (0.2 + 0.65 * (0.5 + 0.5 * towards) ** 2) * 0.25
                for value, a, b in zip(found, rgb(dark), rgb(main)):
                    self.assertAlmostEqual(value, a + (b - a) * share, delta=1)


class SameAsTheGame(unittest.TestCase):
    """If one of these fails, the shader has changed: change game_glass and this test too."""

    def shader(self, name):
        text = (asset_config.REPO / "shaders" / "smashwell" / name).read_text(encoding="utf-8")
        return " ".join(re.sub(r"//.*", "", text).split())

    def test_numbers(self):
        surface, inputs = self.shader("surface_color.glsl"), self.shader("vertex_inputs.glsl")
        surface = surface.split("vec3 view_dir")[1]  # The part before it is only for walls.
        light = re.search(r"float light = ([\d.]+) \+ ([\d.]+) \* max", surface)
        self.assertEqual([float(v) for v in light.groups()],
                         [preview.LIGHT_LEAST, preview.LIGHT_SHARE])
        shine = re.search(r"slant \* \(([\d.]+) \+ ([\d.]+) \* slant\);", surface)
        self.assertEqual([float(v) for v in shine.groups()],
                         [preview.SLANT_LEAST, preview.SLANT_SHARE])
        gleam = re.search(r"gleam = ([\d.]+) \* stripe \* \(1\.0 - edge\) \* \(1\.0 - fog\);",
                          surface)
        self.assertEqual(float(gleam[1]), preview.STRIPE_STRENGTH)
        stripe = re.search(r"mirrored\.xz, vec2\(([\d.]+), ([\d.]+)\)\) - ([\d.]+)\) "
                           r"\* ([\d.]+), 0\.0\)", surface)
        x, z, at, sharpness = (float(v) for v in stripe.groups())
        self.assertEqual((x, -z, 0.0), preview.STRIPE_TOWARDS)
        self.assertEqual((at, sharpness), (preview.STRIPE_AT, preview.STRIPE_SHARPNESS))
        edge = re.search(r"abs\(vertexNormal\.y\) < ([\d.]+) \? 1\.0 : 0\.0", inputs)
        self.assertIsNotNone(edge, "vertex_inputs.glsl has no edge rule like the preview's")
        self.assertEqual(float(edge[1]), preview.EDGE_BELOW)
        batch = asset_config.REPO / "lib" / "render" / "flame3d" / "scene_batch.dart"
        towards = re.search(r"lightDirection = Vector3\(([^)]*)\)\.\.normalize\(\)",
                            batch.read_text(encoding="utf-8"))
        x, y, z = (float(v) for v in towards[1].split(","))
        self.assertEqual((x, -z, y), preview.GAME_LIGHT)  # y up to Blender's Z up.

    def test_walls(self):
        wall = self.shader("surface_color.glsl").split("if (isSurface(WALL)) {")[1].split("}")[0]
        self.assertEqual(
            " ".join(wall.split()),
            "float wrap = 0.5 + 0.5 * dot(normal, look.light.xyz); "
            f"float light = {preview_well.LIGHT_LEAST} + {preview_well.LIGHT_SHARE} * wrap * wrap; "
            "float near = 1.0 - min(distance_m / look.light.w, 1.0); "
            "vec3 rgb = mix(look.fog_color.rgb, look.color.rgb, light * near * near); "
            "return vec4(rgb * fade, fade);")
        scene = asset_config.REPO / "lib" / "render" / "well" / "well_scene.dart"
        end = re.search(r"fogEnd = ([\d.]+);", scene.read_text(encoding="utf-8"))
        self.assertEqual(float(end[1]), preview_well.FOG_END_M)

    def test_near_side_only(self):
        batch = (asset_config.REPO / "lib" / "render" / "flame3d" / "scene_batch.dart")
        self.assertIn("if (entry.unit.look.finish != SceneFinish.glass) { _drawUnit(context, "
                      "entry.unit, CullMode.frontFace, seeThrough: true); }",
                      " ".join(batch.read_text(encoding="utf-8").split()))

    def test_formula(self):
        surface = self.shader("surface_color.glsl")
        for line in ("normal = dot(normal, view_dir) < 0.0 ? -normal : normal;",
                     "* max(dot(normal, look.light.xyz), 0.0);",
                     "float facing = dot(normal, view_dir);",
                     "vec3 rgb = look.color.rgb * light; float alpha = look.color.a;",
                     "float slant = 1.0 - facing; "
                     "vec3 mirrored = 2.0 * facing * normal - view_dir;",
                     "float edge = glass_edge * look.edge_color.a; "
                     "float bright = max(edge, shine);",
                     "rgb = mix(rgb, look.edge_color.rgb, bright); "
                     "alpha = mix(alpha, 1.0, bright);",
                     "alpha *= fade; "
                     "return vec4(rgb * alpha + look.edge_color.rgb * (gleam * fade), alpha);"):
            with self.subTest(line):
                self.assertTrue(line in surface, "surface_color.glsl has no such line")


if __name__ == "__main__":
    result = unittest.TextTestRunner(verbosity=1).run(
        unittest.defaultTestLoader.loadTestsFromModule(sys.modules[__name__]))
    sys.exit(not result.wasSuccessful())
