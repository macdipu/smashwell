"""Tests for the glass in preview.py, and the walls and gems in preview_well.py: their pixels,
and that they still match the game's shader.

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

STYLE = asset_config.load()[0]
GLASS = STYLE["glass"]["glass"]
PIXELS = 600
VIEW_M = 1.2  # The picture shows this many metres, so the 25 mm bevel is 12 pixels wide.
MAIN, DARK, ACCENT = "#A9D3EE", "#35566E", "#FFD9A0"  # World 1.
HALF_M = 0.5  # The test glass is 1 m square and 0.05 m thick.


def rgb(colour):
    return [int(colour[i:i + 2], 16) for i in (1, 3, 5)]


def by_hand(normal, middle=0.0):
    """A flat face over the grey background, worked out apart from preview.py.

    `normal` is already turned to the camera, which is 5 m straight above or below. Only the
    near side of glass is drawn, so there is one layer. `middle` is how far the place is from
    the middle of the shaft, in metres.
    """
    far = 0.1
    sun = [v / math.sqrt(0.3 ** 2 + 0.3 ** 2 + 0.9 ** 2) for v in (0.3, -0.3, 0.9)]
    light = 0.55 + 0.45 * max(sum(a * b for a, b in zip(normal, sun)), 0)
    facing = abs(normal[2])
    # In the game's axes, z is Blender's -y.
    across = 2 * facing * (0.8 * normal[0] - 0.6 * normal[1])
    along = 2 * facing * (-0.6 * normal[0] - 0.8 * normal[1])
    stripe = max(1 - abs(across - 0.24) * 14, 0) + 0.6 * max(1 - abs(across - 0.36) * 50, 0)
    stripe *= max(1 - 1.6 * along ** 2, 0)
    shine = (1 - facing) * (0.25 + 0.6 * (1 - facing))
    clear = GLASS["opacity"] * (1.05 * (1 - far) + (0.1 + 1.02 * (middle ** 2 / 5.8) ** 2) * far)
    opacity = clear + (1 - clear) * shine
    bluer = [1 - far * less for less in (0.25, 0.1, 0)]
    return [back * (1 - opacity) + (own * blue * light * (1 - shine) + edge * shine) * opacity
            + edge * 0.2 * stripe
            for back, own, edge, blue in zip(rgb(preview.BACKGROUND), rgb(GLASS["colour"]),
                                             rgb(GLASS["edgeColour"]), bluer)]


def edge_by_hand(normal, band):
    """The same for a bevel or a side. `band` runs from 0 at its outer side to 1 at the glass."""
    sun = [v / math.sqrt(0.3 ** 2 + 0.3 ** 2 + 0.9 ** 2) for v in (0.3, -0.3, 0.9)]
    light = 0.55 + 0.45 * max(sum(a * b for a, b in zip(normal, sun)), 0)
    step = min(max((band - 0.5) / 0.25, 0), 1)
    line = max(step * step * (3 - 2 * step), 0.6 * max(1 - 4 * band, 0))
    line += (1 - line) * 0.125  # 5 m away.
    opacity = 0.65 + 0.35 * line
    return [back * (1 - opacity) + (own * tint * light * (1 - line) + edge * line) * opacity
            for back, own, edge, tint in zip(rgb(preview.BACKGROUND), rgb(GLASS["colour"]),
                                             rgb(GLASS["edgeColour"]), (0.3, 0.62, 0.72))]


class Pixels(unittest.TestCase):
    def look(self, turn=(0, 0, 0), below=False, thickness=0.05, bevel=0.025, round_look=False):
        """Draws a square of glass from straight above or below. Returns colour(x, y) in metres."""
        tools.clear_scene()
        preview.set_up_render(8, True)
        preview.set_up_light(0, (0, 0, -1))
        square = [(-HALF_M, -HALF_M), (HALF_M, -HALF_M), (HALF_M, HALF_M), (-HALF_M, HALF_M)]
        obj = tools.mesh_object("glass", *shards.prism(square, thickness, bevel))
        obj.rotation_euler = [math.radians(v) for v in turn]
        preview.draw_as_game([obj], STYLE, GLASS)
        if round_look:
            tools.set_material(obj, preview.round_glass(STYLE, GLASS))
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
        self.assertGreater(colours[8.5][0], colours[-8.5][0] + 25)

    def test_flat_angles_are_brighter(self):
        """The dark background shows less through a pane that is seen from the side.

        It leans towards the light, so that the light alone does not make it darker.
        """
        flat, steep = by_hand((0, 0, 1)), self.look((0, 60, 0))(0, 0)
        self.assertColour(steep, by_hand((math.sin(math.radians(60)), 0, 0.5)))
        self.assertGreater(steep[0], flat[0] + 15)

    def test_round_glass_has_no_edges(self):
        """The ball of the button would be white all over if its slanted faces were edges."""
        colour, slope = self.look(round_look=True), math.sqrt(0.5)
        self.assertColour(colour(0, 0), by_hand((0, 0, 1)))
        middle = HALF_M - 0.0125
        self.assertColour(colour(middle, 0), by_hand((slope, 0, slope), middle))

    def test_the_glass_of_the_button_is_found(self):
        class Named:
            def __init__(self, name):
                self.name = name
        found = preview.see_through_parts(STYLE, "mech_button_01", [Named("glass"), Named("sign")])
        self.assertEqual([o.name for o, _ in found], ["glass"])
        self.assertEqual(found[0][1]["colour"], GLASS["colour"])

    def test_bevel_is_thick_glass(self):
        """A bright line on the inner side of the bevel, and a dark tint further out."""
        colour, slope = self.look(), math.sqrt(0.5)
        for x, y in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            normal = (x * slope, y * slope, slope)
            for inward, slack in ((0.021, 2), (0.0085, 3)):
                at = HALF_M - inward
                found = colour(x * at, y * at)
                wanted = edge_by_hand(normal, inward / 0.025)
                self.assertTrue(all(abs(a - b) <= slack for a, b in zip(found, wanted)),
                                (x, y, inward, found, wanted))
        self.assertGreater(min(colour(0.479, 0)), 240)
        self.assertLess(colour(0.4915, 0)[0], 130)
        self.assertColour(colour(0.46, 0), by_hand((0, 0, 1), 0.46))  # Just inside the bevel.
        self.assertColour(colour(0.55, 0), rgb(preview.BACKGROUND))

    def test_bevel_of_thick_glass(self):
        """The same lines on a wider bevel: the shader works them out at the corners only."""
        colour, slope = self.look(thickness=0.15, bevel=0.03), math.sqrt(0.5)
        for inward, slack in ((0.025, 2), (0.0102, 3)):
            found = colour(HALF_M - inward, 0)
            wanted = edge_by_hand((slope, 0, slope), inward / 0.03)
            self.assertTrue(all(abs(a - b) <= slack for a, b in zip(found, wanted)),
                            (inward, found, wanted))

    def test_tilted_shard(self):
        """The flat faces stay glass and the sides stay edges, whichever way it is turned."""
        for turn in ((40, 0, 0), (0, -35, 0), (25, 30, 70)):
            with self.subTest(turn=turn):
                rotation = Euler([math.radians(v) for v in turn]).to_matrix()
                normal = rotation @ Vector((0, 0, 1))
                self.assertLess(normal.z, 0.9)
                colour = self.look(turn)
                self.assertColour(colour(0, 0), by_hand(normal))
                # The bright line at the lower end of whichever sides face the camera.
                for side in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                    if (rotation @ Vector((*side, 0))).z > 0.4:
                        place = rotation @ Vector((side[0] * HALF_M, side[1] * HALF_M, -0.021))
                        self.assertGreater(min(colour(place.x, place.y)), 240)


class Walls(unittest.TestCase):
    def look(self, turn, shade, brightness=None):
        """A square 32 m away, half way to the end of the fog, turned to and from the light."""
        tools.clear_scene()
        preview.set_up_render(8, True)
        preview.set_up_light(0, (0, 0, -1))
        obj = tools.mesh_object("wall", [(-3, -3, 0), (3, -3, 0), (3, 3, 0), (-3, 3, 0)],
                                [(0, 1, 2, 3)])
        obj.rotation_euler.y = math.radians(turn)
        if shade is not None:
            colours = obj.data.color_attributes.new("Color", "FLOAT_COLOR", "CORNER")
            for item in colours.data:
                item.color = (shade, 1, 0, 1)
        preview_well.add_shade(obj)
        tools.set_material(obj, preview_well.game_wall(MAIN, DARK, ACCENT))
        camera = preview.add_camera()
        camera.data.angle = math.radians(2)
        camera.location.z = 32
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder).resolve() / "wall.png"
            preview.render(path, (64, 64))
            return preview.pixel(path, 32, 32)

    def test_pixels(self):
        near, sun = 0.25, Vector((0.3, -0.3, 0.9)).normalized()
        for turn, shade in ((0, None), (0, 1), (0, 0.5), (0, 0), (60, None), (-80, None)):
            with self.subTest(turn=turn, shade=shade):
                found = self.look(turn, shade)
                is_open = 1 if shade is None else shade
                angle = math.radians(turn)
                normal = Vector((math.sin(angle), 0, math.cos(angle)))
                share = 0.85 * (0.5 + 0.5 * normal.dot(sun)) ** 2 * is_open
                between = (sun + Vector((0, 0, 1))).normalized()
                sheen = max(normal.dot(between), 0) ** 4
                fill = max(normal.dot(Vector((-0.74, 0.66, 0.1))), 0)
                shine = ((0.08 + 0.28 * sheen) * sheen + 0.12 * fill ** 2) * is_open
                colour = [(a + (b - a) * share) * (0.2 + 0.6 * is_open)
                          + (255 * 0.15 + c * 0.85) * shine
                          for a, b, c in zip(rgb(DARK), rgb(MAIN), rgb(ACCENT))]
                grey = 0.333 * sum(colour)
                colour = [v + (v - grey) * 0.35 * near for v in colour]
                for value, v, dark in zip(found, colour, rgb(DARK)):
                    self.assertAlmostEqual(value, 0.4 * dark * (1 - near) + v * near, delta=1.5)


class Gems(unittest.TestCase):
    AMBER = "#FFB000"
    HEART, RADIUS = Vector((0, 0, -0.03)), 0.45

    def by_hand(self, normal, place, camera):
        """The colour of a facet at `place`, worked out apart from preview_well.py."""
        view = camera - place
        distance = view.length
        view.normalize()
        facing = normal.dot(view)
        bent = -0.6 * view + (0.6 * facing - math.sqrt(1 - 0.36 * (1 - facing ** 2))) * normal
        self.assertAlmostEqual(bent.length, 1, places=5)
        to_heart = self.HEART - place
        beside = to_heart - bent * to_heart.dot(bent)
        glow = max(1 - 9 * beside.length_squared / self.RADIUS ** 2, 0)
        cut = (normal.y * beside.x - normal.x * beside.y) / (0.006 * distance)
        tone = (0.16 + 0.55 * max(normal.dot(Vector((0.62, -0.62, 0.48))), 0)
                + 0.4 * max(normal.dot(Vector((-0.75, -0.28, 0.6))), 0)
                + 0.12 * min(max(cut, -1), 1) + 0.25 * glow + min(0.005 * distance, 0.2))
        tone = min(max(tone, 0), 1)
        mirrored = 2 * facing * normal - view
        length = max(math.hypot(mirrored.x, mirrored.y), 0.4)
        x, y = mirrored.x / length, mirrored.y / length
        flash = min(max((x * (x * x - 3 * y * y) - 0.65) / 0.35, 0), 1)
        flash *= flash * (3 - 2 * flash)
        colour = []
        for own in (v / 255 for v in rgb(self.AMBER)):
            dark = 0.55 * own * own
            colour.append(255 * min(dark + (own - dark) * tone + 0.25 * glow ** 3
                                    + 0.55 * flash * (own + (1 - own) * 0.6), 1))
        return colour, glow, flash

    def test_pixels(self):
        """Facets that lean to several sides, near and far, with the heart 0.3 m below them."""
        glows, flashes = [], []
        for lean, side, depth in ((0, 0, 5), (30, 0, 5), (30, 60, 5), (30, 180, 5), (12, 20, 5),
                                  (50, 240, 5), (30, 0, 20), (12, 130, 20), (30, 60, 50)):
            with self.subTest(lean=lean, side=side, depth=depth):
                tools.clear_scene()
                preview.set_up_render(8, True)
                preview.set_up_light(0, (0, 0, -1))
                turn = (Euler((0, 0, math.radians(side))).to_matrix()
                        @ Euler((0, math.radians(lean), 0)).to_matrix())
                middle = Vector((0.04, 0.03, 0.27))
                corners = [middle + turn @ Vector((x, y, 0))
                           for x, y in ((-0.2, -0.2), (0.2, -0.2), (0.2, 0.2), (-0.2, 0.2))]
                obj = tools.mesh_object("facet", [tuple(v) for v in corners], [(0, 1, 2, 3)])
                tools.set_material(obj, preview_well.game_gem(self.AMBER, self.HEART, self.RADIUS))
                camera = preview.add_camera()
                camera.data.angle = 2 * math.atan(0.05 / depth)
                camera.location = (middle.x, middle.y, middle.z + depth)
                with tempfile.TemporaryDirectory() as folder:
                    path = Path(folder).resolve() / "gem.png"
                    preview.render(path, (65, 65))
                    found = preview.pixel(path, 32, 32)
                wanted, glow, flash = self.by_hand(turn @ Vector((0, 0, 1)), middle,
                                                   camera.location.copy())
                glows.append(glow)
                flashes.append(flash)
                for a, b in zip(found, wanted):
                    self.assertAlmostEqual(a, b, delta=1.5, msg=(found, wanted))
        # The places above show each part of the formula, and its absence.
        for values in (glows, flashes):
            self.assertEqual(min(values), 0)
            self.assertGreater(max(values), 0.5)

    def test_heart(self):
        obj = tools.mesh_object("shape", [(0, 0, -1), (2, 0, 0), (0, 2, 0), (0, 0, 2)],
                                [(0, 1, 2), (0, 1, 3), (1, 2, 3), (0, 2, 3)])
        middle, radius = preview_well.heart_of(obj)
        self.assertEqual(tuple(middle), (1, 1, 0.5))
        self.assertAlmostEqual(radius, math.sqrt(1 + 1 + 1.5 ** 2), places=5)


class SameAsTheGame(unittest.TestCase):
    """If one of these fails, the shader has changed: change the preview and this test too."""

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
        numbers = r"([-\d.]+)"
        for name, wanted in (("across", preview.STRIPE_TOWARDS), ("along", preview.STRIPE_ALONG)):
            found = re.search(rf"float {name} = dot\(mirrored\.xz, vec2\({numbers}, {numbers}\)\)",
                              surface)
            x, z = (float(v) for v in found.groups())
            self.assertEqual((x, -z, 0.0), wanted)
        stripe = re.search(rf"float stripe = max\(1\.0 - abs\(across - {numbers}\) \* {numbers}, "
                           rf"0\.0\) \+ {numbers} \* max\(1\.0 - abs\(across - {numbers}\) \* "
                           rf"{numbers}, 0\.0\);", surface)
        at, sharp, strength, second_at, second_sharp = (float(v) for v in stripe.groups())
        self.assertEqual(((at, sharp, 1.0), (second_at, second_sharp, strength)), preview.STRIPES)
        inside = re.search(rf"look\.color\.rgb \* vec3\({numbers}, {numbers}, {numbers}\) "
                           r"\* light;", surface)
        self.assertEqual(tuple(float(v) for v in inside.groups()), preview.EDGE_INSIDE)
        high = re.search(r"min\(abs\(vertexPosition\.y\) / ([\d.]+), 1\.0\)", inputs)
        self.assertEqual(float(high[1]), preview.EDGE_HIGH_M)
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
        x, y, z = preview_well.FILL_LIGHT
        self.assertEqual(
            " ".join(wall.split()),
            "float open = detail.w; "
            "float wrap = 0.5 + 0.5 * dot(normal, look.light.xyz); "
            "float near = 1.0 - min(distance_m / look.light.w, 1.0); near *= near; "
            "float sheen = max(dot(normal, normalize(view_dir + look.light.xyz)), 0.0); "
            "sheen *= sheen; sheen *= sheen; "
            f"float fill = max(dot(normal, vec3({x}, {z}, {-y})), 0.0); "
            "vec3 rgb = mix(look.detail.rgb, look.color.rgb, (0.85 * wrap * wrap) * open); "
            "rgb = rgb * (0.2 + 0.6 * open) + look.edge_color.rgb "
            "* (((0.08 + 0.28 * sheen) * sheen + 0.12 * fill * fill) * open); "
            "rgb += (rgb - dot(rgb, vec3(0.333))) * (0.35 * near); "
            "return vec4(mix(look.fog_color.rgb, rgb, near) * fade, fade);")
        look = asset_config.REPO / "lib" / "render" / "well" / "world_look.dart"
        text = look.read_text(encoding="utf-8")
        for name, wanted in (("fogBrightness", preview_well.FOG_BRIGHTNESS),
                             ("_accentInLight", preview_well.ACCENT_IN_LIGHT)):
            self.assertEqual(float(re.search(rf"{name} = ([\d.]+);", text)[1]), wanted)
        scene = asset_config.REPO / "lib" / "render" / "well" / "well_scene.dart"
        end = re.search(r"fogEnd = ([\d.]+);", scene.read_text(encoding="utf-8"))
        self.assertEqual(float(end[1]), preview_well.FOG_END_M)

    def test_gems(self):
        gem = self.shader("surface_color.glsl").split("isSurface(GEM)) {")[1].split("}")[0]
        lamps = ["vec3({}, {}, {})".format(x, z, -y) for x, y, z in preview_well.GEM_LAMPS]
        self.assertEqual(
            " ".join(gem.split()),
            "vec3 bent = refract(-view_dir, normal, 0.6); "
            "vec3 to_heart = look.detail.xyz - position; "
            "vec3 beside = to_heart - bent * dot(to_heart, bent); "
            "float glow = max(1.0 - 9.0 * dot(beside, beside) * look.detail.w, 0.0); "
            "float cut = dot(beside, vec3(-normal.z, 0.0, normal.x)) / (0.006 * distance_m); "
            "cut = clamp(cut, -1.0, 1.0); "
            f"float tone = 0.16 + 0.55 * max(dot(normal, {lamps[0]}), 0.0) "
            f"+ 0.4 * max(dot(normal, {lamps[1]}), 0.0) "
            "+ 0.12 * cut + 0.25 * glow + min(0.005 * distance_m, 0.2); "
            "vec3 mirrored = 2.0 * facing * normal - view_dir; "
            "vec2 aside = mirrored.xz / max(length(mirrored.xz), 0.4); "
            "float flash = smoothstep(0.65, 1.0, "
            "aside.x * (aside.x * aside.x - 3.0 * aside.y * aside.y)); "
            "vec3 deep = look.color.rgb * look.color.rgb * 0.55; "
            "rgb = mix(deep, look.color.rgb, clamp(tone, 0.0, 1.0)) "
            "+ 0.25 * glow * glow * glow "
            "+ mix(look.color.rgb, vec3(1.0), 0.6) * (0.55 * flash); "
            "fog *= fog;")

    def test_near_side_only(self):
        batch = (asset_config.REPO / "lib" / "render" / "flame3d" / "scene_batch.dart")
        text = " ".join(batch.read_text(encoding="utf-8").split())
        self.assertIn("if (!_nearSideOnly(entry.unit.look)) { _drawUnit(context, "
                      "entry.unit, CullMode.frontFace, seeThrough: true); }", text)
        self.assertIn("_nearSideOnly(SceneLook look) => look.nearSideOnly || "
                      "look.finish == SceneFinish.glass ||", text)

    def test_formula(self):
        surface = self.shader("surface_color.glsl")
        for line in ("normal = dot(normal, view_dir) < 0.0 ? -normal : normal;",
                     "* max(dot(normal, look.light.xyz), 0.0);",
                     "float facing = dot(normal, view_dir);",
                     "vec3 rgb = look.color.rgb * light; float alpha = look.color.a;",
                     "float slant = 1.0 - facing; "
                     "vec3 mirrored = 2.0 * facing * normal - view_dir;",
                     "float far = clamp(distance_m * 0.1 - 0.4, 0.0, 1.0); "
                     "float outer = min(dot(position.xz, position.xz) / 5.8, 1.0); "
                     "alpha *= mix(1.05, 0.1 + 1.02 * outer * outer, far); "
                     "rgb *= mix(vec3(1.0), vec3(0.75, 0.9, 1.0), far);",
                     "stripe *= max(1.0 - 1.6 * along * along, 0.0);",
                     "rgb = mix(rgb, look.edge_color.rgb, shine); "
                     "alpha = mix(alpha, 1.0, shine);",
                     "float edge = detail.y * look.edge_color.a; float band = detail.z; "
                     "float line = max(smoothstep(0.5, 0.75, band), "
                     "0.6 * max(1.0 - 4.0 * band, 0.0)); "
                     "line = mix(line, 1.0, clamp((distance_m - 4.0) / 8.0, 0.0, 1.0));",
                     "rgb = mix(rgb, mix(inside, look.edge_color.rgb, line), edge); "
                     "alpha = mix(alpha, 0.65 + 0.35 * line, edge);",
                     "alpha *= fade; "
                     "return vec4(rgb * alpha + look.edge_color.rgb * (gleam * fade), alpha);"):
            with self.subTest(line):
                self.assertTrue(line in surface, "surface_color.glsl has no such line")


if __name__ == "__main__":
    result = unittest.TextTestRunner(verbosity=1).run(
        unittest.defaultTestLoader.loadTestsFromModule(sys.modules[__name__]))
    sys.exit(not result.wasSuccessful())
