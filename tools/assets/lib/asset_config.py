"""Loads and checks tools/assets/style.json and manifest.json.

Asset scripts:
    sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "lib"))
    import asset_config
    style, manifest = asset_config.load()
    asset_config.require_blender(manifest)

Check both files from the command line (add "-- --contrast" for the colour table):
    blender --background --factory-startup --python-exit-code 1 \
        --python tools/assets/lib/asset_config.py
"""

import json
import math
import re
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import colours  # noqa: E402
import daylight  # noqa: E402
import kits  # noqa: E402
import lands  # noqa: E402
import looks  # noqa: E402

ASSETS_DIR = Path(__file__).resolve().parents[1]
REPO = ASSETS_DIR.parents[1]
STYLE = ASSETS_DIR / "style.json"
MANIFEST = ASSETS_DIR / "manifest.json"
BALANCE = REPO / "assets" / "config" / "balance.json"
GAMEPLAY_DOC = REPO / "docs" / "gameplay.md"

WORLDS = [f"w{n:02d}" for n in range(1, 25)]
LATER = WORLDS[12:]  # Made after the rule that all worlds differ. See worldsApart in style.json.
TEXTURED = WORLDS[:12]  # The game does not use the wall textures, so later worlds have none.
ENDLESS = "w00"  # Key from docs/levels.md. It has music, and its look comes from looks.py.
PANES = ["flat", "gap", "rotating", "thick", "frosted", "iris", "linked", "heart"]
GEMS = ["amber", "jade", "star"]
ITEMS = ["ball", "feather", "burst", "rain"]
MECHANICAL = ["door", "button", "rods"]
# Files per event, from docs/audio.md.
SOUNDS = {"throw": 2, "break": 6, "crack": 2, "gem": 8, "streak": 3,
          "crash": 2, "power": 3, "low": 1, "menu": 3}
STATUSES = ["planned", "built", "rejected", "approved", "fallback"]
UI_ICON_COUNT = 20
FAMILIES = ["soft", "stone", "built", "sharp"]
BANDS = ["light", "middle", "deep"]
GLOW_PLACES = ["near", "frame", "ground", "points"]  # Where a glowing part of a world is.
SLABS = ["panel", "quiet", "button"]  # Colours of screens with one entry each for top to bottom.
TONES = ["light", "middle", "shade"]
ORNAMENT_CORNERS = 130

# style.json gives a roughness only for the ball. Every other material uses this.
DEFAULT_ROUGHNESS = 0.5

HEX = re.compile(r"#[0-9A-Fa-f]{6}")
NUMBER = (int, float)


class ConfigError(Exception):
    """A missing or bad value. The message names the file and the field."""


def _numbered(prefix, count):
    return [f"{prefix}_{n:02d}" for n in range(1, count + 1)]


# Group: (exact names, file extensions). Counts follow docs/assets.md. Closed walls and props are only
# made for world 1. The other worlds have an open kit.
# Menu icons are not itemised in the specs, so only their pattern and count are fixed.
GROUPS = {
    "wall": (_numbered("w01_wall", 4), [".glb", ".json"]),
    "prop": (_numbered("w01_prop", 3), [".glb"]),
    **{f"kit of {w}" + ("" if ext == ".glb" else f", {ext[1:]}"): (
        [n for n, own in kits.outputs(w).items() if own == ext], [ext])
       for w in kits.KITS for ext in (".glb", ".webp", ".json")},
    **{f"land of {w}" + ("" if ext == ".glb" else f", {ext[1:]}"): (
        [n for n, own in lands.outputs(w).items() if own == ext], [ext])
       for w in lands.LANDS for ext in (".glb", ".json")},
    "texture": ([f"{w}_tex_01" for w in TEXTURED], [".png"]),
    "whole pane": ([f"glass_{p}_whole" for p in PANES], [".glb"]),
    "broken pane": ([n for p in PANES for n in _numbered(f"glass_{p}_break", 4)],
                    [".glb", ".json"]),
    "mechanical": ([f"mech_{m}_01" for m in MECHANICAL], [".glb"]),
    "gem": ([f"gem_{g}_{state}" for g in GEMS for state in ("whole", "break")], [".glb"]),
    "item": ([f"item_{i}_01" for i in ITEMS], [".glb"]),
    "store icon": (["store_icon"], [".png", "_foreground.png", "_background.png"]),
    "store picture": (["store_feature"], [".png"]),
    "sound": ([n for e, count in SOUNDS.items() for n in _numbered(f"sfx_{e}", count)],
              [".ogg"]),
    "music": ([f"music_{w}" for w in [ENDLESS, *WORLDS]], [".ogg"]),
}
ICON_NAME = re.compile(r"ui_[a-z]+(_[a-z]+)*_01")


# --- Reading ---------------------------------------------------------------

def _unique_keys(pairs):
    result = {}
    for key, value in pairs:
        if key in result:
            raise ValueError(f"duplicate key {key!r}")
        result[key] = value
    return result


def _parse(text, name):
    try:
        data = json.loads(text, object_pairs_hook=_unique_keys)
    except ValueError as error:
        raise ConfigError(f"{name}: not valid JSON: {error}") from None
    if not isinstance(data, dict):
        raise ConfigError(f"{name}: the top level must be an object")
    return data


def _read(path):
    try:
        return Path(path).read_text(encoding="utf-8")
    except OSError as error:
        raise ConfigError(f"{path}: cannot read: {error.strerror}") from None
    except UnicodeDecodeError:
        raise ConfigError(f"{path}: not UTF-8 text") from None


class _Fields:
    """Reads fields by dotted path, so every error names the file and field."""

    def __init__(self, data, file):
        self.data, self.file = data, file

    def fail(self, path, problem):
        raise ConfigError(f"{self.file}: {path}: {problem}")

    def get(self, path, kind):
        value = self.data
        for key in path.split("."):
            if not isinstance(value, dict) or key not in value:
                self.fail(path, "missing")
            value = value[key]
        if not isinstance(value, kind) or (isinstance(value, bool) and kind is not bool):
            self.fail(path, f"wrong type, got {value!r}")
        return value

    def text(self, path):
        value = self.get(path, str)
        if not value.strip():
            self.fail(path, "empty")
        return value

    def colour(self, path):
        value = self.get(path, str)
        if not HEX.fullmatch(value):
            self.fail(path, f"{value!r} is not a #RRGGBB colour")
        return value

    def positive(self, path):
        value = self.get(path, NUMBER)
        if not 0 < value < float("inf"):
            self.fail(path, f"{value!r} is not a number above 0")
        return value

    def keys(self, path, expected):
        found = self.get(path, dict)
        for key in found:
            if key not in expected:
                self.fail(f"{path}.{key}", f"unknown key, expected one of {list(expected)}")
        for key in expected:
            if key not in found:
                self.fail(f"{path}.{key}", "missing")

    def texts(self, path, count=None):
        values = self.get(path, list)
        if not values or not all(isinstance(v, str) and v.strip() for v in values):
            self.fail(path, "must be a list of text")
        if count and len(values) != count:
            self.fail(path, f"expected {count} entries, found {len(values)}")


# --- Colours ----------------------------------------------------------------

def colour_distance(colour, background, opacity=1.0):
    """OKLab distance. A see-through colour is first blended over the background in sRGB."""
    return colours.distance(colours.between(background, colour, opacity), background)


def lightness(colour):
    """How light a colour looks, from 0 for black to 1 for white."""
    return colours.oklch(colour)[0]


linear = colours.linear


def kit_colours(style, name):
    """The three own colours of a model of an open kit, for the slots 0, 1 and 2."""
    world, _, part = name.partition("_")
    where = "ground" if part.startswith("ground") else "near"
    return style["openWorlds"]["worlds"][world]["kitColours"][where]


def material_values(style, name, part=""):
    """The style's material values for a gem, item, pane, wall, prop or mechanical part, from its
    asset name.

    `part` is the name of an object in the file. Only the glass of the button differs from the rest.
    Returns colour, opacity, metallic, roughness and glow. Props have the colour of the walls,
    so that they never look like something to hit.
    """
    group, _, rest = name.partition("_")
    kind = rest.split("_")[0]
    values = {"opacity": 1.0, "metallic": 0.0, "roughness": DEFAULT_ROUGHNESS,
              "glow": 0.0}
    if group == "gem" and kind in style["gems"]:
        values["colour"] = style["gems"][kind]["colour"]
        values["glow"] = style["choices"]["gemGlowStrength"]
    elif group == "item" and kind in style["items"]:
        values["colour"] = style["items"][kind]["colour"]
        if style["items"][kind].get("material") == "metal":
            values["metallic"] = 1.0
            values["roughness"] = style["choices"]["ballRoughness"]
    elif group == "mech" and kind == "button" and part == "glass":
        return material_values(style, "glass_flat")
    elif group == "mech" and kind in style["mechanical"]:
        values["colour"] = style["mechanical"][kind]["colour"]
    elif group == "glass" and kind in PANES:
        glass = style["glass"][kind if kind in style["glass"] else "glass"]
        values["colour"], values["opacity"] = glass["colour"], glass["opacity"]
    elif group in WORLDS and kind in ("wall", "prop"):
        values["colour"] = style["worlds"][group]["main"]
    elif group in kits.KITS and rest in kits.models(group):  # The first of its colours, slot 0.
        values["colour"] = kit_colours(style, name)[0]
    elif group in lands.LANDS and rest in lands.models(group):  # The game takes the list of facts.
        values["colour"] = style["daylight"]["worlds"][group]["land"][0]["colour"]
    else:
        raise ConfigError(f"style.json: no single material for {name!r}")
    return values


# --- Checks ----------------------------------------------------------------

def check_style(style, file="style.json"):
    f = _Fields(style, file)
    f.texts("look.rules")
    f.text("look.endlessWorlds")
    f.positive("fog.startBeyondM")
    if f.positive("fog.brightness") > 1:
        f.fail("fog.brightness", "must be 1 or less")
    if f.text("fog.colourFrom") not in ("main", "dark", "accent"):
        f.fail("fog.colourFrom", "must be main, dark or accent")

    f.keys("worlds", WORLDS)
    for world in WORLDS:
        for key in ("main", "dark", "accent"):
            f.colour(f"worlds.{world}.{key}")
        for key in ("name", "wallShape", "mood", "endlessName"):
            f.text(f"worlds.{world}.{key}")
        if f.text(f"worlds.{world}.family") not in FAMILIES:
            f.fail(f"worlds.{world}.family", f"must be one of {FAMILIES}")
        f.texts(f"worlds.{world}.props", 3)
        f.get(f"worlds.{world}.gemsNeedingRim", list)

    f.keys("glass", ["glass", "thick", "frosted", "iris", "linked", "heart"])
    for kind in style["glass"]:
        f.colour(f"glass.{kind}.colour")
        f.positive(f"glass.{kind}.thicknessM")
        if f.positive(f"glass.{kind}.opacity") > 1:
            f.fail(f"glass.{kind}.opacity", "must be 1 or less")
    for kind in ("iris", "linked"):
        thick, flat = (style["glass"][k]["thicknessM"] for k in (kind, "glass"))
        if thick != flat:
            f.fail(f"glass.{kind}.thicknessM", f"is {thick}, but flat glass has {flat}")
    f.positive("glass.heart.layers")
    f.colour("glass.glass.edgeColour")

    for group, names in (("gems", GEMS), ("items", ITEMS)):
        f.keys(group, names)
        for name in names:
            f.colour(f"{group}.{name}.colour")
            f.text(f"{group}.{name}.shape")
    f.keys("mechanical", ["about", *MECHANICAL])
    f.text("mechanical.about")
    for name in MECHANICAL:
        f.colour(f"mechanical.{name}.colour")
        f.text(f"mechanical.{name}.shape")
    f.positive("gems.amber.sides")
    f.positive("gems.jade.sides")
    f.positive("gems.star.points")
    f.text("items.ball.material")
    f.text("gemGlow")

    f.colour("gemRim.colour")
    f.positive("gemRim.closeBelowDistance")
    f.text("gemRim.measure")
    for world in WORLDS:
        path = f"worlds.{world}.gemsNeedingRim"
        listed, needed = f.get(path, list), looks.rim_gems(style, style["worlds"][world]["main"])
        if listed != needed:
            f.fail(path, f"is {listed}, but the measure gives {needed}")
        if len(needed) > 1:
            f.fail(path, "the game draws a rim on one gem at most")

    _check_worlds_differ(f)
    _check_visibility(f)
    _check_screens(f)
    _check_endless(f)
    _check_ornaments(f)
    _check_open_worlds(f)
    daylight.check(f, WORLDS)

    f.text("appIcon.description")
    f.positive("appIcon.readableAtPx")
    f.text("notAllowed")

    for section in ("sharedSizes", "imageSizes", "choices"):
        for key in f.get(section, dict):
            path = f"{section}.{key}"
            if key == "about" or key.endswith("Reason"):
                f.text(path)
            elif key.endswith("Colour"):
                f.colour(path)
            elif section == "sharedSizes":
                f.positive(f"{path}.value")
                f.text(f"{path}.balanceKey")
            else:
                f.positive(path)
    for path in ("sharedSizes.shaftRadiusM", "sharedSizes.ballRadiusM",
                 "sharedSizes.cameraRadiusM", "sharedSizes.breakRadiusM",
                 "sharedSizes.gemRadiusM", "sharedSizes.powerUpRadiusM",
                 "sharedSizes.doorThicknessM",
                 "sharedSizes.buttonRadiusM", "sharedSizes.rodRadiusM",
                 "sharedSizes.rodLengthM", "sharedSizes.verticalFovDegrees"):
        f.get(path, dict)
    for path in ("imageSizes.wallTexturePx", "imageSizes.storeIconWidthPx",
                 "imageSizes.storeIconHeightPx", "imageSizes.adaptiveIconPx",
                 "imageSizes.adaptiveIconCirclePx", "imageSizes.storeFeatureWidthPx",
                 "imageSizes.storeFeatureHeightPx", "choices.wallSectionHeightM",
                 "choices.wallThicknessM", "choices.bevelWidthM", "choices.propMaxSizeM",
                 "choices.gemGlowStrength",
                 "choices.ballRoughness", "choices.uiIconPx", "choices.uiIconLinePx",
                 "choices.uiIconMarginPx"):
        f.positive(path)
    f.colour("choices.uiIconColour")
    f.colour("choices.appIconShaftColour")


def _check_worlds_differ(f):
    worlds, apart = f.data["worlds"], f.positive("worldsApart.leastDistance")
    f.text("worldsApart.about")
    for number, world in enumerate(WORLDS):
        own = worlds[world]
        for other in WORLDS[:number]:
            for key in ("name", "wallShape", "endlessName"):
                if own[key].lower() == worlds[other][key].lower():
                    f.fail(f"worlds.{world}.{key}", f"the same as in {other}")
            shared = {p.lower() for p in own["props"]} & {p.lower() for p in worlds[other]["props"]}
            if len(shared) > (0 if world in LATER else 1):
                f.fail(f"worlds.{world}.props", f"{other} has {sorted(shared)} too")
            gap = colour_distance(own["main"], worlds[other]["main"])
            if world in LATER and gap < apart:
                f.fail(f"worlds.{world}.main", f"only {gap:.3f} from {other}, at least {apart}")


def _check_visibility(f):
    f.keys("standOut", ["about", "glass", "gems", "ball"])
    f.text("standOut.about")
    for key in ("glass", "gems", "ball"):
        f.positive(f"standOut.{key}")
    for world in WORLDS:
        look = f.data["worlds"][world]
        for name, value, limit in looks.too_faint(f.data, look["main"], look["dark"],
                                                  f.data["fog"]["brightness"]):
            f.fail(f"worlds.{world}.main", f"{name} is only {value:.3f} from the walls, "
                                           f"at least {limit}")


def _check_screens(f):
    f.keys("screens", ["about", "leastContrast", "slabOpacity", *looks.SCREEN_COLOURS])
    f.text("screens.about")
    least = f.positive("screens.leastContrast")
    if f.positive("screens.slabOpacity") > 1:
        f.fail("screens.slabOpacity", "must be 1 or less")
    for name in looks.SCREEN_COLOURS:
        rule = f.get(f"screens.{name}", list if name in SLABS else dict)
        if name in SLABS and len(rule) != 3:
            f.fail(f"screens.{name}", f"expected 3 entries, found {len(rule)}")
        for number, step in enumerate(rule if name in SLABS else [rule]):
            one = _Fields(step, f"{f.file}: screens.{name}[{number}]")
            if one.text("from") not in ("main", "dark", "accent"):
                one.fail("from", "must be main, dark or accent")
            for key in ("light", "strength", "most"):
                one.positive(key)
            if step["light"] > 1:
                one.fail("light", "must be 1 or less")
    for world in WORLDS:
        look, path = f.data["worlds"][world], f"worlds.{world}.screen"
        f.keys(path, ["stone", *looks.SCREEN_COLOURS])
        needed = looks.screen_colours(f.data, look["main"], look["dark"], look["accent"])
        for name, wanted in needed.items():
            if look["screen"][name] != wanted:
                f.fail(f"{path}.{name}", f"is {look['screen'][name]}, but the rule gives {wanted}")
        for text, slab, found in looks.text_contrasts(f.data, look["screen"]):
            if found < least:
                f.fail(f"{path}.{text}", f"contrast {found:.2f} on {slab}, at least {least}")


def _check_endless(f):
    ranges = ["darkStrength", "accentLight", "accentStrength", "fogBrightness"]
    numbers = ["hueFromLastWorld", "hueStep", "hueJitter", "darkHue", "nameHueStart",
               "accentFromMain", "neighbourDistance"]
    counts = ["runStream", "worldStream", "tries", "guestPercent"]
    f.keys("endless", ["about", "bands", "zones", "darkTurns", "accentTurns", "kitSteps", "names",
                       *ranges, *numbers, *counts])
    f.text("endless.about")
    for key in numbers:
        f.positive(f"endless.{key}")
    for key in counts:
        f.positive(f"endless.{key}")
        f.get(f"endless.{key}", int)

    def two(path, most=1):
        pair = f.get(path, list)
        if (len(pair) != 2 or not all(isinstance(v, NUMBER) and not isinstance(v, bool)
                                      for v in pair) or not 0 <= pair[0] <= pair[1] <= most):
            f.fail(path, f"must be two rising numbers from 0 to {most}")

    for key in ranges:
        two(f"endless.{key}")
    f.keys("endless.bands", BANDS)
    f.keys("endless.names", BANDS)
    for band in BANDS:
        f.keys(f"endless.bands.{band}", ["light", "strength", "darkLight"])
        for key in ("light", "strength", "darkLight"):
            two(f"endless.bands.{band}.{key}")
        f.texts(f"endless.names.{band}", 8)
    for number, zone in enumerate(f.get("endless.zones", list)):
        one = _Fields(zone, f"{f.file}: endless.zones[{number}]")
        one.text("about")
        for key in ("hue", "within", "most"):
            one.positive(key)
        if not 0 <= one.get("least", NUMBER) <= zone["most"] <= 1:
            one.fail("least", "must be from 0 to most")
    for key, most in (("darkTurns", 1), ("accentTurns", 360), ("kitSteps", len(WORLDS) - 1)):
        values = f.get(f"endless.{key}", list)
        if not values or not all(isinstance(v, NUMBER) and not isinstance(v, bool)
                                 and 0 <= v <= most for v in values):
            f.fail(f"endless.{key}", f"must be a list of numbers from 0 to {most}")
    for step in f.data["endless"]["kitSteps"]:
        if not isinstance(step, int) or math.gcd(step, len(WORLDS)) != 1:
            f.fail("endless.kitSteps", f"{step} would leave out kits, it shares a factor with "
                                       f"{len(WORLDS)}")


def _check_ornaments(f):
    f.keys("ornaments", ["about", *WORLDS])
    f.text("ornaments.about")
    for world in WORLDS:
        f.keys(f"ornaments.{world}", ["name", "polygons"])
        f.text(f"ornaments.{world}.name")
        path, corners = f"ornaments.{world}.polygons", 0
        for number, polygon in enumerate(f.get(path, list)):
            here = f"{path}[{number}]"
            if not isinstance(polygon, list) or len(polygon) != 2:
                f.fail(here, "must be a tone and a list of points")
            tone, points = polygon
            if tone not in TONES:
                f.fail(here, f"tone {tone!r} is not one of {TONES}")
            if not isinstance(points, list) or len(points) < 3 or not all(
                    isinstance(p, list) and len(p) == 2 and all(
                        isinstance(v, NUMBER) and not isinstance(v, bool) and -1 <= v <= 1
                        for v in p) for p in points):
                f.fail(here, "needs 3 or more points [x, y] from -1 to 1")
            area = sum(a[0] * b[1] - b[0] * a[1] for a, b in zip(points, points[1:] + points[:1]))
            if abs(area) / 2 < 0.001:
                f.fail(here, "has no area")
            corners += len(points)
        if not 3 <= corners <= ORNAMENT_CORNERS:
            f.fail(path, f"has {corners} corners, at most {ORNAMENT_CORNERS}")


def _check_open_worlds(f):
    top = "openWorlds"
    f.keys(top, ["about", "apart", "glow", "standOut", "standOutSmall", "rimBelow", "limits", "rooms", "screens",
                 "endless", "worlds"])
    f.text(f"{top}.about")
    f.positive(f"{top}.rimBelow")
    for group, names in (("apart", ["any", "neighbours"]),
                         ("standOutSmall", ["glass", "gems", "ball"]),
                         ("standOut", ["glass", "gems", "powerUps", "ball"]),
                         ("limits", ["triangles", "drawCalls", "halos", "haloShare",
                                     "haloShareTogether", "points", "pointShareOfWidth"])):
        f.keys(f"{top}.{group}", ["about", *names])
        f.text(f"{top}.{group}.about")
        for name in names:
            f.positive(f"{top}.{group}.{name}")

    for name, group, away in looks.before_door(f.data):
        least = f.data["openWorlds"]["standOut"][group]
        if away < least:
            f.fail("mechanical.door.colour", f"{name} is only {away:.3f} from it, at least {least}")

    glow = f"{top}.glow"
    numbers = ["largeLight", "smallLight", "strength", "nearGem", "yellowTurn", "haloCovered",
               "frameHaloFrom", "gapRingWhite", "gapRingWidth"]
    f.keys(glow, ["about", "smallWidth", "haloPeak", *numbers])
    f.text(f"{glow}.about")
    for name in numbers:
        f.positive(f"{glow}.{name}")
    f.keys(f"{glow}.smallWidth", GLOW_PLACES)
    for name in GLOW_PLACES:
        f.positive(f"{glow}.smallWidth.{name}")
    peak = f.get(f"{glow}.haloPeak", list)
    if len(peak) != 2 or not 0 < peak[0] <= peak[1] <= 1:
        f.fail(f"{glow}.haloPeak", "must be two rising numbers up to 1")

    rules = f.get(f"{top}.screens", dict)
    f.keys(f"{top}.screens", ["about", "leastContrast", "fillOpacity", "playOpacity", "low",
                              "textBox", *looks.OPEN_SCREEN])
    f.colour(f"{top}.screens.low")
    for name in ("leastContrast", "fillOpacity", "playOpacity"):
        f.positive(f"{top}.screens.{name}")
    for name in looks.OPEN_SCREEN:
        if f.text(f"{top}.screens.{name}.from") not in ("light", "second", "haze"):
            f.fail(f"{top}.screens.{name}.from", "must be light, second or haze")
        for key in ("light", "strength", "most"):
            f.positive(f"{top}.screens.{name}.{key}")

    limits = f.data[top]["limits"]
    rooms = f.get(f"{top}.rooms", list)
    if len(rooms) != 6:
        f.fail(f"{top}.rooms", f"expected 6 entries, found {len(rooms)}")
    for number, room in enumerate(rooms):
        one = _Fields(room, f"{f.file}: {top}.rooms[{number}]")
        one.text("name")
        for key in ("glow", "second", "props"):
            if one.positive(key) > 1:
                one.fail(key, "must be 1 or less")
        for key in ("halos", "points"):
            if one.positive(key) > limits[key]:
                one.fail(key, f"at most {limits[key]}, see limits")
        if not one.get("landmarks", list) or not set(room["landmarks"]) <= {1, 2, 3}:
            one.fail("landmarks", "must list some of 1, 2 and 3")

    f.keys(f"{top}.worlds", WORLDS)
    apart, seen = f.data[top]["apart"], {}
    for number, world in enumerate(WORLDS):
        path, own = f"{top}.worlds.{world}", f.data[top]["worlds"][world]
        if f.text(f"{path}.name") != f.data["worlds"][world]["name"]:
            f.fail(f"{path}.name", f"is not the name in worlds.{world}")
        for key in ("place", "hangs", "secondGlows"):
            f.text(f"{path}.{key}")
        for key in ("light", "second", "groundColour", "groundColour2", "haze"):
            f.colour(f"{path}.{key}")
        for key, least, most in (("landmarks", 2, 3), ("props", 3, 5)):
            f.texts(f"{path}.{key}")
            if not least <= len(own[key]) <= most:
                f.fail(f"{path}.{key}", f"needs {least} to {most} entries")
        _check_glow_parts(f, path, own)
        _check_kit(f, path, world, own)
        # Everything that a player tells a world by is there only once.
        for key in ("name", "endlessName", "hour", "ground", "silhouette", "glows", "frame"):
            text = f.text(f"{path}.{key}").lower()
            if (key, text) in seen:
                f.fail(f"{path}.{key}", f"the same as in {seen[key, text]}")
            seen[key, text] = world
        text = f.text(f"{path}.button.shape").lower()
        if ("button", text) in seen:
            f.fail(f"{path}.button.shape", f"the same as in {seen['button', text]}")
        seen["button", text] = world
        _check_button(f, f"{path}.button", rules["textBox"])
        before = f.data[top]["worlds"][WORLDS[number - 1]]
        if f.text(f"{path}.letters") == before["letters"]:
            f.fail(f"{path}.letters", f"the same as in {WORLDS[number - 1]}")
        for other in WORLDS[:number]:
            gap = colours.distance(own["light"], f.data[top]["worlds"][other]["light"])
            least = apart["neighbours" if other == WORLDS[number - 1] else "any"]
            if gap < least:
                f.fail(f"{path}.light", f"only {gap:.3f} from {other}, at least {least}")
        for room in [None, *rooms]:
            for name, value, limit in looks.open_too_faint(f.data, own, room):
                f.fail(path, f"{name} is only {value:.3f} from what is behind it"
                             f"{' in ' + room['name'] if room else ''}, at least {limit}")
        for name, found in looks.open_contrasts(f.data, looks.open_screen(f.data, own)):
            if found < rules["leastContrast"]:
                f.fail(path, f"contrast of {name} is {found:.2f}, at least "
                             f"{rules['leastContrast']}")

    path = f"{top}.endless"
    f.text(f"{path}.about")
    f.texts(f"{path}.names", 8)
    for key in ("light", "strength", "secondLight", "secondStrength", "groundLight",
                "groundStrength", "hazeLight", "hazeStrength"):
        pair = f.get(f"{path}.{key}", list)
        if len(pair) != 2 or not 0 <= pair[0] <= pair[1] <= 1:
            f.fail(f"{path}.{key}", "must be two rising numbers from 0 to 1")
    for key in ("secondTurns", "groundTurns"):
        if not f.get(f"{path}.{key}", list):
            f.fail(f"{path}.{key}", "must be a list of degrees")
    f.positive(f"{path}.groundStep")


def _check_glow_parts(f, path, own):
    """Each light has a part that glows, and something of the world is small enough to be bright."""
    parts, sizes = f.get(f"{path}.glowParts", list), f.data["openWorlds"]["glow"]["smallWidth"]
    for number, part in enumerate(parts):
        one = _Fields(part, f"{f.file}: {path}.glowParts[{number}]")
        one.text("part")
        one.positive("width")
        if one.text("light") not in ("light", "second"):
            one.fail("light", "must be light or second")
        if one.text("on") not in GLOW_PLACES:
            one.fail("on", f"must be one of {GLOW_PLACES}")
        if part["on"] == "points" and part["width"] > sizes["points"]:
            one.fail("width", f"a point is at most {sizes['points']} m wide")
    if {part["light"] for part in parts} != {"light", "second"}:
        f.fail(f"{path}.glowParts", "needs a part for each of the two lights")
    if not any(part["light"] == "light" and looks.is_small(f.data, part) for part in parts):
        f.fail(f"{path}.glowParts", "needs a small part in the main light")


def _check_kit(f, path, world, own):
    """A world with a kit has colours for it, and what a player looks for stands out before them."""
    if world not in kits.KITS:
        return
    counts = (len(own["landmarks"]), len(own["props"]))
    if kits.KITS[world] != counts:
        f.fail(path, f"has {counts} landmarks and props, but lib/kits has {kits.KITS[world]}")
    f.keys(f"{path}.kitColours", ["ground", "near"])
    for where in ("ground", "near"):
        here = f"{path}.kitColours.{where}"
        if len(f.get(here, list)) != 3:
            f.fail(here, "needs 3 colours")
        for number, colour in enumerate(own["kitColours"][where]):
            if not isinstance(colour, str) or not HEX.fullmatch(colour):
                f.fail(here, f"{colour!r} is not a #RRGGBB colour")
            for name, value, limit in looks.faint_before(f.data, colour):
                f.fail(here, f"{name} is only {value:.3f} from colour {number}, at least {limit}")


def _inside(point, outline):
    x, y = point
    within = False
    for (x0, y0), (x1, y1) in zip(outline, outline[1:] + outline[:1]):
        if (y0 > y) != (y1 > y) and x < (x1 - x0) * (y - y0) / (y1 - y0) + x0:
            within = not within
    return within


def _check_button(f, path, box):
    """The outline goes from -1 to 1 both ways, and the box for the text lies inside it."""
    outline = f.get(f"{path}.outline", list)
    f.positive(f"{path}.aspect")
    if len(outline) < 3 or not all(-1 <= v <= 1 for point in outline for v in point):
        f.fail(f"{path}.outline", "needs 3 or more points [x, y] from -1 to 1")
    for n in range(-10, 11):
        for point in ((box[0] * n / 10, box[1]), (box[0] * n / 10, -box[1]),
                      (box[0], box[1] * n / 10), (-box[0], box[1] * n / 10)):
            if not _inside(point, outline):
                f.fail(f"{path}.outline", f"the text box sticks out at {point}")
    for stroke in f.get(f"{path}.strokes", list):
        if len(stroke) < 2 or not all(abs(v) <= 1.8 for point in stroke for v in point):
            f.fail(f"{path}.strokes", "needs lines of 2 or more points from -1.8 to 1.8")


def load_balance():
    """Returns (values, source name). Falls back to the spec until balance.json exists."""
    if BALANCE.exists():
        return _parse(_read(BALANCE), "balance.json"), "balance.json"
    block = re.search(r"```json\n(.*?)```", _read(GAMEPLAY_DOC), re.S)
    if not block:
        raise ConfigError("docs/gameplay.md: no JSON block with the balance values")
    return _parse(block[1], "docs/gameplay.md"), "docs/gameplay.md"


def check_shared_sizes(style, balance, source, file="style.json"):
    owner = _Fields(balance, source)
    for key, entry in style["sharedSizes"].items():
        if key == "about":
            continue
        expected = owner.get(entry["balanceKey"], NUMBER)
        if entry["value"] != expected:
            raise ConfigError(f"{file}: sharedSizes.{key}.value: is {entry['value']}, but "
                              f"{entry['balanceKey']} in {source} is {expected}")
    layers, hits = style["glass"]["heart"]["layers"], owner.get("paneHits.heart", NUMBER)
    if layers != hits:
        raise ConfigError(f"{file}: glass.heart.layers: is {layers}, but paneHits.heart in "
                          f"{source} is {hits}")


def check_manifest(manifest, file="manifest.json"):
    top = _Fields(manifest, file)
    version = top.get("blenderVersion", str)
    if not re.fullmatch(r"\d+\.\d+\.\d+", version):
        top.fail("blenderVersion", f"{version!r} is not like 4.5.10")
    top.text("run")
    assets = top.get("assets", list)

    extensions = {n: ext for names, ext in GROUPS.values() for n in names}
    kit_parts = {name for own in (*map(kits.outputs, kits.KITS), *map(lands.outputs, lands.LANDS))
                 for name in own}
    seen = {"name": {}, "seed": {}, "script and args": {}}
    for index, asset in enumerate(assets):
        label = asset.get("name") if isinstance(asset, dict) else None
        f = _Fields(asset, f"{file}: assets[{index}] ({label})")
        name = f.text("name")
        world = re.match(r"(?:music_)?(w\d+)(?:_|$)", name)
        if world and world[1] not in WORLDS and name != f"music_{ENDLESS}":
            f.fail("name", f"unknown world key {world[1]!r}")
        if name not in extensions and not ICON_NAME.fullmatch(name):
            f.fail("name", "not a name from docs/assets.md")

        script = f.text("script")
        if not re.fullmatch(r"make_[a-z_]+\.py", script):
            f.fail("script", f"{script!r} is not like make_pane.py")
        f.texts("args")
        args = asset["args"]
        for flag, value in zip(args, args[1:]):
            if flag == "--world" and value not in WORLDS and name != f"music_{ENDLESS}":
                f.fail("args", f"unknown world key {value!r}")
        for flag in ("--seed", "--out"):
            if flag in args:
                f.fail("args", f"{flag} is added when the script runs, remove it here")
        if f.get("seed", int) < 0:
            f.fail("seed", "must be 0 or more")
        if f.get("status", str) not in STATUSES:
            f.fail("status", f"{asset['status']!r} is not one of {STATUSES}")

        for field, value in (("name", name), ("seed", asset["seed"]),
                             ("script and args", (script, *args))):
            if value in seen[field]:
                f.fail(field, f"duplicate of assets[{seen[field][value]}]: {value!r}")
            seen[field][value] = index

        number = re.search(r"_(\d\d)$", name)
        in_name = {"--world": world and world[1]}
        if name in kit_parts:
            in_name["--part"] = name[4:]
        for flag in ("--variant", "--pattern"):
            in_name[flag] = number and str(int(number[1]))
        for flag, wanted in in_name.items():
            if wanted and flag in args and args[args.index(flag) + 1:][:1] != [wanted]:
                f.fail("args", f"{flag} must be {wanted!r} to match the name")

        expected = [name + ext for ext in extensions.get(name, [".png"])]
        if f.get("outputs", list) != expected:
            f.fail("outputs", f"expected {expected}, found {asset['outputs']}")

    # Names are unique and known by now, so a wrong count can only mean missing ones.
    for group, count in count_groups(manifest).items():
        names = GROUPS[group][0] if group in GROUPS else []
        wanted = len(names) or UI_ICON_COUNT
        if count != wanted:
            missing = [n for n in names if n not in seen["name"]]
            top.fail("assets", f"expected {wanted} of group {group!r}, found {count}"
                     + (f", missing {missing}" if missing else ""))


def count_groups(manifest):
    names = [a["name"] for a in manifest["assets"]]
    counts = {g: sum(n in known for n in names) for g, (known, _) in GROUPS.items()}
    counts["menu icon"] = sum(bool(ICON_NAME.fullmatch(n)) for n in names)
    return counts


def load(style_path=STYLE, manifest_path=MANIFEST):
    """Returns (style, manifest) as plain dicts, or raises ConfigError."""
    style_path, manifest_path = Path(style_path), Path(manifest_path)
    style = _parse(_read(style_path), style_path.name)
    check_style(style, style_path.name)
    check_shared_sizes(style, *load_balance(), style_path.name)
    manifest = _parse(_read(manifest_path), manifest_path.name)
    check_manifest(manifest, manifest_path.name)
    return style, manifest


def require_blender(manifest):
    """Stops unless this is the Blender version recorded in the manifest."""
    import bpy  # Only exists inside Blender.
    running = ".".join(map(str, bpy.app.version))
    if running != manifest["blenderVersion"]:
        raise ConfigError(f"manifest.json: blenderVersion: needs {manifest['blenderVersion']}, "
                          f"but this is {running}")


def print_contrast(style):
    colours = {**{g: (v["colour"], 1) for g, v in style["gems"].items()},
               **{i: (v["colour"], 1) for i, v in style["items"].items()},
               "glass edge": (style["glass"]["glass"]["edgeColour"], 1),
               **{f"{k} pane": (v["colour"], v["opacity"]) for k, v in style["glass"].items()}}
    for base in ("main", "dark", "accent"):
        print(f"\nOKLab distance from {base}")
        print("     " + "".join(f"{name:>13}" for name in colours))
        for world, look in style["worlds"].items():
            print(world + "  " + "".join(
                f"{colour_distance(c, look[base], opacity):13.3f}"
                for c, opacity in colours.values()))


def main():
    style, manifest = load()
    require_blender(manifest)
    for group, count in count_groups(manifest).items():
        print(f"{count:4} {group}")
    print(f"{len(manifest['assets']):4} assets in total")
    if "--contrast" in sys.argv:
        print_contrast(style)
    print("OK: style.json and manifest.json are valid.")


if __name__ == "__main__":
    try:
        main()
    except ConfigError as error:
        sys.exit(f"ERROR: {error}")
