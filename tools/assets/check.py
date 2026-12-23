"""Checks finished assets by reading the exported files, never the scene that made them.

    blender --background --factory-startup --python-exit-code 1 \
        --python tools/assets/check.py -- gem_amber_whole item_ball_01

Exits with 1 and prints the asset name and reason if anything is wrong. A missing file, or
an asset with no rules here, is a failure. It needs no Blender features, so Blender's own
python.exe can run it too.

To add an asset, add its name to RULES with a list of checks. A check takes an Asset and
returns a list of problems, empty if there are none. Functions such as triangles(320) make
a check. For broken panes, use triangles(40, each=True) and moved(allowed=True), and read
the shard file through asset.shards().

Every asset, whatever its rules, must have finite numbers, a different name for each object,
a material on every face, and no
textures, vertex colours, extensions or animation, because those can change what the player
sees without any other check noticing. If an asset needs one, name it in its rules, for
example allow("baseColorTexture") or allow("COLOR_0"), and add a check for its content.
"""

import argparse
import json
import math
import sys
from dataclasses import dataclass
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent / "lib"))
import asset_config  # noqa: E402
import geometry  # noqa: E402
import glb  # noqa: E402

SIZE_TOLERANCE = 0.01  # Share of the wanted size.
CENTRE_TOLERANCE_M = 0.002
FLAT_NORMAL_DEGREES = 1.0
ROUND_NORMAL_DEGREES = 2.0  # Smooth normals are averages, so they differ a little.
BALL_SIZE_TOLERANCE = 0.03  # Flat faces cut up to 2.4% off the width of a 300-triangle ball.
BALL_VOLUME_SHARE = 0.955  # Our 300-triangle ball has 0.960 of a true sphere's volume.
COLOUR_TOLERANCE = 0.002  # Linear colour from 0 to 1, to allow for rounding.


@dataclass
class Asset:
    name: str
    folder: Path
    style: dict
    model: glb.Model

    def shards(self):
        """The JSON file next to the model."""
        return glb.strict_json((self.folder / f"{self.name}.json").read_text(encoding="utf-8"))


class allow:
    """Put this in an asset's rules to permit things that are refused by default, by name."""
    def __init__(self, *names):
        self.names = names


# --- Checks for every asset, always on ----------------------------------------

PLAIN_ATTRIBUTES = {"POSITION", "NORMAL", "TANGENT", "TEXCOORD_0"}


def has_material(asset):
    return [f"{part.name}: some faces have no material"
            for part in asset.model.parts if None in part.materials]


def different_names(asset):
    """The game finds shards by object name, so a repeated name would hide one."""
    names = [node["name"] for node in asset.model.data["nodes"] if "name" in node]
    return [f"{names.count(name)} objects are named {name!r}"
            for name in dict.fromkeys(names) if names.count(name) > 1]


def extra_features(data):
    """Names everything in the file that can change its look or shape unnoticed."""
    found = {key for key in ("animations", "skins") if data.get(key)}
    found.update(data.get("extensionsUsed", []), data.get("extensionsRequired", []))
    for mesh in data["meshes"]:
        for primitive in mesh["primitives"]:
            found.update(set(primitive["attributes"]) - PLAIN_ATTRIBUTES)
            if primitive.get("targets"):
                found.add("targets")
    for material in data.get("materials", []):
        for values in (material, material.get("pbrMetallicRoughness", {})):
            found.update(key for key in values if key.endswith("Texture"))

    waiting = [data]
    while waiting:
        value = waiting.pop()
        if isinstance(value, dict):
            found.update(value.get("extensions", {}))
            waiting += value.values()
        elif isinstance(value, list):
            waiting += value
    return found


# --- Checks for any model ----------------------------------------------------

def one_object(asset):
    count = len(asset.model.parts)
    return [] if count == 1 else [f"has {count} objects, expected 1"]


def triangles(limit, each=False):
    """At most `limit` triangles in the whole file, or in each object with each=True."""
    def check(asset):
        counts = [(part.name, len(part.triangles)) for part in asset.model.parts]
        if not each:
            counts = [("model", sum(count for _, count in counts))]
        return [f"{name}: {count} triangles, the limit is {limit}"
                for name, count in counts if count > limit]
    return check


def solid(asset):
    """No holes, no inside-out faces, and normals that agree with the faces."""
    problems = []
    for part in asset.model.parts:
        found = geometry.surface_problems(part.points, part.triangles)
        if len(part.normals) != len(part.points):
            found.append("normals are missing")
        else:
            wrong = sum(geometry.dot(part.normals[i], geometry.face_normal(part.points, t)) <= 0
                        for t in part.triangles for i in t)
            if wrong:
                found.append(f"inside-out normals at {wrong} triangle corners")
            wrong = sum(abs(math.hypot(*normal) - 1) > 0.01 for normal in part.normals)
            if wrong:
                found.append(f"{wrong} normals are not 1 long")
        problems += [f"{part.name}: {problem}" for problem in found]
    return problems


def degrees_between(a, b):
    lengths = math.hypot(*a) * math.hypot(*b)
    if not lengths:
        return 180.0
    return math.degrees(math.acos(max(-1.0, min(1.0, geometry.dot(a, b) / lengths))))


def flat_normals(asset):
    """For flat shading: every normal points the same way as its face. Panes can use this."""
    problems = []
    for part in asset.model.parts:
        wrong = 0
        for triangle in part.triangles:
            face = geometry.face_normal(part.points, triangle)
            wrong += sum(degrees_between(part.normals[i], face) > FLAT_NORMAL_DEGREES
                         for i in triangle)
        if wrong:
            problems.append(f"{part.name}: normals at {wrong} triangle corners "
                            "do not match their face")
    return problems


def round_normals(asset):
    """For a smooth ball: every normal points away from the centre."""
    problems = []
    for part in asset.model.parts:
        wrong = sum(degrees_between(normal, point) > ROUND_NORMAL_DEGREES
                    for normal, point in zip(part.normals, part.points, strict=True))
        if wrong:
            problems.append(f"{part.name}: {wrong} normals do not point away from the centre")
    return problems


def moved(allowed=False):
    """Rotation and scale are applied. Only shards may have a position of their own."""
    def check(asset):
        problems = []
        for part in asset.model.parts:
            unapplied = [k for k in ("matrix", "rotation", "scale") if k in part.node]
            if not allowed and "translation" in part.node:
                unapplied.append("translation")
            if unapplied:
                problems.append(f"{part.name}: transforms not applied: {', '.join(unapplied)}")
            if not part.top_level:
                problems.append(f"{part.name}: is inside another object, which may move it")
        return problems
    return check


def centred(asset):
    """Each object's centre point is at the centre of its volume, so it spins evenly."""
    problems = []
    for part in asset.model.parts:
        _, centre = geometry.volume_and_centre(part.points, part.triangles)
        distance = math.hypot(*centre)
        if distance > CENTRE_TOLERANCE_M:
            problems.append(f"{part.name}: centre point is {distance:.3f} m from the middle")
    return problems


def one_material(asset):
    used = {m for part in asset.model.parts for m in part.materials}
    return [] if len(used) == 1 else [f"uses {len(used)} materials, expected 1"]


def style_material(asset):
    """Every material has the values style.json gives for this asset, and shows one side."""
    want = asset_config.material_values(asset.style, asset.name)
    colour = asset_config.linear(want["colour"])
    problems = []
    for material in asset.model.materials:
        surface = material.get("pbrMetallicRoughness", {})
        base = surface.get("baseColorFactor", [1, 1, 1, 1])
        strength = material.get("extensions", {}).get(
            "KHR_materials_emissive_strength", {}).get("emissiveStrength", 1)
        pairs = [("colour", base[:3], colour),
                 ("opacity", base[3:], [want["opacity"]]),
                 ("metallic", [surface.get("metallicFactor", 1)], [want["metallic"]]),
                 ("roughness", [surface.get("roughnessFactor", 1)], [want["roughness"]]),
                 ("glow", [v * strength for v in material.get("emissiveFactor", [0, 0, 0])],
                  [c * want["glow"] for c in colour])]
        problems += [f"material {label} is {[round(v, 3) for v in found]}, "
                     f"expected {[round(v, 3) for v in expected]}"
                     for label, found, expected in pairs
                     if len(found) != len(expected)
                     or any(abs(f - e) > COLOUR_TOLERANCE for f, e in zip(found, expected))]
        blend = "BLEND" if want["opacity"] < 1 else "OPAQUE"
        if material.get("alphaMode", "OPAQUE") != blend:
            problems.append(f"material alphaMode must be {blend}")
        if material.get("doubleSided", False):
            problems.append("material is doubleSided, so the inside of the shape is drawn too")
    return problems


def radius(find):
    """The furthest point is find(style) metres from the centre point."""
    def check(asset):
        want = find(asset.style)
        reach = max((math.hypot(*p) for part in asset.model.parts for p in part.points), default=0)
        return ([] if abs(reach - want) <= want * SIZE_TOLERANCE
                else [f"radius is {reach:.3f} m, expected {want:.3f} m"])
    return check


def box(find, tolerance=SIZE_TOLERANCE):
    """The whole model measures find(style) = (x, y, z) metres. y is up."""
    def check(asset):
        want = find(asset.style)
        points = [[p + at for p, at in zip(point, part.position)]
                  for part in asset.model.parts for point in part.points]
        if not points:
            return ["has no points to measure"]
        low, high = geometry.bounds(points)
        size = [b - a for a, b in zip(low, high)]
        return [f"{axis} size is {found:.3f} m, expected {wanted:.3f} m"
                for axis, found, wanted in zip("xyz", size, want)
                if abs(found - wanted) > wanted * tolerance]
    return check


# --- Checks for one kind of asset ----------------------------------------------

def points_up(asset):
    """A pyramid is taller above its centre point than below it. This proves +Y is up."""
    low, high = geometry.bounds([p for part in asset.model.parts for p in part.points])
    return [] if high[1] > -low[1] * 1.5 else ["the tip does not point up (+Y)"]


def amber_size(style):
    """Works out how big a pyramid with the style's sides, radius and bevel must be."""
    points, _ = geometry.bevelled_pyramid(style["gems"]["amber"]["sides"],
                                          style["choices"]["gemRadiusM"],
                                          style["choices"]["bevelWidthM"])
    return [b - a for a, b in zip(*geometry.bounds(points))]


def ball_size(style):
    return [2 * style["sharedSizes"]["ballRadiusM"]["value"]] * 3


def full_ball(asset):
    """The volume is near a true sphere's, so there are enough points and they are spread out."""
    want = 4 / 3 * math.pi * asset.style["sharedSizes"]["ballRadiusM"]["value"] ** 3
    share = sum(geometry.volume_and_centre(part.points, part.triangles)[0]
                for part in asset.model.parts) / want
    return ([] if share >= BALL_VOLUME_SHARE
            else [f"volume is {share:.0%} of a true sphere, expected {BALL_VOLUME_SHARE:.1%}"])


def round_ball(asset):
    """Every point is on the sphere, not only the furthest."""
    want = asset.style["sharedSizes"]["ballRadiusM"]["value"]
    off = sum(abs(math.hypot(*p) - want) > want * SIZE_TOLERANCE
              for part in asset.model.parts for p in part.points)
    return [f"not a sphere: {off} points are off the surface"] if off else []


COMMON = [solid, moved(), centred, one_material, style_material]

RULES = {
    "gem_amber_whole": [one_object, triangles(320), *COMMON,
                        radius(lambda style: style["choices"]["gemRadiusM"]),
                        box(amber_size), flat_normals, points_up],
    "item_ball_01": [one_object, triangles(320), *COMMON,
                     radius(lambda style: style["sharedSizes"]["ballRadiusM"]["value"]),
                     box(ball_size, BALL_SIZE_TOLERANCE), round_ball, round_normals, full_ball],
}


# --- Running -------------------------------------------------------------------

def check_asset(name, folder, style, manifest):
    """Returns (list of problems, model or None)."""
    entry = next((a for a in manifest["assets"] if a["name"] == name), None)
    if entry is None:
        return ["not in manifest.json"], None
    missing = [f"{file} is missing from {folder}" for file in entry["outputs"]
               if not (folder / file).is_file()]
    if missing:
        return missing, None
    if name not in RULES:
        return ["check.py has no rules for this asset yet"], None
    try:
        model = glb.read(folder / f"{name}.glb")
    except glb.GlbError as error:
        return [str(error)], None
    if not model.parts:
        return ["has no meshes"], model
    asset = Asset(name, folder, style, model)
    allowed = {item for rule in RULES[name] if isinstance(rule, allow) for item in rule.names}

    def only_allowed(asset):
        return [f"{item} is not allowed" for item in sorted(extra_features(asset.model.data))
                if item not in allowed]

    problems = []
    for check in [has_material, different_names, only_allowed,
                  *(rule for rule in RULES[name] if not isinstance(rule, allow))]:
        try:
            problems += check(asset)
        except Exception as error:  # A broken file must not stop the other assets.
            made_by = check.__qualname__.split(".<locals>")[0]  # Such as triangles, for "check".
            label = made_by if check.__name__ == "check" else check.__name__
            problems.append(f"{label} could not run: {error!r}")
    return problems, model


def describe(model):
    points = [[p + at for p, at in zip(point, part.position)]
              for part in model.parts for point in part.points]
    low, high = geometry.bounds(points)
    size = " x ".join(f"{b - a:.3f}" for a, b in zip(low, high))
    return (f"{len(model.parts)} objects, {sum(len(p.triangles) for p in model.parts)} triangles, "
            f"{size} m (x, y up, z)")


def main(arguments):
    parser = argparse.ArgumentParser(prog="check.py")
    parser.add_argument("names", nargs="+", metavar="name", help="asset names from manifest.json")
    parser.add_argument("--dir", type=Path, default=asset_config.REPO / "build" / "assets")
    args = parser.parse_args(arguments)
    try:
        style, manifest = asset_config.load()
    except asset_config.ConfigError as error:
        print(f"FAIL {error}")
        return 1
    failed = 0
    for name in args.names:
        problems, model = check_asset(name, args.dir, style, manifest)
        failed += bool(problems)
        for problem in problems:
            print(f"FAIL {name}: {problem}")
        if not problems:
            print(f"PASS {name}: {describe(model)}")
    print(f"{len(args.names) - failed} passed, {failed} failed")
    return 1 if failed else 0


if __name__ == "__main__":
    inside_blender = "--" in sys.argv or Path(sys.argv[0]).stem.lower() == "blender"
    own = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    sys.exit(main(own if inside_blender else sys.argv[1:]))
