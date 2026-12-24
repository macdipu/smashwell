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
JOINT_M = 0.17  # The joints between blocks.
NICHE_M = 0.44  # The backs of niches. The wall is 0.5 m thick.

ROUNDING_M = 0.3  # Width of the soft edge of a block, along the wall.
CORNER_M = 0.2  # How far a corner of a block's front is cut round.
JOINT_CORNER_M = 0.12  # The same where the block meets the joint. Under half a row.
EDGE_TILT = (42, 66)  # Degrees a normal leans at the joint, for the flattest and highest block.
# How the normals of a front lean, in degrees, so that a large one is not a single flat colour.
# Up is more than down: the light comes from above, and half the shaft would get none of it.
SIDE_TILT = 9
TOP_TILT, END_TILT, BOTTOM_TILT = 34, 12, -6  # END is where a block crosses into the next section.

# Along each third of an end: (columns wide, how far back the front is).
SEAM = ((7, LEVELS_M[0]), (5, LEVELS_M[2]))
SHELL_SIDES = 12
TRIES = 6000  # Changes tried when the blocks are laid out.

LEAST_COLUMNS, LEAST_ROWS = 2, 3
NICHE_COLUMNS, NICHE_ROWS = (3, 3), (4, 7)

# Rule 2, for any height: how much of the rim may be further than NEAR from the wall, and how
# wide one place that is DEEP may be.
RIM_NEAR_M, RIM_FAR_SHARE = 0.15, 0.5
RIM_DEEP_M, RIM_DEEP_SHARE, RIM_DEEP_WIDTH_M = 0.2, 0.2, 1.65

# Texture repeats around and up. A turn of 120 degrees is a whole number of repeats.
UV_AROUND, UV_UP = 6, 2

# The most room a prop takes: wide, high and deep. It stands in a niche, behind the shaft radius.
PROP_BOX_M = (0.8, 0.62, 0.3)
SPOT_TOLERANCE_M = 0.03  # Props have round corners, so their box may touch the niche.
PROP_FRONT_M = 0.09  # From the shaft radius to the front of that box, at its middle.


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
    1: Recipe((5, 6, 7, 8, 9), (8, 9, 10, 11, 12), 18, 2, 9, 11),  # Large and calm.
    2: Recipe((2, 3, 4, 5), (9, 10, 11, 12, 14), 24, 2, 7, 14),  # Tall.
    3: Recipe((6, 7, 8, 9, 10), (3, 4, 5, 6), 26, 2, 10, 7),  # Wide and low.
    4: Recipe((2, 3, 8, 9), (3, 4, 10, 11), 23, 3, 9, 11),  # Large beside small.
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
    def cells(self):
        return [c % COLUMNS for c in range(self.column, self.column + self.columns)]


@dataclass
class Section:
    blocks: list
    points: list
    triangles: list
    normals: list  # One for each corner of each triangle.
    uvs: list  # The same.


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
            heat = 3.0 * (1 - step / TRIES) ** 2 + 0.01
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
        order = list(LEVELS_M)
        rng.shuffle(order)
        block.back = max(order, key=nearest)
    return best


# --- The mesh ----------------------------------------------------------------------

def _place(radius, turn, z):
    return (radius * math.cos(turn), radius * math.sin(turn), z)


def _normal(turn, tilt, around, up):
    """Points to the middle of the shaft, leaning `tilt` degrees along (around, up)."""
    length = math.hypot(around, up)
    lean = math.sin(math.radians(tilt)) / length if length and tilt else 0.0
    inward = math.cos(math.radians(tilt)) if lean else 1.0
    return (-inward * math.cos(turn) - lean * around * math.sin(turn),
            -inward * math.sin(turn) + lean * around * math.cos(turn), lean * up)


def _front_lean(around, up):
    """The lean of a front's normal at a side, the top (up > 0), the bottom or an end (0)."""
    rise = {1: TOP_TILT, 0: END_TILT, -1: BOTTOM_TILT}[(up > 0) - (up < 0)]
    return math.hypot(SIDE_TILT * around, rise), SIDE_TILT * around, rise


class _Mesh:
    def __init__(self, height):
        self.height = height
        self.points, self.index = [], {}
        self.triangles, self.normals, self.uvs = [], [], []

    def corner(self, radius, turn, z, normal):
        """A corner knows its angle, so the texture can run past a full turn."""
        point = _place(radius, turn % math.tau, z)
        key = tuple(round(v, 6) for v in point)
        if key not in self.index:
            self.index[key] = len(self.points)
            self.points.append(point)
        uv = (turn / math.tau * UV_AROUND, (z / self.height + 0.5) * UV_UP)
        return self.index[key], normal, uv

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


class _Edges:
    """Where the outlines of blocks have points. Blocks that touch must use the same ones."""

    def __init__(self, blocks, radius, height):
        self.step, self.cut = math.tau / COLUMNS, JOINT_CORNER_M / radius
        self.row, self.half = height / ROWS, height / 2
        self.sides = {}  # Column and row of each corner: which ways a block lies from it.
        for block in blocks:
            for sign, column in ((1, block.column), (-1, block.column + block.columns)):
                for up, row in ((1, block.low), (-1, block.high)):
                    if 0 < row < ROWS:
                        self.sides.setdefault((column % COLUMNS, row), set()).add((sign, up))

    def level(self, column, columns, row):
        """Angles along the bottom or top of a block, between its cut corners."""
        turns = [column * self.step + self.cut]
        for c in range(column + 1, column + columns):
            ways = {sign for sign, _ in self.sides.get((c % COLUMNS, row), ())}
            turns += ([c * self.step - self.cut] * (-1 in ways) + [c * self.step]
                      + [c * self.step + self.cut] * (1 in ways))
        return turns + [(column + columns) * self.step - self.cut]

    def upright(self, column, low, high):
        """Heights along the side of a block, between its cut corners or the ends."""
        heights = [low * self.row + (JOINT_CORNER_M if low else 0)]
        for r in range(low + 1, high):
            ways = {up for _, up in self.sides.get((column % COLUMNS, r), ())}
            if ways:
                heights += ([r * self.row - JOINT_CORNER_M] * (-1 in ways) + [r * self.row]
                            + [r * self.row + JOINT_CORNER_M] * (1 in ways))
        heights.append(high * self.row - (JOINT_CORNER_M if high < ROWS else 0))
        return [z - self.half for z in heights]


def _add_block(mesh, block, radius, edges):
    """One block or niche: soft edges from the joints to its front, then the front."""
    step, row = edges.step, edges.row
    left, right = block.column * step, (block.column + block.columns) * step
    low, high = (r * row - mesh.height / 2 for r in (block.low, block.high))
    joint, front = radius + JOINT_M, radius + block.back
    if block.niche:
        side, floor, roof, cut = 0.08, 0.02, 0.12, 0.16
        edge = lambda around, up: (76, -around, -up)  # noqa: E731
        inner = lambda around, up: (62, -around, -up)  # noqa: E731
        face = lambda around, up: (14, -around, -up)  # noqa: E731
    else:
        side = ROUNDING_M
        # Low blocks have less of it, so that some of the front is left.
        floor = roof = min(ROUNDING_M, 0.3 * (high - low))
        cut = min(CORNER_M, 0.15 * (high - low))
        share = (JOINT_M - block.back) / (JOINT_M - NEAREST_M)
        tilt = EDGE_TILT[0] + (EDGE_TILT[1] - EDGE_TILT[0]) * share
        edge = lambda around, up: (tilt, around, up)  # noqa: E731
        inner = face = _front_lean
    side, cut_turn = side / radius, cut / radius

    def inside(at_end, z, up):
        """The front's edge along the top or bottom: (angle, height, lean) from left to right."""
        if at_end:  # The block runs on into the next section.
            return ([(left + side, z, (-1, 0))]
                    + [(c * step, z, (0, 0))
                       for c in range(block.column + 1, block.column + block.columns)]
                    + [(right - side, z, (1, 0))])
        z -= up * (roof if up > 0 else floor)
        first, last = left + side + cut_turn, right - side - cut_turn
        middle = [(c * step, z, (0, up))
                  for c in range(block.column + 1, block.column + block.columns)
                  if first + 0.025 < c * step < last - 0.025]
        return [(left + side, z - up * cut, (-1, up / 2)), (first, z, (-0.6, up)), *middle,
                (last, z, (0.6, up)), (right - side, z - up * cut, (1, up / 2))]

    def corner(at, spot, lean):
        turn, z, direction = spot
        return mesh.corner(at, turn, z, _normal(turn, *lean(*direction)))

    def side_corner(turn, z, sign):
        """At a side joint. Its normal also rises with the height, as the front's do.

        Without that, the long thin triangles beside the front show as dark spikes.
        """
        x, y, _ = _normal(turn, *edge(sign, 0))
        if block.niche:
            return mesh.corner(joint, turn, z, (x, y, 0.0))
        bottom = END_TILT if block.low == 0 else BOTTOM_TILT
        top = END_TILT if block.high == ROWS else TOP_TILT
        rise = math.sin(math.radians(bottom + (top - bottom) * (z - low) / (high - low)))
        for up, end in ((-1, low), (1, high)):
            if abs(abs(z - end) - JOINT_CORNER_M) < 1e-6:
                rise += 0.6 * up
        length = math.hypot(1, rise)
        return mesh.corner(joint, turn, z, (x / length, y / length, rise / length))

    ends = {}
    for up, z, at_end in ((-1, low, block.low == 0), (1, high, block.high == ROWS)):
        spots = inside(at_end, z, up)
        ends[up] = spots
        if at_end:
            continue
        # From the joint to the front, then the corners.
        # At a cut corner the normals already lean half way round it.
        turns = edges.level(block.column, block.columns, block.low if up < 0 else block.high)
        outer = [(turn, corner(joint, (turn, z, (-1 if turn == turns[0] else
                                                 1 if turn == turns[-1] else 0, up)), edge))
                 for turn in turns]
        mesh.between(outer, [(s[0], corner(front, s, inner)) for s in spots[1:-1]])
        for sign, turn, spot, beside in ((-1, left, spots[0], spots[1]),
                                         (1, right, spots[-1], spots[-2])):
            along = outer[0 if sign < 0 else -1][1]
            above = side_corner(turn, z - up * JOINT_CORNER_M, sign)
            first, second = corner(front, beside, inner), corner(front, spot, inner)
            mesh.triangle(along, above, first)
            mesh.triangle(above, first, second)
            flat = _normal(turn, 0, 0, 0)
            mesh.triangle(mesh.corner(joint, turn, z, flat), along, above, flat)

    for sign, column, spot in ((-1, block.column, 0), (1, block.column + block.columns, -1)):
        outer = [(z, side_corner(column * step, z, sign))
                 for z in edges.upright(column, block.low, block.high)]
        mesh.between(outer, [(ends[up][spot][1], corner(front, ends[up][spot], inner))
                             for up in (-1, 1)])
    mesh.between(*([(s[0], corner(front, s, face)) for s in ends[up]] for up in (-1, 1)))


def seam_outline(radius, up):
    """The inner outline of the upper (1) or lower (-1) end: (angle, distance from the middle)."""
    step, outline = math.tau / COLUMNS, []
    twist = TWIST_COLUMNS * step if up < 0 else 0.0
    for column, columns, back in _seam_starts():
        inset = ROUNDING_M / radius
        turns = [column * step + inset,
                 *(c * step for c in range(column + 1, column + columns)),
                 (column + columns) * step - inset]
        outline += [(column * step, radius + JOINT_M)] + [(t, radius + back) for t in turns]
    return sorted(((turn + twist) % math.tau, distance) for turn, distance in outline)


def shell_radius(radius, thickness):
    """The outside has few sides, and the middle of each is `thickness` behind the shaft."""
    return (radius + thickness) / math.cos(math.pi / SHELL_SIDES)


def section(blocks, radius, height, thickness):
    """The whole closed section."""
    mesh = _Mesh(height)
    edges = _Edges(blocks, radius, height)
    for block in blocks:
        _add_block(mesh, block, radius, edges)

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
    return Section(blocks, mesh.points, mesh.triangles, mesh.normals, mesh.uvs)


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
        at = radius + PROP_FRONT_M + PROP_BOX_M[2] / 2
        x, z = at * math.cos(turn), -at * math.sin(turn)
        spots.append({
            "x": round(x, 4), "y": round(block.low * height / ROWS - height / 2 + 0.01, 4),
            "z": round(z, 4), "turn": round(math.atan2(-x, -z), 4),
            "width": round(block.columns * math.tau / COLUMNS * radius, 3),
            "height": round((block.high - block.low) * height / ROWS, 3)})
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
