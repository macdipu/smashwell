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
import re
import sys
from pathlib import Path

ASSETS_DIR = Path(__file__).resolve().parents[1]
REPO = ASSETS_DIR.parents[1]
STYLE = ASSETS_DIR / "style.json"
MANIFEST = ASSETS_DIR / "manifest.json"
BALANCE = REPO / "assets" / "config" / "balance.json"
GAMEPLAY_DOC = REPO / "docs" / "gameplay.md"

WORLDS = [f"w{n:02d}" for n in range(1, 13)]
ENDLESS = "w00"  # Key from docs/levels.md. It has music but no look of its own.
PANES = ["flat", "gap", "rotating", "thick", "frosted", "iris", "linked", "heart"]
GEMS = ["amber", "jade", "star"]
ITEMS = ["ball", "feather", "burst", "rain"]
# Files per event, from docs/audio.md.
SOUNDS = {"throw": 2, "break": 6, "crack": 2, "gem": 8, "streak": 3,
          "crash": 2, "power": 3, "low": 1, "menu": 3}
STATUSES = ["planned", "built", "rejected", "approved", "fallback"]
UI_ICON_COUNT = 20

# style.json gives a roughness only for the ball. Every other material uses this.
DEFAULT_ROUGHNESS = 0.5

HEX = re.compile(r"#[0-9A-Fa-f]{6}")
NUMBER = (int, float)


class ConfigError(Exception):
    """A missing or bad value. The message names the file and the field."""


def _numbered(prefix, count):
    return [f"{prefix}_{n:02d}" for n in range(1, count + 1)]


# Group: (exact names, file extensions). Counts follow docs/assets.md.
# Menu icons are not itemised in the specs, so only their pattern and count are fixed.
GROUPS = {
    "wall": ([n for w in WORLDS for n in _numbered(f"{w}_wall", 4)], [".glb", ".json"]),
    "prop": ([n for w in WORLDS for n in _numbered(f"{w}_prop", 3)], [".glb"]),
    "texture": ([f"{w}_tex_01" for w in WORLDS], [".png"]),
    "whole pane": ([f"glass_{p}_whole" for p in PANES], [".glb"]),
    "broken pane": ([n for p in PANES for n in _numbered(f"glass_{p}_break", 4)],
                    [".glb", ".json"]),
    "mechanical": ([f"mech_{m}_01" for m in ("door", "button", "rods")], [".glb"]),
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


# --- Colour distance -------------------------------------------------------

def _rgb(colour):
    return [int(colour[i:i + 2], 16) / 255 for i in (1, 3, 5)]


def _oklab(rgb):
    """sRGB (0 to 1) to OKLab, using Bjorn Ottosson's published matrices."""
    r, g, b = (v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4 for v in rgb)
    l = (0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b) ** (1 / 3)
    m = (0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b) ** (1 / 3)
    s = (0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b) ** (1 / 3)
    return (0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s,
            1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
            0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s)


def colour_distance(colour, background, opacity=1.0):
    """OKLab distance. A see-through colour is first blended over the background in sRGB."""
    back = _rgb(background)
    seen = [c * opacity + b * (1 - opacity) for c, b in zip(_rgb(colour), back)]
    return sum((a - b) ** 2 for a, b in zip(_oklab(seen), _oklab(back))) ** 0.5


def lightness(colour):
    """How light a colour looks, from 0 for black to 1 for white."""
    return _oklab(_rgb(colour))[0]


def linear(colour):
    """#RRGGBB to linear red, green and blue from 0 to 1, as Blender and GLB store colours."""
    return tuple(v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4
                 for v in _rgb(colour))


def material_values(style, name):
    """The style's material values for a gem, item, pane, wall or prop, from its asset name.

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
    elif group == "glass" and kind in PANES:
        glass = style["glass"][kind if kind in style["glass"] else "glass"]
        values["colour"], values["opacity"] = glass["colour"], glass["opacity"]
    elif group in WORLDS and kind in ("wall", "prop"):
        values["colour"] = style["worlds"][group]["main"]
    else:
        raise ConfigError(f"style.json: no single material for {name!r}")
    return values


def gems_close_to_main(style, world):
    limit = style["gemRim"]["closeBelowDistance"]
    main = style["worlds"][world]["main"]
    return [g for g in GEMS if colour_distance(style["gems"][g]["colour"], main) < limit]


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
        f.text(f"worlds.{world}.wallShape")
        f.text(f"worlds.{world}.mood")
        f.texts(f"worlds.{world}.props", 3)
        f.get(f"worlds.{world}.gemsNeedingRim", list)

    f.keys("glass", ["glass", "thick", "frosted"])
    for kind in style["glass"]:
        f.colour(f"glass.{kind}.colour")
        f.positive(f"glass.{kind}.thicknessM")
        if f.positive(f"glass.{kind}.opacity") > 1:
            f.fail(f"glass.{kind}.opacity", "must be 1 or less")
    f.colour("glass.glass.edgeColour")

    for group, names in (("gems", GEMS), ("items", ITEMS)):
        f.keys(group, names)
        for name in names:
            f.colour(f"{group}.{name}.colour")
            f.text(f"{group}.{name}.shape")
    f.positive("gems.amber.sides")
    f.positive("gems.jade.sides")
    f.positive("gems.star.points")
    f.text("items.ball.material")
    f.text("gemGlow")

    f.colour("gemRim.colour")
    f.positive("gemRim.closeBelowDistance")
    f.text("gemRim.measure")
    for world in WORLDS:
        listed, needed = style["worlds"][world]["gemsNeedingRim"], gems_close_to_main(style, world)
        if listed != needed:
            f.fail(f"worlds.{world}.gemsNeedingRim", f"is {listed}, but the measure gives {needed}")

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
                 "sharedSizes.gemRadiusM", "sharedSizes.verticalFovDegrees"):
        f.get(path, dict)
    for path in ("imageSizes.wallTexturePx", "imageSizes.storeIconWidthPx",
                 "imageSizes.storeIconHeightPx", "imageSizes.adaptiveIconPx",
                 "imageSizes.adaptiveIconCirclePx", "imageSizes.storeFeatureWidthPx",
                 "imageSizes.storeFeatureHeightPx", "choices.wallSectionHeightM",
                 "choices.wallThicknessM", "choices.bevelWidthM", "choices.propMaxSizeM",
                 "choices.powerUpRadiusM", "choices.doorThicknessM",
                 "choices.buttonRadiusM", "choices.rodRadiusM", "choices.rodLengthM",
                 "choices.gemGlowStrength", "choices.ballRoughness", "choices.uiIconPx"):
        f.positive(path)
    f.colour("choices.uiIconColour")
    f.colour("choices.appIconShaftColour")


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


def check_manifest(manifest, file="manifest.json"):
    top = _Fields(manifest, file)
    version = top.get("blenderVersion", str)
    if not re.fullmatch(r"\d+\.\d+\.\d+", version):
        top.fail("blenderVersion", f"{version!r} is not like 4.5.10")
    top.text("run")
    assets = top.get("assets", list)

    extensions = {n: ext for names, ext in GROUPS.values() for n in names}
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
