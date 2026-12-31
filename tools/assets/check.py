"""Checks finished assets by reading the exported files, never the scene that made them.

    blender --background --factory-startup --python-exit-code 1 \
        --python tools/assets/check.py -- gem_amber_whole item_ball_01

Exits with 1 and prints the asset name and reason if anything is wrong. A missing file, or
an asset with no rules here, is a failure. Models need no Blender features, so Blender's own
python.exe can check them too. Sounds need Blender itself, because its `aud` decodes them.

To add an asset, add its name to RULES with a list of checks. A check takes an Asset and
returns a list of problems, empty if there are none. Functions such as triangles(320) make
a check. pane_rules() gives those of a pane type. Broken panes are also compared with the shard
file next to the model. Panes with an opening (gap and rotating) have rules of their own, because
glass beside it is hollow.

Sounds work the same way, with a Sound instead of an Asset. Every one gets the checks in SOUND,
which measure the decoded file. Music has its rules in lib/music.py. No check can say whether a
sound is pleasant: a person must listen.

Menu icons have their rules in lib/icon_rules.py. An icon is also compared with the others that are
in the same folder.

The kits of open worlds have their rules in lib/kit_rules.py. Each world in lib/kits gets them. The
picture of Home needs Blender itself to be read. The lands of the turned world have theirs in
lib/land_rules.py, for each world in lib/lands.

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

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent / "lib"))
import asset_config  # noqa: E402
import geometry  # noqa: E402
import gems  # noqa: E402
import glb  # noqa: E402
import icon_rules  # noqa: E402
import items  # noqa: E402
import kit_rules  # noqa: E402
import kits  # noqa: E402
import land_rules  # noqa: E402
import lands  # noqa: E402
import mech  # noqa: E402
import music  # noqa: E402
import shards  # noqa: E402
import sounds  # noqa: E402
import png  # noqa: E402
import walls  # noqa: E402

SIZE_TOLERANCE = 0.01  # Share of the wanted size.
CENTRE_TOLERANCE_M = 0.002
FLAT_NORMAL_DEGREES = 1.0
ROUND_NORMAL_DEGREES = 2.0  # Smooth normals are averages, so they differ a little.
BALL_SIZE_TOLERANCE = 0.01  # An even number of squares has points at its full width.
BALL_VOLUME_SHARE = 0.965  # Our ball has 0.971 of a true sphere's volume.
FACETS_FROM_ABOVE = 20  # At least this many on a cut gem.
LARGEST_FACET = 0.2  # Share of what is seen from above. The rejected pyramid had 0.25.
# Between facets of a gem that share an edge, in the light of the game, at the worst turn. The gem
# rejected for one brightness had an average step of 0.063, with 0.24 of its edges hardly showing.
GAME_LIGHT = (0.3, 0.9, 0.3)  # lightDirection in lib/render/flame3d/scene_batch.dart, y up.
LIGHT_LEAST, LIGHT_SHARE = 0.55, 0.45  # The same in shaders/smashwell/surface_color.glsl.
FACET_STEP = 0.1
WEAK_STEP, WEAK_EDGES = 0.02, 0.12
PIECE_POINTS_M = 0.0001  # Pieces of a gem hold the same points, rounded differently.
SHADE_STEP = 0.3  # The most inside a triangle of a prop. A ragged one had 154 with over 0.4.
SHADE_TOLERANCE = 0.01  # A shade is rounded to 0.01 when it is baked.
OPEN_SHADE, CLOSED_SHADE = 0.9, 0.35  # The lightest is over the first, the darkest under the other.
WALL_LIGHT = 0.6  # Of the area. Darker on average, and a wall would only look dirty.
JOINT_SHADE = 0.4  # The most in the joints of a wall, on average.
BRIGHT_STEP = 0.35  # OKLab lightness, between the light and dark parts of the icon at 48 px.
ICON_BYTES = 1_000_000  # The store takes up to 1 MB.
OUTLINE_TOLERANCE_M = 0.0002  # The GLB and JSON hold the same points, rounded differently.
BEVEL_TOLERANCE_M = 0.0002
GAP_TOLERANCE_M2 = 0.001  # Between the shards of a pane. A gap of 0.5 mm along one long crack is more.
OUTLINE_STEPS = 360  # Directions in which the outline of a power-up is measured.
SIGN_RING = 0.85  # Shares of the radius of the button. The ring is outside this, the arrows inside.
SIGN_TIP = 0.6
SPIKE_TIP = 0.68  # Share of the radius that a spike must reach, seen from above.
SPIKE_LONG = 0.8  # Share of the radius. Corners further out than this are tips of spikes.
SPIKE_LEAN = 60  # Degrees from pointing at the camera. Its foot then covers only the core's edge.
ROCKS = (-0.6, -0.3, 0, 0.3, 0.6)  # Radians around x, from _drawPowerUps in well_scene.dart.
LEAST_SPIKES = 6
WIDEST_BETWEEN_SPIKES = 75  # Degrees. Even gaps between six are 60.
HAIR_M = 0.00005  # Corners are rounded to 0.01 mm, so one on a straight edge can stick out a bit.
VOLUME_TOLERANCE = 0.01  # Share of the glass a pane or shard should hold.
COLOUR_TOLERANCE = 0.002  # Linear colour from 0 to 1, to allow for rounding.

JOIN_TOLERANCE_M = 0.0002
JOIN_NORMAL_TOLERANCE = 0.002  # Blender rounds normals. This is about 0.1 degrees.
DENT_TOLERANCE = 0.02  # In walls.most_closing. The walls rejected for dents had 0.11 to 0.13.
TEXTURE_DARKEST = 224  # Of 255, so the walls lose at most an eighth of their light.
TEXTURE_STEP = 3

# Limits for sounds. The specs give peak, loudness range and length. We chose the rest.
SOUND_BYTES = 40_000  # The 30 effects together then stay under 1.2 MB of the 45 MB.
MIN_SOUND_SECONDS = 0.03
START_SECONDS = 0.005  # A tenth of the 50 ms allowed from impact to sound.
END_SECONDS = 0.005
FIRST_SAMPLE_DB = -40.0  # A louder first sample is a click.
END_DB = -60.0  # Louder than this at the end is a cut-off tail, which clicks.
START_LEVEL_DB = -6.0  # Of the first 10 ms. A break in two steps, the lowest of ours, has -3.3.
MAX_FLAT_TOPS = 40  # Our loudest crash has 18.
# In sounds.time_at_top. One pure tone gives 0.16 to 0.19, depending on its pitch. Glass is a mix
# of tones: ours has up to 0.05, and mostly 0.09 or more if it is clipped to half its height.
TIME_AT_TOP = 0.21
TIME_AT_TOP_MIXED = {"break": 0.08, "crash": 0.12}
PITCH_CENTS = 10  # Trained listeners notice about 5 to 10.
# In sounds.difference_db. For breaks, the same sound 6% faster or slower gives up to 9.3 and the
# same kind of glass from another seed up to 9.8, so 12 needs another kind of glass.
DIFFERENCE_DB = {"throw": 6.0, "break": 12.0, "crash": 12.0, "crack": 8.0, "power": 12.0,
                 "menu": 12.0}
SCALE_CENTS = 15  # Short notes are harder to measure and to hear than chimes.
CHORD_SHARE = 0.9
CHORD_NOTE_DB = -9.0  # The weakest note of a chord, compared with the strongest.
PHONE_LOSS_DB = 3.0  # How much quieter a sound may be on a small speaker.
THUD_SECONDS = 0.25


@dataclass
class Asset:
    name: str
    folder: Path
    style: dict
    model: glb.Model
    entry: dict = None  # The asset's entry in manifest.json.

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


def solid(asset, shell=None):
    """No holes, no inside-out faces, and normals that agree with the faces.

    shell is (points, triangles) that close a model with a side that nobody sees, or a function
    that gives them for each object.
    """
    problems = []
    for part in asset.model.parts:
        found = geometry.surface_problems(*geometry.joined(
            (part.points, part.triangles), shell(part) if callable(shell) else shell))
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
    return material_problems(asset_config.material_values(asset.style, asset.name),
                             asset.model.materials)


def part_materials(asset):
    """The same for models whose objects differ. No object may have two materials."""
    problems = []
    for part in asset.model.parts:
        if len(part.materials) != 1:
            problems.append(f"{part.name}: uses {len(part.materials)} materials, expected 1")
        want = asset_config.material_values(asset.style, asset.name, part.name)
        problems += [f"{part.name}: {problem}" for problem in material_problems(
            want, [asset.model.materials[i] for i in part.materials if i is not None])]
    return problems


def material_problems(want, materials):
    colour = asset_config.linear(want["colour"])
    problems = []
    for material in materials:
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
    """A cut gem has a flat table at the top (+Y) and a point at the bottom."""
    points = {p for part in asset.model.parts for p in part.points}
    low, high = geometry.bounds(points)
    top, bottom = (sum(abs(p[1] - y) < 1e-4 for p in points) for y in (high[1], low[1]))
    return [] if top > 2 and bottom == 1 else ["the table does not point up (+Y)"]


def size_of(points):
    x, y, z = (b - a for a, b in zip(*geometry.bounds(points)))
    return [x, z, y]  # Shapes in lib/ have z up.


def gem_size(kind):
    return lambda style: size_of(gems.cut(style, kind)[0])


def gem_radius(style):
    return style["sharedSizes"]["gemRadiusM"]["value"]


def power_up_radius(style):
    return style["sharedSizes"]["powerUpRadiusM"]["value"]


def power_up_size(shape):
    return lambda style: size_of(shape(power_up_radius(style))[0])


def arches_up(asset):
    """The quill of the Feather is highest near the middle, so that the camera sees it."""
    top = max((p for part in asset.model.parts for p in part.points), key=lambda p: p[1])
    return ([] if math.hypot(top[0], top[2]) < power_up_radius(asset.style) / 2
            else ["the quill does not arch up (+Y)"])


def rocked(asset, radians):
    """The triangles of the model as the camera sees them while the game rocks a power-up."""
    cos, sin = math.cos(radians), math.sin(radians)
    for part in asset.model.parts:
        points = [(x, y * cos - z * sin, y * sin + z * cos) for x, y, z in part.points]
        for triangle in part.triangles:
            yield [points[i] for i in triangle]


def outline_reach(triangles):
    """How far a model reaches from its middle in each direction, seen from above, in metres."""
    reach = [0.0] * OUTLINE_STEPS
    turns = [(math.cos(math.tau * i / OUTLINE_STEPS), math.sin(math.tau * i / OUTLINE_STEPS))
             for i in range(OUTLINE_STEPS)]
    for corners in triangles:
        for (ax, _, az), (bx, _, bz) in zip(corners, corners[1:] + corners[:1]):
            for step, (x, z) in enumerate(turns):
                across, other = ax * z - az * x, bx * z - bz * x
                if across * other > 0 or across == other:
                    continue
                share = across / (across - other)
                reach[step] = max(reach[step], (ax + (bx - ax) * share) * x
                                  + (az + (bz - az) * share) * z)
    return reach


def spiked(asset):
    """Seen from above, spikes stand out around a round core, and none points at the camera, where
    it would look like a hole. Both hold however far the game rocks it. A star has five arms."""
    want, problems = power_up_radius(asset.style), []
    for rock in ROCKS:
        triangles = list(rocked(asset, rock))
        where = f" when rocked by {rock:+.1f}" if rock else ""
        far = [r > SPIKE_TIP * want for r in outline_reach(triangles)]
        # A spike is a run of far directions with near ones on both sides, so a round thing has none.
        starts = [i for i in range(OUTLINE_STEPS) if far[i] and not far[i - 1]]
        tips = []
        for start in starts:
            length = next(n for n in range(OUTLINE_STEPS) if not far[(start + n) % OUTLINE_STEPS])
            tips.append(start + length / 2)
        widest = max(((b - a) % OUTLINE_STEPS for a, b in zip(tips, tips[1:] + tips[:1])),
                     default=0) * 360 / OUTLINE_STEPS
        if len(tips) < LEAST_SPIKES:
            problems.append(f"{len(tips)} spikes stand out seen from above{where}, "
                            f"needs {LEAST_SPIKES}")
        elif widest > WIDEST_BETWEEN_SPIKES:
            problems.append(f"no spike in {widest:.0f} degrees of the outline{where}")
        least = min((degrees_between(p, (0, 1, 0)) for corners in triangles for p in corners
                     if math.hypot(*p) > SPIKE_LONG * want), default=180)
        if least < SPIKE_LEAN:
            problems.append(f"a spike is {least:.0f} degrees from pointing at the camera{where}, "
                            f"needs {SPIKE_LEAN}")
    return problems


def drop_shaped(asset):
    """Seen from above, one pointed end up the screen (-z) and one round end. Jade has two."""
    points = [p for part in asset.model.parts for p in part.points]
    (_, _, tip), (_, _, end) = geometry.bounds(points)
    high = end - tip

    def wide(share):
        """The width at a share of the way from the tip to the round end."""
        at, sides = tip + share * high, []
        for part in asset.model.parts:
            for triangle in part.triangles:
                corners = [part.points[i] for i in triangle]
                for a, b in zip(corners, corners[1:] + corners[:1]):
                    if (a[2] - at) * (b[2] - at) < 0:
                        sides.append(a[0] + (b[0] - a[0]) * (at - a[2]) / (b[2] - a[2]))
        return max(sides) - min(sides) if sides else 0.0
    widest = max(wide(i / 20 + 0.001) for i in range(1, 20))
    problems = []
    if wide(0.101) > 0.3 * widest:
        problems.append("the drop has no pointed end up the screen (-z)")
    if wide(0.901) < 0.6 * widest:
        problems.append("the drop has no round end down the screen (+z)")
    return problems


# --- Door, button and rods -----------------------------------------------------

def only_parts(names):
    """The renderer finds what it moves by name and by number, so names and order must hold."""
    def check(asset):
        found = [part.name for part in asset.model.parts]
        return [] if found == list(names) else [f"objects are {found}, expected {list(names)}"]
    return check


def all_rods(asset):
    count = asset_config.load_balance()[0]["rods"]["count"]
    return only_parts([f"rod_{i}" for i in range(count)])(asset)


def door_size(style):
    wide = 2 * style["sharedSizes"]["shaftRadiusM"]["value"]
    return [wide, style["sharedSizes"]["doorThicknessM"]["value"], wide]


def door_halves(asset):
    """Each half fills its side of the shaft, up to a straight edge where it touches the other."""
    radius = asset.style["sharedSizes"]["shaftRadiusM"]["value"]
    problems = []
    for part in asset.model.parts:
        side = 1 if part.name == "half_right" else -1
        high = asset.style["sharedSizes"]["doorThicknessM"]["value"] / 2
        low, top = (f(p[1] for p in part.points) for f in (min, max))
        if abs(low + high) > HAIR_M or abs(top - high) > HAIR_M:
            problems.append(f"{part.name}: is from {low:.3f} to {top:.3f} m high, "
                            f"expected {-high:.3f} to {high:.3f}")
        across = min(side * p[0] for p in part.points)
        if abs(across) > HAIR_M:
            problems.append(f"{part.name}: its straight edge is at {across:.3f} m, expected 0")
        for degrees in range(-90, 91, mech.RIM_STEP):
            place = (side * radius * math.cos(math.radians(degrees)),
                     radius * math.sin(math.radians(degrees)))
            if not any(math.dist(place, (p[0], p[2])) < HAIR_M * 2 for p in part.points):
                problems.append(f"{part.name}: has no corner on the rim at {degrees} degrees")
                break
        area = sum(max(geometry.face_normal(part.points, t)[1], 0) for t in part.triangles) / 2
        want = 36 * radius ** 2 * math.sin(math.radians(mech.RIM_STEP)) / 2
        if abs(area - want) > want * 0.001:
            problems.append(f"{part.name}: covers {area / want:.1%} of its side seen from above")
        flat = sum(-geometry.face_normal(part.points, t)[1] for t in part.triangles
                   if all(abs(part.points[i][1] + high) < HAIR_M for i in t)) / 2
        if abs(flat - want) > want * 0.001:
            problems.append(f"{part.name}: its flat side is not below, away from the camera")
    return problems


def button_glass(asset):
    """The glass is the ball that the rules hit, and the sign stays inside it."""
    want = asset.style["sharedSizes"]["buttonRadiusM"]["value"]
    problems = []
    for part in asset.model.parts:
        reach = [math.hypot(*p) for p in part.points]
        off = sum(abs(r - want) > want * SIZE_TOLERANCE for r in reach)
        if part.name == "glass" and off:
            problems.append(f"glass: {off} points are off the ball of {want} m")
        elif part.name != "glass" and max(reach) > want + HAIR_M:
            problems.append(f"{part.name}: reaches {max(reach):.3f} m, out of the ball")
        if part.name != "glass":
            problems += [f"{part.name}: {problem}" for problem in sign_problems(part, want)]
    return problems


def sign_problems(part, ball):
    """A ring at the widest place of the ball, and in it arrows to -x and +x, the way the halves
    of the door go. Their smaller side is on top, so that the light shows their edges."""
    ring = [p for p in part.points if math.hypot(p[0], p[2]) > SIGN_RING * ball]
    arrows = [p for p in part.points if math.hypot(p[0], p[2]) <= SIGN_RING * ball]
    if not ring or max(math.hypot(p[0], p[2]) for p in ring) < 0.98 * ball:
        return ["has no ring at the widest place of the ball"]
    problems = []
    for side in (1, -1):
        arrow = [p for p in arrows if side * p[0] > 0]
        tip = max((side * p[0] for p in arrow), default=0)
        at_tip = [abs(p[2]) for p in arrow if side * p[0] > tip - HAIR_M]
        foot = max((abs(p[2]) for p in arrow if side * p[0] < tip / 2), default=0)
        if tip < SIGN_TIP * ball or max(at_tip) > 0.1 * foot or foot < tip / 3:
            problems.append(f"has no arrow to {'+' if side > 0 else '-'}x")
            continue
        top = max(p[1] for p in arrow)
        if max(side * p[0] for p in arrow if p[1] > top - HAIR_M) > tip - 0.01 * ball:
            problems.append("is upside down: the smaller side of the arrows is not on top")
    return problems


def rods_in_place(asset):
    """Every rod has its origin at its hinge, and is as long and thick as in the rules."""
    sizes = asset.style["sharedSizes"]
    radius, length = sizes["rodRadiusM"]["value"], sizes["rodLengthM"]["value"]
    hinge, count = asset.style["sharedSizes"]["shaftRadiusM"]["value"], len(asset.model.parts)
    problems = []
    for number, part in enumerate(asset.model.parts):
        turn = math.tau * number / count  # From +x towards +z.
        x, z = math.cos(turn), math.sin(turn)
        if math.dist(part.position, (hinge * x, 0, hinge * z)) > OUTLINE_TOLERANCE_M:
            problems.append(f"{part.name}: its origin is not at its hinge")
        along = [-(p[0] * x + p[2] * z) for p in part.points]
        if (abs(min(along) + radius) > OUTLINE_TOLERANCE_M
                or abs(max(along) - length - radius) > OUTLINE_TOLERANCE_M):
            problems.append(f"{part.name}: runs from {min(along):.3f} to {max(along):.3f} m from "
                            f"its hinge, expected {-radius:.3f} to {length + radius:.3f}")
        # The round ends reach as far from the middle line, so they would hide a thin rod.
        away = max((math.dist(p, [-x * a, 0, -z * a]) for p, a in zip(part.points, along)
                    if -OUTLINE_TOLERANCE_M <= a <= length + OUTLINE_TOLERANCE_M), default=0)
        if abs(away - radius) > OUTLINE_TOLERANCE_M:
            problems.append(f"{part.name}: has a radius of {away:.3f} m between its hinge and its "
                            f"end, expected {radius:.3f}")
    return problems


def piece_sizes(asset):
    """The number of pieces, and none of them tiny or huge."""
    count = len(asset.model.parts)
    if count != gems.PIECES:
        return [f"has {count} pieces, expected {gems.PIECES}"]
    volumes = [geometry.volume_and_centre(p.points, p.triangles)[0] for p in asset.model.parts]
    low, high = gems.SMALLEST_PIECE - 0.001, gems.LARGEST_PIECE + 0.001  # Rounding.
    return [f"{part.name}: holds {volume / sum(volumes):.1%} of the gem, "
            f"expected {gems.SMALLEST_PIECE:.0%} to {gems.LARGEST_PIECE:.0%}"
            for part, volume in zip(asset.model.parts, volumes)
            if not low <= volume / sum(volumes) <= high]


def whole_again(kind):
    """In place, the pieces are the whole gem: every side is either a part of its surface or lies
    exactly on the side of another piece."""
    def check(asset):
        points, faces = gems.cut(asset.style, kind)
        points = [(x, z, -y) for x, y, z in points]
        gem = gems.triangles_of(faces)
        planes = []
        for triangle in gem:
            normal = geometry.face_normal(points, triangle)
            length = math.hypot(*normal)
            planes.append(([v / length for v in normal], points[triangle[0]]))
        corners, sides = [], {}

        def corner(place):
            """The number of a point, the same for all that are in one place."""
            for number, other in enumerate(corners):
                if math.dist(place, other) < PIECE_POINTS_M:
                    return number
            corners.append(place)
            return len(corners) - 1
        for part in asset.model.parts:
            for triangle in part.triangles:
                place = [corner(tuple(v + at for v, at in zip(part.points[i], part.position)))
                         for i in triangle]
                start = place.index(min(place))
                key = tuple(place[start:] + place[:start])
                sides[key] = sides.get(key, 0) + 1

        surface = lost = 0
        for (a, b, c), count in sides.items():
            open_sides = count - sides.get((a, c, b), 0)
            if open_sides <= 0:
                continue
            normal = geometry.face_normal(corners, (a, b, c))
            length = math.hypot(*normal)
            if any(degrees_between(normal, up) < FLAT_NORMAL_DEGREES
                   and all(abs(geometry.dot(up, geometry.subtract(corners[i], at)))
                           < PIECE_POINTS_M for i in (a, b, c)) for up, at in planes):
                surface += open_sides * length / 2
            else:
                lost += open_sides
        want = sum(math.hypot(*geometry.face_normal(points, t)) for t in gem) / 2
        problems = [f"{lost} sides of pieces touch no other piece"] if lost else []
        if abs(surface - want) > want * 0.001:
            problems.append(f"the pieces have {surface / want:.1%} of the gem's surface")
        return problems
    return check


def cut_facets(asset):
    """Seen from above there are many facets, and none of them is so large that it looks flat."""
    seen = {}
    for part in asset.model.parts:
        for triangle in part.triangles:
            normal = geometry.face_normal(part.points, triangle)
            if normal[1] > 1e-9:
                length = math.hypot(*normal)
                key = tuple(round(v / length, 2) for v in normal)
                seen[key] = seen.get(key, 0) + normal[1]
    if not seen:
        return ["has no facets on top"]
    largest = max(seen.values()) / sum(seen.values())
    problems = []
    if len(seen) < FACETS_FROM_ABOVE:
        problems.append(f"has {len(seen)} facets seen from above, needs {FACETS_FROM_ABOVE}")
    if largest > LARGEST_FACET:
        problems.append(f"one facet is {largest:.0%} of the gem seen from above, "
                        f"the limit is {LARGEST_FACET:.0%}")
    return problems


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


def pane_size(pane_type):
    def size(style):
        pane = shards.pane_settings(style, pane_type)
        return [2 * pane.radius, pane.thickness, 2 * pane.radius]
    return size


def pane_type_of(asset):
    """Such as "thick", for glass_thick_whole and glass_thick_break_01."""
    return asset.name.split("_")[1]


def pane_of(asset):
    return shards.pane_settings(asset.style, pane_type_of(asset))


def whole_pane_size(pane_type):
    """A whole pane has only its bevel and flat top. Nobody sees the rest."""
    def size(style):
        pane = shards.pane_settings(style, pane_type)
        return [2 * pane.radius, pane.bevel, 2 * pane.radius]
    return size


def corners_at(part, find):
    """The corners at the lowest or highest height of an object, seen from above."""
    height = find(p[1] for p in part.points)
    return [seen_from_above(part, p) for p in part.points
            if abs(p[1] - height) <= BEVEL_TOLERANCE_M]


def seen_from_above(part, point):
    """A point of the model in Blender's x and y, like shards.py."""
    return point[0] + part.position[0], -(point[2] + part.position[2])


def hull(points):
    """The smallest convex outline around points. It skips corners that stick out by a hair."""
    points = sorted(set(points))

    def half(points):
        chain = []
        for p in points:
            while len(chain) > 1 and ((chain[-1][0] - chain[-2][0]) * (p[1] - chain[-2][1])
                                      - (chain[-1][1] - chain[-2][1]) * (p[0] - chain[-2][0])
                                      <= HAIR_M * math.dist(p, chain[-2])):
                chain.pop()
            chain.append(p)
        return chain[:-1]
    return half(points) + half(points[::-1])


def footprint(part):
    """The outline of an object seen from above, read from the model alone."""
    return hull([seen_from_above(part, p) for p in part.points])


def outline_difference(found, wanted):
    """The furthest any corner is from its partner, or None if the corner counts differ."""
    if len(found) != len(wanted):
        return None
    return min(max(math.dist(a, b) for a, b in zip(found[turn:] + found[:turn], wanted))
               for turn in range(len(found)))


def pane_outline(asset):
    """A whole pane has exactly the edge that shards.py gives the broken ones."""
    pane = pane_of(asset)
    problems = []
    for part in asset.model.parts:
        rim = shards.round_rim(pane)
        off = outline_difference(footprint(part), rim)
        if off is None or off > OUTLINE_TOLERANCE_M:
            problems.append(f"{part.name}: edge is not the {len(rim)}-sided pane outline")
    return problems


# Walls. lib/walls.py explains the two rules that keep glass and balls inside the shaft.

def upright(part):
    """(points, normals) of a model in Blender's axes, with z up, as lib/walls.py has them."""
    return [(x, -z, y) for x, y, z in part.points], [(x, -z, y) for x, y, z in part.normals]


def shaft_sizes(style):
    return (style["sharedSizes"]["shaftRadiusM"]["value"], style["choices"]["wallSectionHeightM"],
            style["choices"]["wallThicknessM"])


def solid_inside(asset):
    """The inside of a wall has no holes: with the outside and flat ends of any section it is closed.

    The file leaves those out, because nobody sees them. If it had them, or any other face at the
    ends, edges would belong to more than two faces here.
    """
    points, triangles = walls.without_shell(
        walls.section(walls.plain_layout(), *shaft_sizes(asset.style)))[1]
    return solid(asset, ([(x, z, -y) for x, y, z in points], triangles))


def wall_size(asset):
    """As high as every section, and nowhere thicker than a wall."""
    radius, height, thickness = shaft_sizes(asset.style)
    points = [p for part in asset.model.parts for p in part.points]
    low, high = geometry.bounds(points)
    reach = max(math.hypot(x, z) for x, _, z in points)
    problems = []
    if abs(high[1] - low[1] - height) > height * SIZE_TOLERANCE:
        problems.append(f"y size is {high[1] - low[1]:.3f} m, expected {height:.3f} m")
    if reach > radius + thickness:
        problems.append(f"reaches {reach - radius:.3f} m behind the shaft radius, "
                        f"the limit is {thickness} m")
    return problems


def centred_on_shaft(asset):
    """The centre point is halfway up. That it is the middle of the shaft follows from joins()."""
    low, high = geometry.bounds([p for part in asset.model.parts for p in part.points])
    off = abs(low[1] + high[1]) / 2
    return ([] if off <= CENTRE_TOLERANCE_M
            else [f"centre point is {off:.3f} m from the middle of the section"])


def outside_shaft(asset):
    """No part of a wall is where the game lets balls and glass be."""
    radius = shaft_sizes(asset.style)[0]
    nearest = min(walls.nearest_distance(upright(part)[0], part.triangles)
                  for part in asset.model.parts)
    return ([] if nearest >= radius
            else [f"reaches {radius - nearest:.4f} m into the shaft"])


def rim_near_wall(asset):
    """A pane at any height has the wall close behind most of its rim."""
    radius, height, _ = shaft_sizes(asset.style)
    return [problem for part in asset.model.parts
            for problem in walls.rim_problems(upright(part)[0], part.triangles, radius, height)]


def joins(asset):
    """Both ends have the places and normals that every section has, so no joint shows."""
    radius, height, thickness = shaft_sizes(asset.style)
    plain = walls.section(walls.plain_layout(), radius, height, thickness)
    problems = []
    for part in asset.model.parts:
        points, normals = upright(part)
        own = [normals[i] for t in part.triangles for i in t]
        for up, label in ((1, "upper"), (-1, "lower")):
            wanted = walls.end_corners(plain.points, plain.triangles, plain.normals, up, height,
                                       radius)
            found = walls.end_corners(points, part.triangles, own, up, height, radius)

            def alone(some, others):
                return sum(all(math.dist(a[:2], b[:2]) > JOIN_TOLERANCE_M
                               or math.dist(a[2:], b[2:]) > JOIN_NORMAL_TOLERANCE for b in others)
                           for a in some)
            count = max(alone(found, wanted), alone(wanted, found))
            if count:
                problems.append(f"{part.name}: {count} corners of the {label} end do not fit "
                                "the next section")
    return problems


def no_dents(asset):
    """The light shows rounded blocks: their normals open outwards along every edge."""
    problems = []
    for part in asset.model.parts:
        points, normals = upright(part)
        closing, place = walls.most_closing(points, part.triangles, [
            normals[i] for t in part.triangles for i in t], shaft_sizes(asset.style)[0])
        if closing > DENT_TOLERANCE:
            x, y, z = place
            problems.append(f"{part.name}: looks dented near x {x:.2f}, y {z:.2f}, z {-y:.2f}: "
                            f"normals lean together by {closing:.3f}, the limit is "
                            f"{DENT_TOLERANCE}")
    return problems


def wall_texture_places(asset):
    """The texture runs on from one section to the next and once around without a break."""
    radius, height, _ = shaft_sizes(asset.style)
    problems = []
    for part in asset.model.parts:
        if len(part.uvs) != len(part.points):
            problems.append(f"{part.name}: texture positions are missing")
            continue
        wrong = 0
        for (x, y, z), (u, v) in zip(part.points, part.uvs):
            around = math.atan2(-z, x) / math.tau * walls.UV_AROUND - u
            # GLB files count v from the top of the image, Blender from the bottom.
            up = 1 - (y / height + 0.5) * walls.UV_UP - v
            wrong += any(abs(off - round(off)) > 0.001 for off in (around, up))
        if wrong:
            problems.append(f"{part.name}: the texture is out of place at {wrong} points")
    return problems


def prop_places(asset):
    """The JSON file belongs to this wall, and every place in it is free and out of the way."""
    try:
        data = glb.strict_json((asset.folder / f"{asset.name}.json").read_text(encoding="utf-8"))
        want = {"name": asset.name, "seed": asset.entry["seed"],
                "twistDegrees": walls.TWIST_DEGREES, "turnDegrees": walls.TURN_DEGREES}
        problems = [f"place file: {key} is {data[key]!r}, expected {value!r}"
                    for key, value in want.items() if data[key] != value]
        spots = [{key: float(spot[key]) for key in ("x", "y", "z", "turn", "width", "height")}
                 for spot in data["propSpots"]]
    except (OSError, ValueError, KeyError, TypeError, glb.GlbError) as error:
        return [f"place file: {error!r}"]
    if not spots:
        problems.append("place file: has no places for props")
    points, triangles = upright(asset.model.parts[0])[0], asset.model.parts[0].triangles
    return problems + [f"place {n}: {problem}" for n, spot in enumerate(spots) for problem in
                       walls.spot_problems(spot, points, triangles, shaft_sizes(asset.style)[0])]


def stands(asset):
    """A prop's centre point is in the middle of its base, so it can be put on a floor."""
    low, high = geometry.bounds([p for part in asset.model.parts for p in part.points])
    off = max(abs(low[1]), abs(low[0] + high[0]) / 2, abs(low[2] + high[2]) / 2)
    return ([] if off <= CENTRE_TOLERANCE_M
            else [f"centre point is {off:.3f} m from the middle of the base"])


def fits_niche(asset):
    low, high = geometry.bounds([p for part in asset.model.parts for p in part.points])
    return [f"{label} is {b - a:.3f} m, but the place for a prop has {most} m"
            for label, a, b, most in zip(("width", "height", "depth"), low, high,
                                         walls.PROP_BOX_M) if b - a > most]


def bright_steps(asset):
    """Facets next to each other differ clearly in brightness, however the gem is turned."""
    light = [v / math.hypot(*GAME_LIGHT) for v in GAME_LIGHT]
    edges, normals = {}, []
    for part in asset.model.parts:
        for triangle in part.triangles:
            normal = geometry.face_normal(part.points, triangle)
            length = math.hypot(*normal)
            if normal[1] <= 0.02 * length:
                continue  # Not seen from above.
            normals.append([v / length for v in normal])
            corners = [part.points[i] for i in triangle]
            for a, b in zip(corners, corners[1:] + corners[:1]):
                edges.setdefault(frozenset((a, b)), []).append(len(normals) - 1)
    pairs = [(math.dist(*((x, z) for x, _, z in edge)), *(normals[n] for n in faces))
             for edge, faces in edges.items() if len(faces) == 2
             and degrees_between(*(normals[n] for n in faces)) > FLAT_NORMAL_DEGREES]
    total = sum(length for length, _, _ in pairs)
    if not total:
        return ["has no edges between facets on top"]
    averages, weak = [], []
    for turn in range(0, 360, 15):
        c, s = math.cos(math.radians(turn)), math.sin(math.radians(turn))
        lit = (light[0] * c - light[2] * s, light[1], light[0] * s + light[2] * c)
        steps = [(length, LIGHT_SHARE * abs(max(geometry.dot(a, lit), 0.0)
                                            - max(geometry.dot(b, lit), 0.0)))
                 for length, a, b in pairs]
        averages.append(sum(length * step for length, step in steps) / total)
        weak.append(sum(length for length, step in steps if step < WEAK_STEP) / total)
    problems = []
    if min(averages) < FACET_STEP:
        problems.append(f"facets next to each other differ by {min(averages):.3f} in brightness, "
                        f"needs {FACET_STEP}")
    if max(weak) > WEAK_EDGES:
        problems.append(f"{max(weak):.0%} of the edges between facets hardly show, "
                        f"the limit is {WEAK_EDGES:.0%}")
    return problems


# The shadow baked into walls and props. The game multiplies light by the red channel of COLOR_0.

def baked_shadow(asset):
    """Every corner has a grey shade: about 1 where it is open and near 0 in the deepest places."""
    problems = []
    for part in asset.model.parts:
        if len(part.colours) != len(part.points):
            problems.append(f"{part.name}: the baked shadow is missing")
            continue
        if any(max(c[:3]) - min(c[:3]) > SHADE_TOLERANCE or min(c) < 0 or max(c) > 1
               or c[3] < 1 for c in part.colours):
            problems.append(f"{part.name}: the baked shadow must be grey from 0 to 1, with alpha 1")
        used = [part.colours[i][0] for t in part.triangles for i in t]
        if max(used) < OPEN_SHADE:
            problems.append(f"{part.name}: no place is lighter than {max(used):.2f}, "
                            f"needs {OPEN_SHADE}")
        if min(used) > CLOSED_SHADE:
            problems.append(f"{part.name}: no place is darker than {min(used):.2f}, "
                            f"needs {CLOSED_SHADE}")
    return problems


def even_shadow(asset):
    """No ragged teeth of shadow, as where two shapes pass through each other."""
    problems = []
    for part in asset.model.parts:
        if len(part.colours) != len(part.points):
            continue  # baked_shadow reports it.
        steps = [max(shades) - min(shades) for shades in (
            [part.colours[i][0] for i in t] for t in part.triangles)]
        ragged = sum(step > SHADE_STEP for step in steps)
        if ragged:
            problems.append(f"{part.name}: the baked shadow is ragged: it changes by over "
                            f"{SHADE_STEP} in {ragged} triangles")
    return problems


def wall_shadow(asset):
    """Dark in the joints, light on the whole, and the same at the ends of every section."""
    radius, height, _ = shaft_sizes(asset.style)
    problems = []
    for part in asset.model.parts:
        if len(part.colours) != len(part.points):
            continue  # baked_shadow reports it.
        light = area = 0.0
        joints, wrong = [], 0
        for triangle in part.triangles:
            points = [part.points[i] for i in triangle]
            depths = [math.hypot(x, z) - radius for x, _, z in points]
            shades = [part.colours[i][0] for i in triangle]
            size = math.hypot(*geometry.face_normal(part.points, triangle))
            light, area = light + size * sum(shades) / 3, area + size
            joints += [s for d, s in zip(depths, shades) if abs(d - walls.JOINT_M) < 0.001]
            wrong += sum(abs(s - walls.end_shade(d)) > SHADE_TOLERANCE
                         for (_, y, _), d, s in zip(points, depths, shades)
                         if abs(abs(y) - height / 2) < 1e-4)
        if wrong:
            problems.append(f"{part.name}: {wrong} corners at the ends have another shade than "
                            "the next section")
        if light < WALL_LIGHT * area:
            problems.append(f"{part.name}: the baked shadow leaves {light / area:.2f} of the "
                            f"light, needs {WALL_LIGHT}")
        if sum(joints) > JOINT_SHADE * len(joints):
            problems.append(f"{part.name}: joints have a shade of {sum(joints) / len(joints):.2f}, "
                            f"the limit is {JOINT_SHADE}")
    return problems


# The app icon is three pictures. Each is rows of values, 3 or 4 for every pixel.

@dataclass
class Icon:
    name: str
    style: dict
    sizes: list  # Bytes of each file.
    whole: list
    front: list
    back: list


def icon_sizes(icon):
    sizes = icon.style["imageSizes"]
    layer = sizes["adaptiveIconPx"]
    return [f"{label} is {len(rows[0]) // values} x {len(rows)}, expected {wide} x {high}"
            for label, rows, values, wide, high in (
                ("icon", icon.whole, 3, sizes["storeIconWidthPx"], sizes["storeIconHeightPx"]),
                ("foreground", icon.front, 4, layer, layer),
                ("background", icon.back, 3, layer, layer))
            if (len(rows[0]) // values, len(rows)) != (wide, high)]


def icon_bytes(icon):
    return [f"a file is {size} bytes, the limit is {ICON_BYTES}"
            for size in icon.sizes if size > ICON_BYTES]


def icon_circle(icon):
    """Phones may cut off all but the middle circle, so the subject is inside it and fills it."""
    layer, circle = (icon.style["imageSizes"][key]
                     for key in ("adaptiveIconPx", "adaptiveIconCirclePx"))
    reach = max((math.hypot(x + 0.5 - layer / 2, y + 0.5 - layer / 2)
                 for y, row in enumerate(icon.front) for x, alpha in enumerate(row[3::4])
                 if alpha > 8), default=0)
    if reach > circle / 2 + 1:
        return [f"foreground reaches {reach:.0f} px from the middle, the limit is {circle // 2}"]
    return ([] if reach > circle * 0.45
            else [f"foreground reaches only {reach:.0f} px, so the icon looks small"])


def icon_reads_small(icon):
    """At 48 px the lightest and darkest fifths of the middle circle are far apart."""
    small, size = [], icon.style["appIcon"]["readableAtPx"]
    side = len(icon.whole)
    for v in range(size):
        rows = icon.whole[v * side // size:(v + 1) * side // size]
        for u in range(size):
            if math.hypot(u + 0.5 - size / 2, v + 0.5 - size / 2) > size * 0.44:
                continue
            low, high = u * side // size, (u + 1) * side // size
            colour = [sum(sum(row[3 * low + c:3 * high:3]) for row in rows)
                      / (len(rows) * (high - low)) for c in range(3)]
            small.append(asset_config.lightness("#%02X%02X%02X" % tuple(map(round, colour))))
    small.sort()
    fifth = len(small) // 5
    step = (sum(small[-fifth:]) - sum(small[:fifth])) / fifth
    return ([] if step >= BRIGHT_STEP
            else [f"light and dark differ by {step:.2f} at {size} px, needs {BRIGHT_STEP}"])


# Textures get the rows of pixels, from the top down.

@dataclass
class Texture:
    name: str
    style: dict
    rows: list


def texture_size(texture):
    want = texture.style["imageSizes"]["wallTexturePx"]
    found = (len(texture.rows[0]), len(texture.rows))
    return [] if found == (want, want) else [f"is {found[0]} x {found[1]}, expected {want} square"]


def quiet(texture):
    """Almost white and nearly even, because the style allows no detailed textures."""
    values = [v for row in texture.rows for v in row]
    low, high = min(values), max(values)
    problems = []
    if low < TEXTURE_DARKEST:
        problems.append(f"is as dark as {low}, the limit is {TEXTURE_DARKEST}")
    if high < 250:
        problems.append(f"is nowhere brighter than {high}, so it would dull the walls")
    if high - low < 8:
        problems.append("is one flat colour")
    return problems


def _steps(texture):
    """The biggest steps between pixels next to each other: (inside, across the borders)."""
    rows = texture.rows
    size, tall = len(rows[0]), len(rows)
    inside = max(max(abs(row[x] - row[x - 1]) for row in rows for x in range(1, size)),
                 max(abs(a - b) for above, below in zip(rows, rows[1:])
                     for a, b in zip(above, below)))
    across = max(max(abs(row[0] - row[-1]) for row in rows),
                 max(abs(a - b) for a, b in zip(rows[0], rows[tall - 1])))
    return inside, across


def seamless(texture):
    inside, across = _steps(texture)
    return ([] if across <= inside
            else [f"has a seam: a step of {across} across its border, and at most {inside} inside"])


def soft(texture):
    inside, _ = _steps(texture)
    return ([] if inside <= TEXTURE_STEP
            else [f"has a hard edge: a step of {inside}, the limit is {TEXTURE_STEP}"])


def solid_from_above(asset):
    """A whole pane has no holes once the side and bottom that nobody sees are added.

    If the file had them, edges would belong to more than two faces here.
    """
    return solid(asset, pane_shell(asset))


def pane_shell(asset):
    return _as_model(*shards.whole_pane_shell(pane_of(asset)))


def _as_model(points, faces):
    """Blender's axes to those of the model, and faces to triangles."""
    return ([(x, z, -y) for x, y, z in points],
            [(f[0], f[i], f[i + 1]) for f in faces for i in range(1, len(f) - 1)])


def on_its_middle(asset):
    """The bevel of a whole pane starts at height 0. pane_outline() sees a sideways shift.

    The shader finds the lines of an edge by that height. Flat glass is then halfway through.
    """
    pane = pane_of(asset)
    problems = []
    for part in asset.model.parts:
        off = max(p[1] for p in part.points) - shards.heights(pane)[2]
        if abs(off) > OUTLINE_TOLERANCE_M:
            problems.append(f"{part.name}: top is {off:.4f} m from its place above the origin")
    return problems


def inset_corners(outline, amount):
    """The corners left when every side of an anticlockwise outline moves in by `amount`."""
    left = outline
    for a, b in zip(outline, outline[1:] + outline[:1]):
        dx, dy = (b[0] - a[0]) / math.dist(a, b), (b[1] - a[1]) / math.dist(a, b)
        start = a[0] - dy * amount, a[1] + dx * amount
        left = shards._split(left, start, (start[0] + dx, start[1] + dy))[0]
    return left


def bulged(outline, pane):
    """A shard's outline with the rounder rim: the part of the whole pane inside its cracks.

    shards.rounded() gets there in another way, by moving the corners.
    """
    rim = shards.rim_outline(pane)
    left = shards.round_rim(pane)
    for a, b in zip(outline, outline[1:] + outline[:1]):
        if not any(max(abs(shards._side(p, q, a)), abs(shards._side(p, q, b)))
                   <= OUTLINE_TOLERANCE_M for p, q in zip(rim, rim[1:] + rim[:1])):
            left = shards._split(left, a, b)[0]
    return left


def on_round_rim(a, b, pane):
    """Whether the edge a-b is part of the pane's outer edge."""
    sides = shards.RIM_SIDES * shards.ROUND_STEPS
    middle = math.hypot(a[0] + b[0], a[1] + b[1]) / 2
    return middle >= pane.radius * math.cos(math.pi / sides) - OUTLINE_TOLERANCE_M


def out_of_place(found, wanted):
    """How many corners have no partner, looking from the model and from the wanted shape."""
    def alone(some, others):
        places = []  # Two corners in the same place count once.
        for a in some:
            if (all(math.dist(a, b) > BEVEL_TOLERANCE_M for b in others)
                    and all(math.dist(a, b) > HAIR_M for b in places)):
                places.append(a)
        return len(places)
    return max(alone(set(found), wanted), alone(wanted, found))


def bevel_on_top(asset):
    """The bevel is on the top edge only, and has the right width and height all the way round.

    Every point must be a corner of the bottom face, of the edge under the bevel, or of the
    top face, and none may be missing. That is exact, because the bevel is too small a share
    of the glass for glass_volume to notice. The sizes are measured too, to explain a mistake.

    A shard is as wide at the bottom as under the bevel, except at the pane's rim. There the
    bottom has the outline of the shard file, and the edge under the bevel is rounder.
    A whole pane has no bottom face: its lowest points are the edge under the bevel.
    """
    pane = pane_of(asset)
    want = pane.bevel
    whole = asset.name.endswith("_whole")
    problems = []
    for part in asset.model.parts:
        outline = footprint(part)
        points = [(seen_from_above(part, p), p[1]) for p in part.points]
        low, high = min(y for _, y in points), max(y for _, y in points)
        bottom, top = corners_at(part, min), corners_at(part, max)
        middle = [place for place, y in points
                  if min(y - low, high - y) > BEVEL_TOLERANCE_M]
        rings = [("top", top, inset_corners(outline, want))]
        if whole:
            rings += [("bottom", bottom, outline), ("middle", middle, [])]
        else:
            rings += [("bottom", bottom, hull(bottom)),
                      ("middle", middle, bulged(hull(bottom), pane))]
        for label, found, wanted in rings:
            count = out_of_place(found, wanted)
            if count:
                problems.append(f"{part.name}: {count} {label} corners are out of place")

        edges = list(zip(outline, outline[1:] + outline[:1]))

        def cut_back(face, edges=edges):
            """For each side of the outline, how far inside it the nearest point of a face is."""
            return [min(((b[0] - a[0]) * (p[1] - a[1]) - (b[1] - a[1]) * (p[0] - a[0]))
                        / math.dist(a, b) for p in face)
                    for a, b in edges]

        cracks = [edge for edge in edges if whole or not on_round_rim(*edge, pane)]
        most = max(cut_back(bottom, cracks), default=0.0)
        if most > BEVEL_TOLERANCE_M:
            problems.append(f"{part.name}: bottom edge is cut back by {most:.4f} m, "
                            "but only the top edge may have a bevel")
        # Beside a short side the neighbours' bevels meet first, so its own is wider there.
        extra = [max(0.0, width - want) for width in cut_back(inset_corners(outline, want))]
        widths = [width - more for width, more in zip(cut_back(top), extra)]
        heights = [high - max(y for place, y in points
                              if math.dist(place, corner) <= OUTLINE_TOLERANCE_M)
                   for corner in outline]
        wide, tall = (max(values, key=lambda v: abs(v - want)) for values in (widths, heights))
        if max(abs(wide - want), abs(tall - want)) > BEVEL_TOLERANCE_M:
            problems.append(f"{part.name}: top edge bevel is {abs(wide):.4f} m wide and "
                            f"{abs(tall):.4f} m high, expected {want:.4f} m both ways")
    return problems


def glass_volume(asset):
    """Each object fills its own outline to the full thickness, less the bevel.

    A whole pane is measured with the side and bottom that its file leaves out.
    """
    pane = pane_of(asset)
    whole = asset.name.endswith("_whole")
    problems = []
    for part in asset.model.parts:
        outline = footprint(part)
        bottom, foot, half, top = (abs(shards.area(o)) for o in (
            outline if whole else hull(corners_at(part, min)), outline,
            inset_corners(outline, pane.bevel / 2), inset_corners(outline, pane.bevel)))
        want = ((bottom + foot) / 2 * (pane.thickness - pane.bevel)
                + (foot + 4 * half + top) / 6 * pane.bevel)
        found, _ = geometry.volume_and_centre(*geometry.joined(
            (part.points, part.triangles), pane_shell(asset) if whole else None))
        if abs(found - want) > want * VOLUME_TOLERANCE:
            problems.append(f"{part.name}: glass volume is {found:.5f} m3, expected {want:.5f} m3")
    return problems


def centred_in_outline(asset):
    """Each shard's origin is the area centre of its bottom face, where the bevel starts.

    That is halfway through flat glass. In thick glass it is nearer to the top: see on_its_middle().

    The bottom face has the outline of the shard file, without the bulge of the rounder rim.

    The bevel moves the centre of the volume up to 7 mm from there on long, sharp shards, so
    `centred` does not fit. The game needs the origin and the shard file's centre to agree,
    and this is held ten times closer.
    """
    bottom, _, top = shards.heights(pane_of(asset))
    problems = []
    for part in asset.model.parts:
        x, y = shards.centroid(hull(corners_at(part, min)))
        off = math.dist((x, -y), (part.position[0], part.position[2]))
        if off > OUTLINE_TOLERANCE_M:
            problems.append(f"{part.name}: origin is {off:.4f} m from the middle of its outline")
        low, high = min(p[1] for p in part.points), max(p[1] for p in part.points)
        if max(abs(low - bottom), abs(high - top)) > OUTLINE_TOLERANCE_M:
            problems.append(f"{part.name}: glass runs from {low:.4f} to {high:.4f} m, expected "
                            f"{bottom:.4f} to {top:.4f} m from its origin")
    return problems


def shard_count(asset):
    count = len(asset.model.parts)
    return ([] if shards.MIN_SHARDS <= count <= shards.MAX_SHARDS else
            [f"has {count} shard objects, needs {shards.MIN_SHARDS} to {shards.MAX_SHARDS}"])


def shard_fill(asset):
    """The shards in the model cover the pane, whatever the shard file says.

    Together they are as large as the whole pane, so its edge does not move when it breaks.
    """
    pieces = [shards.Shard(i, None, footprint(part), None, None)
              for i, part in enumerate(asset.model.parts)]
    pane = pane_of(asset)
    share = shards.fill(pieces, pane)
    if share < shards.MIN_FILL:
        return [f"shard objects fill {share:.1%} of the pane, needs {shards.MIN_FILL:.0%}"]
    gap = shards.area(shards.round_rim(pane)) - sum(shards.area(s.outline) for s in pieces)
    return ([] if abs(gap) <= GAP_TOLERANCE_M2
            else [f"shard objects cover {-gap:+.4f} m2 compared with the whole pane"])


def shard_file(asset):
    """The JSON belongs to this asset and follows every rule in shards.problems()."""
    try:
        data = asset.shards()
        pieces = shards.from_data(data)
    except (shards.ShardError, glb.GlbError) as error:
        return [f"shard file: {error}"]
    pane = pane_of(asset)
    args = asset.entry["args"]
    want = {"name": asset.name, "type": args[args.index("--type") + 1],
            "pattern": int(args[args.index("--pattern") + 1]), "seed": asset.entry["seed"],
            "radius": pane.radius, "thickness": pane.thickness}
    return ([f"shard file: {key} is {data[key]!r}, expected {value!r}"
             for key, value in want.items() if data[key] != value]
            + [f"shard file: {problem}" for problem in shards.problems(pieces, pane)])


def shards_match(asset):
    """Every shard in the file is an object in the model, with the same place and outline.

    The bottom face has exactly the outline in the file. bevel_on_top() allows the glass above it
    to stand out at the pane's rim only, as far as the rounder rim.

    The file's z is minus Blender's y, which is also the model's z. A file with z the wrong
    way round is a valid pattern by itself, and only this check sees it.
    """
    wanted = {shards.object_name(s.id): s for s in shards.from_data(asset.shards())}
    found = {part.name: part for part in asset.model.parts}
    problems = [f"{name} is in the shard file but not in the model"
                for name in wanted if name not in found]
    problems += [f"{name} is in the model but not in the shard file"
                 for name in found if name not in wanted]
    for name in wanted.keys() & found.keys():
        x, y, z = found[name].position
        off = math.dist((x, y, -z), (wanted[name].centre[0], 0, wanted[name].centre[1]))
        if off > OUTLINE_TOLERANCE_M:
            problems.append(f"{name}: origin is {off:.4f} m from its centre in the shard file")
        off = outline_difference(hull(corners_at(found[name], min)), wanted[name].outline)
        if off is None:
            problems.append(f"{name}: outline has a different number of corners in the shard file")
        elif off > OUTLINE_TOLERANCE_M:
            problems.append(f"{name}: outline is {off:.4f} m from the one in the shard file")
    return sorted(problems)


# Panes with an opening. Glass beside it is hollow, so hull() cannot read its outline. These rules
# follow the edges of the model instead, and compare them with shapes worked out here.

def level_rings(asset, part):
    """The closed outlines of glass at the top, under the bevel ("foot") and at the bottom.

    Each is a list of corners in Blender's x and y, with the glass on its left. A corner at any
    other height is a problem. Returns (rings by name, problems).
    """
    pane = pane_of(asset)
    heights = dict(zip(("bottom", "foot", "top"), shards.heights(pane)))

    def level(point):
        return next((name for name, height in heights.items()
                     if abs(point[1] - height) <= OUTLINE_TOLERANCE_M), None)
    levels = [level(p) for p in part.points]
    lost = {p for p, name in zip(part.points, levels) if name is None}
    problems = [f"{part.name}: {len(lost)} corners are at a wrong height"] if lost else []
    following = {name: {} for name in heights}
    for triangle in part.triangles:
        for n in range(3):
            a, b, c = triangle[n], triangle[(n + 1) % 3], triangle[(n + 2) % 3]
            name = levels[a]
            if name is None or name != levels[b] or name == levels[c]:
                continue
            up = part.points[c][1] > part.points[a][1]
            # Seen from outside, glass above an edge runs along the outline and glass below it back.
            if up and name != "top":
                following[name][part.points[a]] = part.points[b]
            elif not up and name == "top":
                following[name][part.points[b]] = part.points[a]
    rings = {}
    for name, after in following.items():
        rings[name] = []
        while after:
            ring = [min(after)]
            while ring[-1] in after:
                ring.append(after.pop(ring[-1]))
            if ring[0] != ring[-1]:
                problems.append(f"{part.name}: the {name} outline is not closed")
            rings[name].append([seen_from_above(part, p) for p in ring[:-1]])
        rings[name].sort(key=shards.area, reverse=True)
        used = {p for ring in rings[name] for p in ring}
        inside = {seen_from_above(part, p) for p, at in zip(part.points, levels) if at == name}
        if inside - used:
            problems.append(f"{part.name}: {len(inside - used)} {name} corners are not on an edge")
    return rings, problems


def hollow_bevel(asset):
    """Every side of the glass has a bevel along its top, of the right width and height."""
    want = pane_of(asset).bevel
    problems = []
    for part in asset.model.parts:
        rings, found = level_rings(asset, part)
        problems += found
        foot = [edge for ring in rings["foot"] for edge in zip(ring, ring[1:] + ring[:1])]
        top = [edge for ring in rings["top"] for edge in zip(ring, ring[1:] + ring[:1])]

        def beside(low, high):
            """How far the flat top's side `high` is from having the right place beside `low`."""
            way = [(b[0] - a[0], b[1] - a[1]) for a, b in (low, high)]
            if way[0][0] * way[1][0] + way[0][1] * way[1][1] <= 0:
                return math.inf
            return max(abs(shards._side(*low, p) - want) for p in high)
        # A side shorter than the bevel may lose its own, because those next to it meet first.
        long = [low for low in foot if math.dist(*low) > 3 * want]
        off = max([min((beside(low, high) for high in top), default=math.inf) for low in long]
                  + [min((beside(low, high) for low in foot), default=math.inf) for high in top],
                  default=math.inf)
        near = min((shards._distance_to_edge(*low, p) for low in foot for p, _ in top),
                   default=0.0)
        if off > BEVEL_TOLERANCE_M or near < want - BEVEL_TOLERANCE_M:
            problems.append(f"{part.name}: the bevel is not {want:.4f} m wide on every side")
    return problems


def ring_difference(found, wanted):
    """The furthest any corner of either ring is from the other ring, or infinity if one lacks."""
    if not found or not wanted:
        return math.inf
    return max(min(shards._distance_to_edge(a, b, p) for a, b in zip(other, other[1:] + other[:1]))
               for ring, other in ((found, wanted), (wanted, found)) for p in ring)


def gap_outline(asset):
    """A whole pane has the round rim and the round opening, and only the opening has a side."""
    pane = pane_of(asset)
    rim, hole = shards.round_rim(pane), shards.round_opening(pane)[::-1]
    problems = []
    for part in asset.model.parts:
        rings, _ = level_rings(asset, part)
        for name, wanted in (("foot", [rim, hole]), ("bottom", [hole])):
            found = rings[name]
            if (len(found) != len(wanted) or any(
                    len(a) != len(b) or outline_difference(a, b) > OUTLINE_TOLERANCE_M
                    for a, b in zip(found, wanted))):
                problems.append(f"{part.name}: the {name} outline is not that of "
                                f"a {pane_type_of(asset)} pane")
    return problems


def beside_opening(outline, rim, pane):
    """The part of a pane with an opening inside a shard's cracks, for a rim that is round or straight.

    The cracks cut the rim to a convex shape that reaches a little into the opening. Then the
    opening is taken out of it. shards.rounded() gets there in another way, by moving corners.
    """
    straight_rim = shards.rim_outline(pane)
    left, hollow = rim, False
    middle = pane.opening.distance, 0.0
    for a, b in zip(outline, outline[1:] + outline[:1]):
        if any(max(abs(shards._side(p, q, a)), abs(shards._side(p, q, b))) <= OUTLINE_TOLERANCE_M
               for p, q in zip(straight_rim, straight_rim[1:] + straight_rim[:1])):
            continue
        if all(abs(math.dist(p, middle) - pane.opening.radius) <= shards.OPENING_SLACK_M
               for p in (a, b)):
            hollow = True
            length = math.dist(a, b)
            step = -(b[1] - a[1]) / length, (b[0] - a[0]) / length  # To the glass.
            a, b = ((p[0] - 0.08 * step[0], p[1] - 0.08 * step[1]) for p in (a, b))
        left = shards._split(left, a, b)[0]
    if not hollow:
        return left
    hole = shards.round_opening(pane)

    def in_hole(p):
        return all(shards._side(a, b, p) > 0 for a, b in zip(hole, hole[1:] + hole[:1]))
    ring = []
    for a, b in zip(left, left[1:] + left[:1]):
        if not in_hole(a):
            ring.append(a)
        if in_hole(a) == in_hole(b):
            continue
        low, high = 0.0, 1.0  # The place where a-b crosses the edge, by halving.
        for _ in range(50):
            half = (low + high) / 2
            place = a[0] + (b[0] - a[0]) * half, a[1] + (b[1] - a[1]) * half
            low, high = (half, high) if in_hole(place) == in_hole(a) else (low, half)
        ring.append(place)
        if in_hole(b):  # Clockwise along the opening, as far as it lies inside the cracks.
            def turned(p, start=place):
                return (math.atan2(start[1], start[0] - middle[0])
                        - math.atan2(p[1], p[0] - middle[0])) % math.tau
            ring += sorted((p for p in hole if all(
                shards._side(c, d, p) > 0 for c, d in zip(left, left[1:] + left[:1]))), key=turned)
    return ring


def gap_fill(asset):
    """The shards in the model cover as much as the whole pane, whatever the file says."""
    pane = pane_of(asset)
    glass = shards.area(shards.round_rim(pane)) - shards.area(shards.round_opening(pane))
    found = sum(shards.area(ring) for part in asset.model.parts
                for ring in level_rings(asset, part)[0]["foot"])
    return ([] if abs(glass - found) <= GAP_TOLERANCE_M2
            else [f"shard objects cover {found - glass:+.4f} m2 compared with the whole pane"])


def gap_match(asset):
    """Every shard in the file is an object in the model, with the same place and outline.

    The model may differ from the file only at the rim, above the bottom face, and at the opening:
    there it has the round edges of the whole pane.
    """
    pane = pane_of(asset)
    wanted = {shards.object_name(s.id): s for s in shards.from_data(asset.shards())}
    found = {part.name: part for part in asset.model.parts}
    problems = [f"{name} is in only one of the model and the shard file"
                for name in wanted.keys() ^ found.keys()]
    for name in wanted.keys() & found.keys():
        x, y, z = found[name].position
        off = math.dist((x, y, -z), (wanted[name].centre[0], 0, wanted[name].centre[1]))
        if off > OUTLINE_TOLERANCE_M:
            problems.append(f"{name}: origin is {off:.4f} m from its centre in the shard file")
        rings, _ = level_rings(asset, found[name])
        for level, rim in (("foot", shards.round_rim(pane)), ("bottom", shards.rim_outline(pane))):
            off = (ring_difference(rings[level][0], beside_opening(wanted[name].outline, rim, pane))
                   if len(rings[level]) == 1 else math.inf)
            if off > OUTLINE_TOLERANCE_M:
                problems.append(f"{name}: the {level} outline is {off:.4f} m from the one that "
                                "follows from the shard file")
    return sorted(problems)


# The whole iris pane. The game moves its blades by their numbers and the rules know their angles, but
# nothing in the shard files says where a blade is. So this is the only place to notice a mistake.

def blade_count():
    return asset_config.load_balance()[0]["irisPane"]["blades"]


def all_blades(asset):
    return only_parts([f"blade_{i}" for i in range(blade_count())])(asset)


def solid_blades(asset):
    """No blade has a hole once its bottom and its side at the rim are added, which nobody sees."""
    pane, names = pane_of(asset), [part.name for part in asset.model.parts]
    return solid(asset, lambda part: _as_model(*shards.blade_shell(pane, names.index(part.name))))


def blades_in_place(asset):
    """Blade k lies from k x 45 to (k + 1) x 45 degrees, from +x towards +z, with its tip in the
    middle of the pane, a bevel on every side and a side down to the bottom along both cuts.

    Every corner must be one of those worked out here, and none may be missing. The angles come from
    docs/assets.md and the balance, not from shards.py.
    """
    pane, wide = pane_of(asset), 360 / blade_count()
    step = 360 / (shards.RIM_SIDES * shards.ROUND_STEPS)
    problems = []
    for part in asset.model.parts:
        number = int(part.name.rpartition("_")[2])
        angles = [math.radians(number * wide + i * step) for i in range(round(wide / step) + 1)]
        # From the game's x and z to Blender's x and y, and so in the other order.
        rim = [(pane.radius * math.cos(a), -pane.radius * math.sin(a)) for a in angles[::-1]]
        outline = [(0.0, 0.0), *rim]
        levels = {"top": (pane.bevel, inset_corners(outline, pane.bevel)),
                  "foot": (0.0, outline),
                  "bottom": (pane.bevel - pane.thickness, [(0.0, 0.0), rim[0], rim[-1]])}
        lost = [p for p in part.points if all(abs(p[1] - height) > OUTLINE_TOLERANCE_M
                                              for height, _ in levels.values())]
        if lost:
            problems.append(f"{part.name}: {len(lost)} corners are at a wrong height")
        for name, (height, wanted) in levels.items():
            count = out_of_place([seen_from_above(part, p) for p in part.points
                                  if abs(p[1] - height) <= OUTLINE_TOLERANCE_M], wanted)
            if count:
                problems.append(f"{part.name}: {count} {name} corners are out of place")
        off = max((min(math.dist(seen_from_above(part, p), q) for q in outline)
                   for p in part.points if abs(p[1]) <= OUTLINE_TOLERANCE_M), default=math.inf)
        if off > OUTLINE_TOLERANCE_M:
            problems.append(f"{part.name}: is up to {off:.4f} m from the place of this blade")
    return problems


# --- Checks for sounds -----------------------------------------------------------

@dataclass
class Sound:
    name: str
    folder: Path
    clip: sounds.Clip
    entry: dict

    @property
    def samples(self):
        return self.clip.samples

    @property
    def event(self):
        return sounds.event_and_number(self.name)[0]


def sound_format(sound):
    pairs = (("samples a second", sound.clip.rate, sounds.RATE),
             ("channels", sound.clip.channels, sounds.CHANNELS))
    return [f"has {found} {label}, expected {want}" for label, found, want in pairs
            if found != want]


def file_size(sound):
    size = sound.clip.size
    return [] if size <= SOUND_BYTES else [f"file is {size} bytes, the limit is {SOUND_BYTES}"]


def sound_length(sound):
    seconds = sound.clip.seconds
    if seconds >= sounds.MAX_SECONDS:
        return [f"is {seconds:.2f} s long, must be under {sounds.MAX_SECONDS} s"]
    return ([] if seconds >= MIN_SOUND_SECONDS
            else [f"is {seconds:.3f} s long, needs at least {MIN_SOUND_SECONDS} s"])


def peak(sound):
    found = sounds.peak_db(sound.samples)
    return ([] if found <= sounds.MAX_PEAK_DB
            else [f"peak is {found:.1f} dBFS, the limit is {sounds.MAX_PEAK_DB}"])


def not_clipped(sound):
    """Finds a sound that was clipped first and turned down afterwards, which `peak` cannot."""
    count = sounds.flat_tops(sound.samples)
    if count > MAX_FLAT_TOPS:
        return [f"looks clipped: it reaches its peak {count} times, the limit is {MAX_FLAT_TOPS}"]
    # A sound that fades reaches its peak only once, so look at the shape of its tops as well.
    share = sounds.time_at_top(sound.samples)
    limit = TIME_AT_TOP_MIXED.get(sound.event, TIME_AT_TOP)
    return ([] if share <= limit else
            [f"looks clipped: its tops are flat for {share:.2f} of 5 ms, the limit is {limit}"])


def loudness(sound):
    found, want = sounds.loudness(sound.samples), sounds.wanted_loudness(sound.name)
    return ([] if abs(found - want) <= sounds.LOUDNESS_TOLERANCE_DB
            else [f"loudness is {found:.1f} LUFS, expected {want} within "
                  f"{sounds.LOUDNESS_TOLERANCE_DB} dB"])


def starts_at_once(sound):
    found = sounds.start_seconds(sound.samples)
    if found > START_SECONDS:
        return [f"starts after {found * 1000:.1f} ms, the limit is {START_SECONDS * 1000:.0f} ms"]
    # A faint tick is a start too, but the player waits for the loud part.
    level = sounds.start_level_db(sound.samples, START_SECONDS)
    return ([] if level >= START_LEVEL_DB
            else [f"starts too faintly: its first 10 ms are {-level:.1f} dB below its loudest "
                  f"part, the limit is {-START_LEVEL_DB:.0f}"])


def no_click_at_ends(sound):
    first = sounds.db(abs(float(sound.samples[0])))
    last = sounds.peak_db(sound.samples[-round(END_SECONDS * sounds.RATE):])
    problems = []
    if first > FIRST_SAMPLE_DB:
        problems.append(f"clicks at the start: the first sample is {first:.0f} dBFS, the limit is "
                        f"{FIRST_SAMPLE_DB:.0f}")
    if last > END_DB:
        problems.append(f"is cut off at the end: the last {END_SECONDS * 1000:.0f} ms reach "
                        f"{last:.0f} dBFS, the limit is {END_DB:.0f}")
    return problems


def chime_pitch(sound):
    """Each chime is its own note of the scale, so each step of a streak sounds one note higher."""
    want = sounds.note_hz(sounds.CHIME_NOTES[sounds.event_and_number(sound.name)[1] - 1])
    found = sounds.pitch_hz(sound.samples)
    cents = 1200 * math.log2(found / want)
    return ([] if abs(cents) <= PITCH_CENTS
            else [f"note is {found:.1f} Hz, expected {want:.1f} Hz ({cents:+.0f} cents)"])


def different(sound):
    """Unlike every other sound of the same event, which must be in the same folder."""
    limit, problems = DIFFERENCE_DB[sound.event], []
    for number in range(1, asset_config.SOUNDS[sound.event] + 1):
        other = f"sfx_{sound.event}_{number:02d}"
        if other == sound.name:
            continue
        path = sound.folder / f"{other}.ogg"
        if not path.is_file():
            problems.append(f"cannot be compared, because {path.name} is missing")
            continue
        found = sounds.difference_db(sound.samples, sounds.read(path).samples)
        if found < limit:
            problems.append(f"is too much like {other}: they differ by {found:.1f} dB, "
                            f"needs {limit}")
    return problems


def level(label, low, high, least):
    """The part of the sound from low to high Hz is at least `least` dB of the whole."""
    def check(sound):
        found = sounds.band_db(sound.samples, low, high)
        return ([] if found >= least
                else [f"{label} is too weak: {low} to {high} Hz is {found:.1f} dB of the whole, "
                      f"needs {least}"])
    return check


def weak(label, low, high, most):
    """The part of the sound from low to high Hz is at most `most` dB of the whole."""
    def check(sound):
        found = sounds.band_db(sound.samples, low, high)
        return ([] if found <= most
                else [f"{label}: {low} to {high} Hz is {found:.1f} dB of the whole, "
                      f"the limit is {most}"])
    return check


def shorter_than(seconds):
    def check(sound):
        return ([] if sound.clip.seconds < seconds else
                [f"is {sound.clip.seconds:.2f} s long, must be under {seconds} s here"])
    return check


def streak_chord(sound):
    """All notes of its level's chord and hardly anything else between them."""
    notes = [sounds.note_hz(n)
             for n in sounds.STREAK_CHORDS[sounds.event_and_number(sound.name)[1]]]
    power = np.abs(np.fft.rfft(sound.samples * np.hanning(len(sound.samples)))) ** 2
    frequencies = np.fft.rfftfreq(len(sound.samples), 1 / sounds.RATE)
    levels = [power[np.abs(frequencies / hz - 1) < 0.02].sum() for hz in notes]
    share = sum(levels) / power[(frequencies > 100) & (frequencies < notes[-1] * 1.02)].sum()
    weakest = 10 * math.log10(max(min(levels) / max(levels), 1e-10))
    return ([] if share >= CHORD_SHARE and weakest >= CHORD_NOTE_DB else
            [f"is not the chord of its level: {share:.0%} is in it, needs {CHORD_SHARE:.0%}, "
             f"and its weakest note is {weakest:.1f} dB, needs {CHORD_NOTE_DB}"])


def tune(least, most):
    """From its first note to its last it moves by `least` to `most` half tones, to the scale."""
    def check(sound):
        first, last = sounds.first_and_last_hz(sound.samples)
        moved, off, problems = 12 * math.log2(last / first), sounds.cents_off_scale(last), []
        if not least <= moved <= most:
            problems.append(f"moves by {moved:+.1f} half tones from its first note to its last, "
                            f"expected {least} to {most}")
        if abs(off) > SCALE_CENTS:
            problems.append(f"ends on {last:.0f} Hz, {off:+.0f} cents from the scale, "
                            f"the limit is {SCALE_CENTS}")
        return problems
    return check


def heard_on_a_phone(sound):
    loss = sounds.loudness(sound.samples) - sounds.loudness(sounds.on_a_phone(sound.samples))
    return ([] if loss <= PHONE_LOSS_DB else
            [f"loses {loss:.1f} dB on a small speaker, the limit is {PHONE_LOSS_DB}"])


def thud_on_a_phone(sound):
    """With the lows gone, enough of the first 0.25 s is still thud and not only glass."""
    start = sounds.on_a_phone(sound.samples)[:round(THUD_SECONDS * sounds.RATE)]
    found = sounds.band_db(start, 300, 1000)
    return ([] if found >= -6 else [f"thud is too weak on a small speaker: 300 to 1000 Hz is "
                                    f"{found:.1f} dB of the first {THUD_SECONDS} s, needs -6"])


SOUND = [file_size, sound_length, peak, not_clipped, loudness, starts_at_once, no_click_at_ends,
         heard_on_a_phone]
SOUND_RULES = {
    "throw": [*SOUND, different],
    "break": [*SOUND, level("bright glass", 2000, 24000, -3), different],
    "gem": [*SOUND, chime_pitch],
    "crash": [*SOUND, level("low thud", 0, 300, -8), level("glass", 2000, 24000, -10),
              thud_on_a_phone, different],
    # Dull, so that it does not sound like glass that broke.
    "crack": [*SOUND, weak("is too bright for a dull crack", 2000, 24000, -10),
              shorter_than(0.35), different],
    "streak": [*SOUND, streak_chord, shorter_than(1.0)],
    "power": [*SOUND, tune(7, 36), different],
    # It repeats every second.
    "low": [*SOUND, weak("is too sharp for a soft heartbeat", 1500, 24000, -20),
            shorter_than(0.6)],
}
MENU_RULES = {1: [tune(-0.5, 0.5), shorter_than(0.15)], 2: [tune(-12, -2), shorter_than(0.3)],
              3: [tune(5, 36)]}


COMMON = [solid, moved(), centred, one_material, style_material]

def whole_pane_rules(pane_type):
    return [one_object, triangles(shards.MAX_PANE_TRIANGLES), solid_from_above, moved(),
            on_its_middle, one_material, style_material, flat_normals,
            box(whole_pane_size(pane_type)), pane_outline, bevel_on_top, glass_volume]


def broken_pane_rules(pane_type):
    return [shard_count, triangles(shards.MAX_SHARD_TRIANGLES, each=True), solid,
            moved(allowed=True), centred_in_outline, one_material, style_material, flat_normals,
            box(pane_size(pane_type)), bevel_on_top, glass_volume, shard_fill, shard_file,
            shards_match]


def whole_open_pane_rules(pane_type):
    """For a pane with an opening."""
    return [one_object, triangles(shards.MAX_GAP_PANE_TRIANGLES), solid_from_above, moved(),
            one_material, style_material, flat_normals, box(pane_size(pane_type)), gap_outline,
            hollow_bevel]


def broken_open_pane_rules(pane_type):
    return [shard_count, triangles(shards.MAX_SHARD_TRIANGLES, each=True), solid,
            moved(allowed=True), one_material, style_material, flat_normals,
            box(pane_size(pane_type)), hollow_bevel, gap_fill, shard_file, gap_match]


def whole_iris_rules(pane_type):
    """For a pane of blades. That its shards lie in one blade each is in shards.problems()."""
    return [all_blades, triangles(shards.MAX_IRIS_PANE_TRIANGLES), solid_blades, moved(),
            one_material, style_material, flat_normals, box(pane_size(pane_type)), blades_in_place]


def pane_rules(pane_type):
    """The rules for the whole pane of a type and for each of its patterns."""
    whole, broken = ((whole_open_pane_rules, broken_open_pane_rules)
                     if pane_type in shards.OPENINGS else (whole_pane_rules, broken_pane_rules))
    if pane_type in shards.BLADES:
        whole = whole_iris_rules
    patterns = broken(pane_type)
    return {f"glass_{pane_type}_whole": whole(pane_type),
            **{f"glass_{pane_type}_break_{pattern:02d}": patterns for pattern in shards.PATTERNS}}


WALL = [allow("COLOR_0"), one_object, triangles(2800), solid_inside, moved(),
        centred_on_shaft, one_material, style_material, wall_size, outside_shaft, rim_near_wall,
        joins, no_dents, wall_texture_places, prop_places, baked_shadow, wall_shadow]
PROP = [allow("COLOR_0"), one_object, triangles(768), solid, moved(), one_material, style_material,
        stands, fits_niche, baked_shadow, even_shadow]


def gem_rules(kind):
    """A star has no table. cut_facets notices one that is upside down."""
    return [one_object, triangles(80), *COMMON, radius(gem_radius), box(gem_size(kind)),
            flat_normals, *([] if kind == "star" else [points_up]), cut_facets, bright_steps]


def piece_rules(kind):
    """32 triangles are fewer than a flying shard of a pane has on average, 44."""
    return [piece_sizes, triangles(32, each=True), solid, moved(allowed=True), centred,
            one_material, style_material, flat_normals, box(gem_size(kind)), whole_again(kind)]


def kit_model_rules(name):
    """The rules for a model of an open kit, by its part."""
    part = name.split("_")[1]
    own = {"ground": [], "mark": [kit_rules.joins_itself], "thing": [],
           "frame": [kit_rules.frame_place]}[part]
    return [one_object, triangles(kit_rules.TRIANGLES[part]), kit_rules.open_surface, moved(),
            one_material, style_material, allow("COLOR_0"), kit_rules.corner_colours,
            kit_rules.small_glow, kit_rules.seen_from_above, kit_rules.kit_size, *own]


def land_model_rules(part):
    """The rules for a model of the land of a turned world, such as piece_01."""
    kind = part.split("_")[0]
    own = {"ground": [land_rules.ground_size, land_rules.ground_ends, land_rules.ground_strip,
                      land_rules.ground_feet],
           "far": [land_rules.far_place],
           "piece": [land_rules.piece_size, land_rules.no_holes],
           "hold": [land_rules.holder_place, land_rules.no_holes, land_rules.ropes_hold]}[kind]
    return [one_object, triangles(land_rules.TRIANGLES[kind]), kit_rules.open_surface, moved(),
            one_material, style_material, allow("COLOR_0"), land_rules.corner_colours, *own]


ICON = [icon_sizes, icon_bytes, icon_circle, icon_reads_small]
TEXTURE = [texture_size, quiet, seamless, soft]

RULES = {
    **{f"w01_wall_{variant:02d}": WALL for variant in walls.RECIPES},
    **{f"w01_prop_{number:02d}": PROP for number in (1, 2, 3)},
    "w01_tex_01": TEXTURE,
    "store_icon": ICON,
    **icon_rules.RULES,
    **{f"{world}_{part}": kit_model_rules(f"{world}_{part}")
       for world in kits.KITS for part in kits.models(world)},
    # The picture and the list of a kit are no models: see check_kit_file.
    **{f"{world}_{part}": [] for world in kits.KITS for part in (kits.HOME, kits.FACTS)},
    **{f"{world}_{part}": land_model_rules(part) for world in lands.LANDS
       for part in lands.models(world)},
    **{f"{world}_{lands.FACTS}": [] for world in lands.LANDS},  # See check_kit_file.
    **{name: rules for pane_type in asset_config.PANES
       for name, rules in pane_rules(pane_type).items()},
    **{f"gem_{kind}_whole": gem_rules(kind) for kind in asset_config.GEMS},
    **{f"gem_{kind}_break": piece_rules(kind) for kind in asset_config.GEMS},
    "item_feather_01": [one_object, triangles(319), *COMMON, radius(power_up_radius),
                        box(power_up_size(items.feather)), flat_normals, arches_up],
    "item_burst_01": [one_object, triangles(319), *COMMON, radius(power_up_radius),
                      box(power_up_size(items.burst)), spiked],
    "item_rain_01": [one_object, triangles(319), *COMMON, radius(power_up_radius),
                     box(power_up_size(items.rain)), drop_shaped],
    "mech_door_01": [only_parts(mech.DOOR_PARTS), triangles(800), solid, moved(), part_materials,
                     flat_normals, box(door_size), door_halves],
    "mech_button_01": [only_parts(mech.BUTTON_PARTS), triangles(800), solid, moved(),
                       part_materials, button_glass],
    "mech_rods_01": [all_rods, triangles(800), solid,
                     moved(allowed=True), part_materials, rods_in_place],
    "item_ball_01": [one_object, triangles(432), *COMMON,
                     radius(lambda style: style["sharedSizes"]["ballRadiusM"]["value"]),
                     box(ball_size, BALL_SIZE_TOLERANCE), round_ball, round_normals, full_ball],
    **{f"sfx_{event}_{number:02d}": rules for event, rules in SOUND_RULES.items()
       for number in range(1, asset_config.SOUNDS[event] + 1)},
    **{f"sfx_menu_{number:02d}": [*SOUND, *own, different] for number, own in MENU_RULES.items()},
    **{f"music_{world}": music.RULES for world in (asset_config.ENDLESS, *asset_config.WORLDS)},
}


# --- Running -------------------------------------------------------------------

def run(checks, asset):
    problems = []
    for check in checks:
        try:
            problems += check(asset)
        except Exception as error:  # A broken file must not stop the other assets.
            made_by = check.__qualname__.split(".<locals>")[0]  # Such as triangles, for "check".
            label = made_by if check.__name__ == "check" else check.__name__
            problems.append(f"{label} could not run: {error!r}")
    return problems


def check_sound(name, folder, entry):
    try:
        clip = sounds.read(folder / f"{name}.ogg")
    except (sounds.SoundError, ImportError) as error:
        return [str(error)], None
    sound = Sound(name, folder, clip, entry)
    # The measurements expect the right format, so a wrong one is reported alone.
    first = music.right_format if name.startswith("music_") else sound_format
    return run([first], sound) or run(RULES[name], sound), clip


def check_texture(name, folder, style):
    try:
        rows = png.read_grey(folder / f"{name}.png")
    except png.PngError as error:
        return [str(error)], None
    texture = Texture(name, style, rows)
    # A wrong size is reported alone, because the others expect a full square.
    return run([texture_size], texture) or run(RULES[name], texture), texture


def check_icon(name, folder, style, entry):
    try:
        whole, front, back = (png.read_colour(folder / file, alpha="foreground" in file)
                              for file in entry["outputs"])
    except png.PngError as error:
        return [str(error)], None
    icon = Icon(name, style, [(folder / file).stat().st_size for file in entry["outputs"]],
                whole, front, back)
    # Wrong sizes are reported alone, because the others expect the right ones.
    return run([icon_sizes], icon) or run(RULES[name], icon), icon


def check_menu_icon(name, folder, style):
    try:
        icon = icon_rules.read(name, folder, style)
    except png.PngError as error:
        return [str(error)], None
    # A wrong size is reported alone, because the others expect the right one.
    return run([icon_rules.right_size], icon) or run(RULES[name], icon), icon


@dataclass
class KitFile:
    """The picture of Home or the list of facts of an open kit or a land."""
    summary: str


def check_kit_file(name, folder, style):
    world, _, part = name.partition("_")
    if part in (kits.FACTS, lands.FACTS):
        path, rules = folder / f"{name}.json", kit_rules if part == kits.FACTS else land_rules
        return (rules.facts_problems(folder, world, style),
                KitFile(f"{path.stat().st_size} bytes"))
    path = folder / f"{name}.webp"
    size = path.stat().st_size
    try:
        pixels = kit_rules.read_picture(path)
    except (ImportError, RuntimeError, ValueError) as error:
        return [str(error)], None
    return (kit_rules.home_problems(pixels, size),
            KitFile(f"{pixels.shape[1]} x {pixels.shape[0]}, {size} bytes"))


def check_asset(name, folder, style, manifest):
    """Returns (list of problems, model or sound clip or None)."""
    entry = next((a for a in manifest["assets"] if a["name"] == name), None)
    if entry is None:
        return ["not in manifest.json"], None
    missing = [f"{file} is missing from {folder}" for file in entry["outputs"]
               if not (folder / file).is_file()]
    if missing:
        return missing, None
    if name not in RULES:
        return ["check.py has no rules for this asset yet"], None
    if name.startswith(("sfx_", "music_")):
        return check_sound(name, folder, entry)
    if "_tex_" in name:
        return check_texture(name, folder, style)
    if name.startswith("ui_"):
        return check_menu_icon(name, folder, style)
    if name == "store_icon":
        return check_icon(name, folder, style, entry)
    if name.partition("_")[2] in (kits.HOME, kits.FACTS, lands.FACTS):
        return check_kit_file(name, folder, style)
    try:
        model = glb.read(folder / f"{name}.glb")
    except glb.GlbError as error:
        return [str(error)], None
    if not model.parts:
        return ["has no meshes"], model
    asset = Asset(name, folder, style, model, entry)
    allowed = {item for rule in RULES[name] if isinstance(rule, allow) for item in rule.names}

    def only_allowed(asset):
        return [f"{item} is not allowed" for item in sorted(extra_features(asset.model.data))
                if item not in allowed]

    problems = run([has_material, different_names, only_allowed,
                    *(rule for rule in RULES[name] if not isinstance(rule, allow))], asset)
    return problems, model


def describe(model):
    if isinstance(model, KitFile):
        return model.summary
    if isinstance(model, sounds.Clip) and model.channels == music.CHANNELS:
        return music.describe(model)
    if isinstance(model, sounds.Clip):
        return (f"{model.seconds:.2f} s, {sounds.loudness(model.samples):.1f} LUFS, "
                f"peak {sounds.peak_db(model.samples):.1f} dBFS, {model.size} bytes")
    if isinstance(model, Icon):
        return f"3 pictures, {' + '.join(map(str, model.sizes))} bytes"
    if isinstance(model, icon_rules.MenuIcon):
        return icon_rules.describe(model)
    if isinstance(model, Texture):
        values = [v for row in model.rows for v in row]
        return (f"{len(model.rows[0])} x {len(model.rows)}, grey {min(values)} to {max(values)}, "
                f"{sum(values) / len(values):.0f} on average")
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
