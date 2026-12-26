"""Tests for looks.py, colours.py and wall_sketches.py.

    blender --background --factory-startup --python-exit-code 1 \
        --python tools/assets/lib/test_looks.py
"""

import json
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import colours  # noqa: E402
import looks  # noqa: E402
import wall_sketches  # noqa: E402
import walls  # noqa: E402

STYLE = json.loads((Path(__file__).resolve().parents[1] / "style.json").read_text("utf-8"))
WORLDS = list(STYLE["worlds"])


class Colours(unittest.TestCase):
    def test_there_and_back(self):
        for colour in ("#000000", "#FFFFFF", "#7C5CD6", "#00B37A", "#F1D9A0"):
            self.assertEqual(colours.from_oklch(*colours.oklch(colour)), colour)

    def test_known_values(self):
        self.assertAlmostEqual(colours.contrast("#FFFFFF", "#000000"), 21)
        self.assertAlmostEqual(colours.contrast("#767676", "#FFFFFF"), 4.54, places=2)
        light, strength, hue = colours.oklch("#FF0000")
        self.assertAlmostEqual(light, 0.628, places=3)
        self.assertAlmostEqual(strength, 0.258, places=3)
        self.assertAlmostEqual(hue, 29.2, places=1)

    def test_too_strong_colours_get_weaker(self):
        light, strength, hue = colours.oklch(colours.from_oklch(0.6, 0.4, 200))
        self.assertAlmostEqual(light, 0.6, places=2)
        self.assertLess(strength, 0.15)
        self.assertLess(colours.hue_gap(hue, 200), 2)


class Endless(unittest.TestCase):
    def test_generator_is_the_one_of_the_game(self):
        # The numbers in packages/smashwell_core/test/seeded_random_test.dart.
        random = looks.Pcg32(42, 54)
        self.assertEqual([random.next() for _ in range(3)], [0xa15c02b7, 0x7b47f409, 0xba1d3330])

    def test_order_does_not_matter(self):
        forward = [looks.endless_world(STYLE, 7, n) for n in range(30)]
        back = [looks.endless_world(STYLE, 7, n) for n in reversed(range(30))]
        self.assertEqual(forward, back[::-1])

    def test_all_kits_before_one_returns(self):
        for seed in range(50):
            kits = [looks.endless_world(STYLE, seed, n)["wallKit"] for n in range(24)]
            self.assertEqual(sorted(kits), WORLDS)
            self.assertNotEqual(kits[0], WORLDS[-1])

    def test_limits(self):
        for seed in range(300):
            before = STYLE["worlds"][WORLDS[-1]]
            for number in range(6):
                look = looks.endless_world(STYLE, seed, number)
                three = look["main"], look["dark"], look["accent"]
                self.assertEqual(looks.too_faint(STYLE, *three[:2], look["fogBrightness"]), [])
                self.assertLessEqual(len(look["gemsNeedingRim"]), 1)
                self.assertGreaterEqual(colours.distance(before["main"], look["main"]),
                                        STYLE["endless"]["neighbourDistance"])
                for *_, found in looks.text_contrasts(STYLE, looks.screen_colours(STYLE, *three)):
                    self.assertGreaterEqual(found, STYLE["screens"]["leastContrast"])
                self.assertEqual(len(set(look["props"])), 3)
                if look["guestKit"]:
                    self.assertEqual(*(STYLE["worlds"][look[k]]["family"]
                                       for k in ("wallKit", "guestKit")))
                before = look


class Open(unittest.TestCase):
    OPEN = STYLE["openWorlds"]

    def test_large_and_small_lights_keep_their_limits(self):
        glow, bright = self.OPEN["glow"], 0
        for world in self.OPEN["worlds"].values():
            for key in ("light", "second"):
                large, small = (colours.oklch(looks.glow_seen(STYLE, world[key], small))[0]
                                for small in (False, True))
                self.assertLessEqual(large, glow["largeLight"] + 0.005)
                near = looks.near_gem(STYLE, world[key])
                self.assertLessEqual(small, glow["largeLight" if near else "smallLight"] + 0.005)
                bright += not near
        # Else the worlds lose the look that the owner chose.
        self.assertGreater(bright, 24)

    def test_near_a_gem(self):
        worlds = self.OPEN["worlds"]
        self.assertEqual(looks.near_gem(STYLE, worlds["w05"]["light"]), "amber")
        self.assertEqual(looks.near_gem(STYLE, worlds["w20"]["light"]), "jade")
        self.assertIsNone(looks.near_gem(STYLE, worlds["w02"]["light"]))

    def test_small_parts(self):
        self.assertTrue(looks.is_small(STYLE, {"on": "near", "width": 0.6}))
        self.assertFalse(looks.is_small(STYLE, {"on": "near", "width": 0.61}))
        self.assertTrue(looks.is_small(STYLE, {"on": "ground", "width": 7}))

    def test_ring_of_a_gap_pane_never_looks_like_a_gem(self):
        for world in self.OPEN["worlds"].values():
            ring = looks.gap_ring(STYLE, world)
            for gem in STYLE["gems"].values():
                self.assertGreaterEqual(colours.distance(ring, gem["colour"]),
                                        self.OPEN["glow"]["nearGem"])
            self.assertGreater(colours.distance(ring, world["haze"]), 0.4)

    def test_lava_without_the_limit_would_hide_amber(self):
        ember = self.OPEN["worlds"]["w05"]
        amber = STYLE["gems"]["amber"]["colour"]
        self.assertLess(colours.distance(amber, ember["light"]), 0.15)
        self.assertGreater(colours.distance(amber, looks.glow_seen(STYLE, ember["light"])), 0.25)

    def test_values_for_the_game(self):
        self.assertEqual(looks.VALUES.read_text("utf-8"), looks.endless_values(STYLE),
                         "run looks.py --write-values, and then the tests of the game")

    def test_endless(self):
        order = [looks.endless_open(STYLE, 7, n) for n in range(30)]
        self.assertEqual([looks.endless_open(STYLE, 7, n) for n in reversed(range(30))],
                         order[::-1])
        for seed in range(100):
            before = self.OPEN["worlds"]["w24"]["light"]
            for number in range(6):
                look = looks.endless_open(STYLE, seed, number)
                for room in [None, *self.OPEN["rooms"]]:
                    self.assertEqual(looks.open_too_faint(STYLE, look, room), [])
                self.assertGreaterEqual(colours.distance(before, look["light"]),
                                        STYLE["endless"]["neighbourDistance"])
                for _, found in looks.open_contrasts(STYLE, looks.open_screen(STYLE, look)):
                    self.assertGreaterEqual(found, self.OPEN["screens"]["leastContrast"])
                before = look["light"]


class Sketches(unittest.TestCase):
    def test_rim_rule(self):
        self.assertEqual(list(wall_sketches.SKETCHES), WORLDS)
        for world in WORLDS:
            nearest, far, deep, widest = wall_sketches.measure(world)
            self.assertGreaterEqual(nearest, walls.NEAREST_M - 1e-9, world)
            self.assertLessEqual(far, walls.RIM_FAR_SHARE, world)
            self.assertLessEqual(deep, walls.RIM_DEEP_SHARE, world)
            self.assertLessEqual(widest, walls.RIM_DEEP_WIDTH_M, world)


if __name__ == "__main__":
    result = unittest.main(argv=["test_looks"], exit=False).result
    sys.exit(not result.wasSuccessful())
