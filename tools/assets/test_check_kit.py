"""Tests for the rules of open kits in lib/kit_rules.py. Each rule must pass a good piece and fail
a broken one, and every rule must have a broken one here.

    blender --background --factory-startup --python-exit-code 1 \
        --python tools/assets/test_check_kit.py

The pieces are made here by hand, so the tests do not need any built asset.
"""

import math
import sys
import tempfile
import unittest
from pathlib import Path
from types import SimpleNamespace

import numpy as np

sys.path[:0] = [str(Path(__file__).resolve().parent), str(Path(__file__).resolve().parent / "lib")]
import asset_config  # noqa: E402
import check  # noqa: E402
import kit_rules  # noqa: E402
import test_check  # noqa: E402

STYLE, MANIFEST = asset_config.load()
NAMES = {"thing": "w02_thing_01", "mark": "w02_mark_02", "stem": "w02_mark_01",
         "frame": "w02_frame_01", "ground": "w02_ground_01"}
GLOW = 1.0


def grid(place, across, down, colour):
    """Faces between places on a surface: place(u, v) with shares from 0 to 1, down the outside."""
    rows = []
    for j in range(down):
        for i in range(across):
            a, b, c, d = ((i / across, j / down), (i / across, (j + 1) / down),
                          ((i + 1) / across, (j + 1) / down), ((i + 1) / across, j / down))
            rows += [corners for corners in ((a, b, c), (a, c, d))]
    points = [[place(*uv) for uv in corners] for corners in rows]
    return faces(points, [[colour(*uv) for uv in corners] for corners in rows])


def faces(points, colours):
    """An array of (triangle, corner, 10): place, normal, colour. Faces without area are left out."""
    points, colours = np.array(points, float).round(5), np.array(colours, float)
    normals = np.cross(points[:, 1] - points[:, 0], points[:, 2] - points[:, 0])
    size = np.linalg.norm(normals, axis=1)
    normals = np.repeat((normals / np.maximum(size, 1e-12)[:, None])[:, None], 3, axis=1)
    return np.concatenate([points, normals, colours], axis=2)[size > 1e-7]


def spot(x, y, z, radius=0.1, colour=(1, 0, GLOW, 1), sides=6, inner=0.0):
    """A level patch, or a ring if inner is more than 0."""
    def place(u, v):
        far, angle = radius * (inner + (1 - inner) * v), -math.tau * u
        return x + far * math.cos(angle), y, z + far * math.sin(angle)
    return grid(place, sides, 1, lambda u, v: colour)


def dome(radius=1.2, high=1.0, x=0.0, z=0.0, foot=0.0):
    def place(u, v):
        angle, up = -math.tau * (u % 1), math.pi / 2 * (1 - v)
        return (x + radius * math.cos(up) * math.cos(angle), foot + high * math.sin(up),
                z + radius * math.cos(up) * math.sin(angle))
    return grid(place, 12, 4, lambda u, v: (1 - 0.6 * v, 0.3, 0, 1))


def pillar(height, radius=0.8, closed=True):
    def place(u, v):
        angle = -math.tau * (u % 1)
        return radius * math.cos(angle), height * (1 - v), radius * math.sin(angle)

    def colour(u, v):
        return 1 - 0.6 * math.sin(math.pi * v), 0.3, 1 / 3, 1
    side = grid(place, 10, 8, colour)
    top = [spot(0, height, 0, radius, (1, 0.3, 1 / 3, 1), 10)] if closed else []
    # Lights beside the pillar, just above a small step.
    return np.concatenate([side, *top, dome(0.6, 0.5, 1.0, 0, 6), spot(1.0, 6.55, 0)])


def frame(first=0, last=240, near=3.05, far=3.4, up=-0.2):
    def place(u, v):
        angle = -math.radians(first + (last - first) * u)
        distance = near + (far - near) * v
        return distance * math.cos(angle), up - 0.1 * v, distance * math.sin(angle)
    return grid(place, 24, 1, lambda u, v: (1 - 0.5 * v, 0.3, 0, 1))


def ground(rings=(0, 20, 45, 80, 140, 220, 330)):
    parts = []
    for a, b in zip(rings, rings[1:]):
        def place(u, v, a=a, b=b):
            angle, far = -math.tau * (u % 1), a + (b - a) * v
            return far * math.cos(angle), 0, far * math.sin(angle)
        parts.append(grid(place, 40, 1, lambda u, v: (0.5 + 0.5 * (round(u * 40) % 2), 0.3, 0, 1)))
    return np.concatenate([*parts, spot(30, 5, 0, 3)])


GOOD = {"thing": lambda: np.concatenate([dome(), spot(0, 1.05, 0)]),
        "mark": lambda: pillar(15), "stem": lambda: pillar(24, closed=False),
        "frame": lambda: np.concatenate([frame(), spot(3.2, -0.15, 0, 0.05)]),
        "ground": ground}


def moved(piece, x=0, y=0, z=0):
    piece = piece.copy()
    piece[..., :3] += (x, y, z)
    return piece


def coloured(piece, channel, value, rows=slice(None), corners=slice(None)):
    piece = piece.copy()
    piece[rows, corners, 6 + channel] = value
    return piece


def flipped(piece):
    """The same places seen from the other side."""
    piece = piece[:, ::-1].copy()
    piece[..., 3:6] *= -1
    return piece


def with_part(kind, *parts):
    return np.concatenate([GOOD[kind](), *parts])


def higher_end(piece):
    """Colours that differ at the upper end only."""
    piece = piece.copy()
    piece[..., 6][piece[..., 1] > 23.9] = 0.8
    return piece


def bent_normals():
    piece = GOOD["thing"]()
    piece[3, :, 3:6] *= -1
    return piece


def ring_of_light(radius):
    return grid(lambda u, v: ((radius + 0.1 * v) * math.cos(-math.tau * u), 0.75,
                              (radius + 0.1 * v) * math.sin(-math.tau * u)),
                40, 1, lambda u, v: (1, 0, GLOW, 1))


# (kind, broken piece, the rule that must find it, a part of its message)
BROKEN = [
    ("thing", lambda: with_part("thing", *[spot(0.5, 1 + 0.01 * n, 0.3, 0.05, (1, 0.3, 0, 1))
                                           for n in range(35)]), "triangles", "the limit is 280"),
    ("mark", lambda: with_part("mark", *[dome(1, 1, 2, 0, 1 + n / 10) for n in range(16)]),
     "triangles", "the limit is 1500"),
    ("frame", lambda: with_part("frame", *[spot(3.2, -0.2 - n / 100, 0.5, 0.05, (1, 0.3, 0, 1))
                                           for n in range(50)]), "triangles", "the limit is 300"),
    ("ground", lambda: with_part("ground", *[dome(9, 4, 50, 20, n) for n in range(18)]),
     "triangles", "the limit is 1900"),
    ("thing", lambda: with_part("thing", dome()), "open_surface", "used twice in one direction"),
    ("thing", bent_normals, "open_surface", "inside-out normals"),
    ("thing", lambda: with_part("thing", flipped(spot(0, 0, 0, 1.2, (0.3, 0, 0, 1), 12))),
     "nothing_unseen", "never sees them"),
    ("mark", lambda: pillar(15, closed=False), "no_backs", "backs of faces"),
    ("thing", lambda: np.concatenate([dome()[24:], spot(0, 1.05, 0)]), "no_backs",
     "backs of faces"),
    ("thing", lambda: coloured(GOOD["thing"](), 2, 0.5, slice(4)), "layout", "no slot"),
    ("thing", lambda: coloured(GOOD["thing"](), 2, 1 / 3, 5, 0), "layout", "different slots"),
    ("thing", lambda: coloured(GOOD["thing"](), 3, 0.5), "layout", "alpha is not 1"),
    ("thing", lambda: coloured(GOOD["thing"](), 1, 0.95, slice(3)), "layout", "the most is 0.8"),
    ("thing", lambda: coloured(GOOD["thing"](), 0, 0.5, slice(-6, None)), "layout",
     "must have red 1 and green 0"),
    ("thing", lambda: coloured(GOOD["thing"](), 1, 0.0), "layout", "nothing receives the light"),
    ("thing", lambda: coloured(GOOD["thing"](), 0, 1.0), "layout", "no baked shadow"),
    ("thing", lambda: with_part("thing", spot(1.4, 2, 0)), "glowing", "no dark face beside"),
    ("thing", lambda: with_part("thing", spot(0.1, 1.1, 0, 0.4)), "glowing", "look like a gem"),
    ("mark", lambda: with_part("mark", spot(1, 6.7, 0, 1.4)), "glowing", "m wide, the limit is 0.6"),
    ("frame", lambda: with_part("frame", spot(3.2, -0.14, 0.5, 0.1)), "glowing",
     "the limit is 0.15"),
    ("ground", lambda: with_part("ground", spot(60, 5, 0, 9)), "glowing", "the limit is 7.5"),
    ("thing", lambda: with_part("thing", ring_of_light(0.9)), "no_false_opening", "0.9 m radius"),
    ("mark", lambda: pillar(11), "size", "must be 12 to 24"),
    ("mark", lambda: pillar(25), "size", "must be 12 to 24"),
    ("mark", lambda: moved(GOOD["mark"](), y=2), "size", "must be at the centre point"),
    ("stem", lambda: pillar(23.9, closed=False), "size", "exactly from 0 to 24"),
    ("thing", lambda: np.concatenate([dome(0.45, 0.4), spot(0, 0.45, 0)]), "size", "is 0.90 m wide"),
    ("thing", lambda: np.concatenate([dome(3.1), spot(0, 1.05, 0)]), "size", "is 6.20 m wide"),
    ("thing", lambda: moved(GOOD["thing"](), 1), "size", "from its centre point"),
    ("ground", lambda: ground((0, 20, 45, 80, 140, 220, 300)), "size", "expected 330"),
    ("mark", lambda: moved(GOOD["mark"](), -3.4), "free_middle", "free up to 3.3"),
    ("stem", lambda: moved(GOOD["stem"](), -3.4), "free_middle", "free up to 3.3"),
    ("stem", lambda: higher_end(GOOD["stem"]()), "joins_itself", "do not match"),
    ("stem", lambda: pillar(24), "joins_itself", "do not match"),
    ("frame", lambda: with_part("frame", frame(near=2.99)[:2]), "frame_place", "starts at 3.005"),
    ("frame", lambda: moved(GOOD["frame"](), y=0.1), "frame_place", "0.12 m below the pane"),
    ("frame", lambda: with_part("frame", frame(0, 250, 3.45, 3.9, -0.4)), "frame_place",
     "the limit is 67%"),
    ("frame", lambda: np.concatenate([frame(0, 100), spot(3.2, -0.15, 0, 0.05)]), "frame_place",
     "less than a third"),
    ("ground", lambda: GOOD["ground"]()[150:], "ground_whole", "has holes"),
    ("ground", lambda: ground((0, 80, 200, 220, 240, 260, 280, 300, 330)), "ground_whole",
     "not finer in the middle"),
]


class Kit(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.temporary = tempfile.TemporaryDirectory()
        cls.folder = Path(cls.temporary.name)

    @classmethod
    def tearDownClass(cls):
        cls.temporary.cleanup()

    def problems(self, name, piece):
        corners = piece.reshape(-1, 10)
        triangles = np.arange(len(corners)).reshape(-1, 3).tolist()
        test_check.write_glb(
            self.folder / f"{name}.glb", [(corners[:, :3].tolist(), triangles,
                                           corners[:, 3:6].tolist(), 0)],
            [test_check.material(name)], extra={"COLOR_0": (corners[:, 6:].tolist(), "VEC4")})
        return check.check_asset(name, self.folder, STYLE, MANIFEST)[0]

    def test_good(self):
        for kind, piece in GOOD.items():
            with self.subTest(kind):
                self.assertEqual(self.problems(NAMES[kind], piece()), [])

    def test_broken(self):
        for kind, piece, rule, message in BROKEN:
            with self.subTest(f"{kind}: {rule}: {message}"):
                self.assertIn(message, "\n".join(self.problems(NAMES[kind], piece())))

    def test_each_rule_finds_its_own(self):
        """The rule named in BROKEN gives the message, so the test fails if it is removed."""
        for kind, piece, rule, message in BROKEN:
            with self.subTest(f"{kind}: {rule}"):
                rules = check.KIT_RULES["mark" if kind == "stem" else kind]
                self.assertIn(getattr(kit_rules, rule), rules)
        used = {rule for rules in check.KIT_RULES.values() for rule in rules
                if getattr(rule, "__module__", "") == "kit_rules"}
        tested = {getattr(kit_rules, rule) for _, _, rule, _ in BROKEN}
        self.assertEqual(used - tested, {kit_rules.home_problems})

    def test_a_ring_with_gaps_is_allowed(self):
        teeth = [ring_of_light(0.9)[i:i + 4] for i in range(0, 80, 10)]
        self.assertEqual(self.problems("w02_thing_01", with_part("thing", *teeth)), [])

    def test_hangers_may_rise_beside_the_pane(self):
        self.assertEqual(self.problems("w02_frame_01", with_part(
            "frame", dome(0.5, 0.4, 4.5, 0, 0.8))), [])

    def test_no_colours(self):
        piece = GOOD["thing"]()
        corners = piece.reshape(-1, 10)
        test_check.write_glb(self.folder / "w02_thing_02.glb", [(
            corners[:, :3].tolist(), np.arange(len(corners)).reshape(-1, 3).tolist(),
            corners[:, 3:6].tolist(), 0)], [test_check.material("w02_thing_02")])
        found = check.check_asset("w02_thing_02", self.folder, STYLE, MANIFEST)[0]
        self.assertIn("layout could not run: ValueError('colours are missing')", found)

    def test_every_kit_asset_has_rules(self):
        names = [a["name"] for a in MANIFEST["assets"]
                 if asset_config.KIT_NAME.fullmatch(a["name"])]
        self.assertGreater(len(names), 200)
        self.assertEqual([n for n in names if not check.rules_for(n)], [])

    def test_same_section_height_in_both_files(self):
        import kit
        self.assertEqual(kit.SECTION_M, kit_rules.SECTION_M)


class Home(unittest.TestCase):
    def problems(self, change=None, size=200_000, shape=(2340, 1080)):
        light = np.full(shape, 0.2)
        light[600:1200, 300:800] = 0.8
        if change:
            rows, columns, value = change
            light[rows, columns] = value
        return "\n".join(kit_rules.home_problems(SimpleNamespace(light=light, size=size)))

    def test_home(self):
        self.assertEqual(self.problems(), "")
        self.assertIn("expected 1080 x 2340", self.problems(shape=(1080, 1080)))
        self.assertIn("the limit is 300000", self.problems(size=300_001))
        self.assertIn("behind the name", self.problems((slice(300, 340), slice(500, 540), 0.4)))
        self.assertIn("behind the buttons",
                      self.problems((slice(1700, 1740), slice(500, 540), 0.4)))
        self.assertIn("narrow phones", self.problems((slice(600, 1200), slice(0, 120), 0.9)))
        self.assertIn("nothing on it glows",
                      self.problems((slice(600, 1200), slice(300, 800), 0.3)))

    def test_file_that_is_no_picture(self):
        with tempfile.TemporaryDirectory() as folder:
            Path(folder, "w02_home_01.webp").write_bytes(b"nothing")
            found = check.check_asset("w02_home_01", Path(folder), STYLE, MANIFEST)[0]
        self.assertIn("cannot be read as a picture", "\n".join(found))


if __name__ == "__main__":
    result = unittest.TextTestRunner(verbosity=1).run(
        unittest.defaultTestLoader.loadTestsFromModule(sys.modules[__name__]))
    sys.exit(not result.wasSuccessful())
