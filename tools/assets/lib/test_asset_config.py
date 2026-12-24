"""Tests for asset_config.py, and for style.json against docs/style.md.

    blender --background --factory-startup --python-exit-code 1 \
        --python tools/assets/lib/test_asset_config.py
"""

import copy
import json
import re
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import asset_config as config  # noqa: E402

STYLE = json.loads(config.STYLE.read_text(encoding="utf-8"))
MANIFEST = json.loads(config.MANIFEST.read_text(encoding="utf-8"))
STYLE_DOC = (config.REPO / "docs" / "style.md").read_text(encoding="utf-8")


def section(title):
    return re.search(rf"^## {title}.*?\n(.*?)(?=^## |\Z)", STYLE_DOC, re.S | re.M)[1]


def rows(title):
    lines = [l for l in section(title).splitlines() if l.startswith("|")][2:]
    return [[cell.strip() for cell in line.strip("|").split("|")] for line in lines]


class RealFiles(unittest.TestCase):
    def test_load(self):
        _, manifest = config.load()
        config.require_blender(manifest)
        self.assertEqual(len(manifest["assets"]), 214)

    def test_worlds_match_doc(self):
        doc = {key: [main, dark, accent, shape, props.split(", "), mood]
               for key, main, dark, accent, shape, props, mood in rows("Worlds")}
        ours = {key: [w[f] for f in ("main", "dark", "accent", "wallShape", "props", "mood")]
                for key, w in STYLE["worlds"].items()}
        self.assertEqual(len(doc), 12)
        self.assertEqual(doc, ours)

    def test_glass_gems_and_items_match_doc(self):
        glass, gems, items = STYLE["glass"], STYLE["gems"], STYLE["items"]

        def pane(g):
            edge = f", edges {g['edgeColour']}" if "edgeColour" in g else ""
            return [f"{g['colour']} at {g['opacity'] * 100:.0f}% opacity{edge}",
                    f"{g['thicknessM']} m thick"]
        powers = [items[p] for p in ("feather", "burst", "rain")]
        ours = [
            ["Glass", *pane(glass["glass"])],
            ["Thick glass", *pane(glass["thick"])],
            ["Frosted glass", *pane(glass["frosted"])],
            *[[f"{g.capitalize()} gem", gems[g]["colour"], gems[g]["shape"]] for g in gems],
            ["Ball", f"{items['ball']['colour']}, {items['ball']['material']}",
             items["ball"]["shape"]],
            ["Feather / Burst / Rain", " / ".join(p["colour"] for p in powers),
             " / ".join(p["shape"] for p in powers)],
        ]
        self.assertEqual(rows("Glass and gems"), ours)

    def test_text_rules_match_doc(self):
        look = [l[2:] for l in section("Look").splitlines() if l.startswith("- ")]
        self.assertEqual(look, STYLE["look"]["rules"])
        self.assertIn(f"starts beyond {STYLE['fog']['startBeyondM']} m", section("Look"))
        self.assertIn(f"at {STYLE['fog']['brightness']:.0%} of its brightness", section("Look"))
        self.assertIn(STYLE["look"]["endlessWorlds"], section("Worlds"))
        self.assertEqual(section("App icon").strip(), STYLE["appIcon"]["description"])
        self.assertEqual(section("Not allowed").strip(), STYLE["notAllowed"])


class BrokenCopies(unittest.TestCase):
    """Each broken copy must fail with the file and the field in the message."""

    def fails(self, message, style=None, manifest=None):
        with tempfile.TemporaryDirectory() as folder:
            paths = []
            for name, data in (("style.json", style or STYLE),
                               ("manifest.json", manifest or MANIFEST)):
                path = Path(folder, name)
                path.write_text(data if isinstance(data, str) else json.dumps(data),
                                encoding="utf-8")
                paths.append(path)
            with self.assertRaises(config.ConfigError) as caught:
                config.load(*paths)
        print(f"  {caught.exception}")
        self.assertIn(message, str(caught.exception))

    def style(self, path, value, message):
        data = copy.deepcopy(STYLE)
        *parents, last = path.split(".")
        target = data
        for key in parents:
            target = target[key]
        if value is None:
            del target[last]
        else:
            target[last] = value
        self.fails(message, style=data)

    def asset(self, field, value, message):
        data = copy.deepcopy(MANIFEST)
        if value is None:
            del data["assets"][5][field]
        else:
            data["assets"][5][field] = value
        self.fails(message, manifest=data)

    def test_style(self):
        self.style("worlds.w07.main", "#DCEFF", "style.json: worlds.w07.main")
        self.style("worlds.w07.mood", None, "style.json: worlds.w07.mood: missing")
        self.style("worlds.w13", {}, "style.json: worlds.w13: unknown key")
        self.style("worlds.w03", None, "style.json: worlds.w03: missing")
        self.style("glass.thick.opacity", "40%", "style.json: glass.thick.opacity")
        self.style("sharedSizes.gemRadiusM", None, "style.json: sharedSizes.gemRadiusM: missing")
        self.style("fog.startBeyondM", True, "style.json: fog.startBeyondM")
        self.style("fog.brightness", 1.5, "style.json: fog.brightness")

    def test_stale_rim_list(self):
        self.style("worlds.w02.gemsNeedingRim", [], "style.json: worlds.w02.gemsNeedingRim")

    def test_shared_size_drift(self):
        self.style("sharedSizes.shaftRadiusM.value", 3.5, "sharedSizes.shaftRadiusM.value")

    def test_manifest_fields(self):
        first = MANIFEST["assets"][0]
        self.asset("name", first["name"], "name: duplicate of assets[0]")
        self.asset("seed", first["seed"], "seed: duplicate of assets[0]")
        self.asset("args", first["args"], "script and args: duplicate of assets[0]")
        self.asset("name", "w13_wall_01", "name: unknown world key 'w13'")
        self.asset("args", ["--world", "w00"], "args: unknown world key 'w00'")
        self.asset("args", ["--world", "w02", "--variant", "9"], "args: --variant must be '2'")
        self.asset("args", ["--world", "w05", "--variant", "2", "x"], "args: --world must be 'w02'")
        self.asset("args", ["--world", "w02", "--variant"], "args: --variant must be '2'")
        self.asset("seed", None, "seed: missing")
        self.asset("status", "done", "status: 'done'")
        self.asset("outputs", ["x.glb"], "outputs: expected")
        self.asset("script", "wall.py", "script: 'wall.py'")

    def test_wrong_counts(self):
        for name in ("w07_wall_03", "ui_pause_01", "sfx_break_04"):
            data = copy.deepcopy(MANIFEST)
            data["assets"] = [a for a in data["assets"] if a["name"] != name]
            self.fails("manifest.json: assets: expected", manifest=data)

    def test_not_utf8(self):
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder, "style.json")
            path.write_bytes(b'{"a": "\xff"}')
            with self.assertRaisesRegex(config.ConfigError, "style.json: not UTF-8"):
                config.load(path)

    def test_json_errors(self):
        self.fails("style.json: not valid JSON", style="{")
        self.fails("duplicate key 'a'", manifest='{"a": 1, "a": 2}')


if __name__ == "__main__":
    result = unittest.main(argv=["test_asset_config"], exit=False).result
    sys.exit(not result.wasSuccessful())
