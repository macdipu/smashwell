"""Tests for the rules of open kits in lib/kit_rules.py, through check.py, and for the shapes.

    blender --background --factory-startup --python-exit-code 1 \
        --python tools/assets/test_kits.py

Each rule must pass a good model and fail one that is broken on purpose. The models are simple ones
made here, so the tests do not need a built kit.
"""

import json
import math
import random
import sys
import tempfile
import unittest
from pathlib import Path

import bpy
import numpy as np

sys.path[:0] = [str(Path(__file__).resolve().parent), str(Path(__file__).resolve().parent / "lib")]
import asset_config  # noqa: E402
import blender_tools as tools  # noqa: E402
import check  # noqa: E402
import geometry  # noqa: E402
import kit_rules  # noqa: E402
import kit_shapes  # noqa: E402
import kits  # noqa: E402
import test_check  # noqa: E402

STYLE, MANIFEST = asset_config.load()
GLOW = (1.0, 0.0, 1.0, 1.0)
FACTS = {"landmarks": 3, "props": 4, "goesOn": [1],
         "halos": {"mark_01": [{"x": 0.5, "y": 18, "z": 3.3, "radius": 5.2}]}}


class Model:
    """Triangles with a colour for each corner, all with flat normals."""

    def __init__(self):
        self.triangles, self.colours = [], []

    def add(self, corners, colours, times=1):
        self.triangles += [tuple(corners)] * times
        self.colours += [list(colours)] * times

    def quad(self, corners, colours):
        for pick in ((0, 1, 2), (0, 2, 3)):
            self.add([corners[i] for i in pick], [colours[i] for i in pick])

    def glow(self, x, y, z, size=0.1, deep=None):
        half, deep = size / 2, (deep or size) / 2
        self.quad([(x - half, y, z - deep), (x - half, y, z + deep), (x + half, y, z + deep),
                   (x + half, y, z - deep)], [GLOW] * 4)

    def tube(self, radius, bottom, top, sides=8, slot=2, top_radius=None):
        def at(k, r, y):
            angle = math.tau * (k % sides) / sides
            return (r * math.cos(angle), y, r * math.sin(angle))
        shades = [(0.5 if k % 2 else 1.0, 0.0, slot / 3, 1.0) for k in range(sides + 1)]
        shades[-1] = shades[0]
        high = top_radius or radius
        for k in range(sides):
            self.quad([at(k, radius, bottom), at(k, high, top), at(k + 1, high, top),
                       at(k + 1, radius, bottom)], [shades[k], shades[k], shades[k + 1], shades[k + 1]])

    def arc(self, inner, outer, y, degrees, steps=24):
        def at(n, r):
            angle = math.radians(degrees) * n / steps
            return (r * math.cos(angle), y, r * math.sin(angle))
        for n in range(steps):
            one, two = ((0.5 if k % 2 else 1.0, 0.1, 1 / 3, 1.0) for k in (n, n + 1))
            self.quad([at(n, inner), at(n + 1, inner), at(n + 1, outer), at(n, outer)],
                      [one, two, two, one])

    def ring(self, middle, inner, outer, sides=10):
        def at(k, r):
            angle = math.tau * (k % sides) / sides
            return (middle[0] + r * math.cos(angle), middle[1], middle[2] + r * math.sin(angle))
        for k in range(sides):
            self.quad([at(k, inner), at(k + 1, inner), at(k + 1, outer), at(k, outer)], [GLOW] * 4)


def ground():
    model = Model()
    sides, dark, light = 24, (0.5, 0.0, 0.0, 1.0), (1.0, 0.1, 0.0, 1.0)
    for k in range(sides):
        a, b = ((330 * math.cos(math.tau * (n % sides) / sides), -4.0,
                 330 * math.sin(math.tau * (n % sides) / sides)) for n in (k, k + 1))
        model.add([(0.0, 0.0, 0.0), b, a], [dark, light, light])
    model.glow(50, 5, 50, 4)
    return model


def mark(high=24.0, glow=0.3):
    model = Model()
    model.tube(1.0, 0.0, high)
    model.glow(2, 5, 0, glow)
    return model


def frame(inner=3.05, y=-0.2, degrees=200, glow=0.1):
    model = Model()
    model.arc(inner, 3.4, y, degrees)
    model.glow(0, y + 0.02, 3.2, glow)
    return model


def thing(radius=1.0):
    model = Model()
    model.tube(radius, 0.0, 1.5, top_radius=0.6 * radius)
    model.glow(0, 1.6, 0, 0.3)
    return model


GOOD = {"ground_01": ground, "mark_01": mark, "mark_02": lambda: mark(16), "mark_03": lambda: mark(13),
        "frame_01": frame, **{f"thing_{n:02d}": thing for n in (1, 2, 3, 4)}}


class KitTest(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.folder = Path(folder.name)
        self.facts(FACTS)

    def facts(self, facts):
        text = facts if isinstance(facts, str) else json.dumps(facts)
        (self.folder / "w02_kit.json").write_text(text, encoding="utf-8")

    def save(self, part, model, normals=None):
        points = [p for t in model.triangles for p in t]
        triangles = [tuple(range(n, n + 3)) for n in range(0, len(points), 3)]
        points, triangles, flat = test_check.split(points, triangles)
        colours = [c for own in model.colours for c in own]
        test_check.write_glb(self.folder / f"w02_{part}.glb",
                             [(points, triangles, normals(flat) if normals else flat, 0)],
                             [test_check.material(f"w02_{part}")],
                             extra={"COLOR_0": (colours, "VEC4")} if colours else None)

    def check(self, name):
        return check.check_asset(f"w02_{name}", self.folder, STYLE, MANIFEST)[0]

    def problems(self, part, model=None, normals=None):
        self.save(part, model or GOOD[part](), normals)
        return self.check(part)

    def assertFails(self, text, part, model, normals=None):
        found = self.problems(part, model, normals)
        self.assertIn(text, "; ".join(found))


class Models(KitTest):
    def test_good_kit(self):
        self.assertEqual(list(GOOD), kits.models("w02"))
        for part in GOOD:
            self.assertEqual(self.problems(part), [], part)
        self.assertEqual(self.check("kit"), [])

    def test_every_part_has_a_limit_of_triangles(self):
        for part, limit in (("ground_01", 1900), ("mark_02", 1500), ("frame_01", 300),
                            ("thing_01", 280)):
            model = GOOD[part]()
            while len(model.triangles) <= limit:
                model.glow(0, 1 + 0.001 * len(model.triangles), 0, 0.01)
            self.assertFails(f"{limit}", part, model)

    def test_open_surface(self):
        model = thing()
        model.triangles[0] = (*model.triangles[0][:2], model.triangles[0][0])
        self.assertFails("no area", "thing_01", model)
        model = thing()
        a, b, c = model.triangles[0]
        model.triangles[0] = (a, c, b)
        self.assertFails("inside-out", "thing_01", model)
        self.assertFails("points to their back", "thing_01",
                         thing(), lambda flat: [tuple(-v for v in flat[0]), *flat[1:]])

    def test_corner_colours(self):
        def spoiled(change, corners=(0, 1, 2)):
            model = thing()
            for k in corners:
                colour = list(model.colours[0][k])
                change(colour)
                model.colours[0][k] = tuple(colour)
            return model
        self.assertFails("alpha is not 1", "thing_01", spoiled(lambda c: c.__setitem__(3, 0.5)))
        self.assertFails("blue is not", "thing_01", spoiled(lambda c: c.__setitem__(2, 0.5)))
        self.assertFails("1 triangles mix two colours", "thing_01",
                         spoiled(lambda c: c.__setitem__(2, 0.0), (0,)))
        model = thing()
        model.colours[-1] = [(0.7, 0.0, 1.0, 1.0)] * 3
        self.assertFails("a glowing face is not red 1", "thing_01", model)
        model = thing()
        del model.triangles[-2:], model.colours[-2:]
        self.assertFails("nothing glows", "thing_01", model)
        model = thing()
        model.colours = [[GLOW] * 3 for _ in model.colours]
        self.assertFails("has no colour of its own", "thing_01", model)
        model = thing()
        model.colours = [[(1.0, *c[1:]) for c in own] for own in model.colours]
        self.assertFails("baked shadow goes from", "thing_01", model)

    def test_no_corner_colours(self):
        model = thing()
        model.colours = []
        self.assertFails("has no COLOR_0", "thing_01", model)

    def test_glowing_parts_stay_small(self):
        for part, model, limit in (("mark_01", mark(glow=0.7), 0.6),
                                   ("frame_01", frame(glow=0.2), 0.15)):
            self.assertFails(f"m wide, at most {limit}", part, model)
        model = ground()
        model.glow(-80, 5, 0, 8)
        self.assertFails("8.00 m wide, at most 7.5", "ground_01", model)
        model = mark()
        model.glow(0, 9, 4, 0.4, 5)  # A line may be long.
        self.assertEqual(self.problems("mark_01", model), [])

    def test_a_glowing_ring_looks_like_a_gap(self):
        for outer, fails in ((1.0, True), (0.4, False)):
            model = mark()
            model.ring((0, 9, 4), outer - 0.2, outer)
            found = "; ".join(self.problems("mark_01", model))
            self.assertEqual("opening of a gap pane" in found, fails, found)

    def test_width_of_a_turned_piece(self):
        for turn in (0.0, 0.4, 1.1):
            across, up = (math.cos(turn), math.sin(turn), 0), (0, 0, 1)
            points = [tuple(a * 0.3 * i + u * 2 * j for a, u in zip(across, up))
                      for i, j in ((0, 0), (1, 0), (1, 1), (0, 1))]
            narrow, long = kit_rules.width(points, [(0, 1, 2), (0, 2, 3)])
            self.assertAlmostEqual(narrow, 0.3, 2)
            self.assertAlmostEqual(long, math.hypot(0.3, 2), 1)

    def test_faces_that_nobody_sees(self):
        model = thing()
        model.quad([(-1, 0, -1), (1, 0, -1), (1, 0, 1), (-1, 0, 1)], [(1.0, 0.0, 2 / 3, 1.0)] * 4)
        self.assertFails("faces down, where nobody sees it", "thing_01", model)

    def test_sizes(self):
        self.assertFails("is 25.00 m high", "mark_02", mark(25))
        self.assertFails("is 11.00 m high", "mark_02", mark(11))
        self.assertFails("is 0.80 m wide", "thing_01", thing(0.4))
        self.assertFails("is 6.40 m wide", "thing_01", thing(3.2))
        model = ground()
        model.triangles = [tuple((x * 0.9, y, z * 0.9) for x, y, z in t) for t in model.triangles]
        self.assertFails("it should be 330", "ground_01", model)
        model = ground()
        model.glow(20, 30, 0, 4)
        self.assertFails("34.0 m high, at most 20", "ground_01", model)
        model = thing()
        model.triangles = [tuple((x, y - 2, z) for x, y, z in t) for t in model.triangles]
        self.assertFails("its foot should be near 0", "thing_01", model)

    def test_a_landmark_that_goes_on_joins_itself(self):
        self.assertFails("no two ends to join", "mark_01", mark(23))
        self.assertEqual(self.problems("mark_02", mark(23)), [])  # It does not go on.

        def top(change):
            model = mark()
            for n, own in enumerate(model.triangles[:-2]):
                moved = [change(p, c) if p[1] == 24 else (p, c)
                         for p, c in zip(own, model.colours[n])]
                model.triangles[n] = tuple(p for p, _ in moved)
                model.colours[n] = [c for _, c in moved]
            return model
        self.assertFails("a gap shows", "mark_01", top(
            lambda p, c: ((p[0] + 0.01, p[1], p[2]), c)))
        self.assertFails("baked light of its two ends differs", "mark_01", top(
            lambda p, c: (p, (0.9 * c[0], *c[1:]))))
        model = mark()
        model.glow(3, 24.5, 0, 0.3)
        self.assertFails("reaches past its ends", "mark_01", model)

        def turned(flat):  # The normals of the first triangle, at one of its ends.
            x, _, z = flat[0]
            return [(x * 0.995, 0.0998, z * 0.995)] * 3 + flat[3:]
        self.assertFails("the light has a step", "mark_01", mark(), turned)
        (self.folder / "w02_kit.json").unlink()
        self.assertFails("w02_kit.json is missing", "mark_01", mark())

    def test_place_of_a_frame(self):
        self.assertFails("over the edge of the pane", "frame_01", frame(inner=2.99))
        self.assertFails("below the pane at its edge", "frame_01", frame(y=-0.1))
        self.assertFails("covers 75% of the way around", "frame_01", frame(degrees=270))
        self.assertFails("covers only", "frame_01", frame(degrees=60))

    def test_width_of_a_frame(self):
        def with_leaf(inside, outside, wide):
            model = frame()
            model.quad([(-wide, -0.3, inside), (-wide, -0.3, outside), (wide, -0.3, outside),
                        (wide, -0.3, inside)], [(1.0, 0.0, 0.0, 1.0)] * 4)
            return model
        self.assertEqual(self.problems("frame_01", with_leaf(3.3, 3.49, 0.1)), [])
        self.assertFails("reaches 3.5", "frame_01", with_leaf(3.3, 3.55, 0.1))
        # What holds it goes on, in narrow places only.
        self.assertEqual(self.problems("frame_01", with_leaf(3.3, 4.5, 0.1)), [])
        self.assertEqual(self.problems("frame_01", with_leaf(4.1, 5.0, 0.8)), [])
        self.assertFails("at most 10% for what holds it", "frame_01", with_leaf(3.3, 4.5, 1.2))

    def test_a_ring_further_out_makes_a_tube_too(self):
        model = frame()
        model.arc(4.05, 4.6, -0.2, 300)
        self.assertFails("covers 84% of the way around", "frame_01", model)


class Facts(KitTest):
    def setUp(self):
        super().setUp()
        for part, make in GOOD.items():
            self.save(part, make())

    def assertFacts(self, text, **changes):
        self.facts({**FACTS, **changes})
        self.assertIn(text, "; ".join(self.check("kit")))

    def test_facts(self):
        halo = FACTS["halos"]["mark_01"][0]
        self.assertFacts("landmarks is 2, the kit has 3", landmarks=2)
        self.assertFacts("props is 5, the kit has 4", props=5)
        self.assertFacts("goesOn needs numbers", goesOn=[4])
        self.assertFacts("goesOn needs numbers", goesOn=[True])
        self.assertFacts("needs exactly the keys", more=1)
        self.assertFacts("mark_07, which is no model", halos={"mark_07": [halo]})
        self.assertFacts("needs the numbers x, y, z and radius", halos={"mark_01": [{"x": 1}]})
        self.assertFacts("needs the numbers x, y, z and radius", halos={"mark_01": []})
        self.assertFacts("has the radius 9", halos={"mark_01": [{**halo, "radius": 9}]})
        self.facts("{")
        self.assertIn("not valid JSON", self.check("kit")[0])

    def test_the_kit_as_a_whole(self):
        (self.folder / "w02_thing_03.glb").unlink()
        self.assertIn("w02_thing_03.glb is missing", self.check("kit")[0])
        (self.folder / "w02_thing_03.glb").write_bytes(b"0" * kit_rules.KIT_BYTES)
        self.assertIn("at most 330000", self.check("kit")[0])


class Home(unittest.TestCase):
    def picture(self):
        pixels = np.full((2340, 1080, 3), 0.1)
        pixels[1000:1200, 400:600] = 0.8
        return pixels

    def test_good(self):
        self.assertEqual(kit_rules.home_problems(self.picture(), 200_000), [])
        stars = self.picture()
        stars[300, ::10] = 0.35  # A few points of light do no harm.
        self.assertEqual(kit_rules.home_problems(stars, 200_000), [])

    def test_broken(self):
        def fails(text, pixels, size=200_000):
            self.assertIn(text, "; ".join(kit_rules.home_problems(pixels, size)))
        fails("is 1080 x 2000", self.picture()[:2000])
        fails("at most 300000", self.picture(), 300_001)
        for rows, name in ((slice(300, 320), "the name"), (slice(1700, 1720), "the buttons")):
            pixels = self.picture()
            pixels[rows, 200:800] = 0.5
            fails(f"the part for {name}", pixels)
        pixels = self.picture()
        pixels[300, 500] = 1
        fails("a star behind the name is as light as 1.000, at most 0.5", pixels)
        pixels = self.picture()
        pixels[1700, 500] = 0.35  # Not even one behind the buttons.
        fails("the part for the buttons", pixels)
        fails("hardly any light and dark", np.full((2340, 1080, 3), 0.1))

    def test_light_is_oklch(self):
        for colour in ("#63E9C4", "#002826", "#FFFFFF"):
            pixels = np.array([[asset_config.colours.rgb(colour)]])
            self.assertAlmostEqual(float(kit_rules.light_of(pixels)[0, 0]),
                                   asset_config.lightness(colour), 3)

    def test_the_file_is_read_from_the_top_down(self):
        rows = [[(255, 0, 0)] * 4, *[[(0, 0, 255)] * 4] * 2]
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder, "a.png")
            image = bpy.data.images.new("a", 4, 3)
            image.pixels = [v / 255 for row in rows[::-1] for p in row for v in (*p, 255)]
            image.file_format = "PNG"
            image.save(filepath=str(path))
            pixels = kit_rules.read_picture(path)
            self.assertEqual(pixels.shape, (3, 4, 3))
            np.testing.assert_allclose(pixels[0, 0], (1, 0, 0), atol=0.01)
            fake = Path(folder, "w02_home_01.webp")
            fake.write_bytes(path.read_bytes())
            with self.assertRaisesRegex(ValueError, "not a WebP"):
                kit_rules.read_picture(fake)


class Shapes(unittest.TestCase):
    """kit_shapes.py: what `build` makes of simple shapes."""

    def built(self, seed=1):
        tools.clear_scene()
        shape = kit_shapes.Shape(random.Random(seed))
        shape.tube([(0, 0, 0), (0.2, 1, 0), (0, 2, 0)], (0.3, 0.3, 0.2), 6, 2, bumps=0.1)
        place = shape.cap((0, 2.8, 0), 1.2, (0.1, 1, 0), 12, 0)
        shape.spot(place, 1.0, 0.3, 0.3)
        shape.glow((0, 2, 0), 2)
        obj = shape.build("part")
        mesh = obj.data
        return ([tuple(v.co) for v in mesh.vertices], [tuple(p.vertices) for p in mesh.polygons],
                [tuple(round(v, 3) for v in c.color) for c in mesh.color_attributes[0].data])

    def test_same_seed_same_shape(self):
        self.assertEqual(self.built(), self.built())
        self.assertNotEqual(self.built(), self.built(2))

    def test_no_face_that_the_camera_never_sees(self):
        points, triangles, _ = self.built()
        for t in triangles:
            normal = geometry.face_normal(points, t)
            self.assertGreater(normal[2], (kit_shapes.UNSEEN - 0.01) * math.hypot(*normal))

    def test_a_spot_throws_no_shadow(self):
        def shades(spot):
            tools.clear_scene()
            shape = kit_shapes.Shape(random.Random(1))
            place = shape.small_cap((0, 1, 0), 1, (0, 1, 0), 12, 0)
            if spot:
                shape.spot(place, 0.5, 0.5, 0.3)
            obj = shape.build("part")
            return [round(c.color[0], 3) for c in obj.data.color_attributes[0].data]
        without = shades(False)
        self.assertEqual(shades(True)[:len(without)], without)

    def test_glow_lights_what_is_near(self):
        shape = kit_shapes.Shape(random.Random(1))
        near, far = shape.add([(0, 0, 0), (0, -5, 0)])
        shape.glow((0, 1, 0), 3)
        self.assertGreater(shape.light_at(near, (0, 1, 0)), shape.light_at(near, (0, -1, 0)))
        self.assertEqual(shape.light_at(far, (0, 1, 0)), 0)


if __name__ == "__main__":
    result = unittest.TextTestRunner(verbosity=1).run(
        unittest.defaultTestLoader.loadTestsFromModule(sys.modules[__name__]))
    sys.exit(not result.wasSuccessful())
