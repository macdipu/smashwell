"""Walls that are a puzzle of rounded blocks on a grid of COLUMNS around and ROWS up.

Blocks stand out by different amounts, large ones have a raised panel and a few are deep niches
with an arch. World 1 uses it. The rules that all walls keep are in walls.py.
"""

import math
import random
from dataclasses import dataclass, replace

import walls

COLUMNS, ROWS = 36, 24
TWIST_COLUMNS = round(walls.TWIST_DEGREES * COLUMNS / 360)

# How far behind the shaft radius things are, in metres.
LEVELS_M = (walls.NEAREST_M, 0.045, 0.085, 0.12)  # Fronts of blocks.
PANEL_LEVELS_M = (0.062, 0.09, 0.12)  # Fronts of blocks with a raised panel on them.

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
# (depth, shade), going back.
END_SHADES = ((0.0, 1.0), (PANEL_LEVELS_M[2], 0.95), (walls.JOINT_M, 0.3))
TRIES = 12000  # Changes tried when the blocks are laid out.

LEAST_COLUMNS, LEAST_ROWS = 2, 3
NICHE_COLUMNS, NICHE_ROWS = (4, 4), (6, 8)


@dataclass
class Recipe:
    """What one variant prefers. Sizes are in columns and rows."""
    widths: tuple
    heights: tuple
    blocks: int
    niches: int
    level_run: int  # The longest straight joint around the shaft, and up it.
    upright_run: int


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


# --- Where the blocks go ---------------------------------------------------------

def _seam_starts():
    """(first column, columns, how far back) of each block that crosses an end."""
    starts, column = [], 0
    for _ in range(walls.TURNS):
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
    score += 1.5 * max(0, max(walls.longest(c, COLUMNS, True) for c in level) - recipe.level_run)
    score += 1.0 * sum(max(0, len(cells) - 11) ** 1.5 for cells in level)
    score += sum(max(0, walls.longest(c, ROWS, False) - recipe.upright_run) for c in upright)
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


def layout(recipe, seed):
    """The blocks of one section. The same seed always gives the same ones."""
    rng = random.Random(seed)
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
        block.niche, block.back = True, walls.NICHE_M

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
    share = (walls.JOINT_M - front) / (walls.JOINT_M - walls.NEAREST_M)
    # An ellipse.
    edge = front + (walls.JOINT_M - front) * (1 - math.sqrt(1 - (1 - EDGE_SHARE) ** 2))
    steep, middling = (walls.slope(low + (high - low) * share)
                       for low, high in (JOINT_TILT, EDGE_TILT))

    def cushion(sides, low, high):
        """Slopes along the angle and along the height, from (place, slope) pairs."""
        def sideways(turn):
            places, slopes = zip(*[(outline.left + m / radius, -s) for m, s in sides],
                                 *[(outline.right - m / radius, s) for m, s in reversed(sides)])
            return walls.between(turn, places, slopes)
        places, slopes = zip(*low, *high)
        return lambda p: walls.normal(p.turn, sideways(p.turn), walls.between(p.z, places, slopes))

    calm = cushion(
        [(0, steep), (near, middling), (soft, walls.slope(SIDE_TILT))],
        [(outline.low, walls.slope(END_TILT))] if outline.at_low else
        [(outline.low, -steep), (outline.low + UNDER_M, walls.slope(BOTTOM_TILT))],
        [(outline.high, walls.slope(END_TILT))] if outline.at_high else
        [(outline.high - soft, walls.slope(TOP_TILT)), (outline.high - near, middling),
         (outline.high, steep)])

    def leaning(degrees):
        """Leans out of a ring, or into it if below 0."""
        slope = walls.slope(degrees)
        return lambda p: walls.normal(p.turn, slope * p.out[0], slope * p.out[1])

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
            [(soft + PANEL_SLOPE_M, walls.slope(PANEL_SIDE_TILT))],
            [(top[0][0].z, walls.slope(BOTTOM_TILT))],
            [(top[2][0].z, walls.slope(PANEL_TOP_TILT))]))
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
        (outline.joint(), walls.JOINT_M), (middle, lambda p: front if p.spot in shared else edge),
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
        mesh.between(corners(opening, front, leaning(-76)),
                     corners(back, walls.NICHE_M, leaning(-62)))
        fill(rings[1], walls.NICHE_M, leaning(-16))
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


def section(blocks, size):
    """The whole closed section."""
    mesh = walls.Mesh(size.height)
    corners = {(c % COLUMNS, r) for b in blocks for c in (b.column, b.column + b.columns)
               for r in (b.low, b.high)}
    for block in blocks:
        _add_block(mesh, _Outline(block, size.radius, size.height, corners))
    return walls.close(mesh, size, prop_spots(blocks, size))


def prop_spots(blocks, size):
    """Where a prop can stand: the floor of each niche, from the top down."""
    row = size.height / ROWS
    return sorted((walls.prop_spot(
        size, (b.column + b.columns / 2) * math.tau / COLUMNS % math.tau,
        b.low * size.height / ROWS - size.height / 2 + NICHE_FLOOR_M,
        b.columns * math.tau / COLUMNS * size.radius - 2 * NICHE_SIDE_M,
        (b.high - b.low) * row - NICHE_FLOOR_M - NICHE_ROOF_M)
        for b in blocks if b.niche), key=lambda spot: -spot["y"])
