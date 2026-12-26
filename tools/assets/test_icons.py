"""Tests for the menu icons and their rules. Each rule must pass every icon and its plain version,
and fail an icon that is broken on purpose.

    blender --background --factory-startup --python-exit-code 1 \
        --python tools/assets/test_icons.py

The icons are drawn here, so the tests do not need any built asset.
"""

import importlib.util
import sys
import tempfile
import unittest
from pathlib import Path
from unittest import mock

import numpy as np

HERE = Path(__file__).resolve().parent
sys.path[:0] = [str(HERE), str(HERE / "lib")]
import asset_config  # noqa: E402
import check  # noqa: E402
import icon_rules  # noqa: E402
import icons  # noqa: E402
import png  # noqa: E402

STYLE, MANIFEST = asset_config.load()
SIZE, LINE, COLOUR = (STYLE["choices"][key] for key in ("uiIconPx", "uiIconLinePx", "uiIconColour"))


def plain_drawings():
    spec = importlib.util.spec_from_file_location("plain", HERE / "fallback" / "make_icon.py")
    module = importlib.util.module_from_spec(spec)
    # It only needs Blender to write files, and these tests also run without it.
    with mock.patch.dict(sys.modules, {"icon_file": mock.Mock()}):
        spec.loader.exec_module(module)
    return module.DRAWINGS


PLAIN = plain_drawings()


def picture(kind, drawings=icons.DRAWINGS, line=LINE):
    return icons.picture(icons.draw(drawings[kind], SIZE, line), COLOUR)


class TestIcons(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.folder = Path(folder.name)

    def problems(self, kind, pixels):
        name = f"ui_{kind}_01"
        png.write_colour(self.folder / f"{name}.png", pixels)
        return check.check_asset(name, self.folder, STYLE, MANIFEST)[0]

    def assert_only(self, text, kind, pixels):
        """Exactly one rule refuses it, and for this reason."""
        found = self.problems(kind, pixels)
        self.assertEqual(len(found), 1, found)
        self.assertIn(text, found[0])

    def test_manifest_drawings_and_rules_have_the_same_icons(self):
        names = [a["name"] for a in MANIFEST["assets"] if a["name"].startswith("ui_")]
        self.assertEqual(len(names), 20)
        self.assertEqual(names, [f"ui_{kind}_01" for kind in icons.DRAWINGS])
        self.assertEqual(names, list(icon_rules.RULES))
        self.assertEqual(list(PLAIN), list(icons.DRAWINGS))

    def test_all_icons_and_all_plain_ones_pass(self):
        for label, drawings in (("icon", icons.DRAWINGS), ("plain", PLAIN)):
            pictures = {kind: picture(kind, drawings) for kind in drawings}
            for kind, pixels in pictures.items():
                png.write_colour(self.folder / f"ui_{kind}_01.png", pixels)
            for kind, pixels in pictures.items():
                with self.subTest(label, kind=kind):
                    self.assertEqual(self.problems(kind, pixels), [])

    def test_a_plain_one_fits_among_the_others(self):
        for kind in icons.DRAWINGS:
            png.write_colour(self.folder / f"ui_{kind}_01.png", picture(kind))
        for kind in PLAIN:
            with self.subTest(kind=kind):
                self.assertEqual(self.problems(kind, picture(kind, PLAIN)), [])
                png.write_colour(self.folder / f"ui_{kind}_01.png", picture(kind))

    def test_the_same_drawing_gives_the_same_bytes(self):
        for kind in ("worlds", "feather"):
            files = [self.folder / f"{n}.png" for n in (1, 2)]
            for path in files:
                png.write_colour(path, picture(kind))
            self.assertEqual(files[0].read_bytes(), files[1].read_bytes())

    def test_size(self):
        self.assert_only("is 192 x 191, expected 192 x 192", "home", picture("home")[1:])

    def test_not_a_clear_png(self):
        self.assert_only("must be 8-bit red, green, blue and alpha", "home",
                         picture("home")[..., :3])
        (self.folder / "ui_home_01.png").write_bytes(b"not a picture")
        self.assertEqual(check.check_asset("ui_home_01", self.folder, STYLE, MANIFEST)[0],
                         ["not a PNG file"])

    def test_missing(self):
        self.assertEqual(check.check_asset("ui_home_01", self.folder, STYLE, MANIFEST)[0],
                         [f"ui_home_01.png is missing from {self.folder}"])

    def test_bytes(self):
        with mock.patch.object(icon_rules, "BYTES", 1000):
            self.assert_only("bytes, the limit is 1000", "home", picture("home"))

    def test_one_colour_also_where_it_is_clear(self):
        pixels = picture("home")
        pixels[0, 0, :3] = 0
        self.assert_only("1 pixels are not #FFFFFF", "home", pixels)

    def test_background_that_is_not_clear(self):
        pixels = picture("home")
        pixels[..., 3] = np.maximum(pixels[..., 3], 1)
        self.assertTrue(any("has 0 px of clear margin" in p for p in self.problems("home", pixels)))

    def test_cut_off(self):
        """The middle of the file moves up by 30 px, so the roof is cut off at the edge."""
        pixels = picture("home")
        pixels[..., 3] = np.concatenate([pixels[30:, :, 3], np.zeros((30, SIZE), np.uint8)])
        found = self.problems("home", pixels)
        self.assertTrue(any("has 0 px of clear margin" in p for p in found), found)

    def test_one_pixel_in_the_margin(self):
        pixels = picture("home")
        pixels[15, 96, 3] = 255
        self.assert_only("has 15 px of clear margin, needs 16", "home", pixels)

    def test_empty_and_faint(self):
        pixels = picture("home")
        pixels[..., 3] = 0
        self.assertTrue(self.problems("home", pixels))
        pixels = picture("home")
        pixels[..., 3] //= 2
        self.assertTrue(any("no line that covers" in p for p in self.problems("home", pixels)))

    def test_glow_in_the_file(self):
        pixels = picture("close")
        glow = pixels[..., 3].astype(float)
        for _ in range(20):
            glow = sum(np.roll(glow, move, axis) for axis in (0, 1) for move in (-1, 1)) / 4
        pixels[..., 3] = np.maximum(pixels[..., 3], glow)
        found = self.problems("close", pixels)
        self.assertTrue(any("is half clear" in p for p in found), found)

    def test_small(self):
        def small(d):
            d.shape(icons.box(6, 6, 18, 18, 1))
        self.assert_only("so it looks small", "home", picture("home", {"home": small}))

    def test_off_centre(self):
        def low(d):
            d.shape(icons.box(2.9, 9, 21.1, 21.1, 1))
        found = self.problems("home", picture("home", {"home": low}))
        self.assertTrue(any("middle of its outline" in p for p in found), found)

        def heavy(d):
            d.line([(3, 3), (21, 21)], *([(3, y), (6, y)] for y in range(6, 21, 3)))
        found = self.problems("home", picture("home", {"home": heavy}))
        self.assertTrue(any("middle of its area" in p for p in found), found)

    def test_line_width(self):
        for kind in ("home", "back"):
            with self.subTest(kind=kind):
                self.assert_only("of its lines are thinner than 14 px", kind,
                                 picture(kind, line=10))

    def test_blot(self):
        def blot(d):
            d.shape(icons.box(2.9, 2.9, 21.1, 21.1, 1))
            d.alpha[70:120, 70:120] = 1
        self.assert_only("has a solid part over", "home", picture("home", {"home": blot}))

    def test_too_much_like_another(self):
        png.write_colour(self.folder / "ui_pause_01.png", picture("pause"))
        self.assert_only("is too much like ui_pause_01: 1.00", "home", picture("pause"))

    def test_shape_of_another_power_up(self):
        for kind, other in (("feather", "rain"), ("burst", "feather"), ("rain", "burst"),
                            ("rain", "lock")):
            with self.subTest(kind=kind, other=other):
                found = self.problems(kind, picture(other))
                self.assertTrue(any("its model" in p for p in found), found)

    def test_power_up_the_wrong_way_round(self):
        for kind, turned in (("feather", picture("feather")[:, ::-1]),
                             ("rain", picture("rain")[::-1])):
            with self.subTest(kind=kind):
                found = self.problems(kind, turned)
                self.assertTrue(any("its model" in p for p in found), found)

    def test_the_rules_are_those_that_are_tested_here(self):
        """A new rule needs a broken icon in this file."""
        tested = {"small_file", "one_colour", "drawn", "clear_margin", "fills_square", "centred",
                  "line_width", "different", "like_model"}
        self.assertEqual({rule.__name__ for rules in icon_rules.RULES.values() for rule in rules},
                         tested)

    def test_opacity_of_the_fill_is_that_of_the_app(self):
        source = asset_config.REPO / "lib" / "app" / "screens" / "power_up_button.dart"
        self.assertIn(f"color.withValues(alpha: {icons.FILL})", source.read_text(encoding="utf-8"))


if __name__ == "__main__":
    result = unittest.TextTestRunner(verbosity=1).run(
        unittest.defaultTestLoader.loadTestsFromModule(sys.modules[__name__]))
    sys.exit(not result.wasSuccessful())
