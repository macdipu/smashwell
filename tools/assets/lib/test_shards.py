"""Tests for shards.py, run on the panes with their manifest seeds.

    blender --background --factory-startup --python-exit-code 1 \
        --python tools/assets/lib/test_shards.py

Checks on the real shards work from the JSON data where they can, with their own geometry, so a
mistake in shards.py cannot hide itself. `Broken` feeds bad input to show the checks can fail.
"""

import json
import math
import random
import sys
import unittest
from collections import Counter
from pathlib import Path
from unittest import mock

sys.path.insert(0, str(Path(__file__).resolve().parent))
import asset_config  # noqa: E402
import geometry  # noqa: E402
import shards  # noqa: E402

STYLE, MANIFEST = asset_config.load()
PANE = shards.pane_settings(STYLE)
BREAK = STYLE["sharedSizes"]["breakRadiusM"]["value"]
CAMERA = STYLE["sharedSizes"]["cameraRadiusM"]["value"]
SEEDS = {p: next(a["seed"] for a in MANIFEST["assets"] if a["name"] == f"glass_flat_break_{p:02d}")
         for p in shards.PATTERNS}
CUT = {p: shards.cut_pane(PANE, seed, p) for p, seed in SEEDS.items()}


def data_for(pieces, pattern=1):
    return shards.to_data(pieces, PANE, f"glass_flat_break_{pattern:02d}", "flat", pattern,
                          SEEDS[pattern])


# What the game will read.
FILES = {p: json.loads(shards.to_json_text(data_for(CUT[p], p))) for p in CUT}


# --- Geometry written again, separately from shards.py ---------------------

def edges(points):
    return [(points[i], points[(i + 1) % len(points)]) for i in range(len(points))]


def turn(a, b, c):
    return (b[0] - a[0]) * (c[1] - b[1]) - (b[1] - a[1]) * (c[0] - b[0])


def contains(outline, p):
    return all(turn(a, b, p) >= 0 for a, b in edges(outline))


def nearest(outline, p, step=0.002):
    """Distance from p to the outline, by walking along its edges."""
    if contains(outline, p):
        return 0.0
    best = math.inf
    for a, b in edges(outline):
        count = int(math.dist(a, b) / step) + 1
        for i in range(count + 1):
            t = i / count
            best = min(best, math.dist(p, (a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t)))
    return best


def narrowest(outline):
    """Smallest width over 720 directions."""
    spans = []
    for i in range(720):
        c, s = math.cos(math.pi * i / 720), math.sin(math.pi * i / 720)
        along = [x * c + y * s for x, y in outline]
        spans.append(max(along) - min(along))
    return min(spans)


def disc(radius, step):
    count = int(radius / step)
    grid = [i * step for i in range(-count, count + 1)]
    return [(x, y) for x in grid for y in grid if math.hypot(x, y) <= radius]


def balance_point(outline):
    """Area centre, from triangles that fan out of the first corner."""
    x = y = total = 0.0
    first = outline[0]
    for b, c in zip(outline[1:], outline[2:]):
        size = turn(first, b, c)
        x += size * (first[0] + b[0] + c[0]) / 3
        y += size * (first[1] + b[1] + c[1]) / 3
        total += size
    return x / total, y / total


def reaches_rim(pieces, standing):
    """Ids with a path to the rim, found by spreading until nothing changes."""
    held = {i for i in standing if pieces[i]["touchesRim"]}
    while True:
        more = {n for i in held for n in pieces[i]["neighbours"] if n in standing} - held
        if not more:
            return held
        held |= more


def camera_blockers(pieces, released):
    """Ids of remaining shards that cover part of the camera circle."""
    points = disc(CAMERA, 0.02) + [(CAMERA * math.cos(a), CAMERA * math.sin(a))
                                   for a in (math.tau * i / 720 for i in range(720))]
    return {s["id"] for s in pieces if s["id"] not in released
            and any(contains(s["outline"], p) for p in points)}


# --- How different two patterns look ---------------------------------------

def look(data, hub=(0.0, 0.0)):
    """Shares of crack length: running outwards, running around, and in one shared direction.

    None of them changes when the game rotates the pattern. Outwards and around are seen from hub.
    """
    cracks = []
    for s in data["shards"]:
        for a, b in edges(s["outline"]):
            if min(math.hypot(*a), math.hypot(*b)) < 0.98 * PANE.radius:  # Not the pane's edge.
                middle = ((a[0] + b[0]) / 2, (a[1] + b[1]) / 2)
                way = math.atan2(b[1] - a[1], b[0] - a[0])
                outwards = math.atan2(middle[1] - hub[1], middle[0] - hub[0])
                off = abs((way - outwards + math.pi / 2) % math.pi - math.pi / 2)
                cracks.append((math.dist(a, b), way, math.degrees(off)))
    total = sum(c[0] for c in cracks)

    def together(angle):
        return sum(n for n, way, _ in cracks
                   if abs((way - angle + math.pi / 2) % math.pi - math.pi / 2) < math.radians(8))
    return (sum(n for n, _, off in cracks if off < 15) / total,
            sum(n for n, _, off in cracks if off > 65) / total,
            max(together(math.radians(d)) for d in range(180)) / total)


def look_distance(a, b, hubs=((0.0, 0.0),)):
    return max(abs(x - y) for hub in hubs for x, y in zip(look(a, hub), look(b, hub)))


CLEARLY_DIFFERENT = 0.15


# --- Tests -----------------------------------------------------------------

class RealPatterns(unittest.TestCase):
    def each(self):
        for pattern, data in FILES.items():
            with self.subTest(pattern=shards.PATTERNS[pattern]):
                yield pattern, data["shards"]

    def test_no_problems_reported(self):
        for pattern, _ in self.each():
            self.assertEqual(shards.problems(CUT[pattern], PANE), [])

    def test_count_and_ids(self):
        for _, pieces in self.each():
            self.assertTrue(12 <= len(pieces) <= 24, len(pieces))
            self.assertEqual([s["id"] for s in pieces], list(range(len(pieces))))

    def test_convex(self):
        for _, pieces in self.each():
            for s in pieces:
                o = s["outline"]
                corners = [turn(o[i - 2], o[i - 1], o[i]) for i in range(len(o))]
                self.assertGreater(min(corners), 0, s["id"])
                self.assertTrue(contains(o, s["centre"]))

    def test_centre_is_the_area_centre(self):
        for _, pieces in self.each():
            for s in pieces:
                self.assertLess(math.dist(s["centre"], balance_point(s["outline"])), 2e-5, s["id"])

    def test_fill_and_overlap(self):
        """Every point of the pane is in exactly one shard, counted on a 4 cm grid."""
        step = 0.04
        shift = (0.0013, 0.0007)  # Keeps grid points off the cracks.
        points = [(x + shift[0], y + shift[1]) for x, y in disc(PANE.radius, step)]
        for _, pieces in self.each():
            hits = Counter(sum(contains(s["outline"], p) for s in pieces) for p in points)
            self.assertEqual(set(hits) - {0, 1}, set(), "overlap")
            self.assertGreaterEqual(hits[1] / len(points), 0.98)
            total = sum(turn((0, 0), a, b) / 2 for s in pieces for a, b in edges(s["outline"]))
            self.assertGreaterEqual(total / (math.pi * PANE.radius ** 2), 0.98)

    def test_no_slivers(self):
        for _, pieces in self.each():
            for s in pieces:
                self.assertGreaterEqual(narrowest(s["outline"]), 0.08, s["id"])

    def test_smaller_near_the_middle(self):
        for pattern, _ in self.each():
            self.assertGreater(shards.size_growth(CUT[pattern], PANE), 1.4)

    def test_neighbours_and_rim(self):
        for _, pieces in self.each():
            for s in pieces:
                self.assertNotIn(s["id"], s["neighbours"])
                self.assertEqual(s["neighbours"], sorted(set(s["neighbours"])))
                for n in s["neighbours"]:
                    self.assertIn(s["id"], pieces[n]["neighbours"])
                edge = PANE.radius * math.cos(math.pi / shards.RIM_SIDES) - 1e-3
                on_rim = sum(math.hypot(*p) > edge for p in s["outline"])
                self.assertEqual(s["touchesRim"], on_rim >= 2, s["id"])
            everyone = {s["id"] for s in pieces}
            self.assertEqual(reaches_rim(pieces, everyone), everyone)

    def test_neighbours_match_a_probe(self):
        """Steps 1 mm across every edge and looks which shard is there."""
        for _, pieces in self.each():
            for s in pieces:
                found = set()
                for a, b in edges(s["outline"]):
                    length = math.dist(a, b)
                    out = ((b[1] - a[1]) / length * 0.001, (a[0] - b[0]) / length * 0.001)
                    for i in range(1, 100):
                        p = (a[0] + (b[0] - a[0]) * i / 100 + out[0],
                             a[1] + (b[1] - a[1]) * i / 100 + out[1])
                        found |= {o["id"] for o in pieces if contains(o["outline"], p)}
                self.assertEqual(sorted(found - {s["id"]}), s["neighbours"], s["id"])

    def test_centre_hit_clears_the_camera(self):
        for pattern, pieces in self.each():
            touching = {s["id"] for s in pieces if nearest(s["outline"], (0, 0)) <= BREAK}
            standing = {s["id"] for s in pieces} - touching
            expected = touching | (standing - reaches_rim(pieces, standing))
            released = shards.released_by(CUT[pattern], (0.0, 0.0), BREAK)
            self.assertEqual(released, sorted(expected))
            self.assertEqual(camera_blockers(pieces, released), set())
            self.assertGreaterEqual(shards.gap_radius(CUT[pattern], released), CAMERA)
            self.assertLess(len(released), len(pieces), "some glass should stay on the rim")

    def test_patterns_look_different(self):
        for a in FILES:
            for b in range(1, a):
                self.assertGreater(look_distance(FILES[a], FILES[b]), CLEARLY_DIFFERENT,
                                   f"{shards.PATTERNS[a]} and {shards.PATTERNS[b]}")

    def test_the_game_has_the_same_data(self):
        """The rules and their stored runs use these files, so a new look must not change them."""
        for pattern, data in FILES.items():
            path = asset_config.REPO / "assets" / "models" / f"glass_flat_break_{pattern:02d}.json"
            self.assertEqual(path.read_bytes(), shards.to_json_text(data).encode())

    def test_same_seed_same_text(self):
        for pattern, seed in SEEDS.items():
            random.seed(pattern)  # The global generator must not matter.
            again = shards.cut_pane(PANE, seed, pattern)
            self.assertEqual(shards.to_json_text(data_for(again, pattern)),
                             shards.to_json_text(data_for(CUT[pattern], pattern)))
        other = shards.cut_pane(PANE, SEEDS[1] + 1, 1)
        self.assertNotEqual(other, CUT[1])


class Json(unittest.TestCase):
    def test_fields_and_axes(self):
        for pattern, data in FILES.items():
            self.assertEqual(list(data), ["version", "name", "type", "pattern", "seed",
                                          "radius", "thickness", "shards"])
            self.assertEqual((data["radius"], data["thickness"]), (PANE.radius, PANE.thickness))
            for s, piece in zip(data["shards"], CUT[pattern]):
                self.assertEqual(list(s), ["id", "centre", "outline", "neighbours", "touchesRim"])
                self.assertEqual(s["centre"], [piece.centre[0], -piece.centre[1]])
                self.assertEqual({tuple(p) for p in s["outline"]},
                                 {(x, -y) for x, y in piece.outline})


    def test_from_data_reads_the_same_shards_back(self):
        for pattern, data in FILES.items():
            self.assertEqual(shards.from_data(data), CUT[pattern])

    def test_from_data_refuses_bad_files(self):
        first, *others = FILES[1]["shards"]
        for bad, text in (
                ([], "must have the fields"),
                ({k: v for k, v in FILES[1].items() if k != "radius"}, "must have the fields"),
                ({**FILES[1], "extra": 1}, "must have the fields"),
                ({**FILES[1], "version": 2}, "version is 2"),
                ({**FILES[1], "shards": None}, "must be a list"),
                *(({**FILES[1], "shards": [{**first, **change}, *others]}, reason)
                  for change, reason in (({"colour": 1}, "shard entry 0 must have the fields"),
                                         ({"centre": [1]}, "is not a point"),
                                         ({"outline": [[0, "a"]]}, "is not a point"),
                                         ({"outline": None}, "must be lists"),
                                         ({"neighbours": 3}, "must be lists")))):
            with self.assertRaisesRegex(shards.ShardError, text):
                shards.from_data(bad)

    def test_refuses_nan_and_infinity(self):
        for bad in (math.nan, math.inf, -math.inf):
            for piece in (CUT[1][0]._replace(centre=(bad, 0.0)),
                          CUT[1][0]._replace(outline=[(0.0, bad), *CUT[1][0].outline[1:]])):
                with self.assertRaisesRegex(shards.ShardError, "NaN or infinity"):
                    shards.to_json_text(data_for([piece]))
            with self.assertRaisesRegex(shards.ShardError, "NaN or infinity"):
                shards.to_json_text({**data_for(CUT[1]), "radius": bad})


class Meshes(unittest.TestCase):
    def check_solid(self, vertices, faces, limit):
        """Closed, convex, facing outwards, and within the triangle limit."""
        self.assertLessEqual(sum(len(f) - 2 for f in faces), limit)
        self.assertEqual({i for f in faces for i in f}, set(range(len(vertices))))
        used = Counter(edge for f in faces for edge in edges(f))
        self.assertEqual(set(used.values()), {1}, "an edge is used twice the same way")
        self.assertEqual({(b, a) for a, b in used}, set(used), "a hole")
        for face in faces:
            a, b, c = (vertices[i] for i in face[:3])
            u, v = [b[i] - a[i] for i in range(3)], [c[i] - a[i] for i in range(3)]
            normal = (u[1] * v[2] - u[2] * v[1], u[2] * v[0] - u[0] * v[2],
                      u[0] * v[1] - u[1] * v[0])
            size = math.hypot(*normal)
            self.assertGreater(size, 0)
            heights = [sum(n * (p[i] - a[i]) for i, n in enumerate(normal)) / size
                       for p in vertices]
            self.assertLess(max(heights), 1e-4, "a face points inwards or is not flat")
            self.assertLess(min(heights), -1e-3)

    def test_shards(self):
        """The bottom has the corners of the data, and the edge under the bevel starts at 0."""
        for pieces in CUT.values():
            for s in pieces:
                vertices, faces = shards.shard_prism(s, PANE)
                self.check_solid(vertices, faces, shards.MAX_SHARD_TRIANGLES)
                self.assertTrue(shards.has_bevel(s, PANE))
                base = vertices[:len(s.outline)]
                for (x, y, z), corner in zip(base, s.outline):
                    self.assertAlmostEqual(x + s.centre[0], corner[0])
                    self.assertAlmostEqual(y + s.centre[1], corner[1])
                    self.assertAlmostEqual(z, -PANE.thickness / 2)
                self.assertEqual({round(v[2], 9) for v in vertices}, {-0.025, 0.0, 0.025})

    def foot(self, s):
        """The outline of a shard's model under the bevel, where it is widest."""
        return [(x + s.centre[0], y + s.centre[1])
                for x, y, z in shards.shard_prism(s, PANE)[0] if abs(z) < 1e-9]

    def test_only_rim_edges_bulge(self):
        """Never over another edge of the data, and never beyond the true circle."""
        most = PANE.radius * (1 - math.cos(math.pi / 24))
        for pieces in CUT.values():
            for s in pieces:
                foot = self.foot(s)
                self.assertTrue(shards.is_convex(foot))
                for a, b in edges(s.outline):
                    length = math.dist(a, b)
                    out = max(-turn(a, b, p) / length for p in foot)
                    middle = math.hypot(a[0] + b[0], a[1] + b[1]) / 2
                    on_rim = middle > PANE.radius - most - 1e-4
                    self.assertLess(out, most + 1e-4 if on_rim else 2e-5, s.id)
                self.assertLess(max(math.hypot(*p) for p in foot), PANE.radius + 1e-5)
                for corner in s.outline:
                    if math.hypot(*corner) < PANE.radius - most - 1e-4:
                        self.assertIn(True, [math.dist(corner, p) < 1e-6 for p in foot], s.id)
                if not s.touches_rim:
                    self.assertEqual(len(foot), len(s.outline))

    def test_whole_and_broken_share_the_rim(self):
        """All shards together have the edge of the whole pane, and no gap at the end of a crack."""
        whole = [(x, y) for x, y, z in shards.whole_pane(PANE)[0] if abs(z) < 1e-9]
        self.assertEqual(len(whole), 72)
        for pieces in CUT.values():
            feet = [self.foot(s) for s in pieces]
            corners = [p for foot in feet for p in foot]
            for p in whole:
                self.assertLess(min(math.dist(p, q) for q in corners), 1.1e-3)
            for a, b in edges(whole):
                for i in range(200):  # Just inside the edge, every 1.3 mm.
                    t = (i + 0.5) / 200
                    p = ((a[0] + (b[0] - a[0]) * t) * 0.9999, (a[1] + (b[1] - a[1]) * t) * 0.9999)
                    beside = min(max(-turn(c, d, p) / math.dist(c, d) for c, d in edges(foot))
                                 for foot in feet if math.dist(foot[0], p) < 4)
                    self.assertLess(beside, 2e-5)
            total = sum(turn((0, 0), a, b) / 2 for foot in feet for a, b in edges(foot))
            self.assertAlmostEqual(total, sum(turn((0, 0), a, b) / 2 for a, b in edges(whole)), 4)
            self.assertLess(abs(shards.rim_gap(pieces, PANE)), shards.NEAR)

    def test_the_rim_looks_round(self):
        """The middle of a side is less than half a pixel from the circle at 10 m."""
        pixels = 2340 / 2 / math.tan(math.radians(75 / 2)) * PANE.radius / 10
        rim = shards.round_rim(PANE)
        off = max(1 - math.hypot(a[0] + b[0], a[1] + b[1]) / 2 / PANE.radius for a, b in edges(rim))
        self.assertLess(off * pixels, 0.5)
        self.assertGreater((1 - math.cos(math.pi / 48)) * pixels, 0.5)
        self.assertEqual(rim[::shards.ROUND_STEPS], shards.rim_outline(PANE))

    def test_cracks_that_meet_at_the_rim(self):
        """They run on past each other, so this layout must be refused."""
        rim = shards.rim_outline(PANE)
        ends = [(-1.0, 0.0), (1.0, 0.0)]
        middle = tuple(sum(v) / 2 for v in zip(rim[5], rim[6]))
        rest, right = shards._split(rim, ends[1], middle)
        left, between = shards._split(rest, middle, ends[0])
        fan = shards.make_shards([left, between, right], PANE)
        self.assertGreater(abs(shards.rim_gap(fan, PANE)), shards.NEAR)

    def test_whole_pane(self):
        """Only its bevel and top. With the side and bottom that nobody sees it is closed."""
        for pane_type in ("flat", "thick", "frosted"):
            pane = shards.pane_settings(STYLE, pane_type)
            vertices, faces = shards.whole_pane(pane)
            self.assertEqual(shards.triangle_count(faces), 214)
            for face in faces:
                a, b, c = (vertices[i] for i in face[:3])
                self.assertGreater(turn(a, b, c), 0, "a face that cannot be seen from above")
            below, others = shards.whole_pane_shell(pane)
            points, triangles = geometry.weld(
                vertices + below, [tuple(i + len(vertices) * (part is others) for i in f)
                                   for part in (faces, others) for f in part])
            self.check_solid(points, triangles, math.inf)
            self.assertAlmostEqual(max(v[2] for v in vertices), pane.bevel)
            self.assertAlmostEqual(min(v[2] for v in points), pane.bevel - pane.thickness)

    def test_too_many_corners(self):
        for corners, good in ((7, True), (8, False)):
            ring = [(math.cos(math.tau * i / corners), math.sin(math.tau * i / corners))
                    for i in range(corners)]
            s = shards.Shard(0, (0.0, 0.0), ring, [], False)
            self.assertEqual(shards.has_bevel(s, PANE), good)
            self.check_solid(*shards.shard_prism(s, PANE), 6 * corners - 4)

    def test_a_short_edge_loses_its_bevel(self):
        """Its neighbours' bevels meet first, and the solid stays closed."""
        cut = [(0.0, 0.0), (1.0, 0.0), (1.0, 0.99), (0.99, 1.0), (0.0, 1.0)]
        vertices, faces = shards.prism(cut, 0.05, 0.025)
        self.check_solid(vertices, faces, 25)
        self.assertEqual(sum(v[2] == 0.025 for v in vertices), 4)
        self.assertFalse(shards.has_bevel(shards.Shard(0, (0.5, 0.5), cut, [], False), PANE))
        with self.assertRaisesRegex(shards.ShardError, "does not fit"):
            shards.prism([(0.0, 0.0), (1.0, 0.0), (1.0, 0.04), (0.0, 0.04)], 0.05, 0.025)

    def test_broken_solids_are_caught(self):
        vertices, faces = shards.shard_prism(CUT[1][0], PANE)
        for bad in (faces[1:], [tuple(reversed(f)) for f in faces],
                    [tuple(reversed(faces[0])), *faces[1:]]):
            with self.assertRaises(AssertionError):
                self.check_solid(vertices, bad, 76)
        with self.assertRaises(AssertionError):
            self.check_solid(vertices, faces, shards.triangle_count(faces) - 1)


class Kind:
    """The 4 patterns of a pane type, as shards and as the data that the game reads."""

    def __init__(self, name):
        self.pane = shards.pane_settings(STYLE, name)
        self.seeds, self.cut, self.files = {}, {}, {}
        for p in shards.PATTERNS:
            asset = f"glass_{name}_break_{p:02d}"
            self.seeds[p] = next(a["seed"] for a in MANIFEST["assets"] if a["name"] == asset)
            self.cut[p] = shards.cut_pane(self.pane, self.seeds[p], p)
            self.files[p] = json.loads(shards.to_json_text(shards.to_data(
                self.cut[p], self.pane, asset, name, p, self.seeds[p])))


GAP_KIND, TURNING = Kind("gap"), Kind("rotating")
GAP, GAP_SEEDS, GAP_CUT, GAP_FILES = (GAP_KIND.pane, GAP_KIND.seeds, GAP_KIND.cut, GAP_KIND.files)


class FullDiscs(unittest.TestCase):
    """Thick, frosted, linked and Heart panes: cut like flat ones, with seeds of their own."""
    KINDS = {name: Kind(name) for name in ("thick", "frosted", "linked", "heart")}

    def each(self):
        for name, kind in self.KINDS.items():
            for pattern, data in kind.files.items():
                with self.subTest(name, pattern=shards.PATTERNS[pattern]):
                    yield kind, pattern, data["shards"]

    def test_shards_follow_every_rule(self):
        for kind, pattern, pieces in self.each():
            self.assertEqual(shards.problems(kind.cut[pattern], kind.pane), [])
            self.assertTrue(12 <= len(pieces) <= 24, len(pieces))
            self.assertGreaterEqual(min(narrowest(s["outline"]) for s in pieces), 0.08)
            total = sum(turn((0, 0), a, b) / 2 for s in pieces for a, b in edges(s["outline"]))
            self.assertGreaterEqual(total / (math.pi * 9), 0.98)

    def test_centre_hit_clears_the_camera(self):
        for kind, pattern, pieces in self.each():
            released = shards.released_by(kind.cut[pattern], (0.0, 0.0), BREAK)
            self.assertEqual(camera_blockers(pieces, released), set())
            self.assertLess(len(released), len(pieces), "some glass should stay on the rim")

    def test_patterns_look_different(self):
        for kind in self.KINDS.values():
            for a in kind.files:
                for b in range(1, a):
                    self.assertGreater(look_distance(kind.files[a], kind.files[b]),
                                       CLEARLY_DIFFERENT, (a, b))

    def test_no_pattern_is_that_of_another_type(self):
        cuts = [CUT, *(kind.cut for kind in self.KINDS.values())]
        for pattern in shards.PATTERNS:
            outlines = {tuple(s.outline for s in cut[pattern]).__repr__() for cut in cuts}
            self.assertEqual(len(outlines), len(cuts))

    def test_the_bevel_starts_at_height_0(self):
        """The shader finds the edge band by the height of the corners."""
        for name, wanted in (
                ("thick", {-0.12, 0.0, 0.03}), ("frosted", {-0.025, 0.0, 0.025}),
                ("linked", {-0.025, 0.0, 0.025}), ("heart", {-0.18, 0.0, 0.06})):
            kind = self.KINDS[name]
            for pieces in kind.cut.values():
                for s in pieces:
                    vertices, faces = shards.shard_prism(s, kind.pane)
                    self.assertEqual({round(v[2], 9) for v in vertices}, wanted)
                    self.assertLessEqual(shards.triangle_count(faces), 76)
                    self.assertEqual(geometry.surface_problems(vertices, [
                        (f[0], *f[i:i + 2]) for f in faces for i in range(1, len(f) - 1)]), [])
            self.assertEqual({round(v[2], 9) for v in shards.whole_pane(kind.pane)[0]},
                             wanted - {min(wanted)})

    def test_frosted_and_linked_glass_have_the_shape_of_flat_glass(self):
        for name in ("frosted", "linked"):
            self.assertEqual(self.KINDS[name].pane, PANE)

    def test_the_bevel_of_the_heart_pane_is_one_of_its_layers(self):
        pane = self.KINDS["heart"].pane
        self.assertEqual((pane.thickness, pane.bevel), (0.24, 0.06))

    def test_no_corner_of_the_rim_is_left_out(self):
        for kind, pattern, _ in self.each():
            corners = {p for s in kind.cut[pattern]
                       for chain in shards.rounded(s.outline, kind.pane) for p in chain}
            for p in shards.round_rim(kind.pane):
                self.assertLess(min(math.dist(p, q) for q in corners), 1e-4)


class GapPanes(unittest.TestCase):
    """The opening is a circle of 0.9 m around (1.65, 0)."""
    def each(self):
        for pattern, data in GAP_FILES.items():
            with self.subTest(pattern=shards.PATTERNS[pattern]):
                yield pattern, data["shards"]

    def test_the_opening_and_the_camera(self):
        """The numbers of docs/levels.md. The camera's path is all glass, with 0.1 m to spare."""
        self.assertAlmostEqual(GAP.opening.distance, 1.65)
        self.assertAlmostEqual(GAP.opening.radius, 0.9)
        for _, pieces in self.each():
            for p in disc(CAMERA + 0.1, 0.05):
                self.assertEqual(sum(contains(s["outline"], (p[0] + 0.0013, p[1] + 0.0007))
                                     for s in pieces), 1)

    def test_shards_follow_every_rule(self):
        for pattern, pieces in self.each():
            self.assertEqual(shards.problems(GAP_CUT[pattern], GAP), [])
            self.assertTrue(12 <= len(pieces) <= 24, len(pieces))
            for s in pieces:
                o = s["outline"]
                self.assertGreater(min(turn(o[i - 2], o[i - 1], o[i]) for i in range(len(o))), 0)
                self.assertGreaterEqual(narrowest(o), 0.08, s["id"])
                self.assertLess(math.dist(s["centre"], balance_point(o)), 2e-5, s["id"])
            everyone = {s["id"] for s in pieces}
            self.assertEqual(reaches_rim(pieces, everyone), everyone)
            self.assertGreater(shards.size_growth(GAP_CUT[pattern], GAP), 1.4)

    def test_fill(self):
        """Every point is in one shard or, in the opening, in none. Grid of 4 cm."""
        points = [(x + 0.0013, y + 0.0007) for x, y in disc(PANE.radius, 0.04)]
        glass = math.pi * (3.0 ** 2 - 0.9 ** 2)
        for _, pieces in self.each():
            for p in points:
                count = sum(contains(s["outline"], p) for s in pieces)
                off = math.dist(p, (1.65, 0)) - 0.9
                if off < -0.04:
                    self.assertEqual(count, 0, p)
                elif off > 0.04 and math.hypot(*p) < 3.0 * math.cos(math.pi / 24):
                    self.assertEqual(count, 1, p)
                self.assertLess(count, 2, p)
            total = sum(turn((0, 0), a, b) / 2 for s in pieces for a, b in edges(s["outline"]))
            self.assertGreaterEqual(total / glass, 0.98)

    def test_centre_hit_clears_the_camera(self):
        for pattern, pieces in self.each():
            touching = {s["id"] for s in pieces if nearest(s["outline"], (0, 0)) <= BREAK}
            standing = {s["id"] for s in pieces} - touching
            expected = touching | (standing - reaches_rim(pieces, standing))
            released = shards.released_by(GAP_CUT[pattern], (0.0, 0.0), BREAK)
            self.assertEqual(released, sorted(expected))
            self.assertEqual(camera_blockers(pieces, released), set())
            self.assertGreaterEqual(shards.gap_radius(GAP_CUT[pattern], released), CAMERA)
            self.assertLess(len(released), len(pieces), "some glass should stay on the rim")

    def test_patterns_look_different(self):
        """The web's spokes and rings go around the opening, and the daggers around the axis."""
        hubs = (0.0, 0.0), (1.65, 0.0)
        for a in GAP_FILES:
            for b in range(1, a):
                self.assertGreater(look_distance(GAP_FILES[a], GAP_FILES[b], hubs),
                                   CLEARLY_DIFFERENT,
                                   f"{shards.PATTERNS[a]} and {shards.PATTERNS[b]}")

    def test_same_seed_same_text(self):
        for pattern, pieces in self.each():
            random.seed(pattern)
            self.assertEqual(shards.cut_pane(GAP, GAP_SEEDS[pattern], pattern), GAP_CUT[pattern])
            self.assertEqual(shards.from_data(GAP_FILES[pattern]), GAP_CUT[pattern])

    def test_shard_models(self):
        """Closed, upright at the opening, with an edge at height 0 and the round opening."""
        glass = 0.0
        for radius, sides, sign in ((3.0, 72, 1), (0.9, 40, -1)):
            glass += sign * sides / 2 * radius ** 2 * math.sin(math.tau / sides)
        for pattern, pieces in self.each():
            total = 0.0
            for s in GAP_CUT[pattern]:
                vertices, faces = shards.shard_prism(s, GAP)
                self.assertLessEqual(shards.triangle_count(faces), 76)
                self.assertEqual({round(v[2], 9) for v in vertices}, {-0.025, 0.0, 0.025})
                used = Counter(edge for f in faces for edge in edges(f))
                self.assertEqual(set(used.values()), {1})
                self.assertEqual({(b, a) for a, b in used}, set(used), "a hole")
                levels = {z: [(x + s.centre[0], y + s.centre[1]) for x, y, h in vertices
                              if abs(h - z) < 1e-9] for z in (-0.025, 0.0)}
                total += sum(turn((0, 0), a, b) / 2 for a, b in edges(levels[0.0]))
                around = [{p for p in ring if math.dist(p, (1.65, 0)) < 0.91}
                          for ring in levels.values()]
                for p in around[1]:  # The foot of the bevel is right above the bottom.
                    self.assertLess(min(math.dist(p, q) for q in around[0]), 1e-6)
                    self.assertAlmostEqual(math.dist(p, (1.65, 0)), 0.9, delta=0.003)
            self.assertAlmostEqual(total, glass, 3)

    def test_the_opening_looks_round(self):
        pixels = 2340 / 2 / math.tan(math.radians(75 / 2)) * GAP.opening.radius / 10
        self.assertLess((1 - math.cos(math.pi / shards.OPENING_SIDES)) * pixels, 0.5)
        self.assertEqual(len(shards.round_opening(GAP)), shards.OPENING_SIDES)

    def test_whole_pane(self):
        """The bevels, the top and the side of the opening. With the hidden faces it is closed."""
        vertices, faces = shards.whole_pane(GAP)
        self.assertEqual(shards.triangle_count(faces), 416)
        self.assertEqual({round(v[2], 9) for v in vertices}, {-0.025, 0.0, 0.025})
        self.assertTrue(all(math.dist(v[:2], (1.65, 0)) < 0.901 for v in vertices if v[2] < -0.01))
        below, others = shards.whole_pane_shell(GAP)

        def triangles(faces):
            return [(f[0], *f[i:i + 2]) for f in faces for i in range(1, len(f) - 1)]
        points, all_faces = geometry.joined((vertices, triangles(faces)),
                                            (below, triangles(others)))
        self.assertEqual(geometry.surface_problems(points, all_faces), [])
        volume, _ = geometry.volume_and_centre(points, all_faces)
        self.assertAlmostEqual(volume, 0.05 * math.pi * (9 - 0.81), delta=0.012)

    def test_bad_openings_are_caught(self):
        pieces = GAP_CUT[1]
        self.assertTrue(any("sides of the opening" in p
                            for p in shards.problems(shards.cut_pane(PANE, SEEDS[1], 1), GAP)))
        beside = next(s for s in pieces if any(shards.on_opening(a, b, GAP)
                                               for a, b in edges(s.outline)))
        rest = shards.make_shards([s.outline for s in pieces if s is not beside], GAP)
        self.assertIn("the sides of the opening do not close", shards.problems(rest, GAP))
        inner = next(s for s in pieces if not s.touches_rim and not any(
            shards.on_opening(a, b, GAP) for a, b in edges(s.outline)))
        rest = shards.make_shards([s.outline for s in pieces if s is not inner], GAP)
        self.assertTrue(any("of glass is missing" in p for p in shards.problems(rest, GAP)))

    def test_bad_settings(self):
        for opening in (shards.Opening(1.65, 0.0), shards.Opening(math.nan, 0.9)):
            with self.assertRaises(shards.ShardError):
                shards.whole_pane(GAP._replace(opening=opening))


class RotatingPanes(unittest.TestCase):
    """The opening is a circle of 0.9 m around (0.45, 0), so the pane's own middle is inside it."""
    MIDDLE = 0.45

    def each(self):
        for pattern, data in TURNING.files.items():
            with self.subTest(pattern=shards.PATTERNS[pattern]):
                yield pattern, data["shards"]

    def test_the_opening(self):
        self.assertAlmostEqual(TURNING.pane.opening.distance, self.MIDDLE)
        self.assertAlmostEqual(TURNING.pane.opening.radius, 0.9)

    def test_shards_follow_every_rule(self):
        for pattern, pieces in self.each():
            self.assertEqual(shards.problems(TURNING.cut[pattern], TURNING.pane), [])
            self.assertTrue(12 <= len(pieces) <= 24, len(pieces))
            for s in pieces:
                o = s["outline"]
                self.assertGreater(min(turn(o[i - 2], o[i - 1], o[i]) for i in range(len(o))), 0)
                self.assertGreaterEqual(narrowest(o), 0.08, s["id"])
                self.assertLess(math.dist(s["centre"], balance_point(o)), 2e-5, s["id"])
            everyone = {s["id"] for s in pieces}
            self.assertEqual(reaches_rim(pieces, everyone), everyone)
            self.assertGreater(shards.size_growth(TURNING.cut[pattern], TURNING.pane), 1.4)

    def test_fill(self):
        """Every point is in one shard or, in the opening, in none. Grid of 4 cm."""
        points = [(x + 0.0013, y + 0.0007) for x, y in disc(PANE.radius, 0.04)]
        for _, pieces in self.each():
            for p in points:
                count = sum(contains(s["outline"], p) for s in pieces)
                off = math.dist(p, (self.MIDDLE, 0)) - 0.9
                if off < -0.04:
                    self.assertEqual(count, 0, p)
                elif off > 0.04 and math.hypot(*p) < 3.0 * math.cos(math.pi / 24):
                    self.assertEqual(count, 1, p)
                self.assertLess(count, 2, p)
            total = sum(turn((0, 0), a, b) / 2 for s in pieces for a, b in edges(s["outline"]))
            self.assertGreaterEqual(total / (math.pi * (9 - 0.81)), 0.98)

    def test_a_hit_on_the_axis_clears_the_camera_at_every_turn(self):
        """The axis is 0.45 m from the pane's middle. A ball hits where it touches the glass."""
        for pattern, pieces in self.each():
            hits = 0
            for i in range(72):
                axis = (self.MIDDLE * math.cos(math.tau * i / 72),
                        self.MIDDLE * math.sin(math.tau * i / 72))
                reach, a, b = min((shards._distance_to_edge(a, b, axis), a, b) for s in pieces
                                  for a, b in edges([(x, -y) for x, y in s["outline"]]))
                inside = any(contains([(x, y) for x, y in s["outline"]], (axis[0], -axis[1]))
                             for s in pieces)
                if not inside and reach > 0.15:
                    continue  # The ball flies through.
                share = max(0.0, min(1.0, sum((p - q) * (r - q) for p, q, r in zip(axis, a, b))
                                     / math.dist(a, b) ** 2))
                hit = axis if inside else tuple(q + (r - q) * share for q, r in zip(a, b))
                hits += 1
                released = shards.released_by(TURNING.cut[pattern], hit, BREAK)
                left = [s for s in TURNING.cut[pattern] if s.id not in released]
                self.assertTrue(left, "some glass should stay on the rim")
                self.assertGreater(min(nearest(s.outline, axis) for s in left), CAMERA)
            self.assertGreater(hits, 20)  # Elsewhere the whole ball fits through.

    def test_patterns_look_different(self):
        hubs = (0.0, 0.0), (self.MIDDLE, 0.0)
        for a in TURNING.files:
            for b in range(1, a):
                self.assertGreater(look_distance(TURNING.files[a], TURNING.files[b], hubs),
                                   CLEARLY_DIFFERENT,
                                   f"{shards.PATTERNS[a]} and {shards.PATTERNS[b]}")

    def test_only_gap_panes_may_leave_out_a_corner_of_the_rim(self):
        """The approved gap pattern 4 has a crack that ends beside one. No other pane may."""
        self.assertTrue(shards._drops_rim_corner(GAP_CUT[4], GAP))
        for pattern, _ in self.each():
            self.assertFalse(shards._drops_rim_corner(TURNING.cut[pattern], TURNING.pane))
        with mock.patch.object(shards, "_drops_rim_corner", return_value=True):
            for pieces, pane, allowed in ((GAP_CUT[4], GAP, True), (CUT[1], PANE, False),
                                          (TURNING.cut[1], TURNING.pane, False)):
                found = any("is left out" in text for text in shards._untidy(pieces, pane))
                self.assertEqual(found, not allowed, pane)

    def test_models(self):
        """Closed, with an edge at height 0 and the round opening, whole and broken."""
        pane = TURNING.pane
        for pattern, _ in self.each():
            for s in TURNING.cut[pattern]:
                vertices, faces = shards.shard_prism(s, pane)
                self.assertLessEqual(shards.triangle_count(faces), 76)
                self.assertEqual({round(v[2], 9) for v in vertices}, {-0.025, 0.0, 0.025})
                used = Counter(edge for f in faces for edge in edges(f))
                self.assertEqual(set(used.values()), {1})
                self.assertEqual({(b, a) for a, b in used}, set(used), "a hole")
            self.assertLess(abs(shards.rim_gap(TURNING.cut[pattern], pane)), shards.NEAR)
        vertices, faces = shards.whole_pane(pane)
        self.assertEqual(shards.triangle_count(faces), 416)

        def triangles(faces):
            return [(f[0], *f[i:i + 2]) for f in faces for i in range(1, len(f) - 1)]
        below, others = shards.whole_pane_shell(pane)
        points, all_faces = geometry.joined((vertices, triangles(faces)),
                                            (below, triangles(others)))
        self.assertEqual(geometry.surface_problems(points, all_faces), [])


class IrisPanes(unittest.TestCase):
    """8 blades, closed in the files. Everything here is in the coordinates of the game."""
    KIND = Kind("iris")

    def each(self):
        for pattern, data in self.KIND.files.items():
            with self.subTest(pattern=shards.PATTERNS[pattern]):
                yield pattern, data["shards"]

    @staticmethod
    def beside_cuts(p, blade):
        """How far a point is inside a blade, from the nearer of the two cuts beside it."""
        low, high = (math.radians(45 * (blade + side)) for side in (0, 1))
        return min(p[1] * math.cos(low) - p[0] * math.sin(low),
                   p[0] * math.sin(high) - p[1] * math.cos(high))

    @staticmethod
    def blade_of(shard):
        return int(math.degrees(math.atan2(shard["centre"][1], shard["centre"][0])) % 360 / 45)

    def slid(self, shard, opening):
        """The outline of a shard when the pane is open, by the table in docs/assets.md."""
        blade = self.blade_of(shard)
        way, far = math.radians(45 * blade + 112.5), opening / math.cos(math.radians(22.5))
        return [(x + far * math.cos(way), z + far * math.sin(way)) for x, z in shard["outline"]]

    def test_the_numbers_are_those_of_the_balance(self):
        self.assertEqual(self.KIND.pane.blades, asset_config.load_balance()[0]["irisPane"]["blades"])
        self.assertEqual(self.KIND.pane._replace(blades=0), PANE)

    def test_every_shard_lies_in_one_blade(self):
        for _, pieces in self.each():
            for s in pieces:
                self.assertGreater(min(self.beside_cuts(p, self.blade_of(s)) for p in s["outline"]),
                                   -1e-4, s["id"])
            count = Counter(map(self.blade_of, pieces))
            self.assertEqual(set(count), set(range(8)))
            self.assertLessEqual(max(count.values()), 3)

    def test_shards_follow_every_rule(self):
        for pattern, pieces in self.each():
            self.assertEqual(shards.problems(self.KIND.cut[pattern], self.KIND.pane), [])
            self.assertTrue(12 <= len(pieces) <= 24, len(pieces))
            self.assertGreaterEqual(min(narrowest(s["outline"]) for s in pieces), 0.08)
            self.assertGreater(shards.size_growth(self.KIND.cut[pattern], self.KIND.pane), 1.4)
            total = sum(turn((0, 0), a, b) / 2 for s in pieces for a, b in edges(s["outline"]))
            self.assertGreaterEqual(total / (math.pi * 9), 0.98)
            self.assertFalse(shards._drops_rim_corner(self.KIND.cut[pattern], self.KIND.pane))

    def test_a_hit_on_the_axis_clears_the_camera_at_every_opening(self):
        """From 0.15 m on a ball on the axis flies through, so a little more is tried here."""
        for _, pieces in self.each():
            for step in range(9):
                moved = [{**s, "outline": self.slid(s, step * 0.02)} for s in pieces]
                hit = {s["id"] for s in moved if nearest(s["outline"], (0, 0)) <= BREAK}
                standing = {s["id"] for s in moved} - hit
                released = hit | (standing - reaches_rim(moved, standing))
                self.assertEqual(camera_blockers(moved, released), set())
                self.assertLess(len(released), len(moved), "some glass should stay on the rim")

    def test_patterns_look_different(self):
        for a in self.KIND.files:
            for b in range(1, a):
                self.assertGreater(look_distance(self.KIND.files[a], self.KIND.files[b]),
                                   CLEARLY_DIFFERENT, f"{shards.PATTERNS[a]}, {shards.PATTERNS[b]}")

    def test_same_seed_same_text(self):
        for pattern, _ in self.each():
            random.seed(pattern)
            again = shards.cut_pane(self.KIND.pane, self.KIND.seeds[pattern], pattern)
            self.assertEqual(again, self.KIND.cut[pattern])

    def test_shards_across_a_cut_are_caught(self):
        """The patterns of a flat pane, and those of an iris turned by half a blade or a little."""
        def reported(pieces):
            return any("reaches over a cut between two blades" in text
                       for text in shards.problems(pieces, self.KIND.pane))
        for pattern, _ in self.each():
            self.assertTrue(reported(CUT[pattern]))
            for degrees, wrong in ((22.5, True), (0.1, True), (45, False)):
                c, s = math.cos(math.radians(degrees)), math.sin(math.radians(degrees))
                turned = shards.make_shards([[(x * c - y * s, x * s + y * c) for x, y in o.outline]
                                             for o in self.KIND.cut[pattern]], self.KIND.pane)
                self.assertEqual(reported(turned), wrong, degrees)

    def test_whole_blades(self):
        """Closed once their hidden faces are added, and with a side along both cuts only."""
        blades = shards.whole_blades(self.KIND.pane)
        self.assertEqual(len(blades), 8)
        self.assertEqual(sum(shards.triangle_count(faces) for _, faces in blades), 280)

        def triangles(faces):
            return [(f[0], *f[i:i + 2]) for f in faces for i in range(1, len(f) - 1)]
        for number, (vertices, faces) in enumerate(blades):
            with self.subTest(blade=number):
                self.assertEqual({round(v[2], 9) for v in vertices}, {-0.025, 0.0, 0.025})
                for x, y, _ in vertices:
                    self.assertGreater(self.beside_cuts((x, -y), number), -1e-4)
                below, others = shards.blade_shell(self.KIND.pane, number)
                points, every = geometry.joined((vertices, triangles(faces)),
                                                (below, triangles(others)))
                self.assertEqual(geometry.surface_problems(points, every), [])
                self.assertEqual(sum(round(v[2], 9) == -0.025 for v in vertices), 3)
        rim = {p for vertices, _ in blades for *p, z in map(tuple, vertices)
               for p in [tuple(p)] if z == 0 and math.hypot(*p) > 2.9}
        self.assertEqual(rim, set(shards.round_rim(self.KIND.pane)))


class Broken(unittest.TestCase):
    """Bad shards must be reported."""

    def expect(self, pieces, text):
        self.assertIn(text, " | ".join(shards.problems(pieces, PANE)))

    def change(self, index, **fields):
        pieces = list(CUT[1])
        pieces[index] = pieces[index]._replace(**fields)
        return pieces

    def outlines(self):
        return [s.outline for s in CUT[1]]

    def test_missing_shard(self):
        self.expect(shards.make_shards(self.outlines()[:-1], PANE), "fills")

    def test_too_few_and_too_many(self):
        self.expect(shards.make_shards(self.outlines()[:11], PANE), "11 shards")
        self.expect(shards.make_shards(self.outlines() + self.outlines()[:3], PANE), "25 shards")

    def test_overlap(self):
        self.expect(shards.make_shards(self.outlines() + self.outlines()[:1], PANE), "overlap")

    def test_sliver(self):
        for wide, bad in ((0.079, True), (0.081, False)):
            strip = [(0.0, 0.0), (1.0, 0.0), (1.0, wide), (0.0, wide)]
            found = " ".join(shards.problems(self.change(0, outline=strip), PANE))
            self.assertEqual("m wide" in found, bad)
            self.assertEqual(narrowest(strip) < 0.08, bad)

    def test_not_convex_or_clockwise(self):
        dent = [(0.0, 0.0), (1.0, 0.0), (0.3, 0.3), (0.0, 1.0)]
        self.expect(self.change(0, outline=dent), "shard 0: not convex")
        self.expect(self.change(0, outline=CUT[1][0].outline[::-1]), "shard 0: not convex")

    def test_outside(self):
        far = [(x + 1.0, y) for x, y in CUT[1][-1].outline]
        self.expect(self.change(-1, outline=far), "outside the pane")

    def test_too_many_triangles(self):
        ring = [(math.cos(math.tau * i / 14), math.sin(math.tau * i / 14)) for i in range(14)]
        self.expect(self.change(0, outline=ring), "80 triangles, limit 76")

    def test_neighbours_and_rim(self):
        self.expect(self.change(0, neighbours=CUT[1][0].neighbours[1:]), "shard 0: neighbours")
        self.expect(self.change(0, touches_rim=True), "shard 0: touches_rim")

    def test_no_path_to_rim(self):
        self.expect([s._replace(touches_rim=False) for s in CUT[1]], "no path to the rim")
        alone = [s._replace(neighbours=[n for n in s.neighbours if n and s.id]) for s in CUT[1]]
        self.expect(alone, "no path to the rim: [0]")

    def test_wrong_centre(self):
        x, y = CUT[1][3].centre
        for centre in ((x + 0.05, y), (x, y - 0.001), (2.0, 2.0)):
            self.expect(self.change(3, centre=centre), "shard 3: centre is")
        for bad in (math.nan, math.inf, -math.inf):
            self.expect(self.change(3, centre=(bad, y)), "shard 3: centre is not two finite")
            self.expect(self.change(3, centre=(x, bad)), "shard 3: centre is not two finite")
        self.expect(self.change(3, centre=None), "shard 3: centre is not two finite")
        for pattern, pieces in CUT.items():
            shifted = [s._replace(centre=(s.centre[0] + 0.02, s.centre[1])) for s in pieces]
            corner_mean = [s._replace(centre=tuple(sum(v) / len(v) for v in zip(*s.outline)))
                           for s in pieces]
            with self.subTest(pattern=pattern):
                self.expect(shifted, "centre is")
                self.expect(corner_mean, "centre is")

    def test_one_sided_neighbours(self):
        """Caught even if the edge measure itself is one-sided."""
        real, first = shards._contact, CUT[1][0].outline

        def one_sided(a, b, same_way=False):
            return 0.0 if a is first else real(a, b, same_way)
        pieces = self.change(0, neighbours=[])
        with mock.patch.object(shards, "_contact", one_sided):
            self.expect(pieces, "shard 1: lists 0 as a neighbour, but 0 does not list 1")

    def test_neighbours_stay_symmetric_when_corners_move(self):
        """Corners moved by up to 0.05 mm, about the most a tidy file could be off by."""
        rng = random.Random(3)
        for pattern, pieces in CUT.items():
            for reach in (1e-5, 2e-5, 5e-5):
                for _ in range(20):
                    moved = {p: tuple(round(v + rng.uniform(-reach, reach), 5) for v in p)
                             for s in pieces for p in s.outline}
                    layout = shards.make_shards([[moved[p] for p in s.outline] for s in pieces],
                                                PANE)
                    one_way = [(s.id, n) for s in layout for n in s.neighbours
                               if s.id not in layout[n].neighbours]
                    self.assertEqual(one_way, [], (shards.PATTERNS[pattern], reach))

    def test_contact_is_the_same_both_ways(self):
        """A short edge that leans slightly against a long one."""
        long = [(0.0, 0.0), (3.0, 0.0), (3.0, 1.0), (0.0, 1.0)]
        for lean in (0.0, 1e-5, 6e-5, 9e-5, 1.2e-4, 2e-4):
            short = [(1.0, 0.0), (1.0, -1.0), (1.06, -1.0), (1.06, -lean)]
            both = shards._contact(long, short), shards._contact(short, long)
            self.assertEqual(both[0], both[1], lean)
            self.assertEqual(both[0] > 0, lean <= shards.NEAR, lean)

    def test_malformed_shards_are_reported_not_raised(self):
        o = CUT[1][0].outline
        self.expect(self.change(0, outline=[]), "shard 0: outline needs 3 or more")
        self.expect(self.change(0, outline=o[:2]), "shard 0: outline needs 3 or more")
        self.expect(self.change(0, outline=[o[0], *o]), "shard 0: repeated corner")
        self.expect(self.change(0, outline=[*o, o[0]]), "shard 0: repeated corner")
        self.expect(self.change(0, outline=[o[0], o[1], o[0], *o[1:]]), "shard 0: not convex")
        self.expect(self.change(0, outline=[(math.nan, 0.0), *o[1:]]), "shard 0: outline needs")
        self.expect(self.change(1, id=1.0), "ids must count up from 0")
        self.expect(self.change(1, id=True), "ids must count up from 0")
        self.expect(self.change(-1, touches_rim=1), "touches_rim")
        self.expect(self.change(0, neighbours=[-1, 99]), "shard 0: neighbours are")
        self.expect([], "0 shards")

    def test_small_hit_leaves_the_camera_blocked(self):
        for pattern, pieces in CUT.items():
            released = shards.released_by(pieces, (0.0, 0.0), 0.05)
            blocked = camera_blockers(FILES[pattern]["shards"], released)
            if pattern != 2:  # In the burst, every inner shard meets at the middle.
                self.assertTrue(blocked, pattern)
                self.assertLess(shards.gap_radius(pieces, released), CAMERA)
        self.assertEqual(camera_blockers(FILES[2]["shards"], []), set(range(12)))

    def test_unsupported_shards_fall(self):
        """Three squares in a row, with only the last one held by the rim."""
        def square(x, y):
            return [(x, y), (x + 1.0, y), (x + 1.0, y + 1.0), (x, y + 1.0)]
        row = [shards.Shard(0, (0.5, 0.5), square(0.0, 0.0), [1], False),
               shards.Shard(1, (1.5, 0.5), square(1.0, 0.0), [0, 2], False),
               shards.Shard(2, (2.5, 0.5), square(2.0, 0.0), [1], True)]
        self.assertEqual(shards.released_by(row, (1.5, 0.5), 0.1), [0, 1])
        self.assertEqual(shards.released_by(row, (2.5, 0.5), 0.1), [0, 1, 2])
        self.assertEqual(shards.released_by(row, (0.5, 0.5), 0.1), [0])

    def test_alike_patterns_are_caught(self):
        """The same style with another seed, and the same shards rotated, count as alike."""
        for pattern in (1, 2, 4):
            other = data_for(shards.cut_pane(PANE, SEEDS[pattern] + 100, pattern))
            self.assertLess(look_distance(FILES[pattern], other), CLEARLY_DIFFERENT, pattern)
        c, s = math.cos(1.0), math.sin(1.0)
        for data in FILES.values():
            turned = {"shards": [{"outline": [(x * c - y * s, x * s + y * c)
                                              for x, y in piece["outline"]]}
                                 for piece in data["shards"]]}
            self.assertLess(look_distance(data, turned), 0.05)

    def test_bad_settings(self):
        with self.assertRaisesRegex(shards.ShardError, "pattern 5"):
            shards.cut_pane(PANE, 1, 5)
        for field in PANE._fields:
            for bad in (math.nan, math.inf, -math.inf, 0.0, -0.01):
                pane = PANE._replace(**{field: bad})
                for use in (lambda: shards.whole_pane(pane),
                            lambda: shards.shard_prism(CUT[1][0], pane),
                            lambda: shards.cut_pane(pane, 1, 1)):
                    with self.assertRaisesRegex(shards.ShardError, f"pane {field}"):
                        use()
        for blades in (-8, 5, 7):
            with self.assertRaisesRegex(shards.ShardError, "pane blades"):
                shards.cut_pane(PANE._replace(blades=blades), 1, 1)
        with self.assertRaisesRegex(shards.ShardError, "bevel must be smaller"):
            shards.whole_pane(PANE._replace(bevel=PANE.thickness))


if __name__ == "__main__":
    if "--looks" in sys.argv:
        for number, file in FILES.items():
            print(shards.PATTERNS[number], [round(v, 2) for v in look(file)],
                  [round(look_distance(file, other), 2) for other in FILES.values()])
    result = unittest.main(argv=["test_shards"], exit=False).result
    sys.exit(not result.wasSuccessful())
