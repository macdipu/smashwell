"""The rules for the kits of open worlds, which check.py uses.

"Kit of an open world" in docs/assets.md has the limits. A check takes an Asset of check.py and
returns a list of problems. check.py adds those that hold for every model.
"""

import json
import math

import geometry
import kits

TRIANGLES = {"ground": 1900, "mark": 1500, "thing": 280, "frame": 300}
KIT_BYTES = 330_000  # All models of a world together.
FACT_KEYS = ["landmarks", "props", "goesOn", "halos"]
HALO_M = 8.0  # The largest radius.

GROUND_M = 330.0  # Half of the 660 m.
GROUND_HIGH_M = 20.0  # From the lowest to the highest point. A share of the 150 m to the camera.
MARK_HIGH_M = (12.0, 24.0)
THING_WIDE_M = (1.0, 6.0)
JOIN_M = 0.0002
JOIN_NORMAL = 0.002  # Blender rounds normals.
JOIN_COLOUR = 0.01

FRAME_IN_M, FRAME_OUT_M = 3.005, 3.505
FRAME_BELOW_M = 0.12
HOLDER_OUT_M = 4.0  # What holds a frame, such as a stem, goes on at least this far.
HOLDER_AROUND = 0.1  # The share of the way around where it may cross to there.
RIM_AROUND = 2 / 3  # The most that a frame covers.
LEAST_AROUND = 0.25
STEPS = 360

SLOT_TOLERANCE = 0.01
LIGHTEST, DARKEST = 0.9, 0.6  # The open parts of a model are over the first, some under the second.
DOWN = -0.76  # The height of a normal that no camera angle sees, as UNSEEN in kit_shapes.py.
MOST_DOWN = 0.05  # Of the area.
RING_M = (1.0, 3.0)

HOME_SIZE = (1080, 2340)
HOME_BYTES = 300_000
CALM = {"the name": (0.08, 0.22), "the buttons": (0.70, 0.92)}  # Shares of the height, from the top.
CALM_LIGHT = 0.35  # OKLCH.
STAR_SHARE, STAR_LIGHT = 0.002, 0.5  # So many pixels behind the name may be stars, up to this light.


def part_of(asset):
    """ground, mark, thing or frame."""
    return asset.name.split("_")[1]


def corners(asset):
    part = asset.model.parts[0]
    return part.points, part.triangles, part.colours


def is_glow(colours, triangle):
    return colours[triangle[0]][2] > 1 - SLOT_TOLERANCE


def open_surface(asset):
    """Leaves out what nobody sees, so it has holes, but its faces agree on where outside is."""
    points, triangles, _ = corners(asset)
    normals = asset.model.parts[0].normals
    problems = geometry.surface_problems(points, triangles, is_open=True)
    if problems:
        return problems
    against = 0
    for triangle in triangles:
        face = geometry.face_normal(points, triangle)
        against += any(geometry.dot(face, normals[i]) <= 0 for i in triangle)
    if against:
        problems.append(f"{against} triangles have a normal that points to their back")
    return problems


def corner_colours(asset):
    points, triangles, colours = corners(asset)
    if len(colours) != len(points):
        return ["has no COLOR_0"]
    problems, used = [], set()
    if any(abs(c[3] - 1) > SLOT_TOLERANCE for c in colours):
        problems.append("alpha is not 1 everywhere")
    slots = [round(c[2] * 3) for c in colours]
    if any(abs(c[2] - slot / 3) > SLOT_TOLERANCE for c, slot in zip(colours, slots)):
        problems.append("blue is not 0, 1/3, 2/3 or 1 everywhere")
    mixed = 0
    for triangle in triangles:
        own = {slots[i] for i in triangle}
        used |= own
        mixed += len(own) > 1
    if mixed:
        problems.append(f"{mixed} triangles mix two colours")
    glow = [c for c, slot in zip(colours, slots) if slot == 3]
    if any(c[0] < 1 - SLOT_TOLERANCE or c[1] > SLOT_TOLERANCE for c in glow):
        problems.append("a glowing face is not red 1 and green 0")
    if not glow:
        problems.append("nothing glows")
    if not used - {3}:
        problems.append("has no colour of its own")
    own = [c[0] for c, slot in zip(colours, slots) if slot != 3]
    if own and (max(own) < LIGHTEST or min(own) > DARKEST):
        problems.append(f"baked shadow goes from {min(own):.2f} to {max(own):.2f}, it needs "
                        f"{DARKEST} or less to {LIGHTEST} or more")
    return problems


def glow_pieces(asset):
    points, triangles, colours = corners(asset)
    glow = [t for t in triangles if is_glow(colours, t)]
    points, glow = geometry.weld(points, glow)
    return points, geometry.pieces(glow)


def width(points, triangles):
    """How wide a flat piece is where it is narrowest: a line is as wide as its short side."""
    normal = [sum(v) for v in zip(*(geometry.face_normal(points, t) for t in triangles))]
    long = math.hypot(*normal)
    if long < 1e-9:  # It goes around and faces all ways, such as a bulb.
        normal, long = [0.0, 1.0, 0.0], 1.0
    x, y, z = (v / long for v in normal)
    first = (y, -x, 0.0) if abs(z) < 0.9 else (0.0, z, -y)
    size = math.hypot(*first)
    first = tuple(v / size for v in first)
    second = (y * first[2] - z * first[1], z * first[0] - x * first[2], x * first[1] - y * first[0])
    own = [points[i] for i in {i for t in triangles for i in t}]
    flat = [(geometry.dot(p, first), geometry.dot(p, second)) for p in own]
    found = []
    for step in range(36):
        angle = math.pi * step / 36
        across = [a * math.cos(angle) + b * math.sin(angle) for a, b in flat]
        found.append(max(across) - min(across))
    return min(found), max(found)


def small_glow(asset):
    """Everything that glows in a model is small. Large glowing areas have their light in green."""
    part = part_of(asset)
    where = {"ground": "ground", "frame": "frame"}.get(part, "near")
    limit = asset.style["openWorlds"]["glow"]["smallWidth"][where]
    points, pieces = glow_pieces(asset)
    problems = []
    for piece in pieces:
        narrow, long = width(points, piece)
        if narrow > limit + 0.001:
            problems.append(f"a glowing part is {narrow:.2f} m wide, at most {limit} there")
        edges = {}
        for t in piece:
            for a, b in ((0, 1), (1, 2), (2, 0)):
                key = tuple(sorted((t[a], t[b])))
                edges[key] = edges.get(key, 0) + 1
        corners_ = len({i for t in piece for i in t})
        # A flat piece without a hole has one more corner and face than edges.
        if corners_ - len(edges) + len(piece) < 1 and RING_M[0] <= long <= RING_M[1]:
            problems.append(f"a closed glowing ring {long:.2f} m wide looks like the opening of a "
                            "gap pane")
    return problems


def seen_from_above(asset):
    points, triangles, _ = corners(asset)
    down = whole = 0.0
    for triangle in triangles:
        normal = geometry.face_normal(points, triangle)
        area = math.hypot(*normal)
        whole += area
        down += area if normal[1] < DOWN * area else 0
    if down > MOST_DOWN * whole:
        return [f"{down / whole:.0%} of its area faces down, where nobody sees it, at most "
                f"{MOST_DOWN:.0%}"]
    return []


def goes_on(asset):
    module = asset.folder / f"{asset.name[:3]}_{kits.FACTS}.json"
    if not module.is_file():
        return None
    return int(asset.name[-2:]) in json.loads(module.read_text(encoding="utf-8")).get("goesOn", [])


def kit_size(asset):
    points, _, _ = corners(asset)
    low, high = geometry.bounds(points)
    part, problems = part_of(asset), []
    wide = max(math.hypot(p[0], p[2]) for p in points)
    tall = high[1] - low[1]
    if part == "ground":
        if abs(wide - GROUND_M) > 0.01 * GROUND_M:
            problems.append(f"reaches {wide:.1f} m from the middle, it should be {GROUND_M:g}")
        if tall > GROUND_HIGH_M:
            problems.append(f"is {tall:.1f} m high, at most {GROUND_HIGH_M:g}")
    if part == "mark" and not MARK_HIGH_M[0] <= round(tall, 3) <= MARK_HIGH_M[1]:
        problems.append(f"is {tall:.2f} m high, it should be {MARK_HIGH_M[0]:g} to "
                        f"{MARK_HIGH_M[1]:g}")
    if part == "thing":
        across = max(high[0] - low[0], high[2] - low[2])
        if not THING_WIDE_M[0] <= across <= THING_WIDE_M[1]:
            problems.append(f"is {across:.2f} m wide, it should be {THING_WIDE_M[0]:g} to "
                            f"{THING_WIDE_M[1]:g}")
    if part in ("mark", "thing") and low[1] < -1:
        problems.append(f"its lowest point is {low[1]:.2f} m, its foot should be near 0")
    return problems


def joins_itself(asset):
    """A landmark that goes on through the world ends exactly as it begins, 24 m higher."""
    on = goes_on(asset)
    if on is None:
        return [f"{asset.name[:3]}_{kits.FACTS}.json is missing, which says if it goes on"]
    if not on:
        return []
    high = MARK_HIGH_M[1]
    part = asset.model.parts[0]
    low_end, top_end = [], []
    for point, normal, colour in zip(part.points, part.normals, part.colours):
        for end, y in ((low_end, 0.0), (top_end, high)):
            if abs(point[1] - y) < JOIN_M:
                end.append(((point[0], point[2]), normal, colour))
    if len(top_end) < 3 or len(low_end) < 3:
        return [f"has no two ends to join, at 0 and {high:g} m"]
    problems = set()
    for ends, others, name in ((low_end, top_end, "lower"), (top_end, low_end, "upper")):
        for place, normal, colour in ends:
            near = [o for o in others if math.dist(place, o[0]) < JOIN_M]
            if not near:
                problems.add(f"a point of the {name} end has none at the other end: a gap shows")
            elif min(math.dist(normal, o[1]) for o in near) > JOIN_NORMAL:
                problems.add("the normals of its two ends differ, so the light has a step")
            elif min(math.dist(colour, o[2]) for o in near) > JOIN_COLOUR:
                problems.add("the baked light of its two ends differs")
    if abs(max(p[1] for p in part.points) - high) > JOIN_M or min(p[1] for p in part.points) < -JOIN_M:
        problems.add("reaches past its ends, into the next piece")
    return sorted(problems)


def dense(points, triangles):
    """Points along the edges of every triangle, close enough to miss nothing."""
    for triangle in triangles:
        own = [points[i] for i in triangle]
        for a, b in zip(own, own[1:] + own[:1]):
            steps = max(1, math.ceil(math.dist(a, b) / 0.05))
            for n in range(steps):
                yield tuple(p + (q - p) * n / steps for p, q in zip(a, b))


def filled(points, triangles):
    """The same with points inside every triangle too."""
    for a, b, c in ([points[i] for i in triangle] for triangle in triangles):
        for end in dense([b, c, c], [(0, 1, 2)]):
            steps = max(1, math.ceil(math.dist(a, end) / 0.05))
            for n in range(steps + 1):
                yield tuple(p + (q - p) * n / steps for p, q in zip(a, end))


def frame_width(points, triangles):
    """Everything ends at FRAME_OUT_M, except what holds the frame: that goes on to HOLDER_OUT_M at
    least, and crosses the free space between them only in a few narrow places."""
    problems, crossing = [], set()
    points, triangles = geometry.weld(points, triangles)
    for piece in geometry.pieces(triangles):
        own = list(filled(points, piece))
        away = [math.hypot(x, z) for x, _, z in own]
        if min(away) < FRAME_OUT_M < max(away) < HOLDER_OUT_M:
            problems.append(f"a part of it reaches {max(away):.3f} m from the middle, at most "
                            f"{FRAME_OUT_M}")
        crossing |= {int(math.atan2(z, x) / math.tau * STEPS) % STEPS
                     for (x, _, z), far in zip(own, away) if FRAME_OUT_M + 0.001 < far < HOLDER_OUT_M}
    if len(crossing) > HOLDER_AROUND * STEPS:
        problems.append(f"covers {len(crossing) / STEPS:.0%} of the way around outside of "
                        f"{FRAME_OUT_M} m, at most {HOLDER_AROUND:.0%} for what holds it")
    return problems[:3]


def frame_place(asset):
    points, triangles, _ = corners(asset)
    problems, covered, anywhere = [], set(), set()
    all_points = list(dense(points, triangles))
    nearest = min(math.hypot(p[0], p[2]) for p in all_points)
    if nearest < FRAME_IN_M:
        problems.append(f"is {nearest:.3f} m from the middle, over the edge of the pane at "
                        f"{FRAME_IN_M}")
    for x, y, z in all_points:
        away = math.hypot(x, z)
        step = int(math.atan2(z, x) / math.tau * STEPS) % STEPS
        anywhere.add(step)
        if away < FRAME_OUT_M:
            covered.add(step)
            if y > -FRAME_BELOW_M:
                problems.append(f"is {-y:.2f} m below the pane at its edge, at least "
                                f"{FRAME_BELOW_M}")
                break
    # A wide ring further out would make a tube as well, so this counts at every distance.
    share = len(anywhere) / STEPS
    if share > RIM_AROUND:
        problems.append(f"covers {share:.0%} of the way around, at most {RIM_AROUND:.0%}")
    share = len(covered) / STEPS
    if share < LEAST_AROUND:
        problems.append(f"covers only {share:.0%} of the way around, so it frames nothing")
    return problems + frame_width(points, triangles)


# --- The list of facts -------------------------------------------------------------------

def facts_problems(folder, world, style):
    """Problems of <world>_kit.json, which the renderer reads, and of the kit as a whole."""
    path = folder / f"{world}_{kits.FACTS}.json"
    try:
        facts = json.loads(path.read_text(encoding="utf-8"))
    except ValueError as error:
        return [f"is not valid JSON: {error}"]
    if not isinstance(facts, dict) or list(facts) != FACT_KEYS:
        return [f"needs exactly the keys {', '.join(FACT_KEYS)}"]
    marks, things = kits.KITS[world]
    problems = []
    for key, count, named in (("landmarks", marks, "landmarks"), ("props", things, "props")):
        in_style = len(style["openWorlds"]["worlds"][world][named])
        if facts[key] != count or count != in_style:
            problems.append(f"{key} is {facts[key]}, the kit has {count} and style.json {in_style}")
    if not isinstance(facts["goesOn"], list) or any(
            type(n) is not int or not 1 <= n <= marks for n in facts["goesOn"]):
        problems.append(f"goesOn needs numbers of landmarks, 1 to {marks}")
    if not isinstance(facts["halos"], dict):
        return [*problems, "halos needs a list for each model"]
    for name, halos in facts["halos"].items():
        if name not in kits.models(world):
            problems.append(f"halos has {name}, which is no model of the kit")
            continue
        for halo in halos if isinstance(halos, list) and halos else [None]:
            if not isinstance(halo, dict) or list(halo) != ["x", "y", "z", "radius"] or any(
                    type(v) not in (int, float) or not math.isfinite(v) for v in halo.values()):
                problems.append(f"a halo of {name} needs the numbers x, y, z and radius")
            elif not 0 < halo["radius"] <= HALO_M:
                problems.append(f"a halo of {name} has the radius {halo['radius']}, at most "
                                f"{HALO_M:g}")
    files = [folder / f"{world}_{part}.glb" for part in kits.models(world)]
    missing = [file.name for file in files if not file.is_file()]
    if missing:
        return [*problems, f"{', '.join(missing)} is missing from the kit"]
    size = sum(file.stat().st_size for file in files)
    if size > KIT_BYTES:
        problems.append(f"the models have {size} bytes together, at most {KIT_BYTES}")
    return problems


# --- The picture of Home -----------------------------------------------------------------

def light_of(pixels):
    """The OKLCH light of each pixel. The last axis is red, green and blue from 0 to 1."""
    import numpy as np

    flat = np.where(pixels <= 0.04045, pixels / 12.92, ((pixels + 0.055) / 1.055) ** 2.4)
    red, green, blue = (flat[..., k] for k in range(3))
    return (0.2104542553 * np.cbrt(0.4122214708 * red + 0.5363325363 * green + 0.0514459929 * blue)
            + 0.7936177850 * np.cbrt(0.2119034982 * red + 0.6806995451 * green + 0.1073969566 * blue)
            - 0.0040720468 * np.cbrt(0.0883024619 * red + 0.2817188376 * green + 0.6299787005 * blue))


def home_problems(pixels, size):
    """`pixels` as rows from the top down with 3 colours from 0 to 1, `size` in bytes."""
    import numpy as np

    high, wide = pixels.shape[:2]
    if (wide, high) != HOME_SIZE:
        return [f"is {wide} x {high}, it should be {HOME_SIZE[0]} x {HOME_SIZE[1]}"]
    problems = []
    if size > HOME_BYTES:
        problems.append(f"has {size} bytes, at most {HOME_BYTES}")
    light = light_of(pixels)
    for name, (start, end) in CALM.items():
        here = light[round(start * high):round(end * high)]
        stars = STAR_SHARE if name == "the name" else 0
        found, most = float(np.quantile(here, 1 - stars)), float(here.max())
        if found > CALM_LIGHT:
            problems.append(f"the part for {name} is as light as {found:.3f}, at most "
                            f"{CALM_LIGHT}")
        elif stars and most > STAR_LIGHT:
            problems.append(f"a star behind the name is as light as {most:.3f}, at most "
                            f"{STAR_LIGHT}")
    if float(light.max() - light.min()) < 0.4:
        problems.append("has hardly any light and dark")
    return problems


def read_picture(path):
    """The pixels of a picture as `home_problems` takes them. Needs Blender itself."""
    import bpy
    import numpy as np

    with path.open("rb") as file:
        head = file.read(12)
    if path.suffix == ".webp" and (head[:4] != b"RIFF" or head[8:] != b"WEBP"):
        raise ValueError("is not a WebP file")
    image = bpy.data.images.load(str(path.resolve()))
    try:
        wide, high = image.size
        if not wide or not high:
            raise ValueError("cannot be read as a picture")
        image.colorspace_settings.name = "Non-Color"
        values = np.empty(wide * high * image.channels, np.float32)
        image.pixels.foreach_get(values)
        return values.reshape(high, wide, image.channels)[::-1, :, :3].astype(np.float64)
    finally:
        bpy.data.images.remove(image)
