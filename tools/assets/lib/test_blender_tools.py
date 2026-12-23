"""Tests for blender_tools.py: broken shapes must stop the script before anything is written.

    blender --background --factory-startup --python-exit-code 1 \
        --python tools/assets/lib/test_blender_tools.py
"""

import math
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import blender_tools as tools  # noqa: E402

POINTS = [(1, 0, 0), (0, 1, 0), (-1, -1, 0), (0, 0, 1)]
FACES = [(2, 1, 0), (0, 1, 3), (1, 2, 3), (2, 0, 3)]


class BadShapes(unittest.TestCase):
    def setUp(self):
        tools.clear_scene()
        self.obj = tools.mesh_object("shape", POINTS, FACES)

    def spoil(self, bad):
        """Blender turns infinity into a large number when one point is set, but not here."""
        numbers = [n for point in POINTS for n in point]
        self.obj.data.vertices.foreach_set("co", [bad, *numbers[1:]])

    def stops(self, text, action, *args, **options):
        with self.assertRaises(SystemExit) as stopped:
            action(*args, **options)
        self.assertIn("ERROR: shape: ", str(stopped.exception.code))
        self.assertIn(text, str(stopped.exception.code))

    def export_stops(self):
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder) / "shape.glb"
            self.stops("not a finite number", tools.export_glb, [self.obj], path)
            self.assertFalse(path.exists())

    def test_finish_stops_on_a_bad_point(self):
        for bad in (math.nan, math.inf):
            self.setUp()
            self.spoil(bad)
            self.stops("not a finite number", tools.finish, self.obj)

    def test_finish_stops_on_a_bad_centre_or_scale(self):
        self.stops("not a finite number", tools.finish, self.obj, centre=(0, math.nan, 0))
        self.setUp()
        self.obj.scale.x = math.nan
        self.stops("not a finite number", tools.finish, self.obj)

    def test_finish_stops_on_a_hole(self):
        obj = tools.mesh_object("shape", POINTS, FACES[1:])
        obj.name = "shape"
        with self.assertRaisesRegex(SystemExit, "not closed"):
            tools.finish(obj)

    def test_export_stops_on_a_bad_point_or_position(self):
        tools.finish(self.obj)
        self.spoil(math.inf)
        self.export_stops()
        self.setUp()
        tools.finish(self.obj)
        self.obj.location.x = math.nan
        self.export_stops()

    def test_a_good_shape_is_exported(self):
        tools.finish(self.obj)
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder) / "shape.glb"
            tools.export_glb([self.obj], path)
            self.assertTrue(path.exists())


if __name__ == "__main__":
    result = unittest.TextTestRunner(verbosity=1).run(
        unittest.defaultTestLoader.loadTestsFromModule(sys.modules[__name__]))
    sys.exit(not result.wasSuccessful())
