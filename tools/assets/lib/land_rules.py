"""The rules for the lands of the turned world, which check.py uses.

"Land of the turned world" in docs/assets.md has the limits, and "The turned world" in
docs/architecture.md where they come from. A check takes an Asset of check.py and returns a list of
problems. check.py adds those that hold for every model.
"""

import importlib
import json
import math

import colours
import geometry
import glb
import kit_rules
import land_facts
import land_place
import lands

TRIANGLES = {"ground": 1200, "far": 600, "piece": 300, "hold": 125}  # Of one model.
FAR_TRIANGLES, PIECE_TRIANGLES, KINDS = 1000, 10_000, 8  # All backdrops, and all copies of all pieces.
MOST_COPIES = 32  # In one draw call.
LAND_BYTES = 330_000  # All models of a world together.
FACT_KEYS = ["grounds", "holders", "light", "paints", "backdrops", "pieces"]
PIECE_KEYS = ["model", "name", "copies", "metresApart", "from", "to", "smallest", "largest", "sink",
              "room", "turns"]

LONG_M, WIDE_M = 80.0, 220.0  # A ground.
ABOVE_M = 12.0  # From the flight down to the usual height of the ground.
LEVEL_M, FLAT_TO_M = 1.2, 12.0  # So far from its usual height is the ground at most, near the way.
JOIN_M, JOIN_NORMAL, JOIN_COLOUR = 0.0002, 0.0005, 0.005
SPREAD_DEGREES = 38.0  # To each side: a tablet of 3 : 4 shows 30, and a backdrop turns by up to 6.
FOOT_DEGREES = 2.8  # Up to here a backdrop is all haze, so its lower edge does not show.
RIM_M, TOUCH_M = 3.0, 3.12  # A pane, and how near to it something has to come to hold it.
HOLDER_DEEP_M, HOLDER_THICK_M = 17.0, 1.5
PIECE_HIGH_M, PIECE_LOW_M = 22.0, 2.5
SMALL_M = 1.0  # A colour that is not one of the land belongs to things narrower than this.
DARKEST, LIGHTEST = 0.2, 0.9
SLOT = 0.005
TONE = 0.02  # In OKLab. Colours are rounded to whole numbers.
WAY_M = 5200.0  # So far along the way the free middle is looked at: a backdrop then repeats.


def part_of(asset):
    return asset.name.split("_")[1]


def corners(asset):
    part = asset.model.parts[0]
    return part.points, part.triangles, part.colours


def corner_colours(asset):
    """Red is the shade, green the sway, blue the slot."""
    points, triangles, found = corners(asset)
    if len(found) != len(points):
        return ["has no COLOR_0"]
    problems = []
    slots = [round(c[2] * 3) for c in found]
    if any(abs(c[3] - 1) > SLOT for c in found):
        problems.append("alpha is not 1 everywhere")
    if any(abs(c[2] - slot / 3) > SLOT for c, slot in zip(found, slots)):
        problems.append("blue is not 0, 1/3, 2/3 or 1 everywhere")
    mixed = sum(len({slots[i] for i in t}) > 1 for t in triangles)
    if mixed:
        problems.append(f"{mixed} triangles mix two colours")
    shades = [c[0] for c in found]
    if min(shades) < DARKEST - SLOT or max(shades) < LIGHTEST:
        problems.append(f"shade goes from {min(shades):.2f} to {max(shades):.2f}, it needs {DARKEST} or "
                        f"more to {LIGHTEST} or more")
    return problems


# --- Grounds -----------------------------------------------------------------------------

def end_line(part, z, turn=False):
    """[(x, y, normal, shade and slot)] of the points at one end, as seen after half a turn if `turn`."""
    side = -1 if turn else 1
    return sorted((round(side * p[0], 3), p[1], (side * n[0], n[1], side * n[2]), c)
                  for p, n, c in zip(part.points, part.normals, part.colours) if abs(p[2] - z) < JOIN_M)


def same_line(one, other):
    """Whether two ends meet: each point of one has a point of the other with the same light."""
    for a, b in ((one, other), (other, one)):
        for x, y, normal, colour in a:
            if not any(abs(x - u) < 2 * JOIN_M + 0.001 and abs(y - v) < JOIN_M
                       and math.dist(normal, m) < JOIN_NORMAL and math.dist(colour, c) < JOIN_COLOUR
                       for u, v, m, c in b):
                return False
    return bool(one)


def ground_ends(asset):
    part = asset.model.parts[0]
    near, far = end_line(part, LONG_M / 2), end_line(part, -LONG_M / 2)
    problems = [] if same_line(near, far) else ["its near and its far end differ"]
    if not same_line(near, end_line(part, LONG_M / 2, turn=True)):
        problems.append("its end is not the same from both sides, so it does not fit after half a turn")
    return problems


def ground_size(asset):
    points, triangles, _ = corners(asset)
    low, high = geometry.bounds(points)
    problems = []
    for axis, size in ((0, WIDE_M), (2, LONG_M)):
        if abs(low[axis] + size / 2) > JOIN_M or abs(high[axis] - size / 2) > JOIN_M:
            problems.append(f"goes from {low[axis]:.3f} to {high[axis]:.3f} m along {'xyz'[axis]}, it "
                            f"should be {-size / 2:g} to {size / 2:g}")
    mesh, holes, uneven = land_place.Mesh(points, triangles), 0, 0
    for r in range(20):
        for c in range(44):
            x, z = -WIDE_M / 2 + 5 * c + 2.5, -LONG_M / 2 + 4 * r + 2
            y = mesh.height_at(x, z)
            holes += y is None
            uneven += y is not None and abs(x) < FLAT_TO_M and abs(y) > LEVEL_M
    if holes:
        problems.append(f"has a hole at {holes} of 880 places")
    if uneven:
        problems.append(f"is over {LEVEL_M} m from its usual height at {uneven} places near the way")
    return problems


# --- The others -----------------------------------------------------------------------------

def far_place(asset):
    """It reaches far enough to the sides, and its lower edge is where all is haze."""
    points, triangles, _ = corners(asset)
    lowest = {}
    for triangle in triangles:
        turns = [math.degrees(math.atan2(points[i][0], -points[i][2])) for i in triangle]
        ups = [math.degrees(math.atan2(points[i][1], math.hypot(points[i][0], points[i][2])))
               for i in triangle]
        for step in range(math.ceil(min(turns)), math.floor(max(turns)) + 1):
            lowest[step] = min(lowest.get(step, 90.0), min(ups))
    wide = int(SPREAD_DEGREES)
    missing = [step for step in range(-wide, wide + 1) if step not in lowest]
    if missing:
        return [f"has nothing at {len(missing)} of {2 * wide + 1} degrees around the way ahead"]
    high = [step for step in range(-wide, wide + 1) if lowest[step] > FOOT_DEGREES]
    if high:
        return [f"its lower edge is over {FOOT_DEGREES} degrees at {len(high)} places, where it shows"]
    return []


def piece_size(asset):
    low, high = geometry.bounds(corners(asset)[0])
    problems = []
    if not -PIECE_LOW_M <= low[1] <= 0.3:
        problems.append(f"its lowest point is {low[1]:.2f} m, its foot should be 0 or a little below")
    if high[1] > PIECE_HIGH_M:
        problems.append(f"is {high[1]:.1f} m high, at most {PIECE_HIGH_M:g}")
    return problems


def holder_place(asset):
    """Outside of the pane, which it touches at 2 to 4 places, and in the snow with a foot of snow."""
    points, triangles, found = corners(asset)
    problems, near = [], []
    for x, y, z in kit_rules.dense(points, triangles):
        away = math.hypot(x, y)
        if away < RIM_M:
            return [f"is {away:.3f} m from the middle of the pane, inside its rim"]
        if away < TOUCH_M:
            near.append((x, y))
    places = []
    for p in near:
        if all(math.dist(p, q) > 0.5 for q in places):
            places.append(p)
    if not 2 <= len(places) <= 4:
        problems.append(f"touches the pane at {len(places)} places, it should be 2 to 4")
    low, high = geometry.bounds(points)
    if low[1] > -HOLDER_DEEP_M + 0.05:
        problems.append(f"goes down to {-low[1]:.2f} m, at least {HOLDER_DEEP_M:g}")
    if max(high[2], -low[2]) > HOLDER_THICK_M:
        problems.append(f"is {max(high[2], -low[2]):.2f} m thick before or behind the pane")
    foot = [p for p, c in zip(points, found) if round(c[2] * 3) == 1 and p[1] < -ABOVE_M / 2]
    if not foot or not min(p[1] for p in foot) < -ABOVE_M < max(p[1] for p in foot):
        problems.append(f"has no foot of snow {ABOVE_M:g} m below the pane")
    return problems


# --- The list of facts and the land as a whole -------------------------------------------------

def of_the_land(world, colour):
    """Whether a colour is one of the land in a tone that is allowed, in the sun or in its shadow."""
    for land in world["land"]:
        lighter = land.get("lighter", 0.4)
        for tone in range(-8, round(lighter * 20) + 1):
            for shadow in range(0, 11):
                known = land_facts.paint(world, (land["what"], tone / 20, shadow / 10))
                if colours_apart(known, colour) < TONE:
                    return True
    return False


def colours_apart(one, other):
    return math.dist(colours.oklab(colours.rgb(one)), colours.oklab(colours.rgb(other)))


def narrow(points, triangle):
    """The smallest height of a triangle."""
    a, b, c = (points[i] for i in triangle)
    return math.hypot(*geometry.face_normal(points, triangle)) / max(
        math.dist(a, b), math.dist(b, c), math.dist(c, a))


def paint_problems(style, world, facts, models):
    problems, own = [], style["daylight"]["worlds"][world]
    for part, model in models.items():
        name = land_facts.paint_name(part)
        paint = facts["paints"].get(name)
        if not isinstance(paint, list) or len(paint) != 4 or not all(
                isinstance(c, str) and len(c) == 7 and c[0] == "#" for c in paint):
            problems.append(f"paints needs 4 colours for {name}")
            continue
        for slot, colour in enumerate(paint):
            if of_the_land(own, colour):
                continue
            found = model.parts[0]
            wide = max((narrow(found.points, t) for t in found.triangles
                        if round(found.colours[t[0]][2] * 3) == slot), default=0)
            if wide > SMALL_M:
                problems.append(f"{part}: {colour} is no colour of the land, and is on a face "
                                f"{wide:.2f} m wide")
    return problems


def budget_problems(facts, models):
    count = {part: len(model.parts[0].triangles) for part, model in models.items()}
    problems, pieces = [], sum(own["copies"] * count[own["model"]] for own in facts["pieces"])
    far = sum(count[own["model"]] for own in facts["backdrops"])
    if pieces > PIECE_TRIANGLES:
        problems.append(f"all copies of all pieces have {pieces} triangles, at most {PIECE_TRIANGLES}")
    if far > FAR_TRIANGLES:
        problems.append(f"the backdrops have {far} triangles together, at most {FAR_TRIANGLES}")
    if len(facts["pieces"]) > KINDS:
        problems.append(f"has {len(facts['pieces'])} kinds of pieces, at most {KINDS}")
    for own in facts["pieces"]:
        reach = (own["copies"] - 2) * own["metresApart"] - land_place.BEHIND_M
        if reach < land_place.HAZE_END_M:
            problems.append(f"{own['model']} comes into view {reach:g} m ahead, before the haze at "
                            f"{land_place.HAZE_END_M:g} m")
        if own["copies"] > MOST_COPIES:
            problems.append(f"{own['model']} has {own['copies']} copies, at most {MOST_COPIES}")
    return problems


def free_middle(style, world, facts, models):
    """No piece that the game puts anywhere, and nothing on the ground, is near the flight."""
    slope = math.radians(style["daylight"]["worlds"][world]["slope"])
    meshes = {part: land_place.Mesh(m.parts[0].points, m.parts[0].triangles) for part, m in models.items()}
    places = land_place.Places([meshes[f"ground_{n:02d}"] for n in range(1, facts["grounds"] + 1)],
                               [meshes[own["model"]] for own in facts["pieces"]], facts["pieces"], slope,
                               ABOVE_M)
    problems = []
    for n in range(1, facts["grounds"] + 1):
        nearest = min(math.hypot(x, y - ABOVE_M) for x, y, _ in meshes[f"ground_{n:02d}"].points)
        if nearest < land_place.FREE_M:
            problems.append(f"ground_{n:02d} is {nearest:.2f} m from the flight")
    for kind, own in enumerate(facts["pieces"]):
        nearest = min((places.nearest(kind, places.place(kind, number)), number)
                      for number in range(int(WAY_M / own["metresApart"])))
        if nearest[0] < land_place.FREE_M:
            problems.append(f"{own['model']} number {nearest[1]} is {nearest[0]:.2f} m from the flight, at "
                            f"least {land_place.FREE_M:g}")
    return problems


def facts_problems(folder, world, style):
    """Problems of <world>_place.json, and of the land as a whole."""
    path = folder / f"{world}_{lands.FACTS}.json"
    try:
        facts = json.loads(path.read_text(encoding="utf-8"))
    except ValueError as error:
        return [f"is not valid JSON: {error}"]
    if not isinstance(facts, dict) or list(facts) != FACT_KEYS:
        return [f"needs exactly the keys {', '.join(FACT_KEYS)}"]
    made = land_facts.facts(style, world, importlib.import_module(f"lands.{world}"))
    if facts != made:
        return ["is not what lib/lands and style.json say now. Make it again"]
    wrong = [own["model"] for own in facts["pieces"] if list(own) != PIECE_KEYS]
    if wrong:
        return [f"{', '.join(wrong)} needs exactly the fields {', '.join(PIECE_KEYS)}"]
    files = {part: folder / f"{world}_{part}.glb" for part in lands.models(world)}
    missing = [file.name for file in files.values() if not file.is_file()]
    if missing:
        return [f"{', '.join(missing)} is missing from the land"]
    models = {part: glb.read(file) for part, file in files.items()}
    size, problems = sum(file.stat().st_size for file in files.values()), []
    if size > LAND_BYTES:
        problems.append(f"the models have {size} bytes together, at most {LAND_BYTES}")
    first = end_line(models["ground_01"].parts[0], LONG_M / 2)
    for n in range(2, facts["grounds"] + 1):
        if not same_line(first, end_line(models[f"ground_{n:02d}"].parts[0], LONG_M / 2)):
            problems.append(f"ground_{n:02d} does not join ground_01")
    return [*problems, *paint_problems(style, world, facts, models), *budget_problems(facts, models),
            *free_middle(style, world, facts, models)]
