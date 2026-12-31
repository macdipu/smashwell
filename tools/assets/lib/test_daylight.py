"""Tests for `daylight` in style.json: against docs/style.md, and that broken copies are refused.

    python3 tools/assets/lib/test_daylight.py
"""

import copy
import json
import re
import sys
import unittest
from pathlib import Path
from unittest import mock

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

    def land(self, one):
        less = f" (at most {one['lighter']:.0%} lighter)" if "lighter" in one else ""
        return f"{one['what']} {one['colour']}{less}"

    def test_land(self):
        self.assertEqual(rows("Land"), [
            [key, ", ".join(self.land(one) for one in w["land"]),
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

    def limit(self, name):
        limits = DAY["limits"]
        if name in STYLE["gems"]:
            return f"{limits['gems']}, and a rim wherever it is under {limits['rimBelow']}"
        return str(limits[{"free ball": "freeBall"}.get(name, name if name in limits else "powerUps")])

    def test_limits_in_words(self):
        limits = DAY["limits"]
        for text in (f"the body is at least {limits['gems']} from everything behind it. Wherever it is "
                     f"under {limits['rimBelow']}, the gem has a rim that is at least {limits['rim']} away",
                     f"a lower one, {limits['glassInPicture']}, because",
                     f"at most {limits['mostHidden']:.0%} of a rim behind it",
                     f"differ by at least {limits['paidFromFree']} in their dark tones",
                     f"up to {limits['landLighter']:.0%} lighter or {limits['landDarker']:.0%} darker"):
            self.assertIn(text, DOC)

    def test_measured_picture_keeps_the_limits(self):
        found = rows("Measured in the picture")
        self.assertEqual(len(found), 13)
        limits, table = DAY["limits"], {row[0]: row[2:] for row in found}
        for name, least, *values in found:
            thing, _, part = name.lower().partition(", ")
            wanted = (limits["glassInPicture"] if "glass" in thing else
                      limits["rim" if part == "rim" else "gems"] if thing in STYLE["gems"] else
                      float(self.limit(thing)))
            self.assertEqual(float(least), wanted, name)
            self.assertEqual(len(values), 4)
            for n, value in enumerate(values):
                body = table.get(name.replace("rim", "body"), values)[n]
                if not value or (thing in STYLE["gems"] and part == "rim"
                                 and float(body) >= limits["rimBelow"]):
                    continue
                self.assertGreaterEqual(float(value), wanted, name)

    def test_smallest_distances(self):
        least = {}
        for key, world in WORLDS.items():
            for name, (_, value, what) in daylight.stand_out(STYLE, world).items():
                least[name] = min(least.get(name, (9,)), (value, key, what.lower()))
        self.assertEqual([[row[0].lower(), *row[1:]] for row in rows("Contrast limits")],
                         [[name, self.limit(name), f"{value:.3f} ({key}, {what})"]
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


    def test_tones(self):
        land = {"what": "Snow", "colour": "#808080"}
        tones = daylight.tones(STYLE, land)
        self.assertEqual((min(tones), max(tones), len(tones)), (-0.4, 0.4, 17))
        self.assertEqual((tones[-0.4], tones[0], tones[0.4]), ("#4D4D4D", "#808080", "#B3B3B3"))
        self.assertEqual(max(daylight.tones(STYLE, {**land, "lighter": 0.15})), 0.15)

    def test_every_allowed_tone_is_checked(self):
        """Without its own limit, a lighter tone of these 6 colours hides something."""
        narrowed = [(key, n) for key, w in WORLDS.items() for n, one in enumerate(w["land"])
                    if "lighter" in one]
        self.assertEqual([key for key, _ in narrowed], ["w06", "w12", "w17", "w20", "w23", "w24"])
        for key, n in narrowed:
            world = copy.deepcopy(WORLDS[key])
            world["land"][n]["lighter"] += daylight.TONE_STEP
            self.assertTrue(daylight.too_faint(STYLE, world), key)

    def test_rims(self):
        """By day all gems have one. By night only those that need it, and there it must be there."""
        by_night = {key: daylight.rims(STYLE, w) for key, w in WORLDS.items() if w["finish"] == "night"}
        self.assertEqual({key: gems for key, gems in by_night.items() if gems},
                         {"w12": ["star"], "w23": ["jade"]})
        self.assertEqual(daylight.rims(STYLE, WORLDS["w17"]), ["amber", "jade", "star"])
        with mock.patch.object(daylight, "rims", lambda *_: []):
            for key, name in (("w12", "star"), ("w23", "jade"), ("w17", "amber")):
                self.assertIn(f"the rim of {name}",
                              [fault[0] for fault in daylight.too_faint(STYLE, WORLDS[key])])

    def test_gem_near_what_is_behind_needs_a_clear_rim(self):
        """A body at 0.1 to 0.15 is not enough: before something dark, a dark rim cannot be seen."""
        gem = STYLE["gems"]["jade"]["colour"]
        near = next(tone for tone in (colours.between(gem, "#06101A", n / 100) for n in range(100))
                    if 0.11 < colours.distance(gem, tone) < 0.14)
        style = copy.deepcopy(STYLE)
        style["daylight"]["play"]["rim"]["day"] = colours.between(near, "#000000", 0.2)
        world = copy.deepcopy(WORLDS["w01"])
        world["land"] = [{"what": "Near", "colour": near, "lighter": 0}]
        style["daylight"]["limits"]["landDarker"] = 0
        self.assertIn("the rim of jade", [fault[0] for fault in daylight.too_faint(style, world)])

    def test_picture(self):
        limits = DAY["limits"]

        def faults(group, clear=1.0, body=1.0, rim=1.0):
            return daylight.picture_faults(limits, {"thing": {"group": group, "clear": clear,
                                                              "body": body, "rim": rim}})
        for group in ("glassInPicture", "ball", "freeBall", "powerUps"):
            self.assertEqual(faults(group, clear=limits[group]), [])
            self.assertEqual(len(faults(group, clear=limits[group] - 0.001)), 1)
            self.assertEqual(len(faults(group, clear=float("nan"))), 1)
        for share, count in ((limits["mostHidden"], 0), (limits["mostHidden"] + 0.01, 1)):
            rim = {"group": "glassInPicture", "clear": 1.0, "hidden": share}
            self.assertEqual(len(daylight.picture_faults(limits, {"glass": rim})), count)
        self.assertEqual(faults("gems", body=0.11, rim=0.35), [])  # Amber before the straw of w17.
        self.assertEqual(faults("gems", body=0.15, rim=0.0), [])
        self.assertEqual(len(faults("gems", body=0.149, rim=0.34)), 1)
        self.assertEqual(len(faults("gems", body=0.099, rim=0.9)), 1)


class BrokenCopies(unittest.TestCase):
    def test_limits_that_check_nothing(self):
        for name in daylight.LEAST:
            self.refused(f"limits.{name}", 0.001, f"limits.{name}: must be at least")
        self.refused("limits.mostHidden", 0.9, "must be 0 to 0.2")
        self.refused("limits.gemsWithRim", 0.001, "gemsWithRim")
        self.refused("limits.landLighter", 0.03, "in steps of")
        self.refused("limits.landDarker", 0.9, "must be 0 to 0.5")
        self.refused("worlds.w17.land.0.lighter", 0.4, "worlds.w17: amber is only")
        self.refused("worlds.w17.land.0.lighter", None, "worlds.w17: amber is only")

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
    result = unittest.main(argv=["test_daylight"], exit=False).result
    sys.exit(not result.wasSuccessful())
