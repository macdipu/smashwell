"""Tests for blender_tools.py: broken shapes must stop the script before anything is written.

    blender --background --factory-startup --python-exit-code 1 \
        --python tools/assets/lib/test_blender_tools.py
"""

import math
import os
import sys
import tempfile
import unittest
from pathlib import Path
from unittest import mock

sys.path[:0] = [str(Path(__file__).resolve().parent), str(Path(__file__).resolve().parents[1])]
import blender_tools as tools  # noqa: E402
import glb  # noqa: E402
import preview  # noqa: E402
import shadow  # noqa: E402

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

    def test_a_shell_closes_a_shape_without_being_added(self):
        obj = tools.mesh_object("open", POINTS, FACES[1:])
        tools.finish(obj, centre=(0, 0, 0), shell=(POINTS, FACES[:1]))
        self.assertEqual(len(obj.data.polygons), 3)

    def test_soft_shadow(self):
        """No triangle changes by more than the limit, and nothing gets darker."""
        triangles, shades = [(0, 1, 2), (1, 2, 3), (2, 3, 4)], [1, 0.9, 0, 0.9, 0, 0, 0, 0, 0]
        soft = shadow.soften(triangles, shades, 0.3)
        self.assertEqual(soft, [1, 0.9, 0.7, 0.9, 0.7, 0.6, 0.7, 0.6, 0.4])

    def test_shades_reach_the_file(self):
        """Blender can write a white COLOR_0 and put the real colours in COLOR_1."""
        tools.finish(self.obj)
        shades = [n / 11 for n in range(12)]
        tools.set_shades(self.obj, shades)
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder) / "shape.glb"
            tools.export_glb([self.obj], path)
            part = glb.read(path).parts[0]
            self.assertNotIn(b"COLOR_1", path.read_bytes())
        self.assertEqual(sorted(round(c[0], 3) for c in part.colours),
                         [round(s, 3) for s in shades])


class PreviewFolder(unittest.TestCase):
    def test_relative_folders_start_at_the_current_folder(self):
        """Blender would save a relative path at the root of the drive.

        So the render step is guarded here: it runs only for a full path inside the test's own
        folder. If the path is ever wrong again, the test fails before anything is saved.
        """
        render, saved, start = preview.render, [], os.getcwd()
        with tempfile.TemporaryDirectory() as folder:
            folder = Path(folder).resolve()

            def guarded(path, size):
                self.assertTrue(path.is_absolute() and path.is_relative_to(folder),
                                f"{path} would be saved outside {folder}")
                render(path, size)
                saved.append(path)
            Path(folder, "models").mkdir()
            tools.clear_scene()
            obj = tools.mesh_object("gem", [(1, 1, 1), (-1, -1, 1), (-1, 1, -1), (1, -1, -1)],
                                    [(0, 1, 3), (0, 2, 1), (0, 3, 2), (1, 2, 3)])
            tools.set_material(obj, tools.material("gem", "#FFB000"))
            tools.export_glb([obj], folder / "models" / "gem_amber_whole.glb")
            arguments = ["blender", "--", "gem_amber_whole", "--shaft-only", "--samples", "1",
                         "--dir", "models", "--out", "previews"]
            try:
                os.chdir(folder)
                with mock.patch.object(preview, "render", guarded), \
                        mock.patch.object(sys, "argv", arguments):
                    preview.main()
            finally:
                os.chdir(start)
            wanted = folder / "previews" / "gem_amber_whole_5_shaft_w01.png"
            self.assertEqual(saved, [wanted])
            self.assertTrue(wanted.is_file())


if __name__ == "__main__":
    result = unittest.TextTestRunner(verbosity=1).run(
        unittest.defaultTestLoader.loadTestsFromModule(sys.modules[__name__]))
    sys.exit(not result.wasSuccessful())
