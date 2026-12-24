"""The rules for the parts of an open kit, measured on the finished files. check.py uses them for
every world, by name. The limits are those of "Kit of an open world" in docs/assets.md.

A rule takes an asset of check.py and returns a list of problems. GLB axes: y up, metres. The
camera looks straight down, so "seen" means seen from above, up to VIEW_DEGREES from upright.
"""

import ast
import math
from functools import cache
from pathlib import Path

import numpy as np

import asset_config
import geometry

TRIANGLES = {"ground": 1900, "mark": 1500, "thing": 280, "frame": 300}
SECTION_M = 24.0  # Of a landmark that goes on through the world. The same as in kit.py.
MARK_HEIGHT_M = (12.0, 24.0)
PROP_WIDTH_M = (1.0, 6.0)
GROUND_RADIUS_M = 330.0
FRAME_FROM_M, FRAME_WIDE_M, FRAME_BELOW_M = 3.005, 0.5, 0.12
FRAME_AROUND = 2 / 3  # The most of the way around that hangers may cover.
VIEW_DEGREES = 32.4  # The corner of a screen of 1080 x 2340 with a field of view of 60 degrees.
# Of the normal of a face that nobody sees. kit.py leaves such faces out.
UNSEEN_UP = -math.sin(math.radians(VIEW_DEGREES)) - 0.03
BACK_NEAR_M = 0.15  # A front so close behind a back hides that the back is not drawn.
BACKS_SEEN = 0.005  # Share of the view of a piece that may be the back of a face, for thin tips.
SLOTS = (0.0, 1 / 3, 2 / 3, 1.0)
GLOW = 3
CHANNEL_TOLERANCE = 0.004
MOST_RECEIVED = 0.8  # More would look like a glowing face.
LEAST_RECEIVED = 0.2  # Somewhere on every piece with a glowing face.
DARK_WITHIN_M = {"ground": 20.0}  # How near a glowing patch has a dark face. Dots float.
DARK_WITHIN_ELSE_M, DARK_RECEIVED = 0.3, 0.7
GEM_LIKE_M, GEM_LIKE_ROUND = (0.6, 1.2), 0.6
SMALL_ON = {"ground": "ground", "frame": "frame", "mark": "near", "thing": "near"}  # In style.json.
OPENING_M = (0.5, 1.5)  # Radius of a ring of light that would look like the opening of a pane.
OPENING_SECTORS = 72  # A closed ring has light in all of them. Gaps of 5 degrees show.
JOIN_M, JOIN_ELSE = 0.0002, 0.01


@cache
def constant(world, name, folder=Path(__file__).resolve().parent / "kits"):
    """A plain value from the module of a world, read without Blender."""
    for line in ast.parse((folder / f"{world}.py").read_text(encoding="utf-8")).body:
        if isinstance(line, ast.Assign) and getattr(line.targets[0], "id", None) == name:
            return ast.literal_eval(line.value)
    raise ValueError(f"lib/kits/{world}.py has no {name}")


def named(asset):
    """(world, part, number) of an asset."""
    world, part, number = asset_config.KIT_NAME.fullmatch(asset.name).groups()
    return world, part, int(number)


def goes_on(asset):
    world, part, number = named(asset)
    return part == "mark" and number in constant(world, "GOES_ON")


class Surface:
    """All triangles of a model as arrays: a row for each triangle, then its three corners."""

    def __init__(self, asset):
        def rows(kind, width):
            found = []
            for part in asset.model.parts:
                values = getattr(part, kind)
                if len(values) != len(part.points):
                    raise ValueError(f"{kind} are missing")
                found.append(np.array(values, float).reshape(-1, width)[
                    np.array(part.triangles, int).reshape(-1, 3)])
            return np.concatenate(found)
        self.points, self.normals = rows("points", 3), rows("normals", 3)
        self.colours = rows("colours", 4)
        a, b, c = (self.points[:, k] for k in range(3))
        self.faces = np.cross(b - a, c - a)
        self.areas = np.linalg.norm(self.faces, axis=1) / 2
        self.faces = self.faces / np.maximum(2 * self.areas, 1e-12)[:, None]
        blue = self.colours[:, 0, 2]
        self.glows = np.abs(blue[:, None] - np.array(SLOTS)).argmin(axis=1) == GLOW

    def patches(self):
        """Glowing faces that touch, as lists of rows."""
        chosen = np.flatnonzero(self.glows)
        points = [tuple(p) for p in self.points[chosen].reshape(-1, 3)]
        _, corners = geometry.weld(points, [(3 * n, 3 * n + 1, 3 * n + 2)
                                            for n in range(len(chosen))])
        first = {}  # The root of each corner's patch.

        def root(i):
            while first.setdefault(i, i) != i:
                i = first[i]
            return i
        for a, b, c in corners:
            first[root(b)] = root(a)
            first[root(c)] = root(a)
        groups = {}
        for row, corner in zip(chosen, corners):
            groups.setdefault(root(corner[0]), []).append(int(row))
        return list(groups.values())


def outline_distance(corners):
    """How near each triangle comes to the axis, in the plan. corners: (n, 3, 2)."""
    a, b = corners, np.roll(corners, -1, axis=1)
    along = b - a
    share = np.clip(-(a * along).sum(-1) / np.maximum((along ** 2).sum(-1), 1e-12), 0, 1)
    near = np.linalg.norm(a + along * share[..., None], axis=-1).min(axis=1)
    side = a[..., 0] * b[..., 1] - a[..., 1] * b[..., 0]
    return np.where((side > 0).all(1) | (side < 0).all(1), 0.0, near)


def distance(place, triangles):
    """The distance from one place to the nearest of some triangles, (n, 3, 3)."""
    if not len(triangles):
        return np.inf
    a, b = triangles, np.roll(triangles, -1, axis=1)
    along = b - a
    share = np.clip(((place - a) * along).sum(-1) / np.maximum((along ** 2).sum(-1), 1e-12), 0, 1)
    edges = np.linalg.norm(a + along * share[..., None] - place, axis=-1).min(axis=1)
    normal = np.cross(along[:, 0], along[:, 1])
    normal /= np.maximum(np.linalg.norm(normal, axis=1), 1e-12)[:, None]
    inside = (np.cross(along, place - a) * normal[:, None]).sum(-1) >= 0
    flat = np.abs(((place - a[:, 0]) * normal).sum(-1))
    return np.where(inside.all(1), flat, edges).min()


def first_hits(points, towards, count=56, only=None):
    """Parallel rays from above through a grid. Returns the row of the first triangle that each
    one hits, or -1, and the height there. towards: from the piece to the eye. only: which
    triangles count."""
    eye = np.array(towards, float) / np.linalg.norm(towards)
    x = np.cross((0, 0, 1), eye)
    x /= np.linalg.norm(x)
    y = np.cross(eye, x)
    # Not @: on a Mac numpy then warns of errors that did not happen.
    flat = np.stack([(points * x).sum(-1), (points * y).sum(-1)], -1)
    depth = (points * eye).sum(-1)
    low, high = flat.min((0, 1)), flat.max((0, 1))
    # The odd shares keep rays off the edges of regular shapes.
    grid = np.stack(np.meshgrid(*(low[k] + (high[k] - low[k])
                                  * (np.arange(count) + (0.5137, 0.4871)[k]) / count
                                  for k in range(2))), -1).reshape(-1, 2)
    best, row = np.full(len(grid), -np.inf), np.full(len(grid), -1)
    a, b, c = (flat[:, k] for k in range(3))
    area = (b[:, 0] - a[:, 0]) * (c[:, 1] - a[:, 1]) - (b[:, 1] - a[:, 1]) * (c[:, 0] - a[:, 0])
    for n in np.flatnonzero((np.abs(area) > 1e-9) & (True if only is None else only)):
        inside = np.flatnonzero(((grid >= flat[n].min(0)) & (grid <= flat[n].max(0))).all(1))
        if not len(inside):
            continue
        p = grid[inside] - a[n]
        ab, ac = b[n] - a[n], c[n] - a[n]
        v = (p[:, 0] * ac[1] - p[:, 1] * ac[0]) / area[n]
        w = (ab[0] * p[:, 1] - ab[1] * p[:, 0]) / area[n]
        far = depth[n, 0] * (1 - v - w) + depth[n, 1] * v + depth[n, 2] * w
        hit = (v >= 0) & (w >= 0) & (v + w <= 1) & (far > best[inside])
        best[inside[hit]], row[inside[hit]] = far[hit], n
    up = np.where(row >= 0, grid[:, 0] * x[1] + grid[:, 1] * y[1]
                  + np.where(row >= 0, best, 0) * eye[1], -np.inf)
    return row, up


# --- Rules for every model ---------------------------------------------------------------

def triangles(asset):
    part = named(asset)[1]
    count = sum(len(p.triangles) for p in asset.model.parts)
    return ([] if count <= TRIANGLES[part]
            else [f"{count} triangles, the limit is {TRIANGLES[part]}"])


def open_surface(asset):
    """Sound faces. Unlike `solid` it may be open, because faces that nobody sees are left out."""
    s, found = Surface(asset), []
    thin = int((s.areas < 1e-8).sum())
    if thin:
        found.append(f"{thin} triangles have no area")
    for part in asset.model.parts:
        edges = {}
        for a, b, c in geometry.weld(part.points, part.triangles)[1]:
            for edge in ((a, b), (b, c), (c, a)):
                edges[edge] = edges.get(edge, 0) + 1
        twice = sum(count > 1 for count in edges.values())
        if twice:
            found.append(f"{twice} edges are used twice in one direction, by inside-out or "
                         "double faces")
    long = int((np.abs(np.linalg.norm(s.normals, axis=2) - 1) > 0.01).sum())
    if long:
        found.append(f"{long} normals are not 1 long")
    wrong = int(((s.normals * s.faces[:, None]).sum(-1) <= 0).sum())
    if wrong:
        found.append(f"inside-out normals at {wrong} triangle corners")
    return found


def nothing_unseen(asset):
    """No face looks so far down that the camera never sees it."""
    count = int((Surface(asset).faces[:, 1] < UNSEEN_UP).sum())
    return [f"{count} triangles face down, where the camera never sees them"] if count else []


def no_backs(asset):
    """Where faces were left out, the camera must not see into the piece."""
    s, on = Surface(asset), goes_on(asset)
    points = s.points
    if on:  # The next one stands on it and closes its upper end.
        points = np.concatenate([points, points + (0, SECTION_M, 0)])
    seen = backs = 0
    for turn in range(7):  # Straight down, and six ways near the corner of the screen.
        far = math.tan(math.radians(VIEW_DEGREES - 2)) if turn else 0
        eye = np.array((far * math.cos(turn * math.pi / 3 + 0.2), 1,
                        far * math.sin(turn * math.pi / 3 + 0.2)))
        front = np.tile((s.faces * eye).sum(-1) > 0, len(points) // len(s.points))
        (rows, up), (_, up_front) = first_hits(points, eye), first_hits(points, eye, only=front)
        counted = (rows >= 0) & ((up <= SECTION_M) | (not on))
        seen += int(counted.sum())
        backs += int((counted & ~(up_front > up - BACK_NEAR_M)).sum())
    share = backs / max(seen, 1)
    return ([] if share <= BACKS_SEEN else
            [f"{share:.1%} of what the camera sees are backs of faces, which are not drawn"])


# --- COLOR_0 and glowing faces -------------------------------------------------------------

def layout(asset):
    """Red is the shadow, green the light received, blue the slot, alpha 1."""
    s, found = Surface(asset), []
    red, green, blue, alpha = (s.colours[..., k] for k in range(4))
    off = int((np.abs(blue[..., None] - np.array(SLOTS)).min(-1) > CHANNEL_TOLERANCE).sum())
    if off:
        found.append(f"blue is no slot at {off} triangle corners")
    mixed = int((np.ptp(blue, axis=1) > CHANNEL_TOLERANCE).sum())
    if mixed:
        found.append(f"{mixed} triangles have corners of different slots")
    if (np.abs(alpha - 1) > CHANNEL_TOLERANCE).any():
        found.append("alpha is not 1")
    if green.max() > MOST_RECEIVED + CHANNEL_TOLERANCE:
        found.append(f"receives {green.max():.2f} of the light, the most is {MOST_RECEIVED}")
    if s.glows.any():
        if (red[s.glows] < 1 - CHANNEL_TOLERANCE).any() or (
                green[s.glows] > CHANNEL_TOLERANCE).any():
            found.append("glowing faces must have red 1 and green 0")
        if green.max() < LEAST_RECEIVED:
            found.append(f"nothing receives the light of its glowing faces: {green.max():.2f} at "
                         f"most, needs {LEAST_RECEIVED}")
    if s.glows.all() or np.ptp(red[~s.glows]) < 0.2:
        found.append("has no baked shadow")
    return found


def glowing(asset):
    """Patches of light are small, never like a gem, and have a dark face beside them."""
    s, part = Surface(asset), named(asset)[1]
    most = asset.style["openWorlds"]["glow"]["smallWidth"][SMALL_ON[part]]
    dark = s.points[~s.glows & (s.colours[..., 1].min(1) <= DARK_RECEIVED)]
    alone = like_gem = 0
    widest = 0.0
    for patch in s.patches():
        points = s.points[patch].reshape(-1, 3)
        axes = np.linalg.svd(points - points.mean(0), full_matrices=False)[2]
        long, short = sorted((np.ptp(points @ axes[k]) for k in (0, 1)), reverse=True)
        area = s.areas[patch].sum()
        # A bent line is wide as a box, but not as an area along its length.
        widest = max(widest, min(short, 1.5 * area / long))
        if (part != "ground" and GEM_LIKE_M[0] < long <= GEM_LIKE_M[1]
                and short > GEM_LIKE_ROUND * long and area > GEM_LIKE_ROUND * long * short):
            like_gem += 1
        near = min(distance(p, dark) for p in np.unique(points, axis=0))
        alone += near > DARK_WITHIN_M.get(part, DARK_WITHIN_ELSE_M)
    found = []
    if alone:
        found.append(f"{alone} glowing patches have no dark face beside them")
    if like_gem:
        found.append(f"{like_gem} glowing patches look like a gem: one closed shape "
                     f"{GEM_LIKE_M[0]} to {GEM_LIKE_M[1]} m wide")
    if widest > most + 0.005:
        found.append(f"a glowing patch is {widest:.2f} m wide, the limit is {most} m. Split it, "
                     "or let the area receive light instead")
    return found


def no_false_opening(asset):
    """No closed ring of light that looks like the opening of a gap pane. The far ground is so far
    away that a ring of this size is a point."""
    if named(asset)[1] == "ground":
        return []
    s = Surface(asset)
    glow = s.points[s.glows]
    if not len(glow):
        return []
    # Places along all edges of the glowing faces, in the plan.
    a, b = (v[:, :, ::2].reshape(-1, 2) for v in (glow, np.roll(glow, -1, axis=1)))
    spots = np.unique(np.concatenate([a + (b - a) * k / 16 for k in range(16)]).round(2), axis=0)
    low, high = spots.min(0) + OPENING_M[0], spots.max(0) - OPENING_M[0]
    for x in np.arange(low[0], high[0] + 0.1, 0.1):
        for z in np.arange(low[1], high[1] + 0.1, 0.1):
            away = spots - (x, z)
            far = np.hypot(*away.T)
            near = far < OPENING_M[1] + 0.1
            if near.sum() < OPENING_SECTORS:
                continue
            sector = ((np.arctan2(away[near, 1], away[near, 0]) / math.tau + 0.5)
                      * OPENING_SECTORS).astype(int) % OPENING_SECTORS
            for radius in np.arange(OPENING_M[0], OPENING_M[1] + 0.01, 0.1):
                on = np.abs(far[near] - radius) <= 0.12
                inside = far[near] < radius - 0.3
                if (len(np.unique(sector[on])) == OPENING_SECTORS
                        and len(np.unique(sector[inside])) < OPENING_SECTORS / 2):
                    return [f"a closed ring of light of {radius:.1f} m radius looks like the "
                            f"opening of a gap pane, at x {x:.1f}, z {z:.1f}"]
    return []


# --- Size and place ------------------------------------------------------------------------

def size(asset):
    part = named(asset)[1]
    points = Surface(asset).points.reshape(-1, 3)
    low, high = points.min(0), points.max(0)
    x, y, z = high - low
    reach = np.hypot(points[:, 0], points[:, 2]).max()
    found = []
    if part == "mark":
        if goes_on(asset):
            if abs(low[1]) > JOIN_M or abs(high[1] - SECTION_M) > JOIN_M:
                found.append(f"goes from {low[1]:.3f} to {high[1]:.3f} m, but a landmark that goes "
                             f"on is exactly from 0 to {SECTION_M:.0f} m")
        else:
            if not MARK_HEIGHT_M[0] <= y <= MARK_HEIGHT_M[1] + JOIN_M:
                found.append(f"is {y:.2f} m high, must be {MARK_HEIGHT_M[0]:.0f} to "
                             f"{MARK_HEIGHT_M[1]:.0f} m")
            if abs(low[1]) > 0.5:
                found.append(f"its lowest point is at {low[1]:.2f} m, must be at the centre point")
    if part == "thing":
        wide = max(x, z)
        if not PROP_WIDTH_M[0] <= wide <= PROP_WIDTH_M[1]:
            found.append(f"is {wide:.2f} m wide, must be {PROP_WIDTH_M[0]:.0f} to "
                         f"{PROP_WIDTH_M[1]:.0f} m")
        if reach > 0.75 * wide:
            found.append(f"reaches {reach:.2f} m from its centre point, too far for {wide:.2f} m")
    if part == "ground" and abs(reach - GROUND_RADIUS_M) > 0.01 * GROUND_RADIUS_M:
        found.append(f"has a radius of {reach:.1f} m, expected {GROUND_RADIUS_M:.0f} m")
    return found


def free_middle(asset):
    """A landmark stands MARK_FROM_M from the axis, with +x away from it."""
    plan = Surface(asset).points[:, :, ::2] + (asset_config.MARK_FROM_M, 0)
    nearest = outline_distance(plan).min()
    return ([] if nearest >= asset_config.FREE_M else
            [f"comes to {nearest:.2f} m from the axis, the middle is free up to "
             f"{asset_config.FREE_M} m"])


def joins_itself(asset):
    """Both ends of a landmark that goes on have the same corners, normals and colours."""
    if not goes_on(asset):
        return []
    s, ends = Surface(asset), []
    points, normals, colours = (v.reshape(-1, v.shape[-1])
                                for v in (s.points, s.normals, s.colours))
    for height in (0, SECTION_M):
        at = np.abs(points[:, 1] - height) <= JOIN_M
        ends.append(np.concatenate([points[at][:, ::2], normals[at], colours[at]], axis=1))
    if min(map(len, ends)) < 9:
        return ["has no ring of corners at both ends to join"]
    limits = np.array([JOIN_M] * 2 + [JOIN_ELSE] * 7)
    alone = sum(not (np.abs(other - row) <= limits).all(1).any()
                for some, other in (ends, ends[::-1]) for row in some)
    return [f"{alone} corners at its ends do not match the other end"] if alone else []


def frame_place(asset):
    """Outside and under the pane. Hangers further out may rise beside it, and leave a third of the
    way around open."""
    s, found = Surface(asset), []
    far = np.hypot(s.points[..., 0], s.points[..., 2]).max(1) > FRAME_FROM_M + FRAME_WIDE_M + 0.001
    nearest, top = outline_distance(s.points[:, :, ::2]).min(), s.points[~far, :, 1].max()
    if nearest < FRAME_FROM_M:
        found.append(f"comes to {nearest:.3f} m from the axis, a frame starts at {FRAME_FROM_M} m")
    if top > -FRAME_BELOW_M + 1e-4:
        found.append(f"its top is at {top:.3f} m, must be {FRAME_BELOW_M} m below the pane")

    def around(rows):
        """The share of the way around that some triangles cover."""
        covered = np.zeros(360, bool)
        for corners in rows[:, :, ::2]:
            angles = np.unwrap(np.arctan2(corners[:, 1], corners[:, 0]))
            first, last = np.degrees((angles.min(), angles.max()))
            covered[np.arange(math.floor(first), math.ceil(last)) % 360] = True
        return covered.mean()
    share = around(s.points[far])
    if share > FRAME_AROUND:
        found.append(f"more than {FRAME_WIDE_M} m wide on {share:.0%} of the way around, the limit "
                     f"is {FRAME_AROUND:.0%}")
    if around(s.points[~far]) < 1 / 3:
        found.append("holds less than a third of the pane")
    return found


def ground_whole(asset):
    """No holes seen from above, and finer in the middle, where it is seen longest."""
    s, found, count = Surface(asset), [], 90
    rows, _ = first_hits(s.points, (0, 1, 1e-6), count)
    across = (np.arange(count) + 0.5) / count * 2 - 1
    inside = np.hypot(*np.meshgrid(across, across)).reshape(-1) < 0.95
    holes = int(((rows < 0) & inside).sum())
    if holes:
        found.append(f"has holes: {holes} of {int(inside.sum())} places show nothing")
    middle = np.hypot(*s.points.mean(1)[:, ::2].T)
    inner, outer = (s.areas[(middle >= a) & (middle < b)] for a, b in ((0, 80), (200, 400)))
    if not len(inner) or not len(outer) or inner.mean() > outer.mean() / 3:
        found.append("is not finer in the middle")
    return found


# --- The picture of Home -------------------------------------------------------------------

HOME_SIZE, HOME_BYTES = (1080, 2340), 300_000
CALM = {"name": (0.08, 0.22), "buttons": (0.70, 0.92)}  # Shares of the height.
CALM_LIGHT, CALM_BLOCK = 0.35, 12  # The light is measured on squares of so many pixels.
SIDES = 0.12


def home_problems(picture):
    """picture.light: OKLCH light of every pixel, as rows from the top down. picture.size: bytes."""
    light, found = picture.light, []
    height, width = light.shape
    if (width, height) != HOME_SIZE:
        return [f"is {width} x {height} pixels, expected {HOME_SIZE[0]} x {HOME_SIZE[1]}"]
    if picture.size > HOME_BYTES:
        found.append(f"file is {picture.size} bytes, the limit is {HOME_BYTES}")
    n = CALM_BLOCK
    blocks = light[:height // n * n, :width // n * n].reshape(height // n, n, width // n, n)
    blocks = blocks.mean((1, 3))
    for name, (start, end) in CALM.items():
        most = blocks[round(start * len(blocks)):round(end * len(blocks))].max()
        if most > CALM_LIGHT:
            found.append(f"behind the {name} it has {most:.3f} light, the limit is {CALM_LIGHT}")
    edge = round(SIDES * blocks.shape[1])
    sides = np.concatenate([blocks[:, :edge], blocks[:, -edge:]], axis=1)
    if np.quantile(sides, 0.98) > np.quantile(blocks[:, edge:-edge], 0.98):
        found.append(f"its brightest things are in the outer {SIDES:.0%} at the sides, which "
                     "narrow phones cut off")
    if np.quantile(blocks, 0.99) < 0.5:
        found.append("nothing on it glows")
    return found
