"""Tests for `daylight` in style.json: against docs/style.md, and that broken copies are refused.

    python3 tools/assets/lib/test_daylight.py
"""

import copy
import json
import re
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import asset_config as config  # noqa: E402
import colours  # noqa: E402
import daylight  # noqa: E402

STYLE = json.loads(config.STYLE.read_text(encoding="utf-8"))
DAY = STYLE["daylight"]
WORLDS = DAY["worlds"]
DOC = (config.REPO / "docs" / "style.md").read_text(encoding="utf-8")


def rows(title):
    text = re.search(rf"^##+ {title}\n(.*?)(?=^##+ |\Z)", DOC, re.S | re.M)[1]
    lines = [line for line in text.splitlines() if line.startswith("|")][2:]
    return [[cell.strip() for cell in line.strip("|").split("|")] for line in lines]


def side(degrees):
    return "ahead" if not degrees else f"{abs(degrees)}° {'right' if degrees > 0 else 'left'}"


class AgainstTheDoc(unittest.TestCase):
    def test_places(self):
        self.assertEqual(rows("The 24 places"), [
            [key, w["place"], w["hour"], w["weather"]["look"], w["view"], f"{w['slope']}°"]
            for key, w in WORLDS.items()])

    def test_light(self):
        self.assertEqual(rows("Sky, sun and haze"), [
            [key, w["finish"], ", ".join(w["sky"].values()), w["sun"]["is"],
             f"{side(w['sun']['azimuth'])}, {w['sun']['elevation']}° high", w["sun"]["colour"],
             f"{w['sun']['strength']:.0%}", w["haze"]["colour"],
             f"{w['haze']['start']} m, {w['haze']['end']} m", w["shadow"]] for key, w in WORLDS.items()])

    def test_land(self):
        self.assertEqual(rows("Land"), [
            [key, ", ".join(f"{one['what']} {one['colour']}" for one in w["land"]),
             f"{w['landBelow']} m", w["farLand"]] for key, w in WORLDS.items()])

    def test_weather(self):
        def cells(now):
            if now["kind"] == "none":
                return ["none", *[""] * 6]
            return [now["kind"], str(now["amount"]), f"{now['speed']} m/s", f"{now['direction']}°",
                    f"{now['size']} m", f"{now['opacity']:.0%}", now["colour"]]
        self.assertEqual(rows("Weather in numbers"),
                         [[key, *cells(w["weather"])] for key, w in WORLDS.items()])

    def test_what_stands_there(self):
        self.assertEqual(rows("What stands there"), [
            [key, ", ".join(w["landmarks"]), ", ".join(w["props"]), "; ".join(w["holders"])]
            for key, w in WORLDS.items()])

    def test_smallest_distances(self):
        least = {}
        for key, world in WORLDS.items():
            for name, (_, value, what) in daylight.stand_out(STYLE, world).items():
                least[name] = min(least.get(name, (9,)), (value, key, what.lower()))
        self.assertEqual([[row[0].lower(), row[2]] for row in rows("Contrast limits")],
                         [[name, f"{value:.3f} ({key}, {what})"]
                          for name, (value, key, what) in least.items()])

    def test_colours_of_play(self):
        text = " ".join(" ".join(row) for row in rows("Things of play"))
        play = DAY["play"]
        for colour in re.findall("#[0-9A-F]{6}", json.dumps(play)):
            self.assertIn(colour, text)
        self.assertIn(f"{play['glass']['darkLineM']} m wide", text)
        self.assertIn(f"{play['glass']['lineM']} m wide", text)

    def test_mixes_for_endless(self):
        good = sum(not daylight.too_faint(STYLE, {**sky, "land": land["land"]})
                   for land in WORLDS.values() for sky in WORLDS.values() if land is not sky)
        self.assertIn(f"{good} of the {24 * 23} mixes", DOC)


class Limits(unittest.TestCase):
    def test_old_look_keeps_its_keys(self):
        for key in ("worlds", "openWorlds", "fog", "standOut", "screens", "endless", "gemRim", "look"):
            self.assertIn(key, STYLE)

    def test_two_tones_are_clear_on_every_grey(self):
        """The reason for a dark line beside the white one: one tone alone fails somewhere."""
        glass, limits = DAY["play"]["glass"], DAY["limits"]
        greys = [f"#{v:02X}{v:02X}{v:02X}" for v in range(0, 256, 5)]
        pair = [max(colours.distance(glass[k], grey) for k in ("line", "darkLine")) for grey in greys]
        self.assertGreater(min(pair), 0.38)
        self.assertLess(colours.distance(glass["line"], WORLDS["w01"]["land"][0]["colour"]),
                        limits["glass"])
        self.assertGreater(colours.distance(glass["darkLine"], WORLDS["w01"]["land"][0]["colour"]), 0.7)

    def test_sun(self):
        world = copy.deepcopy(WORLDS["w01"])
        world["slope"], world["sun"] = 5, {"azimuth": 0, "elevation": 10}
        self.assertAlmostEqual(daylight.sun_from_middle(world), 15)
        world["sun"] = {"azimuth": 90, "elevation": 0}
        self.assertAlmostEqual(daylight.sun_from_middle(world), 90)


class BrokenCopies(unittest.TestCase):
    def refused(self, path, value, message):
        style = copy.deepcopy(STYLE)
        *parents, last = [int(p) if p.isdigit() else p for p in path.split(".")]
        target = style["daylight"]
        for key in parents:
            target = target[key]
        if value is None:
            del target[last]
        else:
            target[last] = value
        with self.assertRaises(config.ConfigError) as caught:
            config.check_style(style)
        self.assertIn(message, str(caught.exception))

    def test_neighbours_that_are_alike(self):
        for name in ("placeKind", "hourKind", "viewKind"):
            self.refused(f"worlds.w05.{name}", WORLDS["w04"][name], f"worlds.w05.{name}")
        self.refused("worlds.w08.weather.kind", "mist", "worlds.w09.weather.kind: the same as in w08")
        self.refused("worlds.w20.place", WORLDS["w03"]["place"], "the same as in w03")

    def test_missing_and_wrong_values(self):
        self.refused("worlds.w09", None, "worlds.w09: missing")
        self.refused("worlds.w09.slope", 11, "must be 0 to 10")
        self.refused("worlds.w09.landBelow", 3, "must be 4 to 40")
        self.refused("worlds.w09.shadow", "blue", "not a #RRGGBB")
        self.refused("worlds.w09.sun.azimuth", 200, "must be -180 to 180")
        self.refused("worlds.w09.sun.azimuth", 5, "degrees from the middle")
        self.refused("worlds.w09.haze.end", 10, "further away than start")
        self.refused("worlds.w09.land.2.colour", "red", "not a #RRGGBB")
        self.refused("worlds.w09.land", [], "expected 4 entries")
        self.refused("worlds.w09.holders", ["a", "b"], "needs 3 to 3")
        self.refused("worlds.w09.viewKind", "down", "must be one of")
        self.refused("worlds.w09.finish", "dusk", "must be one of")

    def test_weather(self):
        self.refused("worlds.w10.weather.amount", 500, "must be 0 to 160")
        self.refused("worlds.w10.weather.amount", 0, "must be 0 for none")
        self.refused("worlds.w10.weather.kind", "hail", "must be one of")
        self.refused("worlds.w09.weather.opacity", 0.5, "mostVeil")

    def test_things_that_do_not_stand_out(self):
        self.refused("worlds.w22.land.0.colour", "#2FB888", "worlds.w22: jade is only")
        self.refused("worlds.w19.haze.colour", "#F0B040", "worlds.w19: amber is only")
        self.refused("play.glass.darkLine", "#8090A0", "glass is only")
        self.refused("play.ball.dark", "#C0C8D0", "ball is only")
        self.refused("play.freeBall.dark", "#1B2733", "from that of a paid ball")
        self.refused("play.rim.day", "#808080", "is only")
        self.refused("play.ball.darkShare", 0.1, "0.25 to 0.75")


if __name__ == "__main__":
    unittest.main()
