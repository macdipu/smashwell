"""The open worlds by day and night: what can be behind the things of play, and whether glass, gems,
balls and power-ups stand out before it. Plain Python. The values are `daylight` in style.json, and
docs/style.md says them in words.

    python3 tools/assets/lib/daylight.py

prints the smallest distance of each thing in each world.
"""

import functools
import json
import math
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from colours import between, hexed, oklab, rgb  # noqa: E402

FINISHES = ("day", "night")
WEATHER = ("none", "snow", "rain", "ash", "sand", "spray", "pollen", "petals", "bubbles", "mist",
           "clouds", "lightning")
VIEWS = ("over", "between", "low", "beside", "through", "towards", "under", "around")
DIFFERENT = ("placeKind", "hourKind", "viewKind")  # And the kind of weather.
HAZED = (0, 0.25, 0.5, 0.75)  # How much of the haze lies over land, from near to far.
TONE_STEP = 0.05  # The tones of land that are looked at, from the darkest to the lightest allowed.
# No limit may be set lower than this, or the check would say yes to everything.
LEAST = {"glass": 0.35, "gems": 0.1, "rimBelow": 0.15, "rim": 0.3, "powerUps": 0.2, "ball": 0.25,
         "freeBall": 0.25, "paidFromFree": 0.12, "glassInPicture": 0.2, "sunFromMiddle": 10,
         "leastBelow": 3.5}


_lab = functools.lru_cache(maxsize=None)(lambda colour: oklab(rgb(colour)))


def distance(first, second):
    """As in colours.py, but it remembers colours, because here the same ones come very often."""
    return math.dist(_lab(first), _lab(second))


def in_shadow(colour, shadow):
    """Land where no sun falls: its colour times that of the shadow."""
    return hexed(a * b for a, b in zip(rgb(colour), rgb(shadow)))


def tones(style, land):
    """{how much lighter or darker: colour} of all tones that a model may give this land."""
    limits = style["daylight"]["limits"]
    lighter = land.get("lighter", limits["landLighter"])
    steps = [round(TONE_STEP * n, 2) for n in range(-round(limits["landDarker"] / TONE_STEP),
                                                    round(lighter / TONE_STEP) + 1)]
    own = rgb(land["colour"])
    return {step: hexed(v * (1 + step) for v in own) for step in sorted(steps, key=abs)}


def behind(style, world):
    """{what it is: colour} of every large area that a thing of play can be in front of."""
    sky, haze = world["sky"], world["haze"]["colour"]
    found = {f"sky, {name}": colour for name, colour in sky.items()}
    found["sky, upper half"] = between(sky["top"], sky["middle"], 0.5)
    found["sky, lower half"] = between(sky["middle"], sky["horizon"], 0.5)
    found["haze"] = haze
    for land in world["land"]:
        for step, tone in tones(style, land).items():
            change = f" {abs(step):.0%} {'lighter' if step > 0 else 'darker'}" if step else ""
            own, shaded = land["what"] + change, in_shadow(tone, world["shadow"])
            for name, colour in ((own, tone), (f"{own} in shadow", shaded)):
                for share in HAZED:
                    found[f"{name}, {share:.0%} haze" if share else name] = between(colour, haze, share)
    return found


def things(style, world):
    """{name: (group in limits, its colours)}. A thing with two colours always shows both, side by
    side, so the one that differs more counts."""
    play = style["daylight"]["play"]
    rim = play["rim"][world["finish"]]
    return {"glass": ("glass", (play["glass"]["line"], play["glass"]["darkLine"])),
            "ball": ("ball", (play["ball"]["bright"], play["ball"]["dark"])),
            "free ball": ("freeBall", (play["freeBall"]["bright"], play["freeBall"]["dark"])),
            **{name: ("gems", (gem["colour"],)) for name, gem in style["gems"].items()},
            **{name: ("powerUps", (item["colour"], rim))
               for name, item in style["items"].items() if name != "ball"}}


def stand_out(style, world):
    """{name: (group, smallest distance in OKLab, what is behind it there)}"""
    areas = behind(style, world)
    return {name: (group, *min((max(distance(own, colour) for own in colours), what)
                               for what, colour in areas.items()))
            for name, (group, colours) in things(style, world).items()}


def rims(style, world):
    """The gems that have a rim: by day all, so that they look alike in all day worlds. By night only
    those that come nearer than `rimBelow` to something behind them."""
    if world["finish"] == "day":
        return list(style["gems"])
    found, below = stand_out(style, world), style["daylight"]["limits"]["rimBelow"]
    return [gem for gem in style["gems"] if found[gem][1] < below]


def too_faint(style, world):
    """[(name, distance, limit, what is behind it)] of all that breaks a limit.

    The rule for gems: the body is at least `gems` from everything behind it. Wherever it is under
    `rimBelow`, the gem has a rim that is at least `rim` away."""
    limits, areas = style["daylight"]["limits"], behind(style, world)
    faint = [(name, value, limits[group], what)
             for name, (group, value, what) in stand_out(style, world).items() if value < limits[group]]
    rimmed, rim = rims(style, world), style["daylight"]["play"]["rim"][world["finish"]]
    for name, gem in style["gems"].items():
        near = [(distance(rim, colour) if name in rimmed else 0.0, what)
                for what, colour in areas.items() if distance(gem["colour"], colour) < limits["rimBelow"]]
        if near and min(near)[0] < limits["rim"]:
            faint.append((f"the rim of {name}", min(near)[0], limits["rim"], min(near)[1]))
    return faint


def picture_faults(limits, measured):
    """What is too faint in a finished picture, as texts. `measured` is {name: {group, clear, body, rim}}:
    `clear` is the distance that counts for glass, balls and power-ups. Gems have `body` and `rim`, by
    the same rule as in too_faint(). Glass has `hidden`, the share of its rim that the edges of a
    broken pane in front of it cover."""
    faults = []

    def least(name, what, value, limit):
        if not value >= limit:  # So that "not a number" is a fault too.
            faults.append(f"{name}: {what} {value:.3f}, at least {limit}")
    for name, now in measured.items():
        if now["group"] == "gems":
            least(name, "body", now["body"], limits["gems"])
            if not now["body"] >= limits["rimBelow"]:
                least(name, "rim", now["rim"], limits["rim"])
        else:
            least(name, now["group"], now["clear"], limits[now["group"]])
        if now.get("hidden", 0) > limits["mostHidden"]:
            faults.append(f"{name}: {now['hidden']:.0%} of the rim hidden, "
                          f"at most {limits['mostHidden']:.0%}")
    return faults


def sun_from_middle(world):
    """Degrees between the sun and the middle of the picture, where the far gems are."""
    side, up = (math.radians(world["sun"][key]) for key in ("azimuth", "elevation"))
    down = math.radians(world["slope"])
    ahead = math.cos(up) * math.cos(side) * math.cos(down) - math.sin(up) * math.sin(down)
    return math.degrees(math.acos(max(-1.0, min(1.0, ahead))))


# --- Checks for the loader -------------------------------------------------------

def check(f, worlds):
    """`f` is the _Fields of asset_config.py: its errors name the file and the field."""
    top = "daylight"
    f.keys(top, ["about", "limits", "play", "weather", "worlds"])
    f.text(f"{top}.about")
    f.keys(f"{top}.limits", ["about", *LEAST, "landLighter", "landDarker", "mostSlope", "mostHidden"])
    f.text(f"{top}.limits.about")
    for name, least in LEAST.items():
        if f.positive(f"{top}.limits.{name}") < least:
            f.fail(f"{top}.limits.{name}", f"must be at least {least}, or it checks nothing")
    f.positive(f"{top}.limits.mostSlope")
    _number(f, f"{top}.limits.mostHidden", 0, 0.2)
    for name in ("landLighter", "landDarker"):
        _tone(f, f"{top}.limits.{name}", f.get(f"{top}.limits.{name}", (int, float)))
    _check_play(f, f"{top}.play")
    f.keys(f"{top}.weather", ["about", "mostPieces", "lowShare", "mediumShare", "freeAroundWayM",
                              "freeBeforeCameraM", "mostVeil", "leastFlashSeconds"])
    f.text(f"{top}.weather.about")
    for name in f.data[top]["weather"]:
        if name != "about":
            f.positive(f"{top}.weather.{name}")

    f.keys(f"{top}.worlds", worlds)
    texts = {}
    for number, key in enumerate(worlds):
        path = f"{top}.worlds.{key}"
        _check_world(f, path)
        world = f.data[top]["worlds"][key]
        for name in ("place", "hour", "view", "farLand"):
            text = world[name].lower()
            if (name, text) in texts:
                f.fail(f"{path}.{name}", f"the same as in {texts[name, text]}")
            texts[name, text] = key
        if number:
            before = f.data[top]["worlds"][worlds[number - 1]]
            for name in DIFFERENT:
                if world[name] == before[name]:
                    f.fail(f"{path}.{name}", f"{world[name]!r} is also in {worlds[number - 1]}")
            if world["weather"]["kind"] == before["weather"]["kind"]:
                f.fail(f"{path}.weather.kind", f"the same as in {worlds[number - 1]}")
        for name, value, limit, what in too_faint(f.data, world):
            f.fail(path, f"{name} is only {value:.3f} from {what}, at least {limit}")


def _check_play(f, path):
    f.keys(path, ["about", "glass", "ball", "freeBall", "rim"])
    f.text(f"{path}.about")
    f.keys(f"{path}.glass", ["line", "darkLine", "lineM", "darkLineM", "bodies"])
    for name in ("line", "darkLine"):
        f.colour(f"{path}.glass.{name}")
    for name in ("lineM", "darkLineM"):
        f.positive(f"{path}.glass.{name}")
    f.keys(f"{path}.glass.bodies", ["glass", "thick", "frosted"])
    for name in ("glass", "thick", "frosted"):
        body = f"{path}.glass.bodies.{name}"
        f.keys(body, ["colour", "opacity"])
        f.colour(f"{body}.colour")
        if f.positive(f"{body}.opacity") > 1:
            f.fail(f"{body}.opacity", "must be 1 or less")
    for ball in ("ball", "freeBall"):
        f.keys(f"{path}.{ball}", ["bright", "dark", "darkShare"])
        for name in ("bright", "dark"):
            f.colour(f"{path}.{ball}.{name}")
        if not 0.25 <= f.positive(f"{path}.{ball}.darkShare") <= 0.75:
            f.fail(f"{path}.{ball}.darkShare", "must be 0.25 to 0.75, so that both colours are seen")
    f.keys(f"{path}.rim", [*FINISHES, "widthM"])
    for finish in FINISHES:
        f.colour(f"{path}.rim.{finish}")
    f.positive(f"{path}.rim.widthM")
    play, limits = f.data["daylight"]["play"], f.data["daylight"]["limits"]
    apart = distance(play["ball"]["dark"], play["freeBall"]["dark"])
    if apart < limits["paidFromFree"]:
        f.fail(f"{path}.freeBall.dark", f"only {apart:.3f} from that of a paid ball, at least "
                                        f"{limits['paidFromFree']}")


def _number(f, path, least, most):
    value = f.get(path, (int, float))
    if not least <= value <= most:
        f.fail(path, f"is {value}, must be {least} to {most}")
    return value


def _tone(f, path, value):
    if not isinstance(value, (int, float)) or not 0 <= value <= 0.5 or (
            abs(value / TONE_STEP - round(value / TONE_STEP)) > 1e-6):
        f.fail(path, f"is {value!r}, must be 0 to 0.5 in steps of {TONE_STEP}")


def _check_world(f, path):
    limits, most = f.data["daylight"]["limits"], f.data["daylight"]["weather"]["mostPieces"]
    f.keys(path, ["finish", "place", "placeKind", "hour", "hourKind", "view", "viewKind", "slope",
                  "landBelow", "sun", "sky", "haze", "shadow", "land", "weather", "farLand",
                  "landmarks", "props", "holders"])
    for name, allowed in (("finish", FINISHES), ("viewKind", VIEWS)):
        if f.text(f"{path}.{name}") not in allowed:
            f.fail(f"{path}.{name}", f"must be one of {list(allowed)}")
    for name in ("place", "placeKind", "hour", "hourKind", "view", "farLand"):
        f.text(f"{path}.{name}")
    _number(f, f"{path}.slope", 0, limits["mostSlope"])
    _number(f, f"{path}.landBelow", limits["leastBelow"], 40)

    f.keys(f"{path}.sun", ["is", "azimuth", "elevation", "colour", "strength"])
    f.text(f"{path}.sun.is")
    f.colour(f"{path}.sun.colour")
    _number(f, f"{path}.sun.azimuth", -180, 180)
    _number(f, f"{path}.sun.elevation", 0, 90)
    _number(f, f"{path}.sun.strength", 0, 1)
    world = f.get(path, dict)
    f.keys(f"{path}.sky", ["top", "middle", "horizon"])
    for name in ("sky.top", "sky.middle", "sky.horizon", "haze.colour", "shadow"):
        f.colour(f"{path}.{name}")
    f.keys(f"{path}.haze", ["colour", "start", "end"])
    if not 0 < f.positive(f"{path}.haze.start") < f.positive(f"{path}.haze.end"):
        f.fail(f"{path}.haze.end", "must be further away than start")

    land = f.get(f"{path}.land", list)
    if len(land) != 4:
        f.fail(f"{path}.land", f"expected 4 entries, found {len(land)}")
    for number, one in enumerate(land):
        if not isinstance(one, dict) or set(one) - {"lighter"} != {"what", "colour"}:
            f.fail(f"{path}.land[{number}]", "needs what and colour, and may have lighter")
        _tone(f, f"{path}.land[{number}].lighter", one.get("lighter", 0))
        try:
            rgb(one["colour"])
        except (TypeError, ValueError):
            f.fail(f"{path}.land[{number}].colour", f"{one['colour']!r} is not a #RRGGBB colour")
    for name, least, count in (("landmarks", 3, 3), ("props", 3, 5), ("holders", 3, 3)):
        f.texts(f"{path}.{name}")
        if not least <= len(world[name]) <= count:
            f.fail(f"{path}.{name}", f"needs {least} to {count} entries")

    weather = f"{path}.weather"
    f.keys(weather, ["kind", "look", "amount", "speed", "direction", "size", "opacity", "colour"])
    f.text(f"{weather}.look")
    f.colour(f"{weather}.colour")
    if f.text(f"{weather}.kind") not in WEATHER:
        f.fail(f"{weather}.kind", f"must be one of {list(WEATHER)}")
    _number(f, f"{weather}.amount", 0, most)
    _number(f, f"{weather}.speed", 0, 20)
    _number(f, f"{weather}.direction", -180, 180)
    _number(f, f"{weather}.size", 0, 10)
    _number(f, f"{weather}.opacity", 0, 1)
    if (world["weather"]["kind"] == "none") != (world["weather"]["amount"] == 0):
        f.fail(f"{weather}.amount", "must be 0 for none, and only then")
    if world["weather"]["size"] > 1 and world["weather"]["opacity"] > (
            f.data["daylight"]["weather"]["mostVeil"]):
        f.fail(f"{weather}.opacity", "large pieces hide what is behind them, see mostVeil")
    # The covered sun of w12 stands over the heart. It is a dark disc, so it may be nearer.
    if world["hourKind"] != "eclipse" and sun_from_middle(world) < limits["sunFromMiddle"]:
        f.fail(f"{path}.sun", f"is {sun_from_middle(world):.0f} degrees from the middle of the "
                              f"picture, at least {limits['sunFromMiddle']}")


def main():
    style = json.loads((Path(__file__).resolve().parents[1] / "style.json").read_text("utf-8"))
    least = {}
    for key, world in style["daylight"]["worlds"].items():
        found = stand_out(style, world)
        print(key, *(f"{name} {value:.3f}" for name, (_, value, _) in found.items()))
        for name, (_, value, what) in found.items():
            least[name] = min(least.get(name, (9,)), (value, key, what))
    print("least:", *(f"{name} {value:.3f} ({key}, {what})"
                      for name, (value, key, what) in least.items()), sep="\n  ")


if __name__ == "__main__":
    main()
