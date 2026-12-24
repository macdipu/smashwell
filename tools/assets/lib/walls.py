"""The shape of shaft wall sections, in plain Python, for make_wall.py and check.py.

A section is a closed tube. Its inside is a puzzle of rounded blocks on a grid of COLUMNS
around and ROWS up. Blocks stand out by different amounts and a few places are deep niches.

Two rules hold everywhere, and check.py measures both on the finished file:

1. Nothing is nearer to the middle than the shaft radius, because the game bounces balls off a
   plain cylinder there. All relief goes outwards. Flat triangles cut across the curve, so
   their corners stand a little further out: see NEAREST_M.
2. A pane can be at any height, and its rim is at the shaft radius. So at every height most of
   the wall is close behind the rim, and only narrow niches are deep: see the RIM values.

Sections join in any order. The ends of every section have the same outline, SEAM, which
repeats three times around, so 120 degrees more or less makes no difference. The lower end is
turned by TWIST_DEGREES from the upper one, so that the joints there do not line up all the way
down the shaft. The turn of section n from the top must therefore be n * TWIST_DEGREES plus any
multiple of TURN_DEGREES. Blocks run across the ends, so there is no ring there. Never turn a
section upside down.

Axes here are Blender's: z is up and the middle of the shaft is x = y = 0. In the GLB and in
the game z is up as y, and depth into the screen is z = -y.
"""

import math
import random
from dataclasses import dataclass, replace

from geometry import cross, dot, subtract

COLUMNS, ROWS = 36, 24
TURNS = 3  # How often the outline of the ends repeats around the shaft.
TURN_DEGREES = 360 / TURNS
TWIST_COLUMNS = 6
TWIST_DEGREES = TWIST_COLUMNS * 360 / COLUMNS

# How far behind the shaft radius things are, in metres.
NEAREST_M = 0.022
LEVELS_M = (NEAREST_M, 0.045, 0.085, 0.12)  # Fronts of blocks.
PANEL_LEVELS_M = (0.062, 0.09, 0.12)  # Fronts of blocks with a raised panel on them.
JOINT_M = 0.17  # The joints between blocks.
NICHE_M = 0.44  # The backs of niches. The wall is 0.5 m thick.

SOFT_M = 0.24  # Width of the round edge of a block, except at the bottom.
UNDER_M = 0.15  # The same at the bottom, which the camera hardly sees.
EDGE_SHARE = 0.3  # How far across the round edge its middle points are.
CURVE_M = 0.14  # The corners of a front, seen from the middle of the shaft.
# Degrees a normal leans at the joint and at the middle of the round edge, for the flattest and
# the highest block.
JOINT_TILT, EDGE_TILT = (46, 68), (20, 36)
# How the normals of a front lean, in degrees, so that a large one is not a single flat colour.
# Up is more than down: the light comes from above, and half the shaft would get none of it.
SIDE_TILT = 9
TOP_TILT, END_TILT, BOTTOM_TILT = 26, 10, -6  # END is where a block crosses into the next section.

# Large blocks have a raised panel on them. It starts where the round edge ends, with a sharp foot.
PANEL_COLUMNS, PANEL_ROWS = 4, 5  # The smallest block with one.
PANEL_M = 0.04  # How far it stands out.
PANEL_SLOPE_M = 0.035
LIP_SHADES = 0.8, 1.0  # The least at the foot and the top of its slope, to keep a bright line.
PANEL_END_M = 0.3  # From the end of the section, where the block goes on.
PANEL_TILT, PANEL_SIDE_TILT, PANEL_TOP_TILT = 52, 12, 24

# A niche is an arch in a block that stands out a little. FRAME is around the opening.
NICHE_FRONT_M, NICHE_SOFT_M = 0.045, 0.14
NICHE_SIDE_M, NICHE_FLOOR_M, NICHE_ROOF_M, ARCH_M = 0.25, 0.2, 0.2, 0.5

# Along each third of an end: (columns wide, how far back the front is).
SEAM = ((7, PANEL_LEVELS_M[0]), (5, PANEL_LEVELS_M[2]))
END_SHADES = ((0.0, 1.0), (PANEL_LEVELS_M[2], 0.95), (JOINT_M, 0.3))  # (depth, shade), going back.
SHELL_SIDES = 12
TRIES = 12000  # Changes tried when the blocks are laid out.

LEAST_COLUMNS, LEAST_ROWS = 2, 3
NICHE_COLUMNS, NICHE_ROWS = (4, 4), (6, 8)

# Rule 2, for any height: how much of the rim may be further than NEAR from the wall, and how
# wide one place that is DEEP may be.
RIM_NEAR_M, RIM_FAR_SHARE = 0.15, 0.5
RIM_DEEP_M, RIM_DEEP_SHARE, RIM_DEEP_WIDTH_M = 0.2, 0.2, 1.65

# Texture repeats around and up. A turn of 120 degrees is a whole number of repeats.
UV_AROUND, UV_UP = 6, 2

# The most room a prop takes: wide, high and deep. It stands in a niche, behind the shaft radius.
PROP_BOX_M = (1.2, 0.76, 0.32)
SPOT_TOLERANCE_M = 0.03  # Props have round corners, so their box may touch the niche.
PROP_FRONT_M = 0.055  # From the shaft radius to the front of that box, at its middle.


@dataclass
class Recipe:
    """What one variant prefers. Sizes are in columns and rows."""
    widths: tuple
    heights: tuple
    blocks: int
    niches: int
    level_run: int  # The longest straight joint around the shaft, and up it.
    upright_run: int


RECIPES = {
    1: Recipe((4, 6, 7, 8, 9, 10), (8, 9, 10, 11, 12), 14, 1, 9, 11),  # Large and calm.
    2: Recipe((3, 4, 5, 6), (8, 10, 11, 12, 14), 16, 2, 8, 14),  # Tall.
    3: Recipe((4, 7, 8, 9, 10), (4, 5, 6, 7, 8), 16, 2, 10, 8),  # Wide and low.
    4: Recipe((3, 4, 8, 9), (3, 4, 7, 10, 11), 15, 2, 9, 11),  # Large beside small.
}


@dataclass
class Block:
    column: int  # The first one. A block may run on past the last column.
    columns: int
    low: int
    high: int
    back: float = 0.0  # How far behind the shaft radius its front is.
    niche: bool = False

    @property
    def panel(self):
        """Whether it is large enough for a raised panel."""
        return (not self.niche and self.columns >= PANEL_COLUMNS
                and self.high - self.low >= PANEL_ROWS)

    @property
    def cells(self):
        return [c % COLUMNS for c in range(self.column, self.column + self.columns)]


@dataclass
class Section:
    blocks: list
    points: list
    triangles: list
    normals: list  # One for each corner of each triangle.
    uvs: list  # The same.
    least: list  # The same: the darkest shade it may have.
    shell: int = 0  # How many of the last triangles are the outside and the flat ends.


# --- Where the blocks go ---------------------------------------------------------

def _seam_starts():
    """(first column, columns, how far back) of each block that crosses an end."""
    starts, column = [], 0
    for _ in range(TURNS):
        for columns, back in SEAM:
            starts.append((column, columns, back))
            column += columns
    return starts


def _run(cells, column, row, step):
    """How many of these cells follow each other from here, up (1) or down (-1)."""
    count = 0
    while (column, row + step * count) in cells:
        count += 1
    return count


def _end_block(cells, rng):
    """(whether these cells reach an end, a block that crosses it or None if none fits)."""
    for up, turn, end in ((-1, TWIST_COLUMNS, 0), (1, 0, ROWS - 1)):
        for column, columns, back in _seam_starts():
            block = Block((column + turn) % COLUMNS, columns, 0, 0, back)
            if (block.column, end) not in cells:
                continue
            rooms = [_run(cells, c, end, -up) for c in block.cells]
            sizes = [n for n in range(LEAST_ROWS, min(*rooms, 10) + 1)
                     if all(room == n or room - n >= LEAST_ROWS for room in rooms)]
            if not sizes:
                return True, None
            rows = rng.choice(sizes)
            block.low = 0 if up < 0 else ROWS - rows
            block.high = block.low + rows
            return True, block
    return False, None


def _tile(cells, recipe, rng):
    """One try at covering these cells with blocks. Returns None if a sliver would be left."""
    cells, blocks = set(cells), []
    while cells:
        at_end, block = _end_block(cells, rng)
        if not at_end:
            low = min(r for _, r in cells)
            starts = sorted(c for c, r in cells
                            if r == low and ((c - 1) % COLUMNS, r) not in cells)
            if not starts:
                return None
            start = rng.choice(starts)
            room = next(n for n in range(1, COLUMNS + 1)
                        if ((start + n) % COLUMNS, low) not in cells)
            rises = [_run(cells, (start + n) % COLUMNS, low, 1) for n in range(room)]
            choices = []
            for columns in sorted({*recipe.widths, room}):
                if not LEAST_COLUMNS <= columns <= min(room, 10) \
                        or 0 < room - columns < LEAST_COLUMNS:
                    continue
                for skip in sorted({0, room - columns}):
                    over = rises[skip:skip + columns]
                    choices += [((start + skip) % COLUMNS, columns, rows)
                                for rows in sorted({*recipe.heights, min(over)})
                                if LEAST_ROWS <= rows <= 14
                                and all(rise == rows or rise - rows >= LEAST_ROWS
                                        for rise in over)]
            if choices:
                column, columns, rows = rng.choice(choices)
                block = Block(column, columns, low, low + rows)
        if block is None:
            return None
        cells -= {(c, r) for c in block.cells for r in range(block.low, block.high)}
        blocks.append(block)
    return blocks


def _joints(blocks):
    """(columns with a joint at each inner row, rows with a joint at each column)."""
    level, upright = [set() for _ in range(ROWS + 1)], [set() for _ in range(COLUMNS)]
    for block in blocks:
        for row in (block.low, block.high):
            if 0 < row < ROWS:
                level[row].update(block.cells)
        upright[block.column % COLUMNS].update(range(block.low, block.high))
    return level, upright


def _longest(cells, count, around):
    best = run = 0
    for i in range(count * (2 if around else 1)):
        run = run + 1 if i % count in cells else 0
        best = max(best, min(run, count))
    return best


def _neighbours(blocks):
    """Which blocks touch along an edge."""
    owner = {}
    for n, block in enumerate(blocks):
        for c in block.cells:
            for r in range(block.low, block.high):
                owner[c, r] = n
    touching = {n: set() for n in range(len(blocks))}
    for (c, r), n in owner.items():
        for other in (owner.get(((c + 1) % COLUMNS, r)), owner.get((c, r + 1))):
            if other is not None and other != n:
                touching[n].add(other)
                touching[other].add(n)
    return touching


def _score(blocks, recipe):
    """Lower is better. Long straight joints are what makes a wall look like a net."""
    level, upright = _joints(blocks)
    score = 3.0 * abs(len(blocks) - recipe.blocks)
    score += 1.5 * max(0, max(_longest(c, COLUMNS, True) for c in level) - recipe.level_run)
    score += 1.0 * sum(max(0, len(cells) - 11) ** 1.5 for cells in level)
    score += sum(max(0, _longest(c, ROWS, False) - recipe.upright_run) for c in upright)
    corners = {}
    for b in blocks:
        for c in (b.column, b.column + b.columns):
            for r in (b.low, b.high):
                corners[c % COLUMNS, r] = corners.get((c % COLUMNS, r), 0) + 1
        if b.low and b.high < ROWS:
            score += 1.5 * (b.columns not in recipe.widths) \
                + 1.5 * (b.high - b.low not in recipe.heights)
    score += 2 * sum(count == 4 for (_, r), count in corners.items() if 0 < r < ROWS)
    score += 1.2 * sum(b.columns for b in blocks)  # Level joints cost the most triangles.
    score -= 0.5 * len({(b.columns, b.high - b.low) for b in blocks})
    return score + 8 * (recipe.niches - len(_niches(blocks, recipe)))


def _niches(blocks, recipe):
    """The blocks to turn into niches: small ones, well apart from each other."""
    chosen = []
    for block in blocks:
        middle = block.column + block.columns / 2

        def apart(other):
            turn = abs(middle - other.column - other.columns / 2) % COLUMNS
            return min(turn, COLUMNS - turn) >= 7
        level = sum(other.low < block.high and block.low < other.high for other in chosen)
        if (level < 2 and 0 < block.low and block.high < ROWS
                and NICHE_COLUMNS[0] <= block.columns <= NICHE_COLUMNS[1]
                and NICHE_ROWS[0] <= block.high - block.low <= NICHE_ROWS[1]
                and len(chosen) < recipe.niches and all(map(apart, chosen))):
            chosen.append(block)
    return chosen


def plain_layout():
    """Only the blocks that cross the ends, meeting halfway up."""
    return [Block((column + turn) % COLUMNS, columns, low, low + ROWS // 2, back)
            for low, turn in ((0, TWIST_COLUMNS), (ROWS // 2, 0))
            for column, columns, back in _seam_starts()]


def layout(variant, seed):
    """The blocks of one section. The same seed always gives the same ones."""
    recipe, rng = RECIPES[variant], random.Random(seed)
    blocks = best = plain_layout()
    score = best_score = _score(blocks, recipe)
    # Clears a few blocks that touch, fills the hole in another way, and keeps what is better.
    # At first it also keeps some worse ones, so that it does not get stuck.
    for step in range(TRIES):
        touching = _neighbours(blocks)
        first = rng.randrange(len(blocks))
        out = {first, *rng.sample(sorted(touching[first]),
                                  min(len(touching[first]), rng.randint(1, 5)))}
        hole = [(c, r) for n in out for c in blocks[n].cells
                for r in range(blocks[n].low, blocks[n].high)]
        for _ in range(6):
            new = _tile(hole, recipe, rng)
            if new is None:
                continue
            trial = [b for n, b in enumerate(blocks) if n not in out] + new
            trial_score = _score(trial, recipe)
            heat = 1.5 * (1 - step / TRIES) ** 2 + 0.01
            if trial_score < score or rng.random() < math.exp((score - trial_score) / heat):
                blocks, score = trial, trial_score
                if score < best_score:
                    best, best_score = blocks, score
            break
    best = sorted((replace(b) for b in best), key=lambda b: (b.low, b.column))
    for block in _niches(best, recipe):
        block.niche, block.back = True, NICHE_M

    touching = _neighbours(best)
    for n, block in enumerate(best):
        if block.niche or block.low == 0 or block.high == ROWS:
            continue
        # As different from the blocks around it as possible, so each one stands apart.
        def nearest(level):
            return min((abs(level - best[o].back) for o in touching[n]
                        if best[o].back and not best[o].niche), default=1.0)
        order = list(PANEL_LEVELS_M if block.panel else LEVELS_M)
        rng.shuffle(order)
        block.back = max(order, key=nearest)
    return best


# --- The mesh ----------------------------------------------------------------------
#
# A block is a set of rings, one inside the other, joined by strips. From outside to inside:
# the joint, which it shares with the blocks around it, the round edge, the front, and on large
# blocks the foot and the top of a raised panel. On a niche the front is a frame, with the arch
# of the opening and the arch of the back inside it.

def _place(radius, turn, z):
    return (radius * math.cos(turn), radius * math.sin(turn), z)


def _normal(turn, around, up):
    """Points to the middle of the shaft, leaning by the slopes `around` and `up`."""
    length = math.sqrt(1 + around * around + up * up)
    return ((-math.cos(turn) - around * math.sin(turn)) / length,
            (-math.sin(turn) + around * math.cos(turn)) / length, up / length)


def _slope(degrees):
    return math.tan(math.radians(degrees))


def _between(value, places, values):
    """Reads a line drawn through points. `places` go up, and outside them the line is level."""
    for (a, b), (x, y) in zip(zip(places, places[1:]), zip(values, values[1:])):
        if value <= b:
            return x + (y - x) * max(0.0, value - a) / (b - a)
    return values[-1]


class _Mesh:
    def __init__(self, height):
        self.height = height
        self.points, self.index = [], {}
        self.triangles, self.normals, self.uvs, self.least = [], [], [], []

    def corner(self, radius, turn, z, normal, least=0.0):
        """A corner knows its angle, so the texture can run past a full turn."""
        point = _place(radius, turn % math.tau, z)
        key = tuple(round(v, 6) for v in point)
        if key not in self.index:
            self.index[key] = len(self.points)
            self.points.append(point)
        uv = (turn / math.tau * UV_AROUND, (z / self.height + 0.5) * UV_UP)
        return self.index[key], normal, uv, least

    def triangle(self, a, b, c, facing=None):
        """Adds it the way round that agrees with `facing`, or with its normals."""
        if len({a[0], b[0], c[0]}) < 3:
            return
        points = [self.points[i[0]] for i in (a, b, c)]
        face = cross(subtract(points[1], points[0]), subtract(points[2], points[0]))
        want = facing or tuple(sum(v) for v in zip(a[1], b[1], c[1]))
        corners = (a, b, c) if dot(face, want) > 0 else (a, c, b)
        self.triangles.append(tuple(i[0] for i in corners))
        self.normals += [facing or i[1] for i in corners]
        self.uvs += [i[2] for i in corners]
        self.least += [i[3] for i in corners]

    def between(self, first, second, facing=None):
        """Fills the strip between two rows of (position along, corner)."""
        i = j = 0
        while i < len(first) - 1 or j < len(second) - 1:
            if j == len(second) - 1 or (i < len(first) - 1
                                        and first[i + 1][0] <= second[j + 1][0]):
                self.triangle(first[i][1], first[i + 1][1], second[j][1], facing)
                i += 1
            else:
                self.triangle(first[i][1], second[j + 1][1], second[j][1], facing)
                j += 1


@dataclass(frozen=True)
class _Point:
    key: float  # How far around the block: 0 to 1 is the bottom, then right, top and left.
    turn: float
    z: float
    out: tuple  # The direction out of the ring, along (around, up).

    @property
    def spot(self):
        return self.turn, self.z


class _Outline:
    """The rectangle of one block, and the rings inside it. A ring is a list of four sides."""

    def __init__(self, block, radius, height, corners):
        self.block, self.radius, self.corners = block, radius, corners
        self.step, self.row, self.half = math.tau / COLUMNS, height / ROWS, height / 2
        self.left = block.column * self.step
        self.right = (block.column + block.columns) * self.step
        self.low, self.high = (r * self.row - self.half for r in (block.low, block.high))
        self.at_low, self.at_high = block.low == 0, block.high == ROWS  # It crosses that end.

    def point(self, side, turn, z, out):
        across = (turn - self.left) / (self.right - self.left)
        up = (z - self.low) / (self.high - self.low)
        return _Point(side + (across, up, 1 - across, 1 - up)[side], turn, z, out)

    def joint(self):
        """The rectangle itself, with points at every half column and at the corners of blocks."""
        block = self.block
        turns = [c * self.step / 2 for c in range(2 * block.column,
                                                  2 * (block.column + block.columns) + 1)]

        def heights(column):
            return [r * self.row - self.half for r in range(block.low, block.high + 1)
                    if r in (block.low, block.high) or (column % COLUMNS, r) in self.corners]
        right, left = heights(block.column + block.columns), heights(block.column)
        return [[self.point(0, t, self.low, (0, -1)) for t in turns],
                [self.point(1, self.right, z, (1, 0)) for z in right],
                [self.point(2, t, self.high, (0, 1)) for t in reversed(turns)],
                [self.point(3, self.left, z, (-1, 0)) for z in reversed(left)]]

    def ring(self, insets, curves, bends, fine=(2, 1), arch=1.0, whole=False):
        """A rectangle inside this one, `insets` metres from the (sides, bottom, top).

        curves and bends are the radius and the number of straight parts of the (lower, upper)
        corners. fine is how many points each column has along the bottom and the top: the camera
        looks down, so it sees the bottom of a front as a sharp outline. The upper corners are
        `arch` times wider than high. Where the block crosses an end of the section, the ring
        goes straight up to that end, unless `whole`.
        """
        left, right = self.left + insets[0] / self.radius, self.right - insets[0] / self.radius
        open_low, open_high = (end and not whole for end in (self.at_low, self.at_high))
        low = self.low if open_low else self.low + insets[1]
        high = self.high if open_high else self.high - insets[2]
        curves = (0 if open_low else curves[0], 0 if open_high else curves[1])
        sides = [[], [], [], []]
        for side, (turn, z) in enumerate(((right, low), (right, high), (left, high), (left, low))):
            upper = side in (1, 2)
            curve, count = curves[upper], bends[upper]
            wide = curve * (arch if upper else 1) / self.radius
            across, up = ((1, -1), (1, 1), (-1, 1), (-1, -1))[side]
            after = (side + 1) % 4
            if not curve:
                sides[side].append(self.point(side, turn, z, OUTWARDS[side]))
                sides[after].append(self.point(after, turn, z, OUTWARDS[after]))
                continue
            for n in range(count + 1):
                angle = math.pi / 2 * (side - 1 + n / count)
                out = (round(math.cos(angle), 9), round(math.sin(angle), 9))
                place = (turn - (across - out[0]) * wide, z - (up - out[1]) * curve)
                found = self.point(after if n else side, *place, out)
                if 0 < n < count:  # Just after the corner of the ring around it.
                    found = replace(found, key=after + n * 1e-6)
                sides[after if n else side].append(found)
        for side, z, count, curve in (
                (0, low, 1 if open_low else fine[0], curves[0]),
                (2, high, 1 if open_high else fine[1], curves[1] * arch)):
            size = self.step / count
            first, last = left + curve / self.radius, right - curve / self.radius
            sides[side] += [self.point(side, n * size, z, OUTWARDS[side])
                            for n in range(math.ceil(first / size), math.floor(last / size) + 1)
                            if first + 0.2 * size < n * size < last - 0.2 * size]
        return [sorted(points, key=lambda p: p.key) for points in sides]

    def path(self, sides, whole=False):
        """The points in order. Leaves out a side on an end of the section, unless `whole`."""
        opening = None if whole else 0 if self.at_low else 2 if self.at_high else None
        start = 0 if opening is None else opening + 1
        path = []
        for n in range(start, start + (4 if opening is None else 3)):
            path += [replace(p, key=p.key + 4 * (n // 4)) for p in sides[n % 4]
                     if not path or p.spot != path[-1].spot]
        if opening is None:
            end = replace(path[0], key=path[0].key + 4)
            path = [*(path[:-1] if path[-1].spot == end.spot else path), end]
        return path


OUTWARDS = ((0, -1), (1, 0), (0, 1), (-1, 0))


def _add_block(mesh, outline):
    """One block or niche. See the start of this part.

    The normals of a front follow one rule, so that the light shows a smooth cushion: a normal
    leans sideways by its angle alone and up or down by its height alone, and both only ever open
    outwards. The foot of a panel and the opening of a niche are sharp instead.
    """
    block, radius = outline.block, outline.radius
    soft, front = (NICHE_SOFT_M, NICHE_FRONT_M) if block.niche else (SOFT_M, block.back)
    near = soft * EDGE_SHARE
    share = (JOINT_M - front) / (JOINT_M - NEAREST_M)
    edge = front + (JOINT_M - front) * (1 - math.sqrt(1 - (1 - EDGE_SHARE) ** 2))  # An ellipse.
    steep, middling = (_slope(low + (high - low) * share) for low, high in (JOINT_TILT, EDGE_TILT))

    def cushion(sides, low, high):
        """Slopes along the angle and along the height, from (place, slope) pairs."""
        def sideways(turn):
            places, slopes = zip(*[(outline.left + m / radius, -s) for m, s in sides],
                                 *[(outline.right - m / radius, s) for m, s in reversed(sides)])
            return _between(turn, places, slopes)
        places, slopes = zip(*low, *high)
        return lambda p: _normal(p.turn, sideways(p.turn), _between(p.z, places, slopes))

    calm = cushion(
        [(0, steep), (near, middling), (soft, _slope(SIDE_TILT))],
        [(outline.low, _slope(END_TILT))] if outline.at_low else
        [(outline.low, -steep), (outline.low + UNDER_M, _slope(BOTTOM_TILT))],
        [(outline.high, _slope(END_TILT))] if outline.at_high else
        [(outline.high - soft, _slope(TOP_TILT)), (outline.high - near, middling),
         (outline.high, steep)])

    def leaning(degrees):
        """Leans out of a ring, or into it if below 0."""
        slope = _slope(degrees)
        return lambda p: _normal(p.turn, slope * p.out[0], slope * p.out[1])

    def corners(points, depth, normal=calm, least=0.0):
        return [(p.key, mesh.corner(radius + (depth(p) if callable(depth) else depth),
                                    p.turn, p.z, normal(p), least)) for p in points]

    def fill(sides, depth, normal):
        """Fills a ring, from its lower to its upper points."""
        halves = {n: (sides[n][0].z + sides[n][-1].z) / 2 for n in (1, 3)}
        lower = [p for p in sides[3] if p.z < halves[3]] + sides[0] \
            + [p for p in sides[1] if p.z < halves[1]]
        upper = [p for p in sides[1] if p.z >= halves[1]] + sides[2] \
            + [p for p in sides[3] if p.z >= halves[3]]
        mesh.between(*([(p.turn, mesh.corner(radius + depth, p.turn, p.z, normal(p)))
                        for n, p in enumerate(row) if not n or p.spot != row[n - 1].spot]
                       for row in (lower, upper[::-1])))

    curve = min(CURVE_M, soft)
    inner = outline.ring((soft, UNDER_M, soft), (curve, curve), (1, 2))
    middle = outline.ring((near, UNDER_M, near), (curve, curve + soft - near), (1, 2))
    if block.panel:
        low, high = (PANEL_END_M if end else width for end, width in (
            (outline.at_low, UNDER_M), (outline.at_high, soft)))

        def panel(more, fine):
            return outline.ring((soft + more, low + more, high + more), (curve - more,) * 2, (1, 2),
                                fine, whole=True)
        foot, top = panel(0.0, (1, 2)), panel(PANEL_SLOPE_M, (2, 2))
        lip = leaning(PANEL_TILT)
        mesh.between(corners(outline.path(foot, True), front, lip, LIP_SHADES[0]),
                     corners(outline.path(top, True), front - PANEL_M, lip, LIP_SHADES[1]))
        fill(top, front - PANEL_M, cushion(
            [(soft + PANEL_SLOPE_M, _slope(PANEL_SIDE_TILT))],
            [(top[0][0].z, _slope(BOTTOM_TILT))], [(top[2][0].z, _slope(PANEL_TOP_TILT))]))
        inner = _to_the_end(outline, foot, inner)
        if outline.at_low or outline.at_high:
            side = 0 if outline.at_low else 2
            beyond = [p for points in foot for p in points if (
                p.z < outline.low + low + curve + 1e-6 if outline.at_low
                else p.z > outline.high - high - curve - 1e-6)]
            mesh.between(*([(p.turn, c) for p, (_, c) in zip(row, corners(row, front))]
                           for row in (sorted(points, key=lambda p: p.turn)
                                       for points in (inner[side], beyond))))
    if not outline.at_low:
        # The camera hardly sees the underside, so there is no round edge there: up to the end
        # of the lower corners the middle ring is the inner one.
        top_z = outline.low + UNDER_M + curve + 1e-6
        rise = [outline.point(n, turn, top_z + 0.05, OUTWARDS[n]) for n, turn in (
            (1, outline.right - near / radius), (3, outline.left + near / radius))]
        under = [[p for p in inner[n] if p.z < top_z] for n in (1, 3)]
        above = [[p for p in middle[n] if p.z > top_z + 0.07] for n in (1, 3)]
        middle = [inner[0], [*under[0], rise[0], *above[0]], middle[2],
                  [*above[1], rise[1], *(replace(p, key=4.0) for p in under[1])]]
    shared = {p.spot for side in inner for p in side}
    joint, middle_row, inner_row = (corners(outline.path(ring), depth) for ring, depth in (
        (outline.joint(), JOINT_M), (middle, lambda p: front if p.spot in shared else edge),
        (inner, front)))
    mesh.between(joint, middle_row)
    mesh.between(middle_row, inner_row)

    if block.niche:
        half = (outline.right - outline.left) * radius / 2
        tall = min(ARCH_M, outline.high - outline.low - NICHE_FLOOR_M - NICHE_ROOF_M - 0.2)
        rings = [outline.ring((NICHE_SIDE_M + more, NICHE_FLOOR_M, NICHE_ROOF_M + more),
                              (0.06, tall), (1, 6), (2, 1),
                              (half - NICHE_SIDE_M - more - 0.1) / tall)
                 for more in (0.0, 0.04)]
        opening, back = map(outline.path, rings)
        mesh.between(inner_row, corners(opening, front))
        mesh.between(corners(opening, front, leaning(-76)), corners(back, NICHE_M, leaning(-62)))
        fill(rings[1], NICHE_M, leaning(-16))
    elif not block.panel:
        fill(inner, front, calm)


def _to_the_end(outline, foot, inner):
    """The foot of a panel, with its sides going on to the end of the section if there is one."""
    if outline.at_low:
        return [inner[0], [inner[1][0], *(p for p in foot[1] if p.out == OUTWARDS[1])], foot[2],
                [*foot[3], inner[3][-1]]]
    if outline.at_high:
        return [foot[0], [*foot[1], inner[1][-1]], inner[2],
                [inner[3][0], *(p for p in foot[3] if p.out == OUTWARDS[3])]]
    return foot


def _depths(back):
    """How far back the joint, the round edge and the front of a block are."""
    return JOINT_M, back + (JOINT_M - back) * (1 - math.sqrt(1 - (1 - EDGE_SHARE) ** 2)), back


def seam_outline(radius, up):
    """The inner outline of the upper (1) or lower (-1) end: (angle, distance from the middle)."""
    step, outline = math.tau / COLUMNS, []
    twist = TWIST_COLUMNS * step if up < 0 else 0.0
    for column, columns, back in _seam_starts():
        first, last = column * step, (column + columns) * step
        joint, edge, front = _depths(back)
        near, inset = SOFT_M * EDGE_SHARE / radius, SOFT_M / radius
        turns = [first + inset, *(c * step for c in range(column + 1, column + columns)
                                  if first + inset + 0.2 * step < c * step
                                  < last - inset - 0.2 * step), last - inset]
        outline += [(first, joint), (first + near, edge), *((t, front) for t in turns),
                    (last - near, edge)]
    return sorted(((turn + twist) % math.tau, radius + depth) for turn, depth in outline)


def shell_radius(radius, thickness):
    """The outside has few sides, and the middle of each is `thickness` behind the shaft."""
    return (radius + thickness) / math.cos(math.pi / SHELL_SIDES)


def without_shell(made):
    """What the game draws, and the rest: (Section, (points, triangles)).

    Nobody sees the outside and the flat ends, so files leave them out. They are still made,
    because only a closed shape can be tested for holes.
    """
    kept = len(made.triangles) - made.shell
    triangles = made.triangles[:kept]
    count = max(i for t in triangles for i in t) + 1
    return (replace(made, points=made.points[:count], triangles=triangles,
                    normals=made.normals[:3 * kept], uvs=made.uvs[:3 * kept],
                    least=made.least[:3 * kept], shell=0),
            (made.points, made.triangles[kept:]))


def section(blocks, radius, height, thickness):
    """The whole closed section. Its last `shell` triangles are the outside and the flat ends."""
    mesh = _Mesh(height)
    corners = {(c % COLUMNS, r) for b in blocks for c in (b.column, b.column + b.columns)
               for r in (b.low, b.high)}
    for block in blocks:
        _add_block(mesh, _Outline(block, radius, height, corners))

    seen = len(mesh.triangles)
    shell = shell_radius(radius, thickness)
    rims = {}
    for up in (-1, 1):
        z, facing = up * height / 2, (0.0, 0.0, float(up))
        rims[up] = [(turn, mesh.corner(shell, turn, z, None))
                    for turn in (i * math.tau / SHELL_SIDES for i in range(SHELL_SIDES + 1))]
        outline = seam_outline(radius, up)
        outline.append((outline[0][0] + math.tau, outline[0][1]))
        mesh.between(rims[up], [(t, mesh.corner(r, t, z, None)) for t, r in outline], facing)
    for i in range(SHELL_SIDES):
        middle = (i + 0.5) * math.tau / SHELL_SIDES
        mesh.between(rims[-1][i:i + 2], rims[1][i:i + 2], (math.cos(middle), math.sin(middle), 0.0))
    return Section(blocks, mesh.points, mesh.triangles, mesh.normals, mesh.uvs, mesh.least,
                   len(mesh.triangles) - seen)


def end_shade(depth):
    """The shade at the ends of a section, by how far a point is behind the shaft radius.

    Every section has these, so that no line shows between two of them. They are close to what
    shadow.py finds there.
    """
    places, shades = zip(*END_SHADES)
    return round(_between(depth, places, shades), 3)


def finish_shades(made, shades, radius, height):
    """Keeps the slopes of panels light, and gives both ends the shades of every section."""
    result = [max(pair) for pair in zip(shades, made.least, strict=True)]
    for n, i in enumerate(i for t in made.triangles for i in t):
        x, y, z = made.points[i]
        if abs(abs(z) - height / 2) < 1e-6:
            result[n] = end_shade(math.hypot(x, y) - radius)
    return result


# --- Places for props --------------------------------------------------------------

def prop_spots(blocks, radius, height):
    """Where a prop can stand: the floor of each niche, in the axes of the GLB and the game.

    x, y, z is where the middle of the prop's base goes, measured from the section's centre.
    turn is the prop's rotation around +y, in radians, that makes its front (+z) face the
    middle of the shaft. A section turned by t moves its spots by t around +y, and adds t.
    """
    spots = []
    for block in blocks:
        if not block.niche:
            continue
        turn = (block.column + block.columns / 2) * math.tau / COLUMNS % math.tau
        low = block.low * height / ROWS - height / 2
        at = radius + PROP_FRONT_M + PROP_BOX_M[2] / 2
        x, z = at * math.cos(turn), -at * math.sin(turn)
        spots.append({
            "x": round(x, 4), "y": round(low + NICHE_FLOOR_M - 0.01, 4),
            "z": round(z, 4), "turn": round(math.atan2(-x, -z), 4),
            "width": round(block.columns * math.tau / COLUMNS * radius - 2 * NICHE_SIDE_M, 3),
            "height": round((block.high - block.low) * height / ROWS - NICHE_FLOOR_M
                            - NICHE_ROOF_M, 3)})
    return sorted(spots, key=lambda spot: -spot["y"])


def spot_problems(spot, points, triangles, radius):
    """Checks that the box of a prop is free there and outside the shaft, and has a floor."""
    wide, tall, deep = PROP_BOX_M
    at, y = math.hypot(spot["x"], spot["z"]), spot["y"]
    front, back = at - deep / 2, at + deep / 2
    problems = []
    if front < radius:
        problems.append(f"a prop would stand {radius - front:.3f} m inside the shaft")
    facing = (math.sin(spot["turn"]) * spot["x"] + math.cos(spot["turn"]) * spot["z"]) / at
    if facing > -0.999:
        problems.append("a prop would not face the middle of the shaft")
    angles = 360
    middle = math.atan2(-spot["z"], spot["x"])
    blocked = 0.0
    for n in range(1, round(tall / 0.05) + 1):
        row = distances(points, triangles, y + n * 0.05, angles)
        for i, wall in enumerate(row):
            off = abs((i * math.tau / angles - middle + math.pi) % math.tau - math.pi)
            if off < math.atan2(wide / 2, front):
                # Where a line from the middle of the shaft leaves the box, at its back or side.
                leaves = min(back / math.cos(off), wide / 2 / max(math.sin(off), 1e-9))
                blocked = max(blocked, leaves - wall)
    if blocked > SPOT_TOLERANCE_M:
        problems.append(f"a prop would go {blocked:.3f} m into the wall")
    floor = distances(points, triangles, y - 0.05, angles)
    if floor[round(middle / math.tau * angles) % angles] > at:
        problems.append("there is no floor under a prop")
    return problems


# --- Measuring a finished section ----------------------------------------------------

def end_corners(points, triangles, normals, up, height, radius):
    """What the next section must match: the place and normal of each corner at one end.

    Leaves out the flat rim between the sections, which nobody sees. normals has one entry for
    each corner of each triangle.
    """
    found = set()
    for n, triangle in enumerate(triangles):
        for k, i in enumerate(triangle):
            x, y, z = points[i]
            normal = normals[3 * n + k]
            if (abs(z - up * height / 2) < 1e-4 and abs(normal[2]) < 0.99
                    and math.hypot(x, y) < radius + NICHE_M):
                found.add((*(round(v, 5) for v in (x, y)), *(round(v, 4) for v in normal)))
    return found


def most_closing(points, triangles, normals, radius):
    """How much the normals of blocks lean towards each other along the worst triangle edge.

    A block is rounded outwards, so along every edge its normals must open, or stay level. Where
    they close, the light shows a dent that is not in the shape. The curve of the shaft itself
    closes them a little, which is allowed for. Niches are hollow and are left out.
    Returns (the amount, where), with normals as in Section. 0 is right and 0.1 is easy to see.
    """
    worst = (0.0, None)
    for n, triangle in enumerate(triangles):
        corners = [points[i] for i in triangle]
        if max(math.hypot(x, y) for x, y, _ in corners) > radius + JOINT_M + 0.005:
            continue
        for k in range(3):
            j = (k + 1) % 3
            edge = subtract(corners[j], corners[k])
            length = math.hypot(*edge)
            opening = dot(subtract(normals[3 * n + j], normals[3 * n + k]), edge) / length
            worst = max(worst, (-opening - length / radius, corners[k]), key=lambda v: v[0])
    return worst


def nearest_distance(points, triangles):
    """How close any part of the mesh comes to the middle line, z being up."""
    best = math.inf
    for triangle in triangles:
        flat = [points[i][:2] for i in triangle]
        for (ax, ay), (bx, by) in zip(flat, flat[1:] + flat[:1]):
            dx, dy = bx - ax, by - ay
            length = dx * dx + dy * dy
            share = max(0.0, min(1.0, -(ax * dx + ay * dy) / length)) if length else 0.0
            best = min(best, math.hypot(ax + share * dx, ay + share * dy))
    return best


def distances(points, triangles, z, angles=144):
    """From the middle line to the wall at one height, in `angles` even directions."""
    result = [math.inf] * angles
    for triangle in triangles:
        corners = [points[i] for i in triangle]
        crossing = []
        for a, b in zip(corners, corners[1:] + corners[:1]):
            if (a[2] < z) != (b[2] < z):
                share = (z - a[2]) / (b[2] - a[2])
                crossing.append((a[0] + share * (b[0] - a[0]), a[1] + share * (b[1] - a[1])))
        if len(crossing) != 2:
            continue
        (ax, ay), (bx, by) = crossing
        start = math.atan2(ay, ax)
        sweep = (math.atan2(by, bx) - start + math.pi) % math.tau - math.pi
        if sweep < 0:
            (ax, ay), (bx, by), start, sweep = (bx, by), (ax, ay), start + sweep, -sweep
        for n in range(math.ceil(start / math.tau * angles),
                       math.floor((start + sweep) / math.tau * angles) + 1):
            turn = n * math.tau / angles
            c, s = math.cos(turn), math.sin(turn)
            under = c * (by - ay) - s * (bx - ax)
            if abs(under) > 1e-12:
                result[n % angles] = min(result[n % angles], (ax * by - ay * bx) / under)
    return result


def rim_problems(points, triangles, radius, height):
    """Checks rule 2 at heights 5 cm apart. Returns a list of reasons."""
    far = deep = wide = 0.0
    count = round(height / 0.05)
    for n in range(count):
        row = [d - radius for d in distances(points, triangles, (n + 0.5) * height / count
                                             - height / 2)]
        far = max(far, sum(d > RIM_NEAR_M for d in row) / len(row))
        holes = {i for i, d in enumerate(row) if d > RIM_DEEP_M}
        deep = max(deep, len(holes) / len(row))
        wide = max(wide, _longest(holes, len(row), True) / len(row) * math.tau * radius)
    problems = []
    if far > RIM_FAR_SHARE:
        problems.append(f"at one height {far:.0%} of a pane's rim is over {RIM_NEAR_M} m from "
                        f"the wall, the limit is {RIM_FAR_SHARE:.0%}")
    if deep > RIM_DEEP_SHARE:
        problems.append(f"at one height {deep:.0%} of a pane's rim is over {RIM_DEEP_M} m from "
                        f"the wall, the limit is {RIM_DEEP_SHARE:.0%}")
    if wide > RIM_DEEP_WIDTH_M:
        problems.append(f"a deep place is {wide:.2f} m wide, the limit is {RIM_DEEP_WIDTH_M} m")
    return problems
