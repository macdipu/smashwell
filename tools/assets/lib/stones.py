"""Walls of stones with uneven outlines, fitted together without a grid. World 2 uses it.

Every stone grows from a seed and takes the ground that is nearer to it than to any other seed (a
Voronoi diagram, where a larger stone also pushes the others away). So all outlines have straight
sides and open corners, three stones meet at a point, and there is never a slot between them. A
niche is a missing stone.

The seeds near the ends are the same in every section, the SEAM of a recipe's Style. A stone that
grows from there goes on into the next section, with the same sides there.

Places on the wall are (x, z): metres around the shaft, at its radius, and up. The rules that all
walls keep are in walls.py. lib/growth.py puts plants on the stones.
"""

import math
import random
from dataclasses import dataclass, field

import walls

SHELL_SIDES = 48
SEAM_FREE_M = 0.35  # The sides of a seam stone are straight for this far from the end.
SEAM_WEIGHT = 0.25  # How hard a seam stone or a niche pushes. See Seed.
MERGE_M = 0.09  # Corners closer than this become one.
SHORT_SIDE_M = 0.4  # Shorter sides are avoided.
JOINT_STEP_M, FRONT_STEP_M = 1.4, 0.8  # Longer sides get points between, or they cut the curve.
CORNER_M = 0.13  # How much of a front's corner is cut off.
FRONTS_M = 0.066, 0.128  # The nearest and the furthest front. Plants need the room before it.

# How normals lean, in degrees: at the joint, at the edge of the front, and where a niche goes back.
JOINT_TILT, EDGE_TILT, NICHE_TILT, NICHE_BACK_TILT = 60, 20, -74, -16
DOME = 0.09, 0.2  # How much more they lean with each metre from the middle: around and up.
REAL_LEAN = 0.18  # A front leans less than its light says, because there is little depth.
NICHE_SHADES = 0.4, 0.3  # The lightest at the front and the back of a niche.
CHISEL = 0.2  # How much the two halves of a split front lean apart.


@dataclass(frozen=True)
class SeamStone:
    x: float  # From the start of its third of the shaft.
    up: float  # How far its seed is above the end.
    front: float
    soft: float  # The width of its round edge.
    lean: tuple = (0.0, 0.0)  # The slope of its front, around and up, as the light shows it.


@dataclass(frozen=True)
class Recipe:
    """What one variant prefers."""
    sizes: tuple  # (width, height, how many) of the stones in metres, large ones first.
    niches: tuple  # The outline of each niche, from the middle of its floor, anticlockwise.
    fill: tuple = (0.75, 0.6)  # The stones that go in the places left.


@dataclass
class Seed:
    x: float
    z: float
    size: tuple = (1.0, 1.0)
    weight: float = SEAM_WEIGHT  # The square of the distance that it keeps for itself.
    seam: SeamStone = None
    niche: tuple = None  # Its outline, if this stone is missing.
    sill: bool = False  # It is below a niche.


@dataclass
class Side:
    """One side of a stone. The next one starts where it ends."""
    start: tuple
    other: int = None  # The stone on the other side, or None at the end of a section.
    end: tuple = None
    out: tuple = None  # The direction out of the stone.

    @property
    def length(self):
        return math.dist(self.start, self.end)

    def inside(self, place):
        """How far a place is inside this side."""
        return sum(o * (s - p) for o, s, p in zip(self.out, self.start, place))


@dataclass
class Stone:
    seed: Seed
    sides: list
    front: float = 0.0
    soft: float = 0.15
    lean: tuple = (0.0, 0.0)
    split: float = None  # The direction of the edge that a chisel left on it.
    middle: tuple = None

    @property
    def area(self):
        return sum(a.start[0] * a.end[1] - a.end[0] * a.start[1] for a in self.sides) / 2

    def inside(self, place):
        """How far a place is from the nearest side, below 0 outside. Ends do not count."""
        return min(side.inside(place) for side in self.sides if side.other is not None)

    def depth(self, place):
        """How far the front is behind the shaft radius at a place."""
        slope = sum(REAL_LEAN * lean * (p - m)
                    for lean, p, m in zip(self.lean, place, self.middle))
        return min(FRONTS_M[1], max(FRONTS_M[0], self.front + slope))

    def surface(self, place):
        """The same with the round edge."""
        share = min(1.0, max(0.0, self.inside(place) / self.soft))
        return walls.JOINT_M + (self.depth(place) - walls.JOINT_M) * share


@dataclass
class Style:
    """What all sections of a world have in common."""
    seam: tuple  # The SeamStones of one third.
    front_shade: float = 1.0  # The lightest baked shade of a stone,
    joint_shade: float = 0.26  # and of the joints between them.
    softs: tuple = (0.13, 0.22)
    leans: tuple = (0.22, 0.38)  # The most that the fronts of stones lean, around and up.


@dataclass
class Ground:
    """The finished layout of one section, for the plants on it."""
    stones: list
    size: walls.Size

    @property
    def around(self):
        return math.tau * self.size.radius

    def near(self, x, other):
        """x, moved around the shaft to where it is closest to `other`."""
        return other + (x - other + self.around / 2) % self.around - self.around / 2

    def at(self, place):
        """(the stone at a place, the place as that stone counts it)."""
        def look(stone):
            here = (self.near(place[0], stone.middle[0]), place[1])
            return stone.inside(here), here
        found = max(((*look(stone), n) for n, stone in enumerate(self.stones)),
                    key=lambda item: item[0])
        return self.stones[found[2]], found[1]

    def surface(self, place):
        stone, here = self.at(place)
        return walls.JOINT_M if stone.seed.niche else stone.surface(here)


# --- Where the stones go ---------------------------------------------------------------

def _seam_seeds(style, size):
    third, half = math.tau * size.radius / walls.TURNS, size.height / 2
    twist = walls.TWIST_DEGREES / 360 * math.tau * size.radius
    return [Seed(n * third + stone.x + (twist if up < 0 else 0.0), up * half + stone.up, seam=stone)
            for up in (-1, 1) for n in range(walls.TURNS) for stone in style.seam]


def _clip(shape, out, limit, label):
    """The part of a convex shape where out . place <= limit. A shape is [(corner, label)], where
    the label belongs to the side that starts there."""
    result = []
    for (place, name), (after, _) in zip(shape, shape[1:] + shape[:1]):
        a, b = (out[0] * p[0] + out[1] * p[1] - limit for p in (place, after))
        if a <= 0:
            result.append((place, name))
        if (a <= 0) != (b <= 0):
            share = a / (a - b)
            crossing = tuple(p + share * (q - p) for p, q in zip(place, after))
            result.append((crossing, label if a <= 0 else name))
    return result


def _outlines(seeds, size):
    """The ground of every seed, as [(corner, number of the other seed)]."""
    around, half = math.tau * size.radius, size.height / 2
    shapes = []
    for n, seed in enumerate(seeds):
        reach = around / 3
        shape = [((seed.x - reach, -half), None), ((seed.x + reach, -half), None),
                 ((seed.x + reach, half), None), ((seed.x - reach, half), None)]
        others = []
        for m, other in enumerate(seeds):
            if m != n:
                away = (other.x - seed.x + around / 2) % around - around / 2, other.z - seed.z
                others.append((math.hypot(*away), away, m))
        for distance, away, m in sorted(others):
            limit = (seed.x * away[0] + seed.z * away[1]
                     + (distance ** 2 + seed.weight - seeds[m].weight) / 2)
            shape = _clip(shape, away, limit, m)
            if len(shape) < 3:
                return None
        shapes.append(shape)
    return shapes


def _stones(seeds, size):
    """The stones with exactly the same corners where they meet, or None if a seed has no room."""
    shapes = _outlines(seeds, size)
    if shapes is None:
        return None
    around, known, stones = math.tau * size.radius, [], []

    def shared(place):
        for corner in known:
            off = (place[0] - corner[0] + around / 2) % around - around / 2
            if math.hypot(off, place[1] - corner[1]) < MERGE_M:
                return corner[0] + round((place[0] - off - corner[0]) / around) * around, corner[1]
        known.append(place)
        return place
    # The sides that cross an end may not move, so both their corners come first.
    at_end = [[abs(abs(p[1]) - size.height / 2) < 1e-9 for p, _ in shape] for shape in shapes]
    for beside in (False, True):
        for shape, ends in zip(shapes, at_end):
            for n, (place, _) in enumerate(shape):
                if ends[n] or beside and (ends[n - 1] or ends[(n + 1) % len(ends)]):
                    shared(place)
    for seed, shape in zip(seeds, shapes):
        sides = [Side(shared(place), other) for place, other in shape]
        sides = [side for side, after in zip(sides, sides[1:] + sides[:1])
                 if side.start != after.start]
        if len(sides) < 3:
            return None
        # A side on the end of the section comes last, so that a ring runs from end to end.
        last = next((n for n, side in enumerate(sides) if side.other is None), -1)
        sides = sides[last + 1:] + sides[:last + 1]
        for n, side in enumerate(sides):
            side.end = sides[(n + 1) % len(sides)].start
            along = (side.end[0] - side.start[0], side.end[1] - side.start[1])
            side.out = (along[1] / math.hypot(*along), -along[0] / math.hypot(*along))
        stones.append(Stone(seed, sides))
    return stones


def _free(seeds, style, size):
    """Tests a new seed: it may not take ground from the ends or from the corners of niches."""
    around, half = math.tau * size.radius, size.height / 2
    kept = []  # (place, how near a seed may push to it)
    ends = [s for s in seeds if s.seam]
    for up in (-1, 1):
        row = sorted((s for s in ends if s.z * up > 0), key=lambda s: s.x)
        for a, b in zip(row, row[1:] + row[:1]):
            wide = (b.x - a.x) % around
            # Where the line of equal distance to both is, a little inside the section.
            z = up * (half - SEAM_FREE_M)
            x = (wide ** 2 + (z - b.z) ** 2 - (z - a.z) ** 2) / (2 * wide)
            kept.append(((a.x + x, z), x ** 2 + (z - a.z) ** 2 - a.weight))
    for seed in seeds:
        for x, z in seed.niche or ():
            kept.append(((seed.x + x, seed.z + z), x ** 2 + z ** 2 - seed.weight))

    def free(new, spare=0.02):
        for (x, z), power in kept:
            off = (new.x - x + around / 2) % around - around / 2
            if off ** 2 + (new.z - z) ** 2 - new.weight < power + spare:
                return False
        return True
    return free


def _weight(size):
    return (min(size) / 2) ** 2


def _niche_seeds(recipe, rng, size):
    """Each niche and the stones around it: mirror images of its seed give it its outline."""
    around, half, result = math.tau * size.radius, size.height / 2, []
    start = rng.uniform(0, around)
    for n, outline in enumerate(recipe.niches):
        high = max(z for _, z in outline)
        x = start + (n + rng.uniform(-0.12, 0.12)) * around / max(2, len(recipe.niches))
        floor = rng.uniform(-half + 1.7, half - 1.55 - high)
        middle = (sum(p[0] for p in outline) / len(outline), high * 0.47)
        moved = tuple((px - middle[0], pz - middle[1]) for px, pz in outline)
        seed = Seed(x + middle[0], floor + middle[1], niche=moved)
        result.append(seed)
        for (ax, az), (bx, bz) in zip(moved, moved[1:] + moved[:1]):
            out = (bz - az, ax - bx)
            scale = 2 * (out[0] * ax + out[1] * az) / (out[0] ** 2 + out[1] ** 2)
            result.append(Seed(seed.x + out[0] * scale, seed.z + out[1] * scale,
                               sill=out[1] < -0.9 * math.hypot(*out)))
    return result


def _try(style, recipe, rng, size):
    around, half = math.tau * size.radius, size.height / 2
    seeds = _seam_seeds(style, size)
    free = _free(seeds, style, size)
    niches = _niche_seeds(recipe, rng, size)
    if not all(free(seed) for seed in niches):
        return None
    seeds += niches
    free = _free(seeds, style, size)
    if not all(free(seed, -0.01) for seed in niches if not seed.niche):  # They touch their own.
        return None
    placed = list(seeds)

    def room(new):
        for other in placed:
            wide, high = ((a + b) / 2 for a, b in zip(new.size, other.size))
            off = (new.x - other.x + around / 2) % around - around / 2
            if math.hypot(off / wide, (new.z - other.z) / high) < 1:
                return False
        return free(new)
    for wide, high, count in (*recipe.sizes, (*recipe.fill, 60)):
        for _ in range(count):
            for _ in range(60):
                new = Seed(rng.uniform(0, around), rng.uniform(-half + 0.6, half - 0.6),
                           (wide, high), _weight((wide, high)))
                if room(new):
                    placed.append(new)
                    break
            else:
                break
    return placed


def _seam_fits(stone):
    """Whether no other side reaches the front of a seam stone where it crosses the end."""
    first, last, end = stone.sides[0], stone.sides[-2], stone.sides[-1]
    soft = stone.seed.seam.soft
    for near, corner in ((first, end.end), (last, end.start)):
        inward = soft / abs(near.out[0])
        place = corner[0] - math.copysign(inward, near.out[0]), corner[1]
        if min(near.length, *(side.inside(place) for side in stone.sides[1:-2])) < soft + 0.08:
            return False
    return True


def _score(stones):
    """Lower is better, None is not allowed."""
    score = 0.0
    for stone in stones:
        whole = all(side.other is not None for side in stone.sides)
        if stone.seed.niche and len(stone.sides) != len(stone.seed.niche):
            return None
        if stone.seed.seam and whole or not stone.seed.seam and not whole:
            return None
        if stone.seed.seam and not _seam_fits(stone):
            return None
        for side in stone.sides:
            if side.other is not None:
                score += 6 * max(0.0, SHORT_SIDE_M - side.length)
        reach = [p for side in stone.sides for p in side.start]
        wide, high = (max(v) - min(v) for v in (reach[::2], reach[1::2]))
        if whole and not stone.seed.niche:
            score += 4 * max(0.0, stone.area - 3.0) + 8 * max(0.0, 0.45 - stone.area)
            score += 3 * max(0.0, 0.62 - min(wide, high))
        score += 2 * max(0.0, wide - 2.6)
    areas = sorted(stone.area for stone in stones if not stone.seed.seam and not stone.seed.niche)
    # Large beside small is what makes it uneven.
    return score - 1.5 * (areas[-len(areas) // 5] / areas[len(areas) // 5])


def layout(style, recipe, seed, size, tries=160):
    """The Ground of one section. The same seed always gives the same one."""
    rng = random.Random(seed)
    best, best_score = None, math.inf
    for _ in range(tries):
        seeds = _try(style, recipe, rng, size)
        stones = seeds and _stones(seeds, size)
        score = _score(stones) if stones else None
        if score is not None and score < best_score:
            best, best_score = stones, score
    if best is None:
        raise ValueError(f"no layout of stones found in {tries} tries")
    return _dress(best, style, rng, size)


def plain_layout(style, size):
    """Only the stones that cross the ends, meeting halfway up."""
    return _dress(_stones(_seam_seeds(style, size), size), style, random.Random(0), size)


def _dress(stones, style, rng, size):
    """Gives every stone its front."""
    for stone in stones:
        seam = stone.seed.seam
        corners = [side.start for side in stone.sides]
        if seam:
            up = math.copysign(size.height / 2, stone.seed.z)
            stone.middle = (stone.seed.x, up)
            stone.front, stone.soft, stone.lean = seam.front, seam.soft, seam.lean
            continue
        stone.middle = tuple(sum(v) / len(corners) for v in zip(*corners))
        stone.front = rng.uniform(FRONTS_M[0] + 0.005, FRONTS_M[1] - 0.005)
        stone.soft = min(rng.uniform(*style.softs), 0.3 * min(
            stone.inside(stone.middle), 1.0) + 0.06)
        stone.lean = (rng.uniform(-1, 1) * style.leans[0], rng.uniform(-0.3, 1.1) * style.leans[1])
        if stone.seed.sill:
            stone.front, stone.soft, stone.lean = FRONTS_M[0], 0.08, (0.0, 0.1)
        elif stone.area > 0.9 and (rng.random() < 0.75 or stone.area > 1.6):
            stone.split = rng.uniform(0.3, math.pi - 0.3)
    return Ground(stones, size)


# --- The mesh --------------------------------------------------------------------------

@dataclass
class _Point:
    place: tuple
    out: tuple  # The direction out of the stone, or (0, 0) on the end of a section.
    key: float = 0.0  # Where on the ring it is: the number of the side, and the share along it.


def _ring(stone, inset, cut, step):
    """The outline `inset` metres inside that of a stone, with its corners cut off by `cut`.

    Returns the points anticlockwise. The part on an end of the section has no points of its own:
    there the ring starts and stops.
    """
    shape = [(side.start, n) for n, side in enumerate(stone.sides)]
    if inset:
        for n, side in enumerate(stone.sides):
            if side.other is not None:
                # The floor of a niche goes straight back.
                own = 0.004 if stone.seed.niche and side.out[1] < -0.9 else inset
                shape = _clip(shape, side.out, side.inside((0, 0)) - own, n)
        shape = [item for item, after in zip(shape, shape[1:] + shape[:1])
                 if math.dist(item[0], after[0]) > 1e-6]
    points = []
    for n, (start, number) in enumerate(shape):
        side, before = stone.sides[number], stone.sides[shape[n - 1][1]]
        end, after = shape[(n + 1) % len(shape)][0], stone.sides[shape[(n + 1) % len(shape)][1]]
        if side.other is None:
            continue
        long = math.dist(start, end)

        def point(share):
            # From the same end whichever stone it belongs to, so that both get the same points.
            a, b, part = (start, end, share) if start < end else (end, start, 1 - share)
            place = tuple(p + part * (q - p) for p, q in zip(a, b))
            along = sum((p - s) * (e - s) for p, s, e in zip(place, side.start, side.end))
            return _Point(place, side.out, number + min(1 - 1e-6, max(
                1e-6, along / side.length ** 2)))
        first, last = (0.0 if other.other is None else min(0.35, cut / long)
                       for other in (before, after))
        count = math.ceil(abs(end[0] - start[0]) * (1 - first - last) / step - 1e-6)
        shares = [first + (1 - first - last) * i / max(1, count) for i in range(max(1, count) + 1)]
        if cut:
            points += [point(share) for share in shares]
            continue
        points += [point(share) for share in shares[:-1]]
        points[-len(shares) + 1].key = number
        if before.other is not None:
            points[-len(shares) + 1].out = tuple(
                (a + b) / 2 for a, b in zip(before.out, side.out))
        if after.other is None:
            points.append(_Point(end, side.out, number + 1))
    return sorted(points, key=lambda p: p.key)


def _is_open(stone):
    return any(side.other is None for side in stone.sides)


def _add_stone(mesh, stone, size, style):
    radius, missing = size.radius, stone.seed.niche

    def corners(points, depth, lean, most, dome=True):
        row = []
        for point in points:
            slopes = [walls.slope(lean) * o for o in point.out]
            if dome:
                slopes = [s + d * (p - m) + own for s, d, p, m, own in zip(
                    slopes, DOME, point.place, stone.middle, stone.lean)]
            x, z = point.place
            row.append((point.key, mesh.corner(
                radius + depth(point.place), x / radius, z, walls.normal(x / radius, *slopes),
                0.0, most)))
        if not _is_open(stone):
            row.append((row[0][0] + len(stone.sides), row[0][1]))
        return row

    inner = _ring(stone, 0.05 if missing else stone.soft, 0.06 if missing else CORNER_M,
                  FRONT_STEP_M)
    joint = _ring(stone, 0.0, 0.0, JOINT_STEP_M)
    if missing:
        mesh.between(corners(joint, lambda _: walls.JOINT_M, NICHE_TILT, NICHE_SHADES[0], False),
                     corners(inner, lambda _: walls.NICHE_M, NICHE_TILT, NICHE_SHADES[1], False))
        _fill(mesh, inner, lambda p: mesh.corner(
            radius + walls.NICHE_M, p.place[0] / radius, p.place[1], walls.normal(
                p.place[0] / radius, *(walls.slope(NICHE_BACK_TILT) * o for o in p.out)),
            0.0, NICHE_SHADES[1]))
        return
    mesh.between(corners(joint, lambda _: walls.JOINT_M, JOINT_TILT, style.joint_shade),
                 corners(inner, stone.depth, EDGE_TILT, style.front_shade))
    if _is_open(stone):  # The end needs points too, or a wide front cuts the curve.
        a, b = inner[-1].place, inner[0].place
        count = math.ceil(abs(b[0] - a[0]) / FRONT_STEP_M - 1e-6)
        inner = inner + [_Point((a[0] + (b[0] - a[0]) * i / count, a[1]), (0, 0))
                         for i in range(1, count)]
    for part, apart in _halves(stone, inner):
        def front(p):
            slopes = [d * (v - m) + own + CHISEL * side for d, v, m, own, side in zip(
                DOME, p.place, stone.middle, stone.lean, apart)]
            return mesh.corner(radius + stone.depth(p.place), p.place[0] / radius, p.place[1],
                               walls.normal(p.place[0] / radius, *slopes), 0.0, style.front_shade)
        _fill(mesh, part, front)


def _halves(stone, ring):
    """The front in one piece, or in the two that a chisel left: [(points, direction it leans)]."""
    if stone.split is None:
        return [(ring, (0, 0))]
    for turn in (0.0, 0.35, 0.7, 1.05):  # Steeper, until it no longer cuts the curve.
        angle = stone.split + math.copysign(min(turn, abs(math.pi / 2 - stone.split)),
                                            math.pi / 2 - stone.split)
        out = (math.sin(angle), -math.cos(angle))
        sides = [sum(o * (p - m) for o, p, m in zip(out, point.place, stone.middle)) > 0
                 for point in ring]
        starts = [n for n in range(len(ring)) if sides[n] != sides[n - 1]]
        if len(starts) == 2 and abs(
                ring[starts[0]].place[0] - ring[starts[1]].place[0]) <= FRONT_STEP_M:
            break
    else:
        return [(ring, (0, 0))]
    a, b = starts
    first, second = ring[a:b + 1], ring[b:] + ring[:a + 1]
    lean = out if sides[a] else tuple(-v for v in out)
    return [(first, lean), (second, tuple(-v for v in lean))]


def _fill(mesh, points, corner):
    """Fills a convex shape with triangles that are as narrow around the shaft as they can be."""
    left = min(range(len(points)), key=lambda n: points[n].place)
    points = points[left:] + points[:left]
    right = max(range(len(points)), key=lambda n: points[n].place)
    lower, upper = points[:right + 1], [points[0], *reversed(points[right:])]
    mesh.between(*([(p.place[0], corner(p)) for p in row] for row in (lower, upper)))


def section(ground, style, plants=None):
    """The whole closed section. plants(mesh) adds what grows on the stones."""
    size = ground.size
    mesh = walls.Mesh(size.height)
    for stone in ground.stones:
        _add_stone(mesh, stone, size, style)
    if plants:
        plants(mesh)
    return walls.close(mesh, size, prop_spots(ground), SHELL_SIDES)


def prop_spots(ground):
    """Where a prop can stand: the floor of each niche, from the top down."""
    spots = []
    for stone in ground.stones:
        if stone.seed.niche:
            xs, zs = zip(*stone.seed.niche)
            floor = [x for x, z in stone.seed.niche if z - min(zs) < 0.01]
            turn = (stone.seed.x + sum(floor) / len(floor)) / ground.size.radius
            spots.append(walls.prop_spot(
                ground.size, turn % math.tau,
                stone.seed.z + min(zs), max(floor) - min(floor), max(zs) - min(zs)))
    return sorted(spots, key=lambda spot: -spot["y"])
