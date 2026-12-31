"""Tests for the lands of the turned world: their rules in lib/land_rules.py, through check.py, their
places in lib/land_place.py, and that the same script gives the same file.

    blender --background --factory-startup --python-exit-code 1 \
        --python tools/assets/test_land.py

The land of w01 is built here. Each rule must pass it, and fail it after it is broken on purpose.
"""

import json
import math
import random
import sys
import tempfile
import unittest
from pathlib import Path

import bpy

sys.path[:0] = [str(Path(__file__).resolve().parent), str(Path(__file__).resolve().parent / "lib")]
import asset_config  # noqa: E402
import blender_tools as tools  # noqa: E402
import check  # noqa: E402
import glb  # noqa: E402
import land_facts  # noqa: E402
import land_place  # noqa: E402
import land_rules  # noqa: E402
import lands  # noqa: E402
from land_shapes import Land  # noqa: E402
from lands import w01  # noqa: E402

STYLE, MANIFEST = asset_config.load()
SEEDS = {asset["name"]: asset["seed"] for asset in MANIFEST["assets"]}


def build(part, folder, change=None):
    """Makes one model as make_land.py does. `change` may break it first."""
    name = f"w01_{part}"
    land = Land(random.Random(SEEDS[name]))
    w01.PARTS[part](land)
    if change:
        change(land)
    tools.clear_scene()
    obj = land.build(name, **w01.SHADOW[part.split("_")[0]])
    tools.set_material(obj, tools.material(name, **asset_config.material_values(STYLE, name)))
    path = folder / f"{name}.glb"
    tools.export_glb([obj], path)
    glb.pack_colours(path)
    return path


def write_facts(folder, change=None):
    facts = land_facts.facts(STYLE, "w01", w01)
    if change:
        change(facts)
    (folder / "w01_place.json").write_text(json.dumps(facts), encoding="utf-8")
    return facts


class LandTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.keep = tempfile.TemporaryDirectory()
        cls.folder = Path(cls.keep.name)
        for part in lands.models("w01"):
            build(part, cls.folder)
        cls.facts = write_facts(cls.folder)

    @classmethod
    def tearDownClass(cls):
        cls.keep.cleanup()

    def problems(self, part, change=None):
        """What check.py says of a model that was changed."""
        with tempfile.TemporaryDirectory() as folder:
            build(part, Path(folder), change)
            return check.check_asset(f"w01_{part}", Path(folder), STYLE, MANIFEST)[0]

    def expect(self, found, *words):
        text = "; ".join(found)
        for word in words:
            self.assertIn(word, text)

    def models(self):
        return {part: glb.read(self.folder / f"w01_{part}.glb") for part in lands.models("w01")}

    # --- The land as it is -----------------------------------------------------------------

    def test_every_part_passes(self):
        for part in [*lands.models("w01"), lands.FACTS]:
            with self.subTest(part):
                self.assertEqual(
                    check.check_asset(f"w01_{part}", self.folder, STYLE, MANIFEST)[0], [])

    def test_the_same_script_gives_the_same_bytes(self):
        with tempfile.TemporaryDirectory() as folder:
            for part in ("ground_01", "far_01", "piece_02", "hold_03"):
                self.assertEqual(build(part, Path(folder)).read_bytes(),
                                 (self.folder / f"w01_{part}.glb").read_bytes(), part)

    def test_what_may_move_is_marked(self):
        for part, moves in (("piece_03", True), ("hold_03", True), ("piece_01", False)):
            sways = [c[1] for c in glb.read(self.folder / f"w01_{part}.glb").parts[0].colours]
            self.assertEqual(max(sways) > 0, moves, part)

    # --- Broken models ----------------------------------------------------------------------

    def test_too_many_triangles(self):
        def more(land):
            for n in range(400):
                land.poly([(n, 0, 0), (n + 0.5, 0, 0), (n, 1, 0)], 0)
        self.expect(self.problems("piece_01", more), "the limit is 300")
        self.expect(self.problems("hold_01", more), "the limit is 125")

    def test_dark_models(self):
        def darken(land):
            land.faces = [(p, slot, (0.5,) * 3, sway, n) for p, slot, _, sway, n in land.faces]
        self.expect(self.problems("piece_02", darken), "shade goes from")

    def test_grounds_that_do_not_join(self):
        def lift(points, where):
            return tuple((x, y + (0.1 if where(x, z) else 0), z) for x, y, z in points)

        def one_end(land):
            land.faces = [(lift(p, lambda x, z: z > 39.99 and abs(x) < 20), *rest) for p, *rest in land.faces]

        def one_side(land):
            land.faces = [(lift(p, lambda x, z: abs(z) > 39.99 and x > 20), *rest) for p, *rest in land.faces]
        self.expect(self.problems("ground_01", one_end), "near and its far end differ")
        self.expect(self.problems("ground_01", one_side), "does not fit after half a turn")

    def test_light_that_changes_at_the_end(self):
        def dark_end(land):
            land.faces = [(p, slot, tuple(0.9 * s if q[2] > 39.99 else s for q, s in zip(p, shades)), *rest)
                          for p, slot, shades, *rest in land.faces]
        self.expect(self.problems("ground_02", dark_end), "near and its far end differ")

    def test_a_ground_with_a_hole_or_a_hill(self):
        def hole(land):
            land.faces = [f for f in land.faces if not all(30 < x < 60 for x, _, _ in f[0])]

        def hill(land):
            land.faces = [(tuple((x, y + 3 * max(0, 1 - math.hypot(x - 8, z) / 10), z) for x, y, z in p),
                           *rest) for p, *rest in land.faces]
        self.expect(self.problems("ground_01", hole), "has a hole")
        self.expect(self.problems("ground_01", hill), "near the way")

    def test_a_backdrop_that_ends_too_early(self):
        def narrow(land):
            land.faces = [f for f in land.faces if all(abs(x) < 300 for x, _, _ in f[0])]

        def short(land):
            land.faces = [f for f in land.faces if min(y for _, y, _ in f[0]) > 60]
        self.expect(self.problems("far_01", narrow), "degrees around the way ahead")
        self.assertTrue(self.problems("far_01", short))

    def test_a_piece_that_hangs_in_the_air(self):
        def lift(land):
            land.faces = [(tuple((x, y + 3, z) for x, y, z in p), *rest) for p, *rest in land.faces]
        self.expect(self.problems("piece_05", lift), "its foot should be")

    def test_holders(self):
        def inside(land):
            land.bar((2, 0, 0), (6, 0, 0), 0.05, 0, 3)

        def loose(land):
            land.faces = [f for f in land.faces if all(math.hypot(x, y) > 3.3 for x, y, _ in f[0])]

        def short(land):
            land.faces = [(tuple((x, max(y, -14), z) for x, y, z in p), *rest) for p, *rest in land.faces]

        def bare(land):
            land.faces = [(p, 0 if min(y for _, y, _ in p) < -10 else slot, *rest)
                          for p, slot, *rest in land.faces]
        self.expect(self.problems("hold_01", inside), "inside its rim")
        self.expect(self.problems("hold_01", loose), "touches the pane at 0 places")
        self.expect(self.problems("hold_02", short), "goes down to 14.00 m")
        self.expect(self.problems("hold_03", bare), "no foot of snow")

    # --- The list of facts --------------------------------------------------------------------

    def test_an_old_list_of_facts(self):
        with tempfile.TemporaryDirectory() as folder:
            write_facts(Path(folder), lambda facts: facts["pieces"][0].update(copies=9))
            self.expect(land_rules.facts_problems(Path(folder), "w01", STYLE), "Make it again")
            (Path(folder) / "w01_place.json").write_text("{", encoding="utf-8")
            self.expect(land_rules.facts_problems(Path(folder), "w01", STYLE), "not valid JSON")

    def test_missing_models(self):
        with tempfile.TemporaryDirectory() as folder:
            write_facts(Path(folder))
            self.expect(land_rules.facts_problems(Path(folder), "w01", STYLE), "w01_hold_03.glb", "missing")

    def changed(self, change):
        facts = json.loads(json.dumps(self.facts))
        change(facts)
        return facts

    def test_budget(self):
        models = self.models()
        self.assertEqual(land_rules.budget_problems(self.facts, models), [])
        many = self.changed(lambda facts: facts["pieces"][0].update(copies=20))
        self.expect(land_rules.budget_problems(many, models), "at most 10000")
        few = self.changed(lambda facts: facts["pieces"][0].update(copies=5))
        self.expect(land_rules.budget_problems(few, models), "before the haze")

    def test_colours(self):
        models = self.models()
        self.assertEqual(land_rules.paint_problems(STYLE, "w01", self.facts, models), [])
        green = self.changed(lambda facts: facts["paints"]["piece_01"].__setitem__(0, "#00FF00"))
        self.expect(land_rules.paint_problems(STYLE, "w01", green, models), "#00FF00 is no colour of the")
        less = self.changed(lambda facts: facts["paints"].pop("hold"))
        self.expect(land_rules.paint_problems(STYLE, "w01", less, models), "needs 4 colours for hold")

    def test_free_middle(self):
        models = self.models()
        self.assertEqual(land_rules.free_middle(STYLE, "w01", self.facts, models), [])
        models["piece_01"] = models["piece_03"]  # The tower, at the places and sizes of the chalet.
        self.assertEqual(land_rules.free_middle(STYLE, "w01", self.facts, models), [])
        for part in models["ground_02"].parts:
            part.points[0] = (0.0, 9.0, 0.0)
        self.expect(land_rules.free_middle(STYLE, "w01", self.facts, models), "ground_02 is 3.00 m")

    # --- Places -----------------------------------------------------------------------------------

    def test_places_are_those_of_the_game(self):
        """The numbers come from SeededRandom and TurnedPlace of the Dart code, with the grounds and
        pieces of this land. The lists hold kind, x, metres along the way and metres below the flight."""
        rng = land_place.SeededRandom(7, stream=0x3E21)
        self.assertEqual([rng.next_uint32() for _ in range(4)],
                         [1249747475, 3180631597, 229682209, 2176981075])
        self.assertEqual([land_place.ground_at(n, 3) for n in range(8)],
                         [(0, False), (1, True), (2, True), (0, False), (1, False), (0, True), (2, True),
                          (0, True)])
        known = [
            (0, 9.797, 1712.164, 12.399),
            (1, -11.18, 1685.842, 12.289),
            (2, 18.827, 1545.904, 11.414),
            (3, 30.564, 1624.453, 7.974),
            (4, -17.36, 1545.537, 11.599),
            (5, -66.022, 1554.403, -6.417),
            (6, -4.726, 1702.131, 12.193),
            (7, -6.357, 1760.82, 12.101),
        ]
        models = self.models()
        meshes = {part: land_place.Mesh(m.parts[0].points, m.parts[0].triangles)
                  for part, m in models.items()}
        places = land_place.Places([meshes[f"ground_{n:02d}"] for n in (1, 2, 3)],
                                   [meshes[own["model"]] for own in self.facts["pieces"]],
                                   self.facts["pieces"], math.radians(5), 12.0)
        for kind, x, depth, below in known:
            near = [math.dist((x, depth, below), (site["x"], site["depth"], 12 - site["foot"]))
                    for site in places.pieces_from(1500.0, kind)]
            self.assertLess(min(near), 0.01, f"kind {kind}")


if __name__ == "__main__":
    result = unittest.TextTestRunner(verbosity=1).run(
        unittest.defaultTestLoader.loadTestsFromModule(sys.modules[__name__]))
    sys.exit(not result.wasSuccessful())
