"""Tests for asset_config.py, and for the old look in style.json against docs/style-old.md.
test_daylight.py has the new look.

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
import looks  # noqa: E402

STYLE = json.loads(config.STYLE.read_text(encoding="utf-8"))
MANIFEST = json.loads(config.MANIFEST.read_text(encoding="utf-8"))
STYLE_DOC = (config.REPO / "docs" / "style-old.md").read_text(encoding="utf-8")


def section(title, level="##"):
    return re.search(rf"^{level} {title}.*?\n(.*?)(?=^##+ |\Z)", STYLE_DOC, re.S | re.M)[1]


def rows(title, level="##"):
    lines = [l for l in section(title, level).splitlines() if l.startswith("|")][2:]
    return [[cell.strip() for cell in line.strip("|").split("|")] for line in lines]


class RealFiles(unittest.TestCase):
    def test_load(self):
        _, manifest = config.load()
        config.require_blender(manifest)
        self.assertEqual(len(manifest["assets"]), 178)

    def test_only_the_glass_of_the_button_is_glass(self):
        glass = config.material_values(STYLE, "glass_flat_whole")
        self.assertEqual(config.material_values(STYLE, "mech_button_01", "glass"), glass)
        for name, part in (("mech_button_01", "sign"), ("mech_button_01", ""),
                           ("mech_door_01", "half_left"), ("mech_rods_01", "rod_0")):
            values = config.material_values(STYLE, name, part)
            self.assertEqual(values["colour"], STYLE["mechanical"][name.split("_")[1]]["colour"])
            self.assertEqual(values["opacity"], 1)

    def test_worlds_match_doc(self):
        doc = {key: [name, main, dark, accent, shape, props.split(", "), mood]
               for key, name, main, dark, accent, shape, props, mood
               in rows("Walled well, until the open kits replace it")}
        fields = ("name", "main", "dark", "accent", "wallShape", "props", "mood")
        ours = {key: [w[f] for f in fields] for key, w in STYLE["worlds"].items()}
        self.assertEqual(len(doc), 24)
        self.assertEqual(doc, ours)

    def test_open_worlds_match_doc(self):
        worlds = STYLE["openWorlds"]["worlds"]

        def ours(*fields):
            return [[key, *(", ".join(w[f]) if isinstance(w[f], list) else w[f] for f in fields)]
                    for key, w in worlds.items()]
        self.assertEqual(rows("Worlds"), ours("name", "hour", "place", "ground", "landmarks",
                                              "silhouette"))
        self.assertEqual(rows("Light of each world", "###"),
                         ours("glows", "light", "secondGlows", "second", "groundColour",
                              "groundColour2", "haze"))
        self.assertEqual(rows("What glows, and how large", "###"), [
            [key, *("; ".join(f"{p['part']} ({p['on']}, {p['width']} m, "
                              f"{'small' if looks.is_small(STYLE, p) else 'large'})"
                              for p in w["glowParts"] if p["light"] == light)
                    for light in ("light", "second"))] for key, w in worlds.items()])
        near = {key: [n for n in ("light", "second") if looks.near_gem(STYLE, w[n])]
                for key, w in worlds.items()}
        only = [", ".join(key for key in near if near[key] == names)
                for names in (["light"], ["second"], ["light", "second"])]
        self.assertIn("The main light is near in {}, the second light in {}, and both in {}."
                      .format(*only), STYLE_DOC)
        self.assertEqual(rows("Frames and props", "###"), ours("frame", "hangs", "props"))
        self.assertEqual(rows("Buttons and letters", "###"),
                         [[key, w["letters"], w["button"]["shape"]] for key, w in worlds.items()])
        self.assertEqual(rows("Six rooms of one world", "###"), [
            [r["name"], f"{r['glow']:.0%}", f"{r['second']:.0%}",
             ", ".join(map(str, r["landmarks"])), str(r["halos"]), str(r["points"]),
             f"{r['props']:.0%}"] for r in STYLE["openWorlds"]["rooms"]])

    def test_names_match_the_levels(self):
        levels = (config.REPO / "docs" / "levels.md").read_text(encoding="utf-8")
        names = re.findall(r"^\| (w\d\d) \| ([^|]+) \|", levels, re.M)
        ours = [(key, w["name"]) for key, w in STYLE["worlds"].items()]
        self.assertEqual([row for row in names if row[0] != config.ENDLESS], ours)

    def test_glass_gems_and_items_match_doc(self):
        glass, gems, items = STYLE["glass"], STYLE["gems"], STYLE["items"]

        def pane(g):
            edge = f", edges {g['edgeColour']}" if "edgeColour" in g else ""
            layers = f", in {g['layers']} layers" if "layers" in g else ""
            return [f"{g['colour']} at {g['opacity'] * 100:.0f}% opacity{edge}",
                    f"{g['thicknessM']} m thick{layers}"]
        powers = [items[p] for p in ("feather", "burst", "rain")]
        ours = [
            ["Glass", *pane(glass["glass"])],
            ["Thick glass", *pane(glass["thick"])],
            ["Frosted glass", *pane(glass["frosted"])],
            ["Iris glass", *pane(glass["iris"])],
            ["Linked glass", *pane(glass["linked"])],
            ["Heart glass", *pane(glass["heart"])],
            *[[f"{g.capitalize()} gem", gems[g]["colour"], gems[g]["shape"]] for g in gems],
            ["Ball", f"{items['ball']['colour']}, {items['ball']['material']}",
             items["ball"]["shape"]],
            ["Feather / Burst / Rain", " / ".join(p["colour"] for p in powers),
             " / ".join(p["shape"] for p in powers)],
        ]
        self.assertEqual(rows("Glass and gems"), ours)

    def test_every_new_pane_has_its_own_entry(self):
        for kind in ("iris", "linked", "heart"):
            values = config.material_values(STYLE, f"glass_{kind}_break_01")
            self.assertEqual((values["colour"], values["opacity"]),
                             (STYLE["glass"][kind]["colour"], STYLE["glass"][kind]["opacity"]))

    def test_the_heart_pane_has_the_light_of_its_world_and_hides_nothing(self):
        """Its colour lies behind the star gem before it, and behind balls and power-ups."""
        heart, world = STYLE["glass"]["heart"], STYLE["openWorlds"]["worlds"]["w12"]
        self.assertEqual(heart["colour"], world["light"])
        limits = STYLE["openWorlds"]["standOut"]
        for ground in ("groundColour", "groundColour2"):
            seen = config.colours.between(world[ground], heart["colour"], heart["opacity"])
            for group, limit in (("gems", limits["gems"]), ("items", limits["powerUps"])):
                for name, thing in STYLE[group].items():
                    self.assertGreater(config.colours.distance(seen, thing["colour"]), limit, name)

    def test_door_button_and_rods_match_doc(self):
        parts = [STYLE["mechanical"][key] for key in ("door", "button", "rods")]
        self.assertEqual([(*re.findall("#[0-9A-F]{6}", colour), shape)
                          for _, colour, shape in rows("Door, button and rods, same in every world")],
                         [(part["colour"], part["shape"]) for part in parts])

    def test_text_rules_match_doc(self):
        look = [l[2:] for l in section("Look").splitlines() if l.startswith("- ")]
        self.assertEqual(look, STYLE["look"]["rules"])
        old = section("Walled well, until the open kits replace it")
        self.assertIn(f"starts beyond {STYLE['fog']['startBeyondM']} m", old)
        self.assertIn(f"at {STYLE['fog']['brightness']:.0%} of its brightness", old)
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
            del data["assets"][1][field]
        else:
            data["assets"][1][field] = value
        self.fails(message, manifest=data)

    def test_style(self):
        self.style("worlds.w07.main", "#DCEFF", "style.json: worlds.w07.main")
        self.style("worlds.w07.mood", None, "style.json: worlds.w07.mood: missing")
        self.style("worlds.w25", {}, "style.json: worlds.w25: unknown key")
        self.style("worlds.w03", None, "style.json: worlds.w03: missing")
        self.style("glass.thick.opacity", "40%", "style.json: glass.thick.opacity")
        self.style("glass.linked", None, "style.json: glass.linked: missing")
        self.style("glass.iris.thicknessM", 0.06, "glass.iris.thicknessM: is 0.06, but flat glass")
        self.style("glass.linked.thicknessM", 0.1, "glass.linked.thicknessM: is 0.1, but flat")
        self.style("glass.heart.layers", None, "style.json: glass.heart.layers: missing")
        self.style("glass.heart.layers", 3, "glass.heart.layers: is 3, but paneHits.heart")
        self.style("sharedSizes.gemRadiusM", None, "style.json: sharedSizes.gemRadiusM: missing")
        self.style("sharedSizes.powerUpRadiusM", None, "sharedSizes.powerUpRadiusM: missing")
        self.style("sharedSizes.powerUpRadiusM.value", 0.5, "sharedSizes.powerUpRadiusM.value: is 0.5")
        self.style("mechanical.rods", None, "style.json: mechanical.rods: missing")
        self.style("mechanical.door.colour", "grey", "style.json: mechanical.door.colour")
        self.style("fog.startBeyondM", True, "style.json: fog.startBeyondM")
        self.style("fog.brightness", 1.5, "style.json: fog.brightness")

    def test_a_door_that_hides_what_is_in_front_of_it(self):
        path, before = "mechanical.door.colour", "style.json: mechanical.door.colour: "
        self.style(path, "#95A0AE", before + "glass is only")  # The rejected one.
        self.style(path, "#3F8468", before + "jade is only")
        self.style(path, "#7A6FA8", before + "rain is only")
        self.style("openWorlds.standOut.ball", 0.33, before + "ball is only")

    def test_stale_rim_list(self):
        self.style("worlds.w02.gemsNeedingRim", [], "style.json: worlds.w02.gemsNeedingRim")

    def test_worlds_that_are_alike(self):
        worlds = STYLE["worlds"]
        for key in ("name", "wallShape", "endlessName"):
            self.style(f"worlds.w20.{key}", worlds["w03"][key].upper(),
                       f"worlds.w20.{key}: the same as in w03")
        self.style("worlds.w20.props", ["Stars", "a", "b"], "worlds.w20.props: w06 has ['stars']")
        self.style("worlds.w02.props", ["Rings", "pebbles", "b"], "worlds.w02.props: w01 has")
        self.style("worlds.w18.main", worlds["w10"]["main"], "worlds.w18.main: only 0.000 from w10")
        self.style("worlds.w20.family", "loud", "worlds.w20.family: must be one of")

    def test_things_that_do_not_stand_out(self):
        # A light green, far from every other world, that hides the jade gem.
        data = copy.deepcopy(STYLE)
        data["worlds"]["w20"]["main"] = config.colours.from_oklch(0.88, 0.165, 142)
        data["worlds"]["w20"]["gemsNeedingRim"] = []
        self.fails("worlds.w20.main: jade is only", style=data)
        self.style("standOut.gems", 0.2, "worlds.w01.main: jade is only")
        self.style("standOut.ball", None, "standOut.ball: missing")

    def test_screens(self):
        self.style("worlds.w07.screen.text", "#808080", "worlds.w07.screen.text: is #808080")
        self.style("worlds.w07.screen.edge", None, "worlds.w07.screen.edge: missing")
        self.style("worlds.w07.screen.glow", "#FFFFFF", "worlds.w07.screen.glow: unknown key")
        self.style("worlds.w07.accent", "#FF0000", "worlds.w07.screen.button: is")
        self.style("screens.leastContrast", 9, "screen.text: contrast")
        self.style("screens.panel", [], "screens.panel: expected 3 entries")
        self.style("screens.text.from", "wall", "screens.text[0]: from: must be")

    def test_open_worlds(self):
        worlds = "openWorlds.worlds"
        self.style(f"{worlds}.w09", None, f"{worlds}.w09: missing")
        self.style(f"{worlds}.w05.haze", "#FFB000", f"{worlds}.w05: ")
        self.style(f"{worlds}.w12.glows", "jellyfish", f"{worlds}.w12.glows: the same as in w11")
        self.style(f"{worlds}.w12.light", STYLE["openWorlds"]["worlds"]["w11"]["light"],
                   f"{worlds}.w12.light: only 0.000 from w11")
        self.style(f"{worlds}.w04.letters", STYLE["openWorlds"]["worlds"]["w03"]["letters"],
                   f"{worlds}.w04.letters: the same as in w03")
        self.style(f"{worlds}.w07.props", ["a"], f"{worlds}.w07.props: needs 3 to 5")
        self.style(f"{worlds}.w07.button.outline", [[-1, 1], [0, -1], [1, 1]], "text box sticks")
        self.style("openWorlds.glow.largeLight", 0.75, "is only")
        self.style("openWorlds.glow.nearGem", 0.02, "is only")
        self.style("openWorlds.glow.haloPeak", [0.8, 0.5], "haloPeak: must be two rising")
        self.style("openWorlds.glow.smallWidth.near", 0.1, "needs a small part in the main light")
        self.style(f"{worlds}.w02.glowParts", [], "needs a part for each")
        self.style("openWorlds.screens.playOpacity", 0.6, "contrast of")
        self.style("openWorlds.rooms", [], "openWorlds.rooms: expected 6")

    def test_endless(self):
        self.style("endless.accentLight", [0.9, 0.8], "endless.accentLight: must be two rising")
        self.style("endless.kitSteps", [5, 6], "endless.kitSteps: 6 would leave out kits")
        self.style("endless.names.deep", ["Rust"], "endless.names.deep: expected 8 entries")
        self.style("endless.bands.deep", None, "endless.bands.deep: missing")
        self.style("endless.tries", 1.5, "endless.tries: wrong type")
        self.style("endless.zones", [{"about": "x"}], "endless.zones[0]: hue: missing")

    def test_ornaments(self):
        path, square = "ornaments.w05.polygons", [[0, 0], [1, 0], [1, 1]]
        self.style("ornaments.w05", None, "ornaments.w05: missing")
        self.style(path, [["red", square]], "ornaments.w05.polygons[0]: tone 'red'")
        self.style(path, [["light", [[0, 0], [2, 0], [1, 1]]]], "[0]: needs 3 or more points")
        self.style(path, [["light", [[0, 0], [1, 0], [0.5, 0]]]], "[0]: has no area")
        self.style(path, [["light", square]] * 60, "polygons: has 180 corners")

    def test_shared_size_drift(self):
        self.style("sharedSizes.shaftRadiusM.value", 3.5, "sharedSizes.shaftRadiusM.value")

    def test_manifest_fields(self):
        first = MANIFEST["assets"][0]
        self.asset("name", first["name"], "name: duplicate of assets[0]")
        self.asset("seed", first["seed"], "seed: duplicate of assets[0]")
        self.asset("args", first["args"], "script and args: duplicate of assets[0]")
        self.asset("name", "w25_wall_01", "name: unknown world key 'w25'")
        self.asset("args", ["--world", "w00"], "args: unknown world key 'w00'")
        self.asset("args", ["--world", "w01", "--variant", "9"], "args: --variant must be '2'")
        self.asset("args", ["--world", "w05", "--variant", "2", "x"], "args: --world must be 'w01'")
        self.asset("args", ["--world", "w01", "--variant"], "args: --variant must be '2'")
        self.asset("seed", None, "seed: missing")
        self.asset("status", "done", "status: 'done'")
        self.asset("outputs", ["x.glb"], "outputs: expected")
        self.asset("script", "wall.py", "script: 'wall.py'")

    def test_manifest_of_a_kit(self):
        index = next(n for n, a in enumerate(MANIFEST["assets"]) if a["name"] == "w02_mark_01")
        for args, message in ((["--world", "w02", "--part", "mark_09"], "--part must be 'mark_01'"),
                              (["--world", "w03", "--part", "mark_01"], "--world must be 'w02'")):
            data = copy.deepcopy(MANIFEST)
            data["assets"][index]["args"] = args
            self.fails(message, manifest=data)

    def test_colours_of_a_kit(self):
        path = "openWorlds.worlds.w02"
        own = STYLE["openWorlds"]["worlds"]["w02"]["kitColours"]
        self.style(f"{path}.kitColours", None, f"{path}.kitColours")
        self.style(f"{path}.kitColours.near", own["near"][:2], "kitColours.near: needs 3 colours")
        self.style(f"{path}.kitColours.near", [*own["near"][:2], "brown"], "is not a #RRGGBB colour")
        self.style(f"{path}.kitColours.ground", [*own["ground"][:2], STYLE["gems"]["jade"]["colour"]],
                   "glass is only 0.355 from colour 2")
        self.style(f"{path}.landmarks", STYLE["openWorlds"]["worlds"]["w02"]["landmarks"][:2],
                   "landmarks and props, but lib/kits has")

    def test_wrong_counts(self):
        for name in ("w01_wall_03", "w01_prop_02", "w02_mark_03", "w02_home_01", "w02_kit",
                     "music_w13", "ui_pause_01", "sfx_break_04"):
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
