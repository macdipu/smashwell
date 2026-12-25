"""Tests for check.py. Each check must pass a good model and fail a deliberately broken one.

    blender --background --factory-startup --python-exit-code 1 \
        --python tools/assets/test_check.py

The models are written here by hand, so the tests do not need any built asset.
"""

import contextlib
import copy
import io
import json
import math
import random
import struct
import sys
import tempfile
import unittest
from functools import cache
from unittest import mock
from pathlib import Path

import numpy as np

sys.path[:0] = [str(Path(__file__).resolve().parent), str(Path(__file__).resolve().parent / "lib")]
import asset_config  # noqa: E402
import check  # noqa: E402
import gems  # noqa: E402
import geometry  # noqa: E402
import glb  # noqa: E402
import items  # noqa: E402
import mech  # noqa: E402
import shards  # noqa: E402
import sounds  # noqa: E402
import png  # noqa: E402
import shadow  # noqa: E402
import walls  # noqa: E402

STYLE, MANIFEST = asset_config.load()
GEM_RADIUS = STYLE["sharedSizes"]["gemRadiusM"]["value"]
POWER_UP_RADIUS = STYLE["sharedSizes"]["powerUpRadiusM"]["value"]
BALL_RADIUS = STYLE["sharedSizes"]["ballRadiusM"]["value"]


def write_glb(path, meshes, materials, nodes=None, extra=None, edit=None):
    """meshes: list of (points, triangles, normals or None, material index or None).

    extra: more attributes for every mesh, as {name: (value for every point, "VEC2" or other)}.
    A list of values gives each point its own.
    edit(data) changes the JSON part just before it is written.
    """
    binary, views, accessors, entries = b"", [], [], []

    def add(rows, code, kind):
        nonlocal binary
        views.append({"buffer": 0, "byteOffset": len(binary)})
        accessors.append({"bufferView": len(views) - 1, "componentType": code,
                          "count": len(rows), "type": kind})
        start = len(binary)
        letter = {5126: "f", 5125: "I"}[code]
        binary += b"".join(struct.pack(f"<{len(row)}{letter}", *row) for row in rows)
        views[-1]["byteLength"] = len(binary) - start
        return len(accessors) - 1

    for points, triangles, normals, material in meshes:
        primitive = {"attributes": {"POSITION": add(points, 5126, "VEC3")},
                     "indices": add([(i,) for t in triangles for i in t], 5125, "SCALAR")}
        if normals:
            primitive["attributes"]["NORMAL"] = add(normals, 5126, "VEC3")
        for name, (value, kind) in (extra or {}).items():
            primitive["attributes"][name] = add(
                value if isinstance(value, list) else [value] * len(points), 5126, kind)
        if material is not None:
            primitive["material"] = material
        entries.append({"primitives": [primitive]})
    nodes = nodes or [{"name": f"part {i}", "mesh": i} for i in range(len(meshes))]
    children = {c for node in nodes for c in node.get("children", [])}
    data = {"asset": {"version": "2.0"}, "scene": 0,
            "scenes": [{"nodes": [i for i in range(len(nodes)) if i not in children]}],
            "nodes": nodes, "meshes": entries, "materials": materials, "accessors": accessors,
            "bufferViews": views, "buffers": [{"byteLength": len(binary)}]}
    if edit:
        edit(data)
    text = json.dumps(data).encode()
    text += b" " * (-len(text) % 4)
    body = (struct.pack("<I4s", len(text), b"JSON") + text
            + struct.pack("<I4s", len(binary), b"BIN\0") + binary)
    Path(path).write_bytes(struct.pack("<4sII", b"glTF", 2, 12 + len(body)) + body)


def split(points, triangles):
    """Gives every triangle its own points and flat normals, as an exporter does."""
    new_points, new_triangles, normals = [], [], []
    for triangle in triangles:
        normal = geometry.face_normal(points, triangle)
        length = math.hypot(*normal) or 1
        new_triangles.append(tuple(range(len(new_points), len(new_points) + 3)))
        new_points += [points[i] for i in triangle]
        normals += [tuple(v / length for v in normal)] * 3
    return new_points, new_triangles, normals


def crystal(radius=GEM_RADIUS):
    """The cut gem: 62 triangles."""
    return to_model(*gems.cut_amber(STYLE["gems"]["amber"]["sides"], radius))


def pyramid():
    """The gem before it was cut: from above it is four flat triangles."""
    base = GEM_RADIUS * math.sqrt(8) / 3
    return ([(base, -GEM_RADIUS / 3, 0), (0, -GEM_RADIUS / 3, -base),
             (-base, -GEM_RADIUS / 3, 0), (0, -GEM_RADIUS / 3, base), (0, GEM_RADIUS, 0)],
            [(0, 1, 4), (1, 2, 4), (2, 3, 4), (3, 0, 4), (0, 2, 1), (0, 3, 2)])


def ball(squares=6):
    """A sphere made from a cube with squares x squares on each side."""
    points, index, triangles = [], {}, []
    steps = [math.tan(math.pi / 4 * (2 * i / squares - 1)) for i in range(squares + 1)]
    steps[0], steps[-1] = -1, 1

    def point(place):
        if place not in index:
            index[place] = len(points)
            points.append(tuple(BALL_RADIUS * v / math.hypot(*place) for v in place))
        return index[place]
    for side in range(3):
        for sign in (1, -1):
            for i in range(squares):
                for j in range(squares):
                    corners = [(i, j), (i + 1, j), (i + 1, j + 1), (i, j + 1)][::sign]
                    a, b, c, d = (point(tuple((sign, steps[u], steps[v])[(axis - side) % 3]
                                              for axis in range(3))) for u, v in corners)
                    triangles += [(a, b, c), (a, c, d)]
    return points, triangles


def octahedron(radius=BALL_RADIUS, rounds=1):
    points = [(1, 0, 0), (0, 1, 0), (0, 0, 1), (-1, 0, 0), (0, -1, 0), (0, 0, -1)]
    triangles = [(0, 1, 2), (1, 3, 2), (3, 4, 2), (4, 0, 2),
                 (1, 0, 5), (3, 1, 5), (4, 3, 5), (0, 4, 5)]
    for _ in range(rounds):
        middle, smaller = {}, []

        def between(a, b):
            key = (min(a, b), max(a, b))
            if key not in middle:
                total = [x + y for x, y in zip(points[a], points[b])]
                middle[key] = len(points)
                points.append(tuple(v / math.hypot(*total) for v in total))
            return middle[key]
        for a, b, c in triangles:
            ab, bc, ca = between(a, b), between(b, c), between(c, a)
            smaller += [(a, ab, ca), (ab, b, bc), (ca, bc, c), (ab, bc, ca)]
        triangles = smaller
    return [tuple(radius * v for v in p) for p in points], triangles


def material(name):
    want = asset_config.material_values(STYLE, name)
    colour = asset_config.linear(want["colour"])
    result = {"pbrMetallicRoughness": {"baseColorFactor": [*colour, want["opacity"]],
                                       "metallicFactor": want["metallic"],
                                       "roughnessFactor": want["roughness"]},
              "emissiveFactor": [c * want["glow"] for c in colour]}
    if want["opacity"] < 1:
        result["alphaMode"] = "BLEND"
    return result


def to_model(points, faces):
    """Blender's axes to the GLB's, and flat faces to triangles."""
    return ([(x, z, -y) for x, y, z in points],
            [(f[0], f[i], f[i + 1]) for f in faces for i in range(1, len(f) - 1)])


PANE = shards.pane_settings(STYLE)
THICK = shards.pane_settings(STYLE, "thick")
GOOD_SHAPES = {"gem_amber_whole": crystal(), "item_ball_01": ball(),
               "gem_jade_whole": to_model(*gems.cut(STYLE, "jade")),
               "gem_star_whole": to_model(*gems.cut(STYLE, "star")),
               "item_feather_01": to_model(*items.feather(POWER_UP_RADIUS)),
               "item_burst_01": to_model(*items.burst(POWER_UP_RADIUS)),
               "item_rain_01": to_model(*items.rain(POWER_UP_RADIUS)),
               "glass_flat_whole": to_model(*shards.whole_pane(PANE))}


def changed(name, change):
    """The good shape with change(x, y, z) applied to every point."""
    points, triangles = GOOD_SHAPES[name]
    return [change(*p) for p in points], triangles


def thin_top(x, y, z):
    """Pulls the top face in, so the pane is a low cone with the right height and edge."""
    return (x * 0.5, y, z * 0.5) if y > PANE.thickness / 2 - 1e-6 else (x, y, z)


def shrunk_top(share):
    """Makes the top face smaller, which takes about half as much of the volume away."""
    def change(x, y, z):
        return (x * share, y, z * share) if y > PANE.thickness / 2 - 1e-6 else (x, y, z)
    return change


def straight(outline, thickness, bevel=0.0, chains=None):
    """Glass like that of shards.prism(), but its bevel may be missing."""
    if bevel:
        return shards.prism(outline, thickness, bevel, chains)
    count = len(outline)
    points = [(x, y, z) for z in (-thickness / 2, thickness / 2) for x, y in outline]
    return points, [tuple(reversed(range(count))), tuple(range(count, 2 * count)),
                    *((i, (i + 1) % count, count + (i + 1) % count, count + i)
                      for i in range(count))]


HEIGHTS = {"top": PANE.thickness / 2, "middle": PANE.thickness / 2 - PANE.bevel,
           "bottom": -PANE.thickness / 2}


def pulled_in(shape, level, step, distance):
    """Moves every step-th corner at one height towards the middle, or only the first if None."""
    points, triangles = shape
    corners = sorted({p for p in points if abs(p[1] - HEIGHTS[level]) < 1e-6},
                     key=lambda p: math.atan2(p[2], p[0]))
    chosen = set(corners[::step] if step else corners[:1])

    def move(p):
        share = 1 - distance / math.hypot(p[0], p[2])
        return (p[0] * share, p[1], p[2] * share) if p in chosen else p
    return [move(p) for p in points], triangles


def split_top(shape):
    """Adds a corner in the middle of one top triangle. The solid stays the same."""
    points, triangles = list(shape[0]), list(shape[1])
    a, b, c = next(t for t in triangles
                   if all(abs(points[i][1] - HEIGHTS["top"]) < 1e-6 for i in t))
    points.append(tuple(sum(points[i][axis] for i in (a, b, c)) / 3 for axis in range(3)))
    triangles.remove((a, b, c))
    new = len(points) - 1
    return points, triangles + [(a, b, new), (b, c, new), (c, a, new)]


def without_corner(shape, level):
    """Joins one corner at a height to the next, and drops the triangles that vanish."""
    points, triangles = shape
    corners = sorted({p for p in points if abs(p[1] - HEIGHTS[level]) < 1e-6},
                     key=lambda p: math.atan2(p[2], p[0]))
    points = [corners[1] if p == corners[0] else p for p in points]
    return points, [t for t in triangles if len({points[i] for i in t}) == 3]


def upside_down(points, triangles):
    """Turns glass over in place: the same outline, with the bevel at the bottom."""
    return [(x, -y, z) for x, y, z in points], [t[::-1] for t in triangles]


def add_second_material(data):
    primitives = data["meshes"][0]["primitives"]
    primitives.append({**primitives[0], "material": 1})


def rule_cases(name):
    """One broken model for every rule of an asset: (expected problem, arguments of problems())."""
    points, triangles = GOOD_SHAPES[name]
    wrong_colour = material(name)
    wrong_colour["pbrMetallicRoughness"]["baseColorFactor"][:3] = [0, 0, 1]
    cases = [
        ("has 2 objects", {"copies": 2}),
        ("2048 triangles, the limit is " + {
            "glass_flat_whole": "220", "item_ball_01": "432", "item_feather_01": "319",
            "item_burst_01": "319", "item_rain_01": "319"}.get(name, "80"),
         {"shape": octahedron(rounds=4)}),
        ("not closed", {"shape": (points, triangles[:-1])}),
        ("transforms not applied: scale", {"nodes": [{"name": "a", "mesh": 0,
                                                      "scale": [2, 2, 2]}]}),
        ("top is 0.0010 m from its place", {"shape": changed(name, lambda x, y, z: (
            x, y + 0.001, z))}) if name == "glass_flat_whole" else
        ("centre point is", {"shape": changed(name, lambda x, y, z: (x + 0.01, y, z))}),
        ("uses 2 materials", {"materials": [material(name)] * 2, "edit": add_second_material}),
        ("material colour is", {"materials": [wrong_colour]}),
    ]
    if name != "glass_flat_whole":
        cases.append(("radius is", {"shape": changed(name, lambda x, y, z: (x * 1.1, y * 1.1,
                                                                            z * 1.1))}))
    sideways = {"change_normals": lambda normals: [(0, 0.6, 0.8) for _ in normals]}
    cases.append(("y size is", {"shape": changed(name, lambda x, y, z: (x, y * 0.9, z))}))
    flipped = {"shape": changed(name, lambda x, y, z: (x, -y, -z))}
    if name.startswith("gem_"):
        cases += [("facets seen from above, needs", flipped) if name == "gem_star_whole" else
                  ("does not point up", flipped),
                  ("facets seen from above, needs", {"shape": pyramid()}),
                  ("in brightness, needs", {"shape": changed(name, lambda x, y, z: (
                      x, y * 0.2, z))}),
                  ("do not match their face", sideways)]
    elif name == "item_feather_01":
        cases += [("does not arch up", flipped), ("do not match their face", sideways)]
    elif name == "item_burst_01":
        cases += [("spikes stand out seen from above", {"shape": GOOD_SHAPES["gem_star_whole"]}),
                  ("spikes stand out seen from above", {"shape": octahedron(POWER_UP_RADIUS, 2)})]
    elif name == "item_rain_01":
        cases += [("no pointed end up", {"shape": changed(name, lambda x, y, z: (-x, y, -z))}),
                  ("no round end down", {"shape": GOOD_SHAPES["gem_jade_whole"]}),
                  ("no pointed end up", {"shape": octahedron(POWER_UP_RADIUS, 2)})]
    elif name == "glass_flat_whole":
        turn = math.radians(2.5)  # Half a side.
        cases += [("do not match their face", sideways),
                  ("edge is not the 72-sided", {"shape": changed(name, lambda x, y, z: (
                      x * math.cos(turn) - z * math.sin(turn), y,
                      x * math.sin(turn) + z * math.cos(turn)))}),
                  ("glass volume is", {"shape": changed(name, thin_top)}),
                  ("bottom edge is cut back", {"shape": upside_down(points, triangles)})]
    else:
        cases += [("not a sphere", {"shape": changed(name, lambda x, y, z: (x, y * 0.9, z))}),
                  ("do not point away from the centre", sideways),
                  ("of a true sphere", {"shape": octahedron(rounds=0)})]
    return cases


class CheckTest(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.folder = Path(folder.name)

    def problems(self, name="gem_amber_whole", shape=None, materials=None, nodes=None, copies=1,
                 change_normals=None, material_index=0, extra=None, edit=None):
        points, triangles, normals = split(*(shape or GOOD_SHAPES[name]))
        if name == "item_ball_01":  # Smooth shading: every normal points away from the centre.
            normals = [tuple(v / (math.hypot(*p) or 1) for v in p) for p in points]
        if change_normals:
            normals = change_normals(normals)
        write_glb(self.folder / f"{name}.glb", [(points, triangles, normals, material_index)] * copies,
                  materials or [material(name)], nodes, extra, edit)
        return check.check_asset(name, self.folder, STYLE, MANIFEST)[0]

    def assertProblem(self, text, **case):
        problems = self.problems(**case)
        self.assertTrue(any(text in p for p in problems), f"{text!r} not in {problems}")
        return problems

    def run_one(self, rule, name, meshes, nodes=None):
        """Runs one check on a model, for checks that RULES does not use yet."""
        write_glb(self.folder / "one.glb", [(*split(*mesh), 0) for mesh in meshes],
                  [material(name)], nodes)
        return rule(check.Asset(name, self.folder, STYLE, glb.read(self.folder / "one.glb")))


class GoodModels(CheckTest):
    def test_gem_and_ball_pass(self):
        for name in GOOD_SHAPES:
            self.assertEqual(self.problems(name), [])


class BrokenModels(CheckTest):
    def test_too_many_triangles(self):
        self.assertProblem("2048 triangles, the limit is 432", name="item_ball_01",
                           shape=octahedron(rounds=4))

    def test_hole(self):
        points, triangles = crystal()
        found = self.assertProblem("not closed: 3 edges", shape=(points, triangles[:-1]))
        self.assertNotIn("not closed: 0", " ".join(found))

    def test_one_flipped_face(self):
        points, triangles = crystal()
        self.assertProblem("inside-out faces: they disagree",
                           shape=(points, [triangles[0][::-1], *triangles[1:]]))

    def test_all_faces_flipped(self):
        points, triangles = crystal()
        self.assertProblem("whole pieces face inwards",
                           shape=(points, [t[::-1] for t in triangles]))

    def test_second_piece_flipped(self):
        points, triangles = crystal()
        small = [tuple(v / 4 + 1 for v in p) for p in points]
        second = [tuple(i + len(points) for i in t[::-1]) for t in triangles]
        self.assertProblem("1 whole pieces", shape=(points + small, triangles + second))

    def test_three_faces_on_one_edge(self):
        points, triangles = crystal()
        self.assertProblem("more than two faces",
                           shape=(points + [(1, 1, 1)],
                                  triangles + [(*triangles[0][:2], len(points))]))

    def test_triangle_without_area(self):
        points, triangles = crystal()
        self.assertProblem("no area", shape=(points, triangles + [(0, 0, 1)]))

    def test_normals(self):
        self.assertProblem("inside-out normals",
                           change_normals=lambda ns: [tuple(-v for v in n) for n in ns])
        self.assertProblem("normals are missing", change_normals=lambda ns: None)
        self.assertProblem("normals are not 1 long",
                           change_normals=lambda ns: [tuple(v / 2 for v in n) for n in ns])

    def test_size(self):
        self.assertProblem("radius is 0.900 m, expected 0.450 m", shape=crystal(0.9))
        self.assertProblem("radius is 0.441 m", shape=crystal(GEM_RADIUS * 0.98))

    def test_centre_point(self):
        points, triangles = crystal()
        self.assertProblem("centre point is 0.010 m",
                           shape=([(x + 0.01, y, z) for x, y, z in points], triangles))

    def test_wrong_way_up(self):
        points, triangles = crystal()
        self.assertProblem("does not point up", shape=([(x, -y, -z) for x, y, z in points],
                                                       triangles))
        self.assertProblem("does not point up", shape=([(x, -z, y) for x, y, z in points],
                                                       triangles))

    def test_transforms_not_applied(self):
        for key, value in (("scale", [2, 2, 2]), ("rotation", [0, 1, 0, 0]),
                           ("translation", [0, 1, 0]), ("matrix", [1] * 16)):
            self.assertProblem(f"transforms not applied: {key}",
                               nodes=[{"name": "gem", "mesh": 0, key: value}])

    def test_inside_another_object(self):
        self.assertProblem("inside another object", nodes=[
            {"name": "parent", "scale": [2, 2, 2], "children": [1]}, {"name": "gem", "mesh": 0}])

    def test_two_objects(self):
        self.assertProblem("has 2 objects", copies=2)

    def test_no_material(self):
        self.assertProblem("no material", material_index=None)

    def test_two_materials(self):
        points, triangles, normals = split(*crystal())
        write_glb(self.folder / "gem_amber_whole.glb",
                  [(points, triangles[:3], normals, 0), (points, triangles[3:], normals, 1)],
                  [material("gem_amber_whole")] * 2)
        problems = check.check_asset("gem_amber_whole", self.folder, STYLE, MANIFEST)[0]
        self.assertIn("uses 2 materials, expected 1", problems)

    def test_wrong_material_values(self):
        good = material("gem_amber_whole")
        for key, value, text in (("baseColorFactor", [1, 0, 0, 1], "colour"),
                                 ("baseColorFactor", [*good["pbrMetallicRoughness"]
                                                      ["baseColorFactor"][:3], 0.5], "opacity"),
                                 ("metallicFactor", 1, "metallic")):
            bad = copy.deepcopy(good)
            bad["pbrMetallicRoughness"][key] = value
            self.assertProblem(f"material {text} is", materials=[bad])
        self.assertProblem("material glow is", materials=[{**good, "emissiveFactor": [0, 0, 0]}])
        self.assertProblem("alphaMode must be OPAQUE", materials=[{**good, "alphaMode": "BLEND"}])
        ball_material = material("item_ball_01")
        ball_material["pbrMetallicRoughness"]["roughnessFactor"] = 1
        self.assertProblem("material roughness is", name="item_ball_01",
                           materials=[ball_material])

    def test_ball_not_round(self):
        self.assertProblem("not a sphere", name="item_ball_01",
                           shape=changed("item_ball_01", lambda x, y, z: (x, y * 0.9, z)))

    def test_squashed(self):
        """Any axis, with correct normals. The furthest point can stay where it was."""
        for name in GOOD_SHAPES:
            for axis, label in enumerate("xyz"):
                for share in (0.95, 0.8, 0.5, 0.2, 0.05, 1.1):
                    def squash(*point):
                        return tuple(v * share if i == axis else v for i, v in enumerate(point))
                    with self.subTest(name, axis=label, share=share):
                        self.assertProblem(f"{label} size is", name=name,
                                           shape=changed(name, squash))

    def test_gem_that_looks_flat(self):
        """The first gem was a pyramid, and a flat square from above."""
        self.assertProblem("has 4 facets seen from above", shape=pyramid())
        self.assertProblem("one facet is 25% of the gem", shape=pyramid())

        def wide_table(x, y, z):
            """The point of the star touches the step below it."""
            share = 1.7 if y > 0.2 else 1
            return x * share, y, z * share
        self.assertProblem("of the gem seen from above",
                           shape=changed("gem_amber_whole", wide_table))

    def test_gem_of_one_brightness(self):
        """The first cut gem had many facets, but its star was too flat to show them."""
        def flatter(x, y, z):
            return x, y * 0.5, z
        shape = changed("gem_amber_whole", flatter)
        self.assertProblem("differ by 0.0", shape=shape)
        self.assertProblem("edges between facets hardly show", shape=shape)

    def test_repeated_names(self):
        """Shard IDs come from object names. The rule list does not have to ask for this."""
        nodes = [{"name": "gem", "mesh": 0}, {"name": "gem", "mesh": 1}]
        with mock.patch.dict(check.RULES, {"gem_amber_whole": [check.solid]}):
            self.assertProblem("2 objects are named 'gem'", copies=2, nodes=nodes)
            nodes[1]["name"] = "other"
            self.assertEqual(self.problems(copies=2, nodes=nodes), [])
            nodes[1]["mesh"] = 0  # Two objects may share one mesh.
            self.assertEqual(self.problems(copies=2, nodes=nodes), [])

    def test_tilted_normals(self):
        def tilt(degrees):
            turn = math.radians(degrees)
            return lambda normals: [(x * math.cos(turn) - y * math.sin(turn),
                                     x * math.sin(turn) + y * math.cos(turn), z)
                                    for x, y, z in normals]
        self.assertEqual(self.problems(change_normals=tilt(0.2)), [])
        self.assertProblem("do not match their face", change_normals=tilt(5))
        self.assertEqual(self.problems("item_ball_01", change_normals=tilt(0.2)), [])
        self.assertProblem("do not point away from the centre", name="item_ball_01",
                           change_normals=tilt(5))

    def test_ball_with_flat_normals(self):
        flat = split(*GOOD_SHAPES["item_ball_01"])[2]
        self.assertProblem("do not point away from the centre", name="item_ball_01",
                           change_normals=lambda _: flat)

    def test_ball_volume(self):
        name = "item_ball_01"
        self.assertProblem("32% of a true sphere", name=name, shape=octahedron(rounds=0))
        self.assertProblem("of a true sphere", name=name, shape=octahedron(rounds=1))
        self.assertProblem("96% of a true sphere", name=name, shape=ball(5))  # It showed corners.

        def slide(x, y, z):
            """Points bunch together at the top, but stay on the sphere."""
            moved = (x, y + BALL_RADIUS * 0.4, z)
            return tuple(BALL_RADIUS * v / math.hypot(*moved) for v in moved)
        self.assertProblem("of a true sphere", name=name, shape=changed(name, slide))

    def test_gem_roughness(self):
        for value in (0, 1, 0.45):
            broken = material("gem_amber_whole")
            broken["pbrMetallicRoughness"]["roughnessFactor"] = value
            self.assertProblem("material roughness is", materials=[broken])


class WholePane(CheckTest):
    name = "glass_flat_whole"

    def test_upside_down(self):
        self.assertProblem("bottom edge is cut back by 0.0250 m", name=self.name,
                           shape=upside_down(*GOOD_SHAPES[self.name]))
        self.assertProblem("bottom edge is cut back", name=self.name,
                           shape=changed(self.name, lambda x, y, z: (x, -y, -z)))

    def test_hidden_faces(self):
        """The side and bottom are never seen, so they only cost triangles."""
        points, faces = shards.whole_pane_shell(PANE)
        extra = to_model(points, faces)
        first = len(GOOD_SHAPES[self.name][0])
        both = (GOOD_SHAPES[self.name][0] + extra[0],
                GOOD_SHAPES[self.name][1] + [tuple(first + i for i in t) for t in extra[1]])
        self.assertProblem("edges belong to more than two faces", name=self.name, shape=both)
        self.assertProblem("428 triangles, the limit is 220", name=self.name, shape=both)

    def test_corners_of_the_old_rim(self):
        old = shards.rim_outline(PANE)
        shape = to_model(*shards._bevelled_top(old, PANE.thickness / 2, PANE.bevel, 0))
        self.assertProblem("edge is not the 72-sided", name=self.name, shape=shape)

    def test_bevel_size(self):
        for size in (0.005, 0.02, 0.024, 0.026, 0.04):
            points, faces = shards.whole_pane(PANE._replace(bevel=size))
            with self.subTest(size=size):
                self.assertProblem(f"top edge bevel is {size:.4f} m wide and {size:.4f} m high",
                                   name=self.name, shape=to_model(points, faces))

    def test_no_bevel(self):
        shape = to_model(*straight(shards.round_rim(PANE), PANE.thickness))
        self.assertProblem("top edge bevel is 0.0000 m wide and 0.0000 m high", name=self.name,
                           shape=shape)

    def test_bevel_wrong_in_one_direction(self):
        """The right width with the wrong height, and the other way round."""
        middle = PANE.thickness / 2 - PANE.bevel

        def lower(x, y, z):
            return (x, y - 0.005, z) if abs(y - middle) < 1e-6 else (x, y, z)
        self.assertProblem("0.0250 m wide and 0.0300 m high", name=self.name,
                           shape=changed(self.name, lower))
        share = 1 - 0.005 / PANE.radius
        self.assertProblem("m wide and 0.0250 m high", name=self.name,
                           shape=changed(self.name, shrunk_top(share)))

    def test_uneven_bevel(self):
        for level, text in (("top", "top corners are out of place"),
                            ("middle", "edge is not the 72-sided")):  # A whole pane ends there.
            for step in (None, 2):
                # Outwards only at the top: elsewhere it is a new outline, which other rules see.
                for distance in (0.0005, 0.001, 0.005, 0.02) + (-0.001,) * (level == "top"):
                    with self.subTest(level=level, step=step, distance=distance):
                        self.assertProblem(
                            text, name=self.name,
                            shape=pulled_in(GOOD_SHAPES[self.name], level, step, distance))

    def test_extra_top_corner(self):
        self.assertProblem("1 top corners are out of place", name=self.name,
                           shape=split_top(GOOD_SHAPES[self.name]))

    def test_missing_corner(self):
        self.assertProblem("1 top corners are out of place", name=self.name,
                           shape=without_corner(GOOD_SHAPES[self.name], "top"))
        self.assertProblem("edge is not the 72-sided", name=self.name,
                           shape=without_corner(GOOD_SHAPES[self.name], "middle"))

    def test_small_loss_of_glass(self):
        """Between 1% and 3% is missing."""
        self.assertProblem("glass volume is", name=self.name,
                           shape=changed(self.name, shrunk_top(0.96)))


class EveryRule(CheckTest):
    def test_each_rule_is_in_use(self):
        """Fails if any rule is dropped from either asset."""
        for name in GOOD_SHAPES:
            self.assertEqual(self.problems(name), [])
            for text, case in rule_cases(name):
                with self.subTest(name, problem=text):
                    self.assertProblem(text, name=name, **case)

    def test_the_cases_cover_each_rule(self):
        """Drops each rule in turn, to prove the test above would notice."""
        for name in GOOD_SHAPES:
            for index in range(len(check.RULES[name])):
                rules = check.RULES[name][:index] + check.RULES[name][index + 1:]
                with self.subTest(name, dropped=index), mock.patch.dict(check.RULES, {name: rules}):
                    self.assertTrue(any(
                        not any(text in p for p in self.problems(name, **case))
                        for text, case in rule_cases(name)), "no test notices this rule is gone")


class Burst(CheckTest):
    def leaning(self, degrees):
        """The spikes that were rejected: even all around, with one near the camera's direction."""
        up, lean = 1 / math.sqrt(5), math.radians(degrees)
        turns = [math.tau * i / 10 + 0.15 for i in range(10)]
        even = [(0.0, 0.0, 1.0), (0.0, 0.0, -1.0),
                *((2 * up * math.cos(t), 2 * up * math.sin(t), up if i % 2 else -up)
                  for i, t in enumerate(turns))]
        spikes = [(x * math.cos(lean) + z * math.sin(lean), y,
                   z * math.cos(lean) - x * math.sin(lean)) for x, y, z in even]
        with mock.patch.object(items, "spikes", lambda: spikes):
            return to_model(*items.burst(POWER_UP_RADIUS))

    def test_a_spike_towards_the_camera(self):
        for degrees in (1, 8, 22):
            with self.subTest(degrees):
                self.assertProblem(f"a spike is {degrees} degrees from pointing at the camera",
                                   name="item_burst_01", shape=self.leaning(degrees))

    def test_a_spike_that_turns_to_the_camera_when_rocked(self):
        """Tilted by 0.5 around x it is still fine as it lies, but not when it is rocked further."""
        points, triangles = GOOD_SHAPES["item_burst_01"]
        cos, sin = math.cos(0.5), math.sin(0.5)
        tilted = [(x, y * cos - z * sin, y * sin + z * cos) for x, y, z in points]
        problems = self.assertProblem("pointing at the camera when rocked by +0.6",
                                      name="item_burst_01", shape=(tilted, triangles))
        self.assertFalse(any("pointing at the camera, needs" in p for p in problems), problems)


class Mechanical(CheckTest):
    """The door, its button and the rods, whose files hold several objects."""
    NAMES = ("mech_door_01", "mech_button_01", "mech_rods_01")

    def mech_problems(self, name, change=None, materials=None, change_nodes=None, normal=None):
        """change(object name, points, triangles) returns the new points and triangles."""
        kind = name.split("_")[1]
        looks_of, meshes, nodes = [], [], []
        shapes = mech.PARTS[kind](STYLE, asset_config.load_balance()[0])
        for number, (part, (points, faces, (x, y, z))) in enumerate(shapes.items()):
            shape = to_model(points, faces)
            meshes.append((*split(*(change(part, *shape) if change else shape)), number))
            nodes.append({"name": part, "mesh": number, "translation": [x, z, -y]}
                         if kind == "rods" else {"name": part, "mesh": number})
            looks_of.append(self.part_material(name, part))
            if normal:
                meshes[-1] = (*meshes[-1][:2], [normal] * len(meshes[-1][2]), number)
        for change_node in change_nodes or ():
            change_node(nodes)
        write_glb(self.folder / f"{name}.glb", meshes, materials or looks_of, nodes)
        return check.check_asset(name, self.folder, STYLE, MANIFEST)[0]

    @staticmethod
    def part_material(name, part):
        want = asset_config.material_values(STYLE, name, part)
        colour = asset_config.linear(want["colour"])
        return {"pbrMetallicRoughness": {"baseColorFactor": [*colour, want["opacity"]],
                                         "metallicFactor": want["metallic"],
                                         "roughnessFactor": want["roughness"]},
                "emissiveFactor": [0, 0, 0],
                "alphaMode": "BLEND" if want["opacity"] < 1 else "OPAQUE"}

    def cases(self, name):
        """(expected problem, arguments of mech_problems()) with at least one for every rule."""
        def move(change, only=None):
            return {"change": lambda part, points, triangles: (
                [change(*p) for p in points] if only in (None, part) else points, triangles)}

        def rename(nodes):
            nodes[0]["name"] = "something"

        def swap(nodes):
            nodes[0]["name"], nodes[1]["name"] = nodes[1]["name"], nodes[0]["name"]

        def scale(nodes):
            nodes[0]["scale"] = [2, 2, 2]

        def many(part, points, triangles):
            for _ in range(2):
                points, triangles = to_model(*self.quarter(points, triangles))
            return points, triangles
        first = {"mech_door_01": "half_left", "mech_button_01": "glass", "mech_rods_01": "rod_0"}
        count = len(mech.PARTS[name.split("_")[1]](STYLE, asset_config.load_balance()[0]))
        cases = [
            ("objects are", {"change_nodes": [rename]}),
            ("objects are", {"change_nodes": [swap]}),
            ("triangles, the limit is 800", {"change": many}),
            ("not closed", {"change": lambda part, points, triangles: (points, triangles[:-1])}),
            ("transforms not applied: scale", {"change_nodes": [scale]}),
            (f"{first[name]}: material colour is",
             {"materials": [material("item_burst_01")] * count}),
        ]
        if name != "mech_rods_01":
            cases.append(("transforms not applied: translation", {"change_nodes": [
                lambda nodes: nodes[0].update(translation=[0.5, 0, 0])]}))
        if name == "mech_door_01":
            radius = STYLE["sharedSizes"]["shaftRadiusM"]["value"]

            def smaller(x, y, z):
                away = math.hypot(x, z)
                return (x, y, z) if away < radius - 0.01 else (x * 0.9995, y, z * 0.9995)
            cases += [
                ("do not match their face", {"normal": (0.0, 0.8, 0.6)}),
                ("y size is", move(lambda x, y, z: (x, y * 1.5, z))),
                ("half_right: its straight edge is at", move(lambda x, y, z: (x + 0.01, y, z),
                                                             "half_right")),
                ("half_left: its straight edge is at", move(lambda x, y, z: (-x, y, -z),
                                                            "half_left")),
                ("has no corner on the rim", move(smaller)),
                ("of its side seen from above", {"change": self.with_hole}),
                ("half_left: is from 0.000 to 0.200 m high", move(lambda x, y, z: (x, y + 0.1, z))),
                ("half_right: is from -0.050 to 0.050 m high", move(
                    lambda x, y, z: (x, y / 2, z), "half_right")),
                ("its flat side is not below", self.turned_over()),
            ]
        elif name == "mech_button_01":
            cases += [
                ("points are off the ball", move(lambda x, y, z: (x, y * 0.9, z), "glass")),
                ("sign: reaches", move(lambda x, y, z: (x * 1.1, y, z * 1.1), "sign")),
                ("sign: has no ring", move(lambda x, y, z: (x / 10, y / 10, z / 10), "sign")),
                ("sign: has no arrow to +x", move(lambda x, y, z: (z, y, -x), "sign")),
                ("sign: is upside down", self.turned_over("sign")),
            ]
        else:
            def away(nodes):
                nodes[1]["translation"][0] += 0.01
            cases += [
                ("rod_1: its origin is not at its hinge", {"change_nodes": [away]}),
                ("rod_0: runs from", move(lambda x, y, z: (x * 0.98, y, z), "rod_0")),
                ("rod_0: has a radius of 0.132 m", move(lambda x, y, z: (x, y * 1.1, z * 1.1),
                                                        "rod_0")),
                ("rod_0: has a radius of 0.100 m", move(
                    lambda x, y, z: (x, y / 1.2, z / 1.2), "rod_0")),
            ]
        return cases

    @staticmethod
    def quarter(points, triangles):
        """Splits every triangle into four, in Blender's axes, so that to_model turns it back."""
        new, index, result = [(x, -z, y) for x, y, z in points], {}, []

        def between(a, b):
            key = (min(a, b), max(a, b))
            if key not in index:
                index[key] = len(new)
                new.append(tuple((v + w) / 2 for v, w in zip(new[a], new[b])))
            return index[key]
        for a, b, c in triangles:
            ab, bc, ca = between(a, b), between(b, c), between(c, a)
            result += [(a, ab, ca), (ab, b, bc), (ca, bc, c), (ab, bc, ca)]
        return new, result

    @staticmethod
    def turned_over(only=None):
        """Half a turn around x, so that the outline seen from above stays the same."""
        return {"change": lambda part, points, triangles: (
            [(x, -y, -z) for x, y, z in points] if only in (None, part) else points, triangles)}

    @staticmethod
    def with_hole(part, points, triangles):
        """A gap in the door that the camera could be thought to fit through: one top triangle of
        a panel and the bottom are joined by leaving both out."""
        top = max((t for t in triangles if geometry.face_normal(points, t)[1] > 0),
                  key=lambda t: geometry.face_normal(points, t)[1])
        return points, [t for t in triangles if t != top]

    def test_good(self):
        for name in self.NAMES:
            self.assertEqual(self.mech_problems(name), [], name)

    def test_each_rule_is_in_use(self):
        for name in self.NAMES:
            for text, case in self.cases(name):
                with self.subTest(name, problem=text):
                    problems = self.mech_problems(name, **case)
                    self.assertTrue(any(text in p for p in problems), problems)

    def test_the_cases_cover_each_rule(self):
        """Drops each rule in turn, to prove the test above would notice."""
        for name in self.NAMES:
            for index in range(len(check.RULES[name])):
                rules = check.RULES[name][:index] + check.RULES[name][index + 1:]
                with self.subTest(name, dropped=index), mock.patch.dict(check.RULES, {name: rules}):
                    self.assertTrue(any(
                        not any(text in p for p in self.mech_problems(name, **case))
                        for text, case in self.cases(name)), "no test notices this rule is gone")

    def test_the_rods_stop_the_camera_but_not_a_ball(self):
        """The same distances as in docs/gameplay.md, measured on the model."""
        sizes = STYLE["sharedSizes"]
        least = min(math.hypot(x + at[0], y + at[1])
                    for points, _, at in mech.rods(STYLE, asset_config.load_balance()[0]).values()
                    for x, y, _ in points)
        self.assertAlmostEqual(least, 0.38, 6)
        self.assertLess(least, sizes["cameraRadiusM"]["value"])
        self.assertGreater(least, sizes["ballRadiusM"]["value"])


class BrokenGems(CheckTest):
    @classmethod
    def setUpClass(cls):
        cls.pieces = {}
        for kind in asset_config.GEMS:
            entry = next(a for a in MANIFEST["assets"] if a["name"] == f"gem_{kind}_break")
            pieces = gems.break_up(*gems.cut(STYLE, kind), GEM_RADIUS,
                                   random.Random(entry["seed"]))
            cls.pieces[kind] = [to_model(*piece) for piece in pieces]

    def found(self, kind="amber", pieces=None, move=None, **options):
        """The problems of these pieces, each with its centre at the centre of its volume."""
        meshes, nodes, name = [], [], f"gem_{kind}_break"
        for number, (points, triangles) in enumerate(pieces or self.pieces[kind]):
            middle = geometry.volume_and_centre(points, triangles)[1]
            points = [geometry.subtract(p, middle) for p in points]
            points, triangles, normals = split(points, triangles)
            if options.get("normals"):
                normals = options["normals"](normals)
            meshes.append((points, triangles, normals, 0))
            by = move[1] if move and move[0] == number else (0, 0, 0)
            at = [a + b for a, b in zip(middle, by)]
            nodes.append({"name": f"shard_{number:02d}", "mesh": number, "translation": at,
                          **options.get("node", {})})
        write_glb(self.folder / f"{name}.glb", meshes,
                  options.get("materials", [material(name)]), nodes, edit=options.get("edit"))
        return check.check_asset(name, self.folder, STYLE, MANIFEST)[0]

    def cases(self, kind):
        good = self.pieces[kind]
        points, triangles = good[0]
        wrong_colour = material(f"gem_{kind}_break")
        wrong_colour["pbrMetallicRoughness"]["baseColorFactor"][:3] = [0, 0, 1]
        larger = [([tuple(1.1 * v for v in p) for p in ps], ts) for ps, ts in good]
        # A corner in the middle of a side, again and again, keeps the shape.
        many = (list(points), list(triangles))
        while len(many[1]) <= 32:
            a, b, c = many[1].pop(0)
            many[0].append(tuple(sum(many[0][i][n] for i in (a, b, c)) / 3 for n in range(3)))
            new = len(many[0]) - 1
            many[1].extend([(a, b, new), (b, c, new), (c, a, new)])
        return [("has 7 pieces", {"pieces": good[1:]}),
                ("the limit is 32", {"pieces": [many, *good[1:]]}),
                ("not closed", {"pieces": [(points, triangles[1:]), *good[1:]]}),
                ("transforms not applied: scale", {"node": {"scale": [2, 2, 2]}}),
                ("uses 2 materials", {"materials": [material(f"gem_{kind}_break")] * 2,
                                      "edit": add_second_material}),
                ("material colour is", {"materials": [wrong_colour]}),
                ("do not match their face", {"normals": lambda ns: [(0, 0.6, 0.8) for _ in ns]}),
                ("x size is", {"pieces": larger}),
                ("touch no other piece", {"move": (0, (0, 0.001, 0))})]

    def test_good_pieces_pass(self):
        for kind in asset_config.GEMS:
            self.assertEqual(self.found(kind), [])

    def test_each_rule_is_in_use(self):
        for kind in asset_config.GEMS:
            for text, case in self.cases(kind):
                with self.subTest(kind, problem=text):
                    found = self.found(kind, **case)
                    self.assertTrue(any(text in p for p in found), f"{text!r} not in {found}")

    def test_centre_of_a_piece(self):
        """The game spins a piece around its centre point."""
        def shift(data):
            for node in data["nodes"]:
                node["mesh"] = 0
        self.assertIn("centre point is", " ".join(self.run_one(
            check.centred, "gem_amber_break", [self.pieces["amber"][0]])))
        self.assertIn("touch no other piece", " ".join(self.found(edit=shift)))

    def test_a_huge_piece(self):
        """Two pieces joined, and a tiny one more, still make 8."""
        *others, a, b = sorted(  # The largest two, which are too much together.
            self.pieces["amber"], key=lambda piece: geometry.volume_and_centre(*piece)[0])
        joined = (a[0] + b[0], a[1] + [tuple(i + len(a[0]) for i in t) for t in b[1]])
        tiny = ([tuple(v / 100 for v in p) for p in a[0]], a[1])
        found = " ".join(self.found(pieces=[joined, *others, tiny]))
        self.assertIn("shard_00: holds", found)
        self.assertIn("shard_07: holds 0.0%", found)

    def test_same_seed_same_pieces(self):
        shape = gems.cut(STYLE, "star")
        first, second, other = (gems.break_up(*shape, GEM_RADIUS, random.Random(seed))
                                for seed in (1, 1, 2))
        self.assertEqual(first, second)
        self.assertNotEqual(first, other)

    def test_many_seeds(self):
        for kind in asset_config.GEMS:
            whole = gems.cut(STYLE, kind)
            volume = geometry.volume_and_centre(whole[0], gems.triangles_of(whole[1]))[0]
            for seed in range(40):
                pieces = gems.break_up(*whole, GEM_RADIUS, random.Random(seed))
                together = 0
                for points, faces in pieces:
                    faces = gems.triangles_of(faces)
                    self.assertEqual(geometry.surface_problems(points, faces), [])
                    self.assertLessEqual(len(faces), 32)
                    together += geometry.volume_and_centre(points, faces)[0]
                self.assertAlmostEqual(together, volume, places=9)


BAD_NUMBERS = (math.nan, math.inf, -math.inf)


class BadNumbers(CheckTest):
    def test_one_bad_point(self):
        for name, (points, triangles) in GOOD_SHAPES.items():
            for bad in BAD_NUMBERS:
                shape = ([(bad, *points[0][1:]), *points[1:]], triangles)
                with self.subTest(name, bad=bad):
                    self.assertProblem("not a finite number", name=name, shape=shape)

    def test_bad_normals_and_uvs(self):
        for name in GOOD_SHAPES:
            for bad in BAD_NUMBERS:
                with self.subTest(name, bad=bad):
                    self.assertProblem("not a finite number", name=name,
                                       change_normals=lambda ns: [(bad,) * 3] + ns[1:])
                    self.assertProblem("not a finite number", name=name,
                                       change_normals=lambda ns: [(bad,) * 3 for _ in ns])
                    self.assertProblem("not a finite number", name=name,
                                       extra={"TEXCOORD_0": ((0, bad), "VEC2")})

    def test_bad_transform(self):
        for key, value in (("translation", [0, math.nan, 0]), ("scale", [1, 1, math.inf]),
                           ("rotation", [0, 0, 0, math.nan]), ("matrix", [math.nan] * 16)):
            with self.subTest(key):
                self.assertProblem("not a finite number",
                                   nodes=[{"name": "a", "mesh": 0, key: value}])

    def test_bad_material_number(self):
        for name in GOOD_SHAPES:
            for bad in BAD_NUMBERS:
                for key, value in (("baseColorFactor", [bad, 0, 0, 1]), ("metallicFactor", bad),
                                   ("roughnessFactor", bad)):
                    broken = material(name)
                    broken["pbrMetallicRoughness"][key] = value
                    with self.subTest(name, key=key, bad=bad):
                        self.assertProblem("not a finite number", name=name, materials=[broken])
                broken = {**material(name), "emissiveFactor": [0, bad, 0]}
                self.assertProblem("not a finite number", name=name, materials=[broken])

    def test_number_too_big_for_a_float(self):
        """1e999 is valid JSON but reads as infinity."""
        self.problems()
        path = self.folder / "gem_amber_whole.glb"
        raw = path.read_bytes()
        self.assertIn(b', "roughnessFactor": 0.5', raw)
        path.write_bytes(raw.replace(b', "roughnessFactor": 0.5',
                                     b',"roughnessFactor":1e999'))
        problems = check.check_asset("gem_amber_whole", self.folder, STYLE, MANIFEST)[0]
        self.assertIn("not a finite number", problems[0])

    def test_geometry_rejects_them_too(self):
        """Blender scripts use this before export."""
        points, triangles = pyramid()
        for bad in BAD_NUMBERS:
            problems = geometry.surface_problems([(0, bad, 0), *points[1:]], triangles)
            self.assertIn("not a finite number", problems[0])


class Materials(CheckTest):
    def test_missing_material(self):
        for name in GOOD_SHAPES:
            with self.subTest(name):
                self.assertProblem("no material", name=name, material_index=None)
                self.assertProblem("material 0 does not exist", name=name,
                                   edit=lambda data: data.pop("materials"))
                for index in (1, -1, True, "0"):
                    self.assertProblem(f"material {index!r} does not exist", name=name,
                                       material_index=index)

    def test_missing_material_without_the_one_material_rule(self):
        with mock.patch.dict(check.RULES, {"gem_amber_whole": [check.solid]}):
            self.assertProblem("no material", material_index=None)

    def test_textures(self):
        texture = {"textures": [{"source": 0}], "images": [{"uri": "x.png"}]}
        for name in GOOD_SHAPES:
            for key in ("emissiveTexture", "normalTexture", "occlusionTexture"):
                with self.subTest(name, key=key):
                    self.assertProblem(f"{key} is not allowed", name=name,
                                       materials=[{**material(name), key: {"index": 0}}],
                                       edit=lambda data: data.update(texture))
            for key in ("baseColorTexture", "metallicRoughnessTexture"):
                broken = material(name)
                broken["pbrMetallicRoughness"][key] = {"index": 0}
                with self.subTest(name, key=key):
                    self.assertProblem(f"{key} is not allowed", name=name, materials=[broken],
                                       edit=lambda data: data.update(texture))

    def test_vertex_colours(self):
        for name in GOOD_SHAPES:
            for key in ("COLOR_0", "COLOR_1", "_TINT"):
                with self.subTest(name, key=key):
                    self.assertProblem(f"{key} is not allowed", name=name,
                                       extra={key: ((1, 0, 0, 1), "VEC4")})

    def test_extensions(self):
        for name in GOOD_SHAPES:
            for key, value in (("KHR_materials_emissive_strength", {"emissiveStrength": 9}),
                               ("KHR_materials_unlit", {}),
                               ("KHR_materials_transmission", {"transmissionFactor": 1})):
                broken = {**material(name), "extensions": {key: value}}
                with self.subTest(name, key=key):
                    self.assertProblem(f"{key} is not allowed", name=name, materials=[broken])
        self.assertProblem("EXT_mesh_gpu_instancing is not allowed", nodes=[
            {"name": "a", "mesh": 0, "extensions": {"EXT_mesh_gpu_instancing": {}}}])
        self.assertProblem("KHR_materials_unlit is not allowed", edit=lambda data: data.update(
            extensionsUsed=["KHR_materials_unlit"]))

    def test_things_that_move_the_shape(self):
        for key in ("animations", "skins"):
            self.assertProblem(f"{key} is not allowed", edit=lambda data: data.update({key: [{}]}))

        def add_targets(data):
            data["meshes"][0]["primitives"][0]["targets"] = [{"POSITION": 0}]
        self.assertProblem("targets is not allowed", edit=add_targets)

    def test_double_sided(self):
        self.assertProblem("doubleSided", materials=[{**material("gem_amber_whole"),
                                                      "doubleSided": True}])

    def test_short_lists(self):
        broken = material("gem_amber_whole")
        broken["pbrMetallicRoughness"]["baseColorFactor"] = [1.0]
        self.assertProblem("material colour", materials=[broken])
        self.assertProblem("material glow", materials=[{**material("gem_amber_whole"),
                                                        "emissiveFactor": []}])

    def test_a_rule_can_allow_a_named_one(self):
        name = "gem_amber_whole"
        broken = {**material(name), "emissiveTexture": {"index": 0}, "normalTexture": {"index": 0}}
        rules = [*check.RULES[name], check.allow("emissiveTexture", "COLOR_0")]
        with mock.patch.dict(check.RULES, {name: rules}):
            problems = self.problems(materials=[broken], extra={"COLOR_0": ((1, 1, 1, 1), "VEC4")})
        self.assertEqual(problems, ["normalTexture is not allowed"])

    def test_allowed_glow_strength_is_still_checked(self):
        name, key = "gem_amber_whole", "KHR_materials_emissive_strength"
        good = material(name)
        with mock.patch.dict(check.RULES, {name: [*check.RULES[name], check.allow(key)]}):
            for strength, share in ((2, 0.5), (1, 1)):
                split_glow = {**good, "emissiveFactor": [v * share for v in good["emissiveFactor"]],
                              "extensions": {key: {"emissiveStrength": strength}}}
                self.assertEqual(self.problems(materials=[split_glow]), [])
            self.assertProblem("material glow is", materials=[
                {**good, "extensions": {key: {"emissiveStrength": 9}}}])


BROKEN_NAMES = [f"glass_flat_break_{pattern:02d}" for pattern in shards.PATTERNS]
SEEDS = {a["name"]: a["seed"] for a in MANIFEST["assets"]}
CUTS = {name: shards.cut_pane(PANE, SEEDS[name], pattern)
        for pattern, name in zip(shards.PATTERNS, BROKEN_NAMES)}


def swap_z(data):
    """Turns the pattern over: a valid file by itself, but a mirror image of the model."""
    for shard in data["shards"]:
        shard["centre"][1] *= -1
        shard["outline"] = [[x, -z] for x, z in reversed(shard["outline"])]


class BrokenPanes(CheckTest):
    name = BROKEN_NAMES[0]

    def pane_problems(self, name=None, shapes=None, nodes=None, data=None, **options):
        """Writes a good broken pane after each function has changed its part, and checks it.

        shapes: a list of [points, triangles]. nodes: the GLB's objects. data: the shard file.
        """
        name = name or self.name
        pieces = CUTS[name]
        meshes = [list(to_model(*shards.shard_prism(s, PANE))) for s in pieces]
        entries = [{"name": shards.object_name(s.id), "mesh": s.id,
                    "translation": [s.centre[0], 0, -s.centre[1]]} for s in pieces]
        file = json.loads(json.dumps(shards.to_data(pieces, PANE, name, "flat", int(name[-2:]),
                                                    SEEDS[name])))
        for change, target in ((shapes, meshes), (nodes, entries), (data, file)):
            if change:
                change(target)
        change_normals = options.pop("change_normals", lambda normals: normals)
        ready = [split(*mesh) for mesh in meshes]
        write_glb(self.folder / f"{name}.glb",
                  [(p, t, change_normals(n), 0) for p, t, n in ready],
                  options.pop("materials", [material(name)]), entries, **options)
        (self.folder / f"{name}.json").write_text(json.dumps(file), encoding="utf-8")
        return check.check_asset(name, self.folder, STYLE, MANIFEST)[0]

    def assertPaneProblem(self, text, **case):
        problems = self.pane_problems(**case)
        self.assertTrue(any(text in p for p in problems), f"{text!r} not in {problems}")
        return problems

    @staticmethod
    def flip(*numbers):
        def apply(meshes):
            for number in numbers:
                meshes[number][:] = upside_down(*meshes[number])
        return apply

    def test_upside_down(self):
        """One shard, or all of them, in every pattern."""
        for name in BROKEN_NAMES:
            count = len(CUTS[name])
            for numbers in ((0,), (count - 1,), range(count)):
                problems = self.pane_problems(name, shapes=self.flip(*numbers))
                found = [p for p in problems if "bottom edge is cut back" in p]
                self.assertEqual(len(found), len(numbers), problems)

    def test_shard_bevel_size(self):
        def rebuild(bevel):
            def apply(meshes):
                s = CUTS[self.name][3]
                local = [(x - s.centre[0], y - s.centre[1]) for x, y in s.outline]
                meshes[3][:] = to_model(*straight(local, PANE.thickness, bevel))
            return apply
        self.assertEqual(self.pane_problems(shapes=rebuild(PANE.bevel)), [])
        for size in (0.005, 0.024, 0.026):
            self.assertPaneProblem(f"shard_03: top edge bevel is {size:.4f} m wide",
                                   shapes=rebuild(size))
        self.assertPaneProblem("shard_03: top edge bevel is 0.0000 m wide",
                               shapes=rebuild(0))

    def test_uneven_shard_bevel(self):
        for level in HEIGHTS:
            for step in (None, 2):
                # Outwards only at the top: elsewhere it is a new outline, which other rules see.
                for distance in (0.0005, 0.001, 0.005, 0.02) + (-0.001,) * (level == "top"):
                    def pull(meshes):
                        meshes[3][:] = pulled_in(meshes[3], level, step, distance)
                    label = "top" if level == "top" else "middle"  # Measured from the bottom.
                    with self.subTest(level=level, step=step, distance=distance):
                        count = len(CUTS[self.name][3].outline[::step] if step else [0])
                        self.assertPaneProblem(
                            f"shard_03: {count} {label} corners are out of place", shapes=pull)

    def test_missing_shard_corner(self):
        for level in HEIGHTS:
            def join(meshes):
                meshes[3][:] = without_corner(meshes[3], level)
            with self.subTest(level=level):
                label = "top" if level == "top" else "middle"  # Measured from the bottom.
                self.assertPaneProblem(f"shard_03: 1 {label} corners are out of place",
                                       shapes=join)

    def rebuilt(self, change):
        """Problems of every pattern after change(outline, chains) of its last rim shard."""
        for name in BROKEN_NAMES:
            s = [s for s in CUTS[name] if s.touches_rim][-1]

            def local(points, centre=s.centre):
                return [(x - centre[0], y - centre[1]) for x, y in points]

            def apply(meshes, s=s, local=local):
                chains = change(s.outline, shards.rounded(s.outline, PANE))
                meshes[s.id][:] = to_model(*shards.prism(
                    local(s.outline), PANE.thickness, PANE.bevel, [local(c) for c in chains]))
            with self.subTest(name):
                yield shards.object_name(s.id), self.pane_problems(name, shapes=apply)

    def test_rim_edges_must_be_round(self):
        """A shard with the straight rim of the shard file leaves the edge of the pane open."""
        for _, problems in self.rebuilt(lambda outline, chains: chains):
            self.assertEqual(problems, [])
        for shard, problems in self.rebuilt(
                lambda outline, chains: list(zip(outline, outline[1:] + outline[:1]))):
            self.assertTrue(any(p.startswith(f"{shard}: ") and "middle corners are out" in p
                                for p in problems), problems)
            self.assertTrue(any("m2 compared with the whole pane" in p for p in problems), problems)

    def test_only_rim_edges_may_bulge(self):
        """Glass that stands out over a crack by 1 mm would cut into the next shard."""
        def swell(outline, chains):
            inner = next(i for i, chain in enumerate(chains) if len(chain) == 2 and min(
                math.hypot(*p) for p in chain) < 0.9 * PANE.radius)
            (ax, ay), (bx, by) = chains[inner]
            length = math.dist((ax, ay), (bx, by))
            chains[inner] = [(ax, ay), ((ax + bx) / 2 + (by - ay) / length * 0.001,
                                        (ay + by) / 2 - (bx - ax) / length * 0.001), (bx, by)]
            return chains
        for shard, problems in self.rebuilt(swell):
            self.assertTrue(any(p.startswith(f"{shard}: ") and "middle corners are out" in p
                                for p in problems), problems)

    def test_a_rim_may_not_pass_the_circle(self):
        def push(outline, chains):
            for chain in chains:
                chain[1:-1] = [(x * 1.0005, y * 1.0005) for x, y in chain[1:-1]]
            return chains
        for shard, problems in self.rebuilt(push):
            self.assertTrue(any(p.startswith(f"{shard}: ") and "middle corners are out" in p
                                for p in problems), problems)

    def test_small_loss_of_glass(self):
        def shrink(meshes):
            meshes[3][0] = [shrunk_top(0.96)(*p) for p in meshes[3][0]]
        self.assertPaneProblem("shard_03: glass volume is", shapes=shrink)

    def test_origin_not_halfway_through_the_glass(self):
        """The glass stays in place, so the shard would only be seen to wobble as it spins."""
        def lift(meshes):
            meshes[3][0] = [(x, y + 0.001, z) for x, y, z in meshes[3][0]]

        def lower(nodes):
            nodes[3]["translation"][1] -= 0.001
        self.assertPaneProblem("shard_03: glass runs from -0.0240 to 0.0260 m", shapes=lift,
                               nodes=lower)

    def test_loose_json_types(self):
        """A strict reader in Dart would stop on these, or read them in its own way."""
        def shard(key, change):
            return lambda data: data["shards"][0].update({key: change(data["shards"][0][key])})

        def top(key, value):
            return lambda data: data.update({key: value})
        for label, change in {
                "neighbour 1.0": shard("neighbours", lambda ids: [float(i) for i in ids]),
                "neighbour true": shard("neighbours", lambda ids: [True, *ids[1:]]),
                "id 0.0": shard("id", float), "id false": shard("id", bool),
                "touchesRim 0": shard("touchesRim", int),
                "whole number centre": shard("centre", lambda c: [0, c[1]]),
                "true in outline": shard("outline", lambda o: [[True, o[0][1]], *o[1:]]),
                "version true": top("version", True), "version 1.0": top("version", 1.0),
                "pattern 1.0": top("pattern", 1.0), "pattern true": top("pattern", True),
                "seed 5001.0": top("seed", 5001.0), "radius 3": top("radius", 3)}.items():
            with self.subTest(label):
                problems = self.pane_problems(data=change)
                self.assertTrue(any(p.startswith("shard file: ") for p in problems), problems)

    def test_repeated_key(self):
        self.assertEqual(self.pane_problems(), [])
        path = self.folder / f"{self.name}.json"
        good = path.read_text(encoding="utf-8")
        for first in ('"seed": 5001', '"touchesRim": false'):
            self.assertIn(first, good)
            path.write_text(good.replace(first, f"{first}, {first}", 1), encoding="utf-8")
            problems = check.check_asset(self.name, self.folder, STYLE, MANIFEST)[0]
            self.assertTrue(any("shard file: " in p and "repeated" in p for p in problems),
                            problems)

    def cases(self):
        """One broken model for every rule: (expected problem, arguments of pane_problems())."""
        last = len(CUTS[self.name]) - 1

        def every(change):
            def apply(meshes):
                for mesh in meshes:
                    mesh[0] = [change(*p) for p in mesh[0]]
            return apply

        def one(change, number=last):
            return lambda meshes: every(change)([meshes[number]])

        def more_triangles(meshes):
            """Splits one triangle of the flat top again and again, so the shape stays the same."""
            points, triangles = meshes[last]
            top = max(p[1] for p in points)
            while len(triangles) <= shards.MAX_SHARD_TRIANGLES:
                a, b, c = next(t for t in triangles if all(points[i][1] == top for i in t))
                points.append((sum(points[i][0] for i in (a, b, c)) / 3, top,
                               sum(points[i][2] for i in (a, b, c)) / 3))
                triangles.remove((a, b, c))
                middle = len(points) - 1
                triangles += [(a, b, middle), (b, c, middle), (c, a, middle)]

        def off_centre(nodes):
            nodes[last]["translation"][0] -= 0.005

        def keep(count):
            def apply(nodes):
                del nodes[count:]
            return apply
        blue = material(self.name)
        blue["pbrMetallicRoughness"]["baseColorFactor"][:3] = [0, 0, 1]
        return [
            ("has 11 shard objects", {"nodes": keep(11)}),
            ("78 triangles, the limit is 76", {"shapes": more_triangles}),
            ("not closed", {"shapes": lambda meshes: meshes[last][1].pop()}),
            ("transforms not applied: scale",
             {"nodes": lambda nodes: nodes[last].update(scale=[1, 1, 1])}),
            ("origin is 0.0050 m from the middle",  # The glass itself stays in place.
             {"shapes": one(lambda x, y, z: (x + 0.005, y, z)), "nodes": off_centre}),
            ("uses 2 materials", {"materials": [material(self.name)] * 2,
                                  "edit": add_second_material}),
            ("material colour is", {"materials": [blue]}),
            ("do not match their face",
             {"change_normals": lambda normals: [(0, 0.6, 0.8) for _ in normals]}),
            ("y size is", {"shapes": every(lambda x, y, z: (x, y * 0.9, z))}),
            (f"shard_{last:02d}: glass volume is", {"shapes": one(thin_top)}),
            (f"shard_{last:02d}: bottom edge is cut back", {"shapes": self.flip(last)}),
            ("shard objects fill 9", {"nodes": keep(last)}),
            ("shard file: shard 0: neighbours are",
             {"data": lambda data: data["shards"][0]["neighbours"].pop()}),
            ("from the one in the shard file", {"data": swap_z}),
        ]

    def test_good_patterns_pass(self):
        for name in BROKEN_NAMES:
            self.assertEqual(self.pane_problems(name), [], name)

    def test_each_rule_is_in_use(self):
        for text, case in self.cases():
            with self.subTest(problem=text):
                self.assertPaneProblem(text, **case)

    def test_the_cases_cover_each_rule(self):
        """Drops each rule in turn, to prove the test above would notice."""
        rules = check.RULES[self.name]
        self.assertEqual(len(rules), len(self.cases()))
        for index, rule in enumerate(rules):
            fewer = rules[:index] + rules[index + 1:]
            with self.subTest(dropped=index), mock.patch.dict(check.RULES, {self.name: fewer}):
                self.assertTrue(any(
                    not any(text in p for p in self.pane_problems(**case))
                    for text, case in self.cases()), f"no test notices that {rule} is gone")

    def test_every_pattern_has_the_same_rules(self):
        for name in BROKEN_NAMES:
            self.assertIs(check.RULES[name], check.RULES[self.name])

    def test_only_the_match_sees_a_mirrored_file(self):
        """z the wrong way round is the axis mistake that would misplace every hit."""
        for name in BROKEN_NAMES:
            problems = self.pane_problems(name, data=swap_z)
            self.assertTrue(problems)
            self.assertFalse([p for p in problems if "shard file:" in p], problems)

    def test_model_and_file_disagree(self):
        def swap_names(nodes):
            nodes[0]["name"], nodes[1]["name"] = nodes[1]["name"], nodes[0]["name"]
        self.assertPaneProblem("shard_00: origin is", nodes=swap_names)
        self.assertPaneProblem("shard_00 is in the shard file but not in the model",
                               nodes=lambda nodes: nodes[0].update(name="piece"))
        self.assertPaneProblem("piece is in the model but not in the shard file",
                               nodes=lambda nodes: nodes[0].update(name="piece"))
        self.assertPaneProblem("2 objects are named 'shard_01'",
                               nodes=lambda nodes: nodes[0].update(name="shard_01"))
        self.assertPaneProblem("shard_03: origin is 0.0010 m", nodes=lambda nodes: nodes[3].update(
            translation=[v + (i == 1) * 0.001 for i, v in enumerate(nodes[3]["translation"])]))

        def cut_corner(data):
            data["shards"][3]["outline"].pop()
        self.assertPaneProblem("shard_03: outline has a different number", data=cut_corner)

        def move_corner(data):
            data["shards"][3]["outline"][0][0] += 0.001
        self.assertPaneProblem("shard_03: outline is 0.0010 m", data=move_corner)

    def test_wrong_file_details(self):
        for key, bad in (("name", "glass_flat_break_02"), ("type", "gap"), ("pattern", 2),
                         ("seed", 1), ("radius", 2.9), ("thickness", 0.15)):
            self.assertPaneProblem(f"shard file: {key} is {bad!r}",
                                   data=lambda data: data.update({key: bad}))
        self.assertPaneProblem("shard file: version is 9", data=lambda data: data.update(version=9))
        self.assertPaneProblem("shard file: the shard file must have the fields",
                               data=lambda data: data.pop("seed"))

    def test_no_path_to_the_rim(self):
        def loosen(data):
            for shard in data["shards"]:
                shard["touchesRim"] = False
        self.assertPaneProblem("shard file: no path to the rim", data=loosen)

    def test_unreadable_file(self):
        self.pane_problems()
        for text in ("", "{", "[]", '{"radius": NaN}'):
            (self.folder / f"{self.name}.json").write_text(text, encoding="utf-8")
            self.assertTrue(check.check_asset(self.name, self.folder, STYLE, MANIFEST)[0], text)

    def test_wrong_way_up(self):
        """Exported with Blender's Z still up."""
        def tip(meshes):
            for mesh in meshes:
                mesh[0] = [(x, -z, y) for x, y, z in mesh[0]]
        self.assertPaneProblem("y size is", shapes=tip)

    def test_overlap_in_the_model(self):
        """Shard 1 is drawn twice, in place of shard 2, so the total area barely changes."""
        def double(nodes):
            nodes[2].update(mesh=1, translation=nodes[1]["translation"])
        area = [shards.area(s.outline) for s in CUTS[self.name]]
        self.assertLess(abs(area[1] - area[2]), 0.5)
        self.assertPaneProblem("shard objects fill 9", nodes=double)


GAP = shards.pane_settings(STYLE, "gap")
GAP_NAMES = [f"glass_gap_break_{pattern:02d}" for pattern in shards.PATTERNS]
GAP_CUTS = {name: shards.cut_pane(GAP, SEEDS[name], pattern)
            for pattern, name in zip(shards.PATTERNS, GAP_NAMES)}
BESIDE = next(s.id for s in GAP_CUTS[GAP_NAMES[0]] if any(
    shards.on_opening(a, b, GAP) for a, b in zip(s.outline, s.outline[1:] + s.outline[:1])))


def ear_free(points, faces):
    """Cuts the hollow flat faces into triangles. to_model() can only cut convex ones."""
    def turn(a, b, c):
        return ((b[0] - a[0]) * (c[1] - b[1]) - (b[1] - a[1]) * (c[0] - b[0]))
    result = []
    for face in faces:
        way = 1 if all(points[i][2] > 0.02 for i in face) else -1
        if len({points[i][2] for i in face}) > 1:
            result.append(face)
            continue
        left = list(face)
        while len(left) > 3:
            for n, b in enumerate(left):
                a, c = left[n - 1], left[(n + 1) % len(left)]
                corner = [points[i] for i in (a, b, c)]
                if way * turn(*corner) > 1e-9 and not any(
                        min(way * turn(p, q, points[i]) for p, q in
                            zip(corner, corner[1:] + corner[:1])) >= 0
                        for i in left if i not in (a, b, c)):
                    result.append((a, b, c))
                    del left[n]
                    break
            else:
                raise ValueError("no corner can be cut off")
        result.append(tuple(left))
    return points, result


def blue_glass(name):
    blue = material(name)
    blue["pbrMetallicRoughness"]["baseColorFactor"][:3] = [0, 0, 1]
    return blue


def many_triangles(shape, limit):
    """Splits a triangle of the flat top again and again, so the shape stays the same."""
    while len(shape[1]) <= limit:
        shape = split_top(shape)
    return shape


class WholeGapPane(CheckTest):
    name = "glass_gap_whole"
    good = to_model(*shards.whole_pane(GAP))

    def moved(self, change):
        return [change(*p) for p in self.good[0]], self.good[1]

    def cases(self):
        turned = math.radians(4.5)  # Half a side of the opening.

        def turn_opening(x, y, z):
            if math.dist((x, z), (1.65, 0)) > 0.93:
                return x, y, z
            return (1.65 + (x - 1.65) * math.cos(turned) - z * math.sin(turned), y,
                    (x - 1.65) * math.sin(turned) + z * math.cos(turned))
        return [
            ("has 2 objects", {"copies": 2}),
            ("422 triangles, the limit is 420", {"shape": many_triangles(self.good, 420)}),
            ("not closed", {"shape": (self.good[0], self.good[1][:-1])}),
            ("transforms not applied", {"nodes": [{"name": "a", "mesh": 0, "scale": [2, 2, 2]}]}),
            ("uses 2 materials", {"materials": [material(self.name)] * 2,
                                  "edit": add_second_material}),
            ("material colour is", {"materials": [blue_glass(self.name)]}),
            ("do not match their face",
             {"change_normals": lambda normals: [(0, 0.6, 0.8) for _ in normals]}),
            ("y size is", {"shape": self.moved(lambda x, y, z: (x, y * 0.9, z))}),
            ("the foot outline is not that of a gap pane", {"shape": self.moved(turn_opening)}),
            ("the bevel is not", {"shape": self.moved(shrunk_top(0.998))}),
        ]

    def test_good(self):
        self.assertEqual(self.problems(self.name, self.good), [])

    def test_each_rule_is_in_use(self):
        for text, case in self.cases():
            with self.subTest(problem=text):
                self.assertProblem(text, name=self.name, **{"shape": self.good, **case})

    def test_the_cases_cover_each_rule(self):
        rules = check.RULES[self.name]
        self.assertEqual(len(rules), len(self.cases()))
        for index, rule in enumerate(rules):
            fewer = rules[:index] + rules[index + 1:]
            with self.subTest(dropped=index), mock.patch.dict(check.RULES, {self.name: fewer}):
                self.assertTrue(any(
                    not any(text in p for p in self.problems(
                        self.name, **{"shape": self.good, **case}))
                    for text, case in self.cases()), f"no test notices that {rule} is gone")

    def test_wrong_panes(self):
        """A flat pane, an opening that is not round, on the other side, or without its side."""
        text = "outline is not that of a gap pane"
        self.assertProblem(text, name=self.name, shape=GOOD_SHAPES["glass_flat_whole"])
        with mock.patch.object(shards, "OPENING_SIDES", 20):
            coarse = to_model(*shards.whole_pane(GAP))
        self.assertProblem(text, name=self.name, shape=coarse)
        self.assertProblem(text, name=self.name,
                           shape=self.moved(lambda x, y, z: (-x, y, -z)))
        points, triangles = self.good
        self.assertProblem("the bottom outline is not", name=self.name, shape=(points, [
            t for t in triangles if min(points[i][1] for i in t) > -0.001]))
        self.assertProblem("height", name=self.name,
                           shape=self.moved(lambda x, y, z: (x, y + 0.001, z)))

    def test_bevel_size(self):
        for size in (0.02, 0.024):
            shape = to_model(*shards.whole_pane(GAP._replace(bevel=size)))
            self.assertProblem("at a wrong height", name=self.name, shape=shape)

        def pull(x, y, z):
            """Only the opening's bevel is too wide."""
            off = math.dist((x, z), (1.65, 0))
            share = 1.005 if y > 0.024 and off < 1.0 else 1
            return 1.65 + (x - 1.65) * share, y, z * share
        self.assertProblem("the bevel is not", name=self.name, shape=self.moved(pull))


class BrokenGapPanes(CheckTest):
    name = GAP_NAMES[0]

    def pane_problems(self, name=None, shapes=None, nodes=None, data=None, **options):
        """Like that of BrokenPanes."""
        name = name or self.name
        pieces = GAP_CUTS[name]
        meshes = [list(to_model(*ear_free(*shards.shard_prism(s, GAP)))) for s in pieces]
        entries = [{"name": shards.object_name(s.id), "mesh": s.id,
                    "translation": [s.centre[0], 0, -s.centre[1]]} for s in pieces]
        file = json.loads(json.dumps(shards.to_data(pieces, GAP, name, "gap", int(name[-2:]),
                                                    SEEDS[name])))
        for change, target in ((shapes, meshes), (nodes, entries), (data, file)):
            if change:
                change(target)
        change_normals = options.pop("change_normals", lambda normals: normals)
        ready = [split(*mesh) for mesh in meshes]
        write_glb(self.folder / f"{name}.glb",
                  [(p, t, change_normals(n), 0) for p, t, n in ready],
                  options.pop("materials", [material(name)]), entries, **options)
        (self.folder / f"{name}.json").write_text(json.dumps(file), encoding="utf-8")
        return check.check_asset(name, self.folder, STYLE, MANIFEST)[0]

    def assertPaneProblem(self, text, **case):
        problems = self.pane_problems(**case)
        self.assertTrue(any(text in p for p in problems), f"{text!r} not in {problems}")

    def cases(self):
        def one(change):
            def apply(meshes):
                meshes[BESIDE][0] = [change(*p) for p in meshes[BESIDE][0]]
            return apply

        def every(change):
            def apply(meshes):
                for mesh in meshes:
                    mesh[0] = [change(*p) for p in mesh[0]]
            return apply

        def heavy(meshes):
            meshes[BESIDE][:] = many_triangles(meshes[BESIDE], shards.MAX_SHARD_TRIANGLES)

        def drop(count):
            def apply(nodes):
                del nodes[count:]
            return apply
        return [
            ("has 11 shard objects", {"nodes": drop(11)}),
            ("triangles, the limit is 76", {"shapes": heavy}),
            ("not closed", {"shapes": lambda meshes: meshes[BESIDE][1].pop()}),
            ("transforms not applied",
             {"nodes": lambda nodes: nodes[BESIDE].update(scale=[1, 1, 1])}),
            ("uses 2 materials", {"materials": [material(self.name)] * 2,
                                  "edit": add_second_material}),
            ("material colour is", {"materials": [blue_glass(self.name)]}),
            ("do not match their face",
             {"change_normals": lambda normals: [(0, 0.6, 0.8) for _ in normals]}),
            ("y size is", {"shapes": every(lambda x, y, z: (x, y * 0.9, z))}),
            ("the bevel is not", {"shapes": one(shrunk_top(0.98))}),
            ("m2 compared with the whole pane", {"nodes": drop(-1)}),
            ("shard file: shard 0: neighbours are",
             {"data": lambda data: data["shards"][0]["neighbours"].pop()}),
            ("that follows from the shard file", {"data": swap_z}),
        ]

    def test_good_patterns_pass(self):
        for name in GAP_NAMES:
            self.assertEqual(self.pane_problems(name), [], name)
            self.assertIs(check.RULES[name], check.RULES[self.name])

    def test_each_rule_is_in_use(self):
        for text, case in self.cases():
            with self.subTest(problem=text):
                self.assertPaneProblem(text, **case)

    def test_the_cases_cover_each_rule(self):
        rules = check.RULES[self.name]
        self.assertEqual(len(rules), len(self.cases()))
        for index, rule in enumerate(rules):
            fewer = rules[:index] + rules[index + 1:]
            with self.subTest(dropped=index), mock.patch.dict(check.RULES, {self.name: fewer}):
                self.assertTrue(any(
                    not any(text in p for p in self.pane_problems(**case))
                    for text, case in self.cases()), f"no test notices that {rule} is gone")

    def test_the_opening_must_be_round_and_upright(self):
        """Not the straight side of the shard file, and not pulled in at the bottom."""
        shard = GAP_CUTS[self.name][BESIDE]

        def straight_side(meshes):
            flat = GAP._replace(opening=None)
            meshes[BESIDE][:] = to_model(*shards.shard_prism(shard, flat))
        name = shards.object_name(BESIDE)
        for level in ("foot", "bottom"):
            self.assertPaneProblem(f"{name}: the {level} outline is", shapes=straight_side)
        for level in ("middle", "bottom"):
            def pull(meshes):
                meshes[BESIDE][:] = pulled_in(meshes[BESIDE], level, None, 0.001)
            self.assertPaneProblem(f"{name}: the {'foot' if level == 'middle' else level} outline",
                                   shapes=pull)

    def test_upside_down(self):
        def flip(meshes):
            meshes[BESIDE][:] = upside_down(*meshes[BESIDE])
        self.assertPaneProblem("the bevel is not", shapes=flip)

    def test_model_and_file_disagree(self):
        def swap_names(nodes):
            nodes[0]["name"], nodes[1]["name"] = nodes[1]["name"], nodes[0]["name"]
        self.assertPaneProblem("shard_00: origin is", nodes=swap_names)
        self.assertPaneProblem("is in only one of the model and the shard file",
                               nodes=lambda nodes: nodes[3].update(name="piece"))
        self.assertPaneProblem("shard file: type is 'flat'",
                               data=lambda data: data.update(type="flat"))


class OtherPanes(CheckTest):
    """The other panes without blades have the rules of gap and flat ones, for their own shape."""
    TYPES = ("rotating", "thick", "frosted", "linked", "heart")
    CUTS = {}

    @classmethod
    def setUpClass(cls):
        for number, kind in enumerate(cls.TYPES, 1):  # A quick pattern each. Not 3, the mosaic.
            pattern = (2, 4, 1, 2, 4)[number - 1]
            name = f"glass_{kind}_break_{pattern:02d}"
            cls.CUTS[kind] = name, shards.cut_pane(shards.pane_settings(STYLE, kind),
                                                   SEEDS[name], pattern)

    def broken(self, kind, shape_of=None, data=None):
        """Problems of a broken pane, whose shapes may be made for the pane `shape_of`."""
        name, pieces = self.CUTS[kind]
        pane = shards.pane_settings(STYLE, kind)
        ready = [split(*to_model(*ear_free(*shards.shard_prism(s, shape_of or pane))))
                 for s in pieces]
        write_glb(self.folder / f"{name}.glb", [(p, t, n, 0) for p, t, n in ready],
                  [material(name)],
                  [{"name": shards.object_name(s.id), "mesh": s.id,
                    "translation": [s.centre[0], 0, -s.centre[1]]} for s in pieces])
        file = shards.to_data(pieces, pane, name, kind, int(name[-2:]), SEEDS[name])
        file.update(data or {})
        (self.folder / f"{name}.json").write_text(json.dumps(file), encoding="utf-8")
        return check.check_asset(name, self.folder, STYLE, MANIFEST)[0]

    def test_good(self):
        for kind in self.TYPES:
            shape = to_model(*shards.whole_pane(shards.pane_settings(STYLE, kind)))
            self.assertEqual(self.problems(f"glass_{kind}_whole", shape), [])
            self.assertEqual(self.broken(kind), [])

    def test_every_type_has_all_rules(self):
        for kind, like in (("rotating", "gap"), ("thick", "flat"), ("frosted", "flat"),
                           ("linked", "flat"), ("heart", "flat")):
            for state in ("whole", *(f"break_{pattern:02d}" for pattern in shards.PATTERNS)):
                mine, other = (check.RULES[f"glass_{k}_{state}"] for k in (kind, like))
                self.assertEqual([rule.__qualname__ for rule in mine],
                                 [rule.__qualname__ for rule in other])

    def test_the_opening_of_the_other_type(self):
        self.assertProblem("outline is not that of a rotating pane", name="glass_rotating_whole",
                           shape=to_model(*shards.whole_pane(GAP)))
        turning = shards.pane_settings(STYLE, "rotating")
        self.assertProblem("outline is not that of a gap pane", name="glass_gap_whole",
                           shape=to_model(*shards.whole_pane(turning)))
        self.assertProblem("40 edges belong to only one face", name="glass_thick_whole",
                           shape=to_model(*shards.whole_pane(turning)))

    def test_the_bevel_of_thick_glass_starts_at_height_0(self):
        """With the origin halfway through the glass, the shader would draw the edge all white."""
        points, faces = shards.whole_pane(THICK)
        halfway = [(x, y, z + THICK.thickness / 2 - THICK.bevel) for x, y, z in points]
        self.assertProblem("top is 0.0450 m from its place", name="glass_thick_whole",
                           shape=to_model(halfway, faces))
        with mock.patch.object(shards, "shard_prism", side_effect=lambda s, pane, make=(
                shards.shard_prism): (lambda v, f: ([(x, y, z + 0.045) for x, y, z in v], f))(
                    *make(s, pane))):
            self.assertIn("glass runs from -0.0750 to 0.0750 m, expected -0.1200 to 0.0300 m",
                          " ".join(self.broken("thick")))

    def test_the_wrong_thickness(self):
        self.assertProblem("y size is", name="glass_thick_whole",
                           shape=GOOD_SHAPES["glass_flat_whole"])
        self.assertProblem("y size is", name="glass_frosted_whole",
                           shape=to_model(*shards.whole_pane(THICK)))
        self.assertIn("y size is", " ".join(self.broken("thick", PANE)))
        self.assertIn("thickness is 0.05, expected 0.15",
                      " ".join(self.broken("thick", data={"thickness": 0.05})))
        self.assertProblem("y size is", name="glass_heart_whole",
                           shape=to_model(*shards.whole_pane(THICK)))
        self.assertIn("y size is 0.150 m, expected 0.240 m", " ".join(self.broken("heart", THICK)))
        self.assertIn("thickness is 0.15, expected 0.24",
                      " ".join(self.broken("heart", data={"thickness": 0.15})))

    def test_the_bevel_of_the_heart_pane_is_its_top_layer(self):
        heart = shards.pane_settings(STYLE, "heart")
        narrow = heart._replace(bevel=0.03)
        self.assertProblem("top is -0.0300 m from its place", name="glass_heart_whole",
                           shape=to_model(*shards.whole_pane(narrow)))
        problems = " ".join(self.broken("heart", narrow))
        self.assertIn("glass runs from -0.2100 to 0.0300 m, expected -0.1800 to 0.0600 m", problems)
        self.assertIn("expected 0.0600 m both ways", problems)

    def test_files_of_the_wrong_type(self):
        """Linked glass has the shape of flat glass, so only its name and seed tell them apart."""
        self.assertIn("type is 'flat', expected 'linked'",
                      " ".join(self.broken("linked", data={"type": "flat"})))
        self.assertIn("seed is 5002, expected 5026",
                      " ".join(self.broken("linked", data={"seed": 5002})))


class IrisPane(CheckTest):
    """Eight blades that move by themselves. Angles go from +x towards +z, as in the game."""
    whole, half_blade = "glass_iris_whole", 22.5
    pane = shards.pane_settings(STYLE, "iris")

    def blades(self, change=None, faces=None, nodes=None, pane=None, **options):
        """Problems of the whole pane. change(blade, x, y, z) moves its points."""
        meshes = []
        for number, blade in enumerate(shards.whole_blades(pane or self.pane)):
            points, triangles = to_model(*blade)
            if change:
                points = [change(number, *p) for p in points]
            meshes.append((points, faces(number, points, triangles) if faces else triangles))
        entries = [{"name": f"blade_{i}", "mesh": i} for i in range(len(meshes))]
        if nodes:
            nodes(entries)
        change_normals = options.pop("change_normals", lambda normals: normals)
        write_glb(self.folder / f"{self.whole}.glb",
                  [(p, t, change_normals(n), 0) for p, t, n in (split(*m) for m in meshes)],
                  options.pop("materials", [material(self.whole)]), entries, **options)
        return check.check_asset(self.whole, self.folder, STYLE, MANIFEST)[0]

    @staticmethod
    def turned(degrees):
        c, s = math.cos(math.radians(degrees)), math.sin(math.radians(degrees))
        return lambda _, x, y, z: (x * c - z * s, y, x * s + z * c)

    def cases(self):
        def heavy(number, points, triangles):
            return triangles * 2 if number == 0 else triangles
        return [
            ("objects are ['blade_1'", {"nodes": lambda nodes: nodes.pop(0)}),
            ("triangles, the limit is 300", {"faces": heavy}),
            ("blade_3: ", {"faces": lambda n, _, t: t[:-1] if n == 3 else t}),
            ("transforms not applied", {"nodes": lambda nodes: nodes[2].update(
                translation=[0.1, 0, 0])}),
            ("uses 2 materials", {"materials": [material(self.whole)] * 2,
                                  "edit": add_second_material}),
            ("material colour is", {"materials": [blue_glass(self.whole)]}),
            ("do not match their face",
             {"change_normals": lambda normals: [(0, 0.6, 0.8) for _ in normals]}),
            ("y size is", {"change": lambda _, x, y, z: (x, y * 0.9, z)}),
            ("from the place of this blade", {"change": self.turned(self.half_blade)}),
        ]

    def test_good(self):
        self.assertEqual(self.blades(), [])

    def test_each_rule_is_in_use(self):
        for text, case in self.cases():
            with self.subTest(problem=text):
                self.assertIn(text, " | ".join(self.blades(**case)))

    def test_the_cases_cover_each_rule(self):
        rules = check.RULES[self.whole]
        self.assertEqual(len(rules), len(self.cases()))
        for index, rule in enumerate(rules):
            fewer = rules[:index] + rules[index + 1:]
            with self.subTest(dropped=index), mock.patch.dict(check.RULES, {self.whole: fewer}):
                self.assertTrue(any(text not in " | ".join(self.blades(**case))
                                    for text, case in self.cases()),
                                f"no test notices that {rule} is gone")

    def test_blades_at_wrong_angles(self):
        """The game cannot notice them. Half a blade, one side of the rim, a whole blade, and
        blades that count the other way round, as in Blender's coordinates."""
        text = "from the place of this blade"
        for degrees in (self.half_blade, 5, 0.05, 45, -45, 180):
            with self.subTest(degrees=degrees):
                problems = self.blades(self.turned(degrees))
                self.assertEqual(sum(text in p for p in problems), 8, problems)

        def swap(nodes):
            nodes[1]["mesh"], nodes[6]["mesh"] = 6, 1
        self.assertEqual(sum(text in p for p in self.blades(nodes=swap)), 2)

        def reverse(nodes):
            for i, node in enumerate(nodes):
                node["mesh"] = 7 - i
        self.assertEqual(sum(text in p for p in self.blades(nodes=reverse)), 8)

    def test_an_open_pane(self):
        """The file holds the pane closed. This one has every blade 0.1 m on its way."""
        def slide(blade, x, y, z):
            way = math.radians(45 * blade + 112.5)
            return x + 0.1 * math.cos(way), y, z + 0.1 * math.sin(way)
        self.assertEqual(sum("from the place of this blade" in p for p in self.blades(slide)), 8)

    def test_sides_along_the_cuts(self):
        """They show when the pane is open. The side at the rim never does."""
        def without_sides(_, points, triangles):
            return [t for t in triangles if min(points[i][1] for i in t) > -0.001]
        self.assertIn("edges belong to only one face", " ".join(self.blades(faces=without_sides)))
        self.assertIn("bottom corners", " ".join(self.blades(faces=without_sides)))

    def test_bevel_and_heights(self):
        for size in (0.02, 0.024):
            self.assertIn("top corners", " ".join(self.blades(pane=self.pane._replace(bevel=size))))
        self.assertIn("at a wrong height",
                      " ".join(self.blades(lambda _, x, y, z: (x, y + 0.001, z))))

    def broken(self, pieces, pattern=2, data=None):
        name = f"glass_iris_break_{pattern:02d}"
        ready = [split(*to_model(*shards.shard_prism(s, self.pane))) for s in pieces]
        write_glb(self.folder / f"{name}.glb", [(p, t, n, 0) for p, t, n in ready],
                  [material(name)], [{"name": shards.object_name(s.id), "mesh": s.id,
                                      "translation": [s.centre[0], 0, -s.centre[1]]}
                                     for s in pieces])
        file = shards.to_data(pieces, self.pane, name, "iris", pattern, SEEDS[name])
        (self.folder / f"{name}.json").write_text(json.dumps(file), encoding="utf-8")
        return check.check_asset(name, self.folder, STYLE, MANIFEST)[0]

    def test_broken_panes(self):
        for pattern in (1, 2, 4):
            pieces = shards.cut_pane(self.pane, SEEDS[f"glass_iris_break_{pattern:02d}"], pattern)
            self.assertEqual(self.broken(pieces, pattern), [])
        self.assertEqual([rule.__qualname__ for rule in check.RULES["glass_iris_break_03"]],
                         [rule.__qualname__ for rule in check.RULES["glass_flat_break_03"]])

    def test_shards_across_two_blades(self):
        """A good broken pane of flat glass, in a file that says iris."""
        problems = self.broken(CUTS["glass_flat_break_02"])
        self.assertIn("reaches over a cut between two blades", " ".join(problems))
        self.assertTrue(all("reaches over" in p for p in problems), problems)


class ShardHelpers(CheckTest):
    """Options for models with many objects."""
    MOVED = [{"name": "a", "mesh": 0, "translation": [-1, 0, 0]},
             {"name": "b", "mesh": 1, "translation": [1, 0, 0]}]

    def test_triangles_each(self):
        two = [crystal(), crystal()]
        named = [{"name": "a", "mesh": 0}, {"name": "b", "mesh": 1}]
        repeated = [{"name": "a", "mesh": 0}, {"name": "a", "mesh": 1}]
        for nodes in (named, repeated):
            def count(rule):
                return len(self.run_one(rule, "glass_flat_whole", two, nodes))
            with self.subTest(nodes=nodes):
                self.assertEqual(count(check.triangles(62, each=True)), 0)
                self.assertEqual(count(check.triangles(61, each=True)), 2)
                self.assertEqual(count(check.triangles(124)), 0)
                self.assertEqual(count(check.triangles(123)), 1)

    def test_big_shard_hidden_by_a_small_one(self):
        """The first of two objects with one name used to escape the limit."""
        nodes = [{"name": "a", "mesh": 0}, {"name": "a", "mesh": 1}]
        self.assertEqual(len(self.run_one(check.triangles(40, each=True), "glass_flat_whole",
                                          [octahedron(rounds=2), pyramid()], nodes)), 1)

    def test_flat_normals_work_for_panes(self):
        two = [pyramid(), pyramid()]
        self.assertEqual(
            self.run_one(check.flat_normals, "glass_flat_whole", two, self.MOVED), [])

    def test_moved_shards(self):
        two = [pyramid(), pyramid()]
        self.assertEqual(self.run_one(check.moved(True), "glass_flat_whole", two, self.MOVED), [])
        turned = [{**node, "rotation": [0, 1, 0, 0]} for node in self.MOVED]
        self.assertEqual(len(self.run_one(check.moved(True), "glass_flat_whole", two, turned)), 2)

    def test_box_includes_positions(self):
        two = [pyramid(), pyramid()]
        low, high = geometry.bounds(two[0][0])
        gem = [b - a for a, b in zip(low, high)]

        def measure(x):
            size = (x, gem[1], gem[2])
            return self.run_one(check.box(lambda _: size), "glass_flat_whole", two, self.MOVED)
        self.assertEqual(measure(gem[0] + 2), [])
        self.assertIn("x size", measure((gem[0] + 2) * 1.02)[0])

    def test_glass_material(self):
        self.assertEqual(self.run_one(check.style_material, "glass_flat_whole", [pyramid()]), [])


class Files(CheckTest):
    def check(self, name):
        return check.check_asset(name, self.folder, STYLE, MANIFEST)[0]

    def test_missing_file(self):
        self.assertIn("gem_amber_whole.glb is missing", self.check("gem_amber_whole")[0])

    def test_missing_shard_file(self):
        (self.folder / "glass_flat_break_01.glb").write_bytes(b"")
        self.assertIn("glass_flat_break_01.json is missing", self.check("glass_flat_break_01")[0])

    def test_damaged_file(self):
        self.problems()
        path = self.folder / "gem_amber_whole.glb"
        whole = path.read_bytes()
        for damaged in (b"", b"not a model", whole[:200]):
            path.write_bytes(damaged)
            self.assertIn("not a readable GLB", self.check("gem_amber_whole")[0])

    def test_malformed_files(self):
        def primitive(data):
            return data["meshes"][0]["primitives"][0]

        def accessor(key, value, number=0):
            return lambda data: data["accessors"][number].update({key: value})
        # The model has accessors 0 points, 1 indexes, 2 normals.
        edits = {
            "index count not a multiple of 3": accessor("count", 17, 1),
            "index beyond the points": accessor("count", 3),
            "accessor beyond the file": accessor("count", 10 ** 9),
            "negative count": accessor("count", -3, 1),
            "negative offset": accessor("byteOffset", -12),
            "stride too small": lambda data: data["bufferViews"][0].update(byteStride=4),
            "unknown component type": accessor("componentType", 9),
            "points with 2 numbers": accessor("type", "VEC2"),
            "whole number points": accessor("componentType", 5125),
            "indexes as decimals": accessor("componentType", 5126, 1),
            "sparse accessor": accessor("sparse", {"count": 1}),
            "view that does not exist": accessor("bufferView", 9),
            "negative view": accessor("bufferView", -1),
            "view longer than the file": lambda data: data["bufferViews"][0].update(
                byteLength=10 ** 9),
            "accessor that does not exist": lambda data: primitive(data)["attributes"].update(
                POSITION=9),
            "negative accessor": lambda data: primitive(data).update(indices=-2),
            "no points": lambda data: primitive(data)["attributes"].pop("POSITION"),
            "lines": lambda data: primitive(data).update(mode=1),
            "mesh that does not exist": lambda data: data["nodes"][0].update(mesh=5),
            "negative mesh": lambda data: data["nodes"][0].update(mesh=-1),
            "no scenes": lambda data: data.pop("scenes"),
            "node is text": lambda data: data.update(nodes=["a"]),
            "nodes is a number": lambda data: data.update(nodes=5),
            "position is text": lambda data: data["nodes"][0].update(translation=["a", 0, 0]),
            "position with 2 numbers": lambda data: data["nodes"][0].update(translation=[0, 0]),
            "material is a list": lambda data: data.update(materials=[[]]),
            "colour is text": lambda data: data["materials"][0]["pbrMetallicRoughness"].update(
                baseColorFactor="red"),
            "no triangles": accessor("count", 0, 1),
        }
        for label, edit in edits.items():
            with self.subTest(label):
                self.assertTrue(self.problems(edit=edit))
                self.assertGoesOn()

    def test_truncated_anywhere(self):
        self.problems()
        path = self.folder / "gem_amber_whole.glb"
        whole = path.read_bytes()
        for size in range(0, len(whole), 97):
            fixed_header = whole[:8] + struct.pack("<I", size) + whole[12:size]
            for damaged in (whole[:size], fixed_header):
                path.write_bytes(damaged)
                self.assertIn("not a readable GLB", self.check("gem_amber_whole")[0])
        self.assertGoesOn()

    def test_json_is_not_an_object(self):
        for text in (b"[] ", b"null", b"[" * 100000):
            text += b" " * (-len(text) % 4)
            body = struct.pack("<I4s", len(text), b"JSON") + text
            (self.folder / "gem_amber_whole.glb").write_bytes(
                struct.pack("<4sII", b"glTF", 2, 12 + len(body)) + body)
            self.assertIn("not a readable GLB", self.check("gem_amber_whole")[0])
            self.assertGoesOn()

    def test_a_check_that_crashes_is_a_failure(self):
        """A broken shard file, for example."""
        self.problems()
        (self.folder / "gem_amber_whole.json").write_text("{", encoding="utf-8")

        def needs_shards(asset):
            return asset.shards()["shards"]
        rules = [*check.RULES["gem_amber_whole"], needs_shards]
        with mock.patch.dict(check.RULES, {"gem_amber_whole": rules}):
            self.assertIn("needs_shards", self.check("gem_amber_whole")[0])
            for text in ('{"shards": [NaN]}', '{"shards": [1e999]}'):
                (self.folder / "gem_amber_whole.json").write_text(text, encoding="utf-8")
                self.assertIn("not a finite number", self.check("gem_amber_whole")[0])
            self.assertGoesOn()

    def assertGoesOn(self):
        """The broken gem is reported by name and the ball after it is still checked."""
        ball = self.folder / "item_ball_01.glb"
        if not ball.exists():
            self.problems("item_ball_01")
        output = io.StringIO()
        with contextlib.redirect_stdout(output):
            code = check.main(["gem_amber_whole", "item_ball_01", "--dir", str(self.folder)])
        self.assertEqual(code, 1)
        self.assertIn("FAIL gem_amber_whole: ", output.getvalue())
        self.assertIn("PASS item_ball_01: ", output.getvalue())
        self.assertIn("1 passed, 1 failed", output.getvalue())

    def test_no_rules_and_unknown_name(self):
        (self.folder / "w02_prop_01.glb").write_bytes(b"")
        self.assertIn("no rules", self.check("w02_prop_01")[0])
        self.assertEqual(self.check("gem_ruby_whole"), ["not in manifest.json"])

    def test_exit_code(self):
        self.problems()
        for names, code in ((["gem_amber_whole"], 0), (["gem_amber_whole", "item_ball_01"], 1)):
            output = io.StringIO()
            with contextlib.redirect_stdout(output):
                self.assertEqual(check.main([*names, "--dir", str(self.folder)]), code)
        self.assertIn("FAIL item_ball_01: item_ball_01.glb is missing", output.getvalue())


# --- Walls, props and textures -----------------------------------------------------

SHAFT = STYLE["sharedSizes"]["shaftRadiusM"]["value"]
SECTION = STYLE["choices"]["wallSectionHeightM"]
WALL = "w01_wall_04"


@cache
def test_blocks():
    with mock.patch.object(walls, "TRIES", 1200):  # Less tidy than the real one, but quick.
        return walls.layout(1, 1004)


def test_wall(blocks=None):
    """(points, triangles, normals, uvs) with a point of its own for each corner, in GLB axes."""
    made = walls.without_shell(walls.section(blocks or test_blocks(), SHAFT, SECTION,
                                             STYLE["choices"]["wallThicknessM"]))[0]

    def turned(v):
        return (v[0], v[2], -v[1])
    points = [turned(made.points[i]) for t in made.triangles for i in t]
    return (points, [(n, n + 1, n + 2) for n in range(0, len(points), 3)],
            [turned(v) for v in made.normals], [(u, 1 - v) for u, v in made.uvs])


@cache
def test_shades():
    """A shade for each point of test_wall(), as make_wall.py bakes them."""
    made = walls.section(test_blocks(), SHAFT, SECTION, STYLE["choices"]["wallThicknessM"])
    shades = shadow.bake(made.points, made.triangles, made.normals)
    shades = walls.finish_shades(made, shades, SHAFT, SECTION)
    return shades[:len(walls.without_shell(made)[0].normals)]


def grey(shades):
    return [(v, v, v, 1.0) for v in shades]


def test_places():
    return {"name": WALL, "seed": SEEDS[WALL], "twistDegrees": walls.TWIST_DEGREES,
            "turnDegrees": walls.TURN_DEGREES,
            "propSpots": walls.prop_spots(test_blocks(), SHAFT, SECTION)}


class WorldOne(CheckTest):
    def wall_problems(self, change=None, normals=None, uvs=None, places=None, blocks=None,
                      shade=None, **options):
        """change, normals and uvs take one value and return another. places changes the file.

        shade(point, shade) returns another shade, or a whole colour. With False there is none.
        """
        points, triangles, own_normals, own_uvs = test_wall(blocks)
        data = test_places()
        if change:
            points = [change(*p) for p in points]
        if normals:
            own_normals = [normals(p, n) for p, n in zip(points, own_normals)]
        if uvs:
            own_uvs = [uvs(*uv) for uv in own_uvs]
        if places:
            places(data)
        shades = [1.0, 0.0] * (len(points) // 2) if blocks else test_shades()
        extra = {"TEXCOORD_0": (own_uvs, "VEC2")}
        if shade is not False:
            shades = [shade(p, v) for p, v in zip(points, shades)] if shade else shades
            extra["COLOR_0"] = ([v if isinstance(v, tuple) else (v, v, v, 1.0) for v in shades],
                                "VEC4")
        copies = options.pop("copies", 1)
        triangles = triangles[:options.pop("triangles", None)]
        materials = options.pop("materials", None) or [material(WALL)]
        write_glb(self.folder / f"{WALL}.glb", [(points, triangles, own_normals, 0)] * copies,
                  materials, options.pop("nodes", None), extra,
                  options.pop("edit", None))
        (self.folder / f"{WALL}.json").write_text(json.dumps(data), encoding="utf-8")
        return check.check_asset(WALL, self.folder, STYLE, MANIFEST)[0]

    def cases(self):
        wrong = material(WALL)
        wrong["pbrMetallicRoughness"]["baseColorFactor"][:3] = [0, 0, 1]
        ring = walls.plain_layout()  # Its joint goes all the way round halfway up.

        def closer(x, y, z):
            share = 0.99 if math.hypot(x, z) < SHAFT + 0.03 and abs(y) < 2.9 else 1
            return x * share, y, z * share

        def spot(**changes):
            return lambda data: data["propSpots"][0].update(changes)

        def nearer(data):
            for key in ("x", "z"):
                data["propSpots"][0][key] *= 0.95
        return [
            ("has 2 objects", {"copies": 2}),
            ("the limit is 2800", {"copies": 2}),
            ("not closed", {"triangles": -1}),
            ("behind the shaft radius, the limit", {"change": lambda x, y, z: (
                (x * 1.05, y, z * 1.05) if math.hypot(x, z) > SHAFT + 0.4 else (x, y, z))}),
            ("transforms not applied: scale", {"nodes": [{"name": "a", "mesh": 0,
                                                          "scale": [2, 2, 2]}]}),
            ("from the middle of the section", {"change": lambda x, y, z: (x, y + 0.01, z)}),
            ("uses 2 materials", {"materials": [material(WALL)] * 2, "edit": add_second_material}),
            ("material colour is", {"materials": [wrong]}),
            ("y size is", {"change": lambda x, y, z: (x, y * 0.95, z)}),
            ("m into the shaft", {"change": closer}),
            ("of a pane's rim is over 0.15 m", {"blocks": ring}),
            ("corners of the upper end do not fit", {"change": lambda x, y, z: (
                (x * 1.002, y, z * 1.002) if y > 2.99 and math.hypot(x, z) < 3.3 else (x, y, z))}),
            ("looks dented", {"normals": lambda p, n: (n[0], -n[1], n[2])}),
            ("texture is out of place", {"uvs": lambda u, v: (u + 0.1, v)}),
            ("place 0: a prop would stand", {"places": nearer}),
            ("place 0: a prop would not face", {"places": spot(turn=0.0)}),
            ("m into the wall", {"places": spot(y=2.0)}),
            ("place file: seed is", {"places": lambda data: data.update(seed=1)}),
            ("has no places", {"places": lambda data: data.update(propSpots=[])}),
            ("place file: KeyError", {"places": lambda data: data.pop("turnDegrees")}),
            ("the baked shadow is missing", {"shade": False}),
            ("must be grey", {"shade": lambda p, v: (v, v, v, 0.5)}),
            ("must be grey", {"shade": lambda p, v: (v, 1.0, v, 1.0)}),
            ("no place is lighter", {"shade": lambda p, v: v * 0.8}),
            ("no place is darker", {"shade": lambda p, v: 0.5 + v / 2}),
            ("another shade than the next section", {"shade": lambda p, v: (
                v - 0.05 if p[1] > 2.99 and v > 0.9 else v)}),
            ("of the light, needs", {"shade": lambda p, v: (
                v if abs(p[1]) > 2.99 else v * 0.5)}),
            ("joints have a shade of", {"shade": lambda p, v: v if v < 0.01 else max(v, 0.6)}),
        ]

    def test_good_wall_passes(self):
        self.assertEqual(self.wall_problems(), [])

    def test_every_wall_rule_is_in_use(self):
        """Each case is found, and each rule finds something that no other rule does."""
        alone = set()
        for text, case in self.cases():
            finders = set()

            def run(checks, asset):
                problems = []
                for rule in checks:
                    found = real_run([rule], asset)
                    if any(text in p for p in found):
                        finders.add(rule)
                    problems += found
                return problems
            real_run = check.run
            with self.subTest(problem=text), mock.patch.object(check, "run", run):
                problems = self.wall_problems(**case)
                self.assertTrue(finders, f"{text!r} not in {problems}")
            if len(finders) == 1:
                alone |= finders
        self.assertEqual([rule for rule in check.WALL
                          if rule not in alone and not isinstance(rule, check.allow)], [])

    def test_a_wall_with_its_outside(self):
        """Nobody sees the outside and the flat ends, so they may not take up triangles."""
        made = walls.section(test_blocks(), SHAFT, SECTION, STYLE["choices"]["wallThicknessM"])
        points = [(x, z, -y) for x, y, z in made.points]
        shown = made.triangles[:len(made.triangles) - made.shell]
        folder = self.folder / f"{WALL}.glb"
        for triangles, text in ((made.triangles, "belong to more than two faces"),
                                (shown[:900] + shown[901:], "not closed"),
                                ([shown[0][::-1], *shown[1:]], "inside-out faces")):
            write_glb(folder, [(*split(points, triangles), 0)], [material(WALL)])
            asset = check.Asset(WALL, self.folder, STYLE, glb.read(folder))
            with self.subTest(problem=text):
                self.assertTrue(any(text in p for p in check.solid_inside(asset)))

    def test_wrong_normals_at_a_joint(self):
        def lean(point, normal):
            return (normal[0], normal[1] + 0.05, normal[2]) if point[1] < -2.99 else normal
        problems = self.wall_problems(normals=lean)
        self.assertTrue(any("lower end do not fit" in p for p in problems), problems)

    def test_a_wide_niche(self):
        blocks = copy.deepcopy(test_blocks())
        wide = max((b for b in blocks if b.low and b.high < walls.ROWS and not b.niche
                    and b.high - b.low >= 5),
                   key=lambda b: b.columns)
        self.assertGreaterEqual(wide.columns, 4)
        wide.niche, wide.back = True, walls.NICHE_M
        self.assertTrue(any("a deep place is" in p for p in self.wall_problems(blocks=blocks)))

    def test_a_missing_place_file(self):
        self.wall_problems()
        (self.folder / f"{WALL}.json").unlink()
        self.assertIn(f"{WALL}.json is missing",
                      check.check_asset(WALL, self.folder, STYLE, MANIFEST)[0][0])

    def test_sections_fit_after_the_allowed_turns(self):
        """The lower end, turned as the next section must be, is that section's upper end."""
        made = walls.section(test_blocks(), SHAFT, SECTION, 0.5)
        ends = {up: walls.end_corners(made.points, made.triangles, made.normals, up, SECTION,
                                      SHAFT) for up in (1, -1)}

        def turned(corners, degrees):
            c, s = math.cos(math.radians(degrees)), math.sin(math.radians(degrees))
            return [(x * c - y * s, x * s + y * c, nx * c - ny * s, nx * s + ny * c, nz)
                    for x, y, nx, ny, nz in corners]
        for n in range(3):
            next_top = turned(ends[1], walls.TWIST_DEGREES + n * walls.TURN_DEGREES)
            self.assertEqual(len(next_top), len(ends[-1]))
            for corner in ends[-1]:
                self.assertLess(min(math.dist(corner, other) for other in next_top), 0.001)
        self.assertGreater(max(min(math.dist(a, b) for b in ends[1]) for a in ends[-1]), 0.01)

    def test_same_seed_same_wall(self):
        with mock.patch.object(walls, "TRIES", 200):
            self.assertEqual(walls.layout(2, 5), walls.layout(2, 5))
            self.assertNotEqual(walls.layout(2, 5), walls.layout(2, 6))

    def test_props(self):
        def prop(x=0.35, y=0.33, z=0.12, up=0.0, copies=1, rounds=2, least=0.0, rise=0.6,
                 **options):
            points, triangles = octahedron(1, rounds)
            points = [(a * x, b * y + y + up, c * z) for a, b, c in points]
            name = "w01_prop_01"
            mesh = split(points, triangles)
            shades = [least + (1 - least) * min(1, max(0, p[1] - 0.05) / rise) for p in mesh[0]]
            write_glb(self.folder / f"{name}.glb", [(*mesh, 0)] * copies,
                      options.get("materials", [material(name)]),
                      extra={"COLOR_0": (grey(shades), "VEC4")})
            return check.check_asset(name, self.folder, STYLE, MANIFEST)[0]
        self.assertEqual(prop(), [])
        for text, case in (("width is", {"x": 0.65}), ("height is", {"y": 0.4}),
                           ("depth is", {"z": 0.2}), ("middle of the base", {"up": 0.05}),
                           ("has 2 objects", {"copies": 2}), ("the limit is 768", {"rounds": 4}),
                           ("no place is darker", {"least": 0.5}),
                           ("shadow is ragged", {"rise": 0.1}),
                           ("material colour", {"materials": [material("gem_amber_whole")]})):
            with self.subTest(problem=text):
                problems = prop(**case)
                self.assertTrue(any(text in p for p in problems), problems)

    def test_texture(self):
        size = STYLE["imageSizes"]["wallTexturePx"]
        wave = [round(6 * math.sin(math.tau * i / size)) for i in range(size)]
        good = [[244 + a + b - 2 for a in wave] for b in wave]
        good[size // 4 + 1][size // 4 + 1] = 254

        def problems(rows):
            png.write_grey(self.folder / "w01_tex_01.png", rows)
            return check.check_asset("w01_tex_01", self.folder, STYLE, MANIFEST)[0]
        self.assertEqual(problems(good), [])
        dot = copy.deepcopy(good)
        dot[100][100] = 230
        for text, rows in (("square", good[1:]), ("as dark as", [[v - 40 for v in r] for r in good]),
                           ("nowhere brighter", [[v - 10 for v in r] for r in good]),
                           ("one flat colour", [[252] * size] * size),
                           ("has a seam", [[252 - x // 32 for x in range(size)]] * size),
                           ("hard edge", dot)):
            with self.subTest(problem=text):
                found = problems(rows)
                self.assertTrue(any(text in p for p in found), found)
        path = self.folder / "w01_tex_01.png"
        for damaged in (b"", b"not an image", path.read_bytes()[:500]):
            path.write_bytes(damaged)
            self.assertEqual(len(check.check_asset("w01_tex_01", self.folder, STYLE, MANIFEST)[0]), 1)

    def test_icon(self):
        sizes = STYLE["imageSizes"]
        whole, layer = sizes["storeIconWidthPx"], sizes["adaptiveIconPx"]

        def disc(size, reach, inside, outside):
            y, x = np.mgrid[:size, :size] + 0.5 - size / 2
            return np.where((np.hypot(x, y) < reach)[..., None], inside, outside).astype(np.uint8)

        def problems(icon=(250, 250, 250), size=whole, reach=130):
            for end, picture in (("", disc(size, size * 0.3, icon, (20, 30, 70))),
                                 ("_foreground", disc(layer, reach, (250, 250, 250, 255),
                                                      (0, 0, 0, 0))),
                                 ("_background", disc(layer, 0, (0, 0, 0), (20, 30, 70)))):
                png.write_colour(self.folder / f"store_icon{end}.png", picture)
            return check.check_asset("store_icon", self.folder, STYLE, MANIFEST)[0]
        self.assertEqual(problems(), [])
        for text, case in (("icon is 500 x 500", {"size": 500}),
                           ("foreground reaches 150 px", {"reach": 150}),
                           ("so the icon looks small", {"reach": 90}),
                           ("light and dark differ by", {"icon": (60, 70, 110)})):
            with self.subTest(problem=text):
                found = problems(**case)
                self.assertTrue(any(text in p for p in found), found)
        with mock.patch.object(check, "ICON_BYTES", 100):
            self.assertTrue(any("bytes, the limit is" in p for p in problems()))
        path = self.folder / "store_icon.png"
        path.write_bytes((self.folder / "store_icon_foreground.png").read_bytes())
        self.assertIn("must be 8-bit red, green and blue",
                      check.check_asset("store_icon", self.folder, STYLE, MANIFEST)[0][0])

    def test_colour_png_comes_back_the_same(self):
        for values in (3, 4):
            pixels = np.arange(5 * 7 * values, dtype=np.uint8).reshape(5, 7, values)
            png.write_colour(self.folder / "a.png", pixels)
            rows = png.read_colour(self.folder / "a.png", alpha=values == 4)
            self.assertEqual(rows, pixels.reshape(5, -1).tolist())

    def test_shades_stored_in_other_ways(self):
        """Blender stores them as whole numbers, and the game and check.py must agree on them."""
        for code, letter, most in ((5121, "B", 255), (5123, "H", 65535)):
            def values(index, what, kind, allowed):
                return [(0, most, most, most)]
            data = {"accessors": [{"componentType": code, "normalized": True}]}
            self.assertEqual(glb._colours(values, data, 0), [(0, 1, 1, 1)])
            with self.assertRaises(glb.GlbError):
                glb._colours(values, {"accessors": [{"componentType": code}]}, 0)

    def test_the_shadow_is_dark_in_a_corner(self):
        """A floor with a wall: dark where they meet, and open far away from it."""
        points = [(-2, -2, 0), (2, -2, 0), (2, 0, 0), (-2, 0, 0), (0, -0.02, 0), (0, -1.5, 0)]
        triangles = [(0, 1, 5), (1, 2, 4), (4, 3, 0)]
        wall = ([(-2, 0, 0), (2, 0, 0), (2, 0, 3), (-2, 0, 3)], [(0, 1, 2), (0, 2, 3)])
        up = [(0, 0, 1)] * 9
        shades = shadow.bake(points, triangles, up, around=[wall])
        self.assertEqual(shades[2], 1.0)
        self.assertLess(shades[5], 0.6)
        self.assertEqual(shades, shadow.bake(points, triangles, up, around=[wall]))

    def test_png_filters(self):
        """Packing tools use the other row filters, so reading must undo them."""
        rows = [[(x * 7 + y * 13) % 256 for x in range(9)] for y in range(9)]
        data = b""
        for y, row in enumerate(rows):
            kind, above = y % 5, rows[y - 1] if y else [0] * 9
            out = []
            for x, v in enumerate(row):
                a, b, c = (row[x - 1] if x else 0), above[x], (above[x - 1] if x else 0)
                near = min((a, b, c), key=lambda n: abs(a + b - c - n))
                out.append((v - (0, a, b, (a + b) // 2, near)[kind]) % 256)
            data += bytes([kind, *out])
        self.assertEqual(png._unfilter(data, 9), rows)


# --- Sounds ----------------------------------------------------------------------

def tones(parts, seconds):
    """Fading sines. parts: (Hz, level, seconds to fade by 60 dB, start in seconds).

    Each starts at its own point in the wave, so their peaks do not all meet at the start.
    """
    result = np.zeros(round((seconds + 0.01) * sounds.RATE))
    for i, (hz, level, fade, at) in enumerate(parts):
        start = round(at * sounds.RATE)
        times = np.arange(round(seconds * sounds.RATE) - start) / sounds.RATE
        result[start:start + len(times)] += (
            level * np.sin(2 * np.pi * hz * times + 2.4 * i) * np.minimum(1, times / 0.0005)
            * 10 ** (-3 * times / fade))
    return result


# (register in Hz, fade in seconds, start of a second hit) for six clearly different breaks.
TEST_BREAKS = [(2200, 0.2, 0.1), (3200, 0.6, 0.3), (4600, 0.2, 0.5),
               (6000, 0.6, 0.7), (7800, 0.2, 0.2), (3700, 0.3, 0.9)]


# Notes as (Hz, start) and the fade of each, for the sounds that move up or down.
TEST_TUNES = {("power", 1): ([(330, 0), (392, 0.2), (659.3, 0.4)], 0.6),
              ("power", 2): ([(440, 0), (880, 0.06), (1760, 0.12)], 0.15),
              ("power", 3): ([(1046.5, 0), (2093, 0.6), (4186, 0.9)], 0.2),
              ("menu", 1): ([(880, 0)], 0.06),
              ("menu", 2): ([(659.3, 0), (440, 0.1)], 0.1),
              ("menu", 3): ([(523.3, 0), (784, 0.3), (1174.7, 0.6)], 1.0)}


def tune(notes, fade):
    end = notes[-1][1] + min(fade * 1.2, 0.6)
    return tones([(hz, 1, fade, at) for hz, at in notes], end)


def chord(notes, levels=(1, 1, 1)):
    return tones([(sounds.note_hz(note), level, 0.9, 0) for note, level in zip(notes, levels)], 0.9)


@cache
def good_sound(name):
    event, number = sounds.event_and_number(name)
    if (event, number) in TEST_TUNES:
        return tune(*TEST_TUNES[event, number])
    if event == "crack":
        return tones([[(500, 1, 0.25, 0), (870, 1, 0.25, 0)],
                      [(900, 1, 0.05, 0), (1500, 1, 0.05, 0.08)]][number - 1], 0.3)
    if event == "streak":
        return chord(sounds.STREAK_CHORDS[number])
    if event == "low":
        return tones([(400, 1, 0.25, 0), (440, 0.8, 0.25, 0.2)], 0.45)
    if event == "throw":
        return tones([([600, 1400][number - 1], 1, 0.06, 0)], 0.1)
    if event == "gem":
        return tones([(sounds.note_hz(sounds.CHIME_NOTES[number - 1]), 1, 1, 0)], 1.2)
    if event == "break":
        hz, fade, second = TEST_BREAKS[number - 1]
        return tones([(hz * ratio, 1, fade, at) for ratio in (1, 1.13, 1.31)
                      for at in (0, second)], second + 0.4)
    knock, glass_hz, fade = [(400, 3000, 0.8), (700, 6000, 3)][number - 1]
    return tones([(90, 0.7, 3, 0), (knock, 0.8, 3, 0), (glass_hz, 0.6, fade, 0),
                  (glass_hz * 1.3, 0.6, fade, 0.3)], 1.0)


def scaled(samples, lufs):
    return samples * 10 ** ((lufs - sounds.loudness(samples)) / 20)


class Sounds(CheckTest):
    NAMES = [name for name in check.RULES if name.startswith("sfx_")]

    def problems(self, name="sfx_gem_01", change=None, lufs=None, others=True, **options):
        """Checks one sound after change(samples). lufs=None sets the right loudness first."""
        event = sounds.event_and_number(name)[0]
        want = sounds.wanted_loudness(name)
        for other in self.NAMES if others else []:
            path = self.folder / f"{other}.ogg"
            if other.startswith(f"sfx_{event}_") and other != name and not path.exists():
                sounds.write(path, scaled(good_sound(other), sounds.wanted_loudness(other)))
        samples = scaled(good_sound(name), want)
        if change:
            samples = change(samples)
        if lufs is not None:
            samples = scaled(samples, lufs)
        sounds.write(self.folder / f"{name}.ogg", samples, **options)
        return check.check_asset(name, self.folder, STYLE, MANIFEST)[0]

    def test_good_sounds_pass(self):
        self.assertEqual(len(self.NAMES), 30)
        for name in self.NAMES:
            with self.subTest(name):
                self.assertEqual(self.problems(name), [])

    def assertOnly(self, text, **options):
        """Exactly this one problem, so no other rule hides a rule that has stopped working."""
        found = self.problems(**options)
        self.assertEqual(len(found), 1, found)
        self.assertIn(text, found[0])

    def test_format(self):
        self.assertOnly("has 44100 samples a second", rate=44100)
        self.assertOnly("has 2 channels", channels=2)

    def test_not_a_sound(self):
        self.problems()
        path = self.folder / "sfx_gem_01.ogg"
        good = path.read_bytes()
        wrong_byte = good[:-9] + bytes([good[-9] ^ 1]) + good[-8:]
        flac = good.replace(b"\x01vorbis", b"\x01speex ", 1)
        for data, text in ((b"", "it is empty"), (b"RIFF" * 20, "no page at byte 0"),
                           (good[:-5], "cut off"), (good[:len(good) // 2], "cut off"),
                           (wrong_byte, "wrong checksum"), (flac, "wrong checksum")):
            path.write_bytes(data)
            found = check.check_asset("sfx_gem_01", self.folder, STYLE, MANIFEST)[0]
            self.assertEqual(len(found), 1)
            self.assertIn(text, found[0])

    def test_not_vorbis(self):
        page = bytearray(b"OggS" + bytes(22) + b"\x01\x10" + b"OpusHead" + bytes(8))
        struct.pack_into("<I", page, 22, sounds.page_checksum(bytes(page)))
        (self.folder / "sfx_gem_01.ogg").write_bytes(page)
        self.assertEqual(check.check_asset("sfx_gem_01", self.folder, STYLE, MANIFEST)[0],
                         ["is not Ogg Vorbis"])

    def test_length(self):
        self.assertOnly("must be under 1.5 s", change=lambda s: np.append(s, np.zeros(15000)))
        self.assertOnly("needs at least 0.03 s", name="sfx_throw_01", lufs=-30,
                        change=lambda s: np.append(s[:700] * np.linspace(1, 0, 700) ** 2,
                                                   np.zeros(650)))

    def test_file_size(self):
        with mock.patch.object(check, "SOUND_BYTES", 2000):
            self.assertOnly("the limit is 2000")

    def test_peak(self):
        def spike(samples):
            """One loud cycle, too short to change the loudness much."""
            samples = samples.copy()
            samples[4800:4824] += 0.95 * np.sin(np.linspace(0, 2 * np.pi, 24))
            return samples
        self.assertOnly("dBFS, the limit is -1.0", change=spike)

    def test_clipped(self):
        self.assertOnly("looks clipped", lufs=-18,
                        change=lambda s: np.clip(s, -0.1 * s.max(), 0.1 * s.max()))

    def test_clipped_and_faded(self):
        """A fast fade leaves one peak and no later one as high, however flat the tops are."""
        def clipped(samples, fade):
            top = np.max(np.abs(samples))
            times = np.arange(len(samples)) / sounds.RATE
            return np.clip(3 * samples, -top, top) * 10 ** (-3 * times / fade)
        for name in ("sfx_gem_01", "sfx_throw_01", "sfx_break_02", "sfx_crash_01", "sfx_streak_01"):
            for fade in (0.06, 0.15, 0.4):
                with self.subTest(name, fade=fade):
                    if name == "sfx_crash_01" and fade < 0.4:
                        continue  # Too short to keep the rest of a crash.
                    self.assertIn("looks clipped", " ".join(self.problems(
                        name, lambda s: clipped(s, fade), sounds.wanted_loudness(name))))

    def test_faded_only(self):
        """The same fades without clipping are no reason to fail."""
        for fade in (0.25, 0.4):
            with self.subTest(fade=fade):
                self.assertEqual(self.problems(lufs=-19.5, change=lambda s: s * 10 ** (
                    -3 * np.arange(len(s)) / sounds.RATE / fade)), [])

    def test_loudness(self):
        for off, good in ((-2.5, False), (-1.5, True), (1.5, True), (2.5, False)):
            with self.subTest(off=off):
                if good:
                    self.assertEqual(self.problems(lufs=-18 + off), [])
                else:
                    self.assertOnly("LUFS, expected -18.0 within 2.0 dB", lufs=-18 + off)

    def test_leading_silence(self):
        self.assertOnly("starts after 8.", change=lambda s: np.append(np.zeros(400), s))

    def test_faint_tick_before_a_late_break(self):
        """The tick is over a tenth of the peak, so it counts as a start by itself."""
        for late_s, tick_db in ((0.02, -17), (0.15, -17), (0.15, -8)):
            def late(samples):
                result = np.append(np.zeros(round(late_s * sounds.RATE)), samples)
                tick = tones([(3000, 1, 0.01, 0)], 0.01)
                tick *= np.max(np.abs(samples)) * 10 ** (tick_db / 20) / np.max(np.abs(tick))
                result[:len(tick)] += tick
                return result
            with self.subTest(late_s=late_s, tick_db=tick_db):
                self.assertOnly("starts too faintly", name="sfx_break_01", change=late, lufs=-20)

    def test_two_steps(self):
        """A first step 4 dB under the second is a start. One 8 dB under it is not."""
        for step_db, good in ((-4, True), (-8, False)):
            found = self.problems("sfx_crack_02", lambda s: tones(
                [(900, 10 ** (step_db / 20), 0.05, 0), (1500, 1, 0.05, 0.08)], 0.3), -22)
            with self.subTest(step_db=step_db):
                self.assertEqual(found == [], good, found)

    def test_slow_start(self):
        self.assertOnly("starts after", lufs=-18, change=lambda s: s * np.minimum(
            1, np.arange(len(s)) / 9600) ** 2)

    def test_click_at_start(self):
        """A chime that starts in the middle of a wave."""
        self.assertOnly("clicks at the start", change=lambda s: s[23:])

    def test_click_at_end(self):
        self.assertOnly("is cut off at the end", change=lambda s: s[:24000])

    def test_chime_pitch(self):
        for cents, good in ((-30, False), (-5, True), (5, True), (30, False)):
            hz = sounds.note_hz(sounds.CHIME_NOTES[0]) * 2 ** (cents / 1200)
            found = self.problems(change=lambda s: tones([(hz, 1, 1, 0)], 1.2), lufs=-18)
            with self.subTest(cents=cents):
                self.assertEqual(found == [], good, found)
                self.assertTrue(good or "note is" in found[0])

    def test_chimes_swapped(self):
        self.assertOnly("(+200 cents)", change=lambda s: good_sound("sfx_gem_02"), lufs=-18)

    def test_chimes_are_a_rising_pentatonic_scale(self):
        self.assertEqual([note % 12 for note in sounds.CHIME_NOTES], [0, 2, 4, 7, 9, 0, 2, 4])
        self.assertEqual(sounds.CHIME_NOTES, sorted(set(sounds.CHIME_NOTES)))

    def test_same_sound_twice(self):
        """A copy, a quieter copy and a copy played 6% faster are not a new sound."""
        def faster(samples):
            return np.interp(np.arange(0, len(samples) - 1, 1.06), np.arange(len(samples)), samples)
        for event in ("throw", "break", "crash", "crack"):
            source = good_sound(f"sfx_{event}_01")
            for label, copied, off in (("copy", source, 0), ("quieter", source, -1.5),
                                       ("faster", faster(source), 0)):
                with self.subTest(event, label=label):
                    self.assertOnly(f"is too much like sfx_{event}_01", name=f"sfx_{event}_02",
                                    change=lambda s: copied, lufs=sounds.LOUDNESS[event] + off)

    def test_same_power_up_twice(self):
        self.assertOnly("is too much like sfx_power_01", name="sfx_power_02", lufs=-18,
                        change=lambda s: good_sound("sfx_power_01"))

    def test_streak_chords(self):
        """The chord of another level, a missing note and a note between two others all fail."""
        chords = sounds.STREAK_CHORDS
        self.assertEqual({note % 12 for notes in chords.values() for note in notes} - sounds.SCALE,
                         set())
        for low, high in ((1, 2), (2, 3)):
            self.assertTrue(all(a < b for a, b in zip(chords[low], chords[high])))
        for wrong in (chord(chords[1]), chord(chords[3]), chord(chords[2], (1, 0.1, 1)),
                      chord((*chords[2], 77), (1, 1, 1, 0.8))):
            self.assertOnly("is not the chord of its level", name="sfx_streak_02", lufs=-17,
                            change=lambda s: wrong)

    def test_power_up_rises(self):
        for text, notes in (("moves by -12.0 half tones", [(880, 0), (440, 0.2)]),
                            ("moves by +0.0 half tones", [(880, 0), (880, 0.2)]),
                            ("cents from the scale", [(440, 0), (932.3, 0.2)])):
            with self.subTest(text):
                self.assertOnly(text, name="sfx_power_01", lufs=-18,
                                change=lambda s: tune(notes, 0.3))

    def test_menu_tunes(self):
        """A back that rises, a record that falls, and a tap that moves."""
        up, down = [(440, 0), (659.3, 0.08)], [(1046.5, 0), (784, 0.3), (523.3, 0.7)]
        for number, notes, fade in ((1, [(880, 0), (1046.5, 0.05)], 0.05), (2, up, 0.1),
                                    (3, down, 0.8)):
            name = f"sfx_menu_{number:02d}"
            with self.subTest(name):
                self.assertOnly("half tones from its first note", name=name,
                                change=lambda s: tune(notes, fade),
                                lufs=sounds.wanted_loudness(name))

    def test_record_is_louder_than_a_tap(self):
        self.assertEqual((sounds.wanted_loudness("sfx_menu_01"),
                          sounds.wanted_loudness("sfx_menu_03")), (-28, -18))

    def test_bright_crack(self):
        self.assertOnly("is too bright for a dull crack", name="sfx_crack_01", lufs=-22,
                        change=lambda s: s + tones([(3000, 0.8, 0.25, 0)], 0.3))

    def test_heartbeat(self):
        self.assertOnly("is too sharp for a soft heartbeat", name="sfx_low_01", lufs=-28,
                        change=lambda s: s + tones([(2500, 0.3, 0.25, 0)], 0.45))
        self.assertOnly("must be under 0.6 s here", name="sfx_low_01", lufs=-28,
                        change=lambda s: np.append(s, np.zeros(10000)))

    def test_nothing_to_compare_with(self):
        self.assertOnly("sfx_throw_02.ogg is missing", name="sfx_throw_01", others=False)

    def test_dull_break(self):
        self.assertOnly("bright glass is too weak", name="sfx_break_01", lufs=-20,
                        change=lambda s: tones([(900, 1, 0.3, 0), (1200, 1, 0.3, 0)], 0.6))

    def test_crash_parts(self):
        low, knock, glass = (90, 0.6, 2, 0), (400, 0.8, 2, 0), (3000, 0.7, 2, 0)
        for text, parts in (("low thud is too weak", [knock, glass]),
                            ("glass is too weak", [low, knock]),
                            ("thud is too weak on a small speaker", [low, glass])):
            with self.subTest(text):
                self.assertOnly(text, name="sfx_crash_01", lufs=-14,
                                change=lambda s: tones(parts, 1.0))

    def test_too_low_for_a_phone(self):
        self.assertOnly("on a small speaker, the limit is 3.0", name="sfx_throw_01", lufs=-30,
                        change=lambda s: tones([(160, 1, 0.08, 0)], 0.1))

    def test_same_samples_give_the_same_bytes(self):
        files = []
        for _ in range(2):
            self.problems()
            files.append((self.folder / "sfx_gem_01.ogg").read_bytes())
        self.assertEqual(files[0], files[1])

    def test_loudness_of_a_known_tone(self):
        """BS.1770 says that a full 997 Hz sine in one channel is -3.01 LUFS."""
        times = np.arange(sounds.RATE) / sounds.RATE
        self.assertAlmostEqual(sounds.loudness(np.sin(2 * np.pi * 997 * times)), -3.01, delta=0.05)


if __name__ == "__main__":
    result = unittest.TextTestRunner(verbosity=1).run(
        unittest.defaultTestLoader.loadTestsFromModule(sys.modules[__name__]))
    sys.exit(not result.wasSuccessful())
