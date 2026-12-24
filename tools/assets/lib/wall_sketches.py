"""A quick sketch of the wall of every designed world, for the colour sheet and as a brief for
the modeller. They are not models: each is only a depth in metres behind the shaft radius, for
places given in metres around the shaft and up a section. Needs numpy, which Blender has.

measure() applies the rule for a pane's rim from docs/assets.md to a sketch. The finished models
are measured by check.py, and only that counts.
"""

import math

import numpy as np

import walls

AROUND_M, UP_M = 2 * math.pi * 3.0, 6.0
SIXTH = AROUND_M / 6  # Ends that repeat every sixth of the way around also fit when turned by 60.
FRONT, BACK = walls.NEAREST_M, 0.14
NICHE_M = (1.3, 0.95)  # Wide and high enough for any prop.
NICHE_AT = (4.35, 2.3)  # The middle of its floor.


def _ramp(value, low, high):
    share = np.clip((value - low) / (high - low), 0, 1)
    return share * share * (3 - 2 * share)


def _luck(*numbers):
    """The same number from 0 to 1 for the same cell."""
    total = sum(np.asarray(n, float) * f for n, f in zip(numbers, (127.1, 311.7, 74.7)))
    return np.modf(np.abs(np.sin(total) * 43758.5453))[0]


def _cells(u, v, wide, high, shift=0.5):
    """Bricks: the place in a cell in metres from its middle, and its column and row."""
    row = np.floor(v / high)
    along = u / wide + shift * (row % 2)
    column = np.floor(along)
    return ((along - column - 0.5) * wide, (v / high - row - 0.5) * high,
            column % round(AROUND_M / wide), row % round(UP_M / high))


def _inside(x, y, wide, high):
    """Metres to the nearest side of a box around the middle, below 0 outside."""
    return np.minimum(wide / 2 - np.abs(x), high / 2 - np.abs(y))


def _stones(u, v, wide, high, loose):
    """(metres to the nearest joint, luck of the stone, place from its middle) of loose stones."""
    first, second = np.full(u.shape, 9.0), np.full(u.shape, 9.0)
    kept = [np.zeros(u.shape) for _ in range(3)]
    across, rows = round(AROUND_M / wide), round(UP_M / high)
    c0, r0 = np.floor(u / wide), np.floor(v / high)
    for dc in (-2, -1, 0, 1, 2):
        for dr in (-2, -1, 0, 1, 2):
            c, r = c0 + dc, r0 + dr
            a, b = _luck(c % across, r % rows, 1), _luck(c % across, r % rows, 2)
            x = u - (c + 0.5 + loose * (a - 0.5) + 0.5 * (r % 2)) * wide
            y = v - (r + 0.5 + loose * (b - 0.5)) * high
            far = np.hypot(x / wide, y / high)
            nearer = far < first
            second = np.where(nearer, first, np.minimum(second, far))
            for old, new in zip(kept, (_luck(c % across, r % rows, 3), x, y)):
                old[...] = np.where(nearer, new, old)
            first = np.where(nearer, far, first)
    return (second - first) * min(wide, high) / 2, *kept


def _line(u, v, ends, wide):
    """1 in the middle of a line between two places, falling to 0 at its sides."""
    (x0, y0), (x1, y1) = ends
    along = np.clip(((u - x0) * (x1 - x0) + (v - y0) * (y1 - y0))
                    / ((x1 - x0) ** 2 + (y1 - y0) ** 2), 0, 1)
    return np.clip(1 - np.hypot(u - x0 - along * (x1 - x0), v - y0 - along * (y1 - y0)) / wide,
                   0, 1)


def _blocks(u, v):
    x, y, c, r = _cells(u, v, SIXTH / 2, 1.5)
    edge = _inside(x, y, SIXTH / 2, 1.5)
    panel = 0.03 * _ramp(edge, 0.26, 0.31)
    return 0.148 - _ramp(edge, 0, 0.24) * (0.058 + 0.035 * _luck(c, r)) - panel


def _rubble(u, v):
    edge, luck, _, _ = _stones(u, v, SIXTH / 3, 0.75, 0.75)
    return 0.17 - _ramp(edge, 0, 0.15) * (0.06 + 0.085 * luck)


def _beams(u, v):
    post = np.abs((u + SIXTH / 4) % (SIXTH / 2) - SIXTH / 4)
    beam = np.abs(v % 0.6 - 0.3)
    logs = 0.15 - 0.08 * _ramp(0.3 - beam, 0, 0.1)
    return np.where(post < 0.2, FRONT + 0.05 * _ramp(post, 0.13, 0.2), logs)


def _pipes(u, v):
    place = u % (SIXTH / 2)
    wide = SIXTH / 2
    small = place - wide / 2  # From the first of the two thin pipes beside each wide one.
    middle = np.where(small < 0, wide / 4,
                      wide / 2 + (np.floor(small / (wide / 4)) + 0.5) * wide / 4)
    radius = np.where(small < 0, wide / 4, wide / 8)
    across = np.clip(np.abs(place - middle) / radius, 0, 1)
    collar = (np.abs((v + np.where(small >= 0, 1.0, 0)) % 2 - 1) < 0.14)
    return np.where(collar & (across < 0.97), FRONT + 0.07 * across ** 4,
                    0.05 + 0.13 * (1 - np.sqrt(1 - 0.98 * across ** 2)))


def _cracked(u, v):
    edge, luck, x, y = _stones(u, v, SIXTH / 2, 1.5, 0.9)
    slope = 0.035 * (x * np.cos(6.3 * luck) + y * np.sin(6.3 * luck))
    return np.where(edge < 0.045, 0.19, np.clip(0.06 + 0.05 * luck + slope, FRONT, 0.14))


def _frames(u, v):
    x, y, c, r = _cells(u, v, SIXTH / 2, 1.5)
    outer = _inside(x, y, SIXTH / 2 - 0.12, 1.38)
    luck = _luck(c, r)
    inner = _inside(x - 0.12 * (luck - 0.5), y, 0.85, 0.75)
    depth = np.where((outer > 0) & (outer < 0.09), FRONT, BACK)
    return np.where((inner > 0) & (inner < 0.07), 0.05, depth)


def _ice(u, v):
    x, y, c, r = _cells(u, v, SIXTH / 4, 2.0)
    lean = 0.2 * (_luck(c, r) - 0.5)
    left = np.abs(x + lean * y) / (SIXTH / 8 + 0.02)
    tall = np.abs(y - 0.3 * (_luck(c, r, 2) - 0.5)) / 1.1
    return np.clip(FRONT + 0.15 * np.maximum(left * 0.8, tall ** 2) + 0.03 * (x > 0), FRONT, 0.148)


def _plates(u, v):
    x, y, _, _ = _cells(u, v, SIXTH / 2, 2.0)
    edge = _inside(x, y, SIXTH / 2, 2.0)
    depth = np.where(edge < 0.03, 0.15, 0.06 + 0.035 * (y / 2.0 + 0.5))
    corner = np.hypot((np.abs(x) + 0.0) - SIXTH / 4 + 0.17, (np.abs(y) - 0.42) % 0.84 - 0.42)
    return np.where(corner < 0.08, depth - 0.035 * (1 - (corner / 0.08) ** 2), depth)


def _mirrors(u, v):
    column = np.floor(u / (SIXTH / 2))
    x = u - (column + 0.5) * SIXTH / 2
    cut = (v - 6 * _luck(column % 12, 5)) % 6
    seam = np.minimum(cut, 6 - cut)
    return np.where((np.abs(x) > SIXTH / 4 - 0.04) | (seam < 0.035), 0.165, FRONT + x * x / 6)


def _twisted(u, v):
    x, y, c, _ = _cells(u, v, SIXTH / 2, 3.0, 0)
    turn = np.where(c % 2 == 0, 1, -1)
    return np.where(np.abs(x) > SIXTH / 4 - 0.04, 0.18,
                    FRONT + 0.06 * (1 + turn * (x / (SIXTH / 4)) * np.sin(math.pi * y / 3)))


def _coral(u, v):
    place, high = u % (SIXTH / 2), 3.0
    level = v % high
    place = np.where(v % 6 >= high, SIXTH / 2 - place, place)
    twigs = [((0.75, -0.1), (0.8, 1.0)), ((0.8, 1.0), (0.4, 1.7)), ((0.8, 1.0), (1.2, 1.8)),
             ((0.4, 1.7), (0.15, 2.3)), ((0.4, 1.7), (0.62, 2.6)), ((1.2, 1.8), (1.0, 2.5)),
             ((1.2, 1.8), (1.45, 2.4)), ((0.62, 2.6), (0.75, 3.1)), ((0.78, 0.5), (0.3, 1.0)),
             ((0.8, 0.7), (1.35, 1.1))]
    height = np.max([_line(place, level, ends, 0.17 - 0.007 * n)
                     for n, ends in enumerate(twigs)], axis=0)
    return BACK - (BACK - FRONT) * np.sqrt(height)


def _ribs(u, v):
    lean = u + 0.28 * np.sin(2 * math.pi * v / 6)
    x = np.abs((lean / (SIXTH / 3)) % 1 - 0.5) * 2
    return FRONT + 0.135 * np.sqrt(np.clip(x * 1.15 - 0.15, 0, 1))


def _scales(u, v):
    """Rows of round scales. Each hangs over the row below, and stands out most at its tip."""
    wide, high = SIXTH / 3, 0.75
    depth, done = np.full(u.shape, 0.13), np.zeros(u.shape, bool)
    row = np.floor(v / high)
    for up in (0, 1):  # The upper row is in front.
        r = row + 1 - up
        x = (u / wide + 0.5 * (r % 2)) % 1 - 0.5
        y = v - r * high  # From 0 at the middle of the scale down.
        far = np.hypot(x * wide, np.minimum(y - 0.12, 0) * 0.62) / (wide / 2)
        mine = (far < 0.97) & (y < high) & ~done
        shape = FRONT + 0.015 * far ** 4 + 0.1 * np.clip((y + 0.7) / 1.45, 0, 1)
        depth, done = np.where(mine, shape, depth), done | mine
    return depth


def _folds(u, v):
    zigzag = 0.45 * np.abs((v / 1.5) % 1 - 0.5) * 2
    x = np.abs(((u + zigzag) / (SIXTH / 4)) % 1 - 0.5) * 2
    return FRONT + 0.13 * x


def _weave(u, v):
    wide, high = SIXTH / 4, 0.75
    c, r = np.floor(u / wide), np.floor(v / high)
    x, y = (u / wide - c - 0.5) * 2, (v / high - r - 0.5) * 2
    level = (c + r) % 2 == 0
    along, across = np.where(level, x, y), np.where(level, y, x)
    return np.where(np.abs(across) > 0.9, 0.148, FRONT + 0.09 * along ** 2 + 0.025 * across ** 2)


def _cushions(u, v):
    wide, high = SIXTH / 2, 1.5
    a, b = (u / wide + v / high) % 1, (u / wide - v / high) % 1
    puff = (np.sin(math.pi * a) * np.sin(math.pi * b)) ** 0.45
    near = np.hypot((u / wide * 2 + 0.5) % 1 - 0.5, (v / high * 2 + 0.5) % 1 - 0.5)
    odd = (np.round(u / wide * 2) + np.round(v / high * 2)) % 2 == 0
    return np.where(odd & (near < 0.13), 0.09 + 3 * near ** 2, 0.17 - 0.145 * puff)


def _honeycomb(u, v):
    wide, high = SIXTH / 2, 1.5
    best = np.full(u.shape, 9.0)
    for shift, lift in ((0, 0), (0.5, 1)):
        for up in (-1, 0, 1):
            r = np.floor(v / (2 * high)) * 2 + lift + 2 * up
            x = ((u / wide + shift) % 1 - 0.5) * wide
            y = (v - (r + 0.5) * high) * (2 / math.sqrt(3) * wide * 0.75 / high)
            best = np.minimum(best, np.maximum(np.abs(x), np.abs(x) / 2
                                               + np.abs(y) * math.sqrt(3) / 2) / (wide / 2))
    return FRONT + 0.115 * (1 - _ramp(best, 0.66, 0.9))


def _fossils(u, v):
    slab = v % 1.5
    depth = np.where(np.minimum(slab, 1.5 - slab) < 0.035, 0.148, 0.085)
    x, y, c, r = _cells(u, v, SIXTH / 2, 3.0)
    x, y = np.where(r % 2 == 0, x, -x), y - 0.35
    far, angle = np.hypot(x, y), np.arctan2(y, x) / (2 * math.pi) % 1
    size = 0.62 + 0.08 * _luck(c, r)
    turns = np.log(np.maximum(far, 0.02) / size) / math.log(2.1) + angle
    coil = np.abs(turns % 1 - 0.5) * 2
    ribs = 0.012 * np.cos(2 * math.pi * angle * 18)
    shell = FRONT + 0.012 + 0.09 * coil ** 2 + ribs * (coil < 0.8)
    return np.where(turns < 0, np.maximum(shell, FRONT), depth)


def _layers(u, v):
    wave = 0.16 * np.sin(2 * math.pi * u / SIXTH) + 0.07 * np.sin(4 * math.pi * u / SIXTH + 1)
    level = (v + wave * np.sin(math.pi * v / 6) ** 0.5) * 11 / 6
    n = np.floor(level)
    x = level - n
    out = 0.03 + 0.075 * _luck(n % 11, 7)
    return np.clip(out + 0.055 * (2 * np.abs(x - 0.6)) ** 3, FRONT, 0.17)


def _swags(u, v):
    x, y, _, _ = _cells(u, v, SIXTH / 2, 2.0)
    sag = (y + 1.0) + 0.75 * (1 - (x / (SIXTH / 4)) ** 2)
    fold = np.abs((sag / 0.42) % 1 - 0.4)
    gather = np.abs(x) > SIXTH / 4 - 0.1
    return np.where(gather, FRONT + 0.03, 0.045 + 0.13 * np.clip(fold * 1.6, 0, 1) ** 1.5)


def _dishes(u, v):
    x, y, _, _ = _cells(u, v, SIXTH / 2, 1.5)
    far = np.hypot(x, y)
    step = np.clip(np.floor((0.72 - far) / 0.17) + 1, 0, 4)
    cone = (far < 0.12) * 0.07 * (1 - far / 0.12)
    return np.where(far > 0.72, 0.075, FRONT + np.array((0, 0, 0.045, 0.085, 0.12))[
        step.astype(int)] - cone)


def _lattice(u, v):
    wide, high = SIXTH / 2, 1.5
    a, b = u / wide + v / high, u / wide - v / high
    front, second = np.abs(a % 1 - 0.5) < 0.1, np.abs(b % 1 - 0.5) < 0.1
    return np.where(front, FRONT, np.where(second, 0.06, 0.145))


def _books(u, v):
    shelf, level = np.floor(v / 1.5), v % 1.5
    slot = np.floor(u / (SIXTH / 9))
    # Two slots in five hold one wide book.
    pair, half = np.floor(slot / 2), slot % 2
    joined = _luck(pair % 27, shelf % 4, 4) < 0.4
    book = np.where(joined, 2 * pair, slot)
    wide = np.where(joined, 2, 1) * SIXTH / 9
    x = np.abs(u - book * SIXTH / 9 - wide / 2) / wide * 2
    luck = _luck(book % 54, shelf % 4)
    tall = 0.12 + 0.95 + 0.3 * luck
    out = 0.04 + 0.07 * _luck(book % 54, shelf % 4, 3) + 0.05 * x ** 4
    bands = (np.abs(level - 0.4) < 0.035) | (np.abs(level - tall + 0.2) < 0.035)
    depth = np.where(level < tall, np.where(x > 0.93, 0.17, out - 0.015 * bands), 0.148)
    return np.where(level < 0.12, FRONT, depth)


def _sunbursts(u, v):
    x, y, _, _ = _cells(u, v, SIXTH, 3.0)
    far = np.hypot(x, y)
    ray = np.abs((np.arctan2(y, x) / (2 * math.pi) * 16) % 1 - 0.5) * 2
    disc = FRONT + 0.06 * (far / 0.5) ** 2
    ring = (far > 0.5) & (far < 0.6)
    return np.where(far < 0.5, disc, np.where(ring, 0.15, FRONT + 0.012 + 0.115 * ray))


SKETCHES = dict(zip((f"w{n:02d}" for n in range(1, 25)), (
    _blocks, _rubble, _beams, _pipes, _cracked, _frames, _ice, _plates, _mirrors, _twisted, _coral,
    _ribs, _scales, _folds, _weave, _cushions, _honeycomb, _fossils, _layers, _swags, _dishes,
    _lattice, _books, _sunbursts)))


def sketch(world, u, v, niche=True):
    """The depth of the wall of this world, with one niche for a prop in each section."""
    depth = SKETCHES[world](u, v % UP_M)
    if niche:
        x = np.abs((u - NICHE_AT[0] + AROUND_M / 2) % AROUND_M - AROUND_M / 2) / NICHE_M[0] * 2
        y = (v % UP_M - NICHE_AT[1]) / NICHE_M[1]
        hole = (y > 0) & (y < 1) & (x < 1) & (x ** 2 + np.maximum(2 * y - 1, 0) ** 2 < 1.35)
        frame = (y > -0.09) & (y < 1.09) & (x < 1.13) & ~hole
        depth = np.where(hole, walls.NICHE_M, np.where(frame, 0.045, depth))
    return depth


def measure(world):
    """(least depth, worst share of the rim over 0.15 m, worst over 0.2 m, widest deep place)."""
    across = np.linspace(0, AROUND_M, 1440, endpoint=False)
    u, v = np.meshgrid(across, np.linspace(0.005, UP_M - 0.005, 400))
    depth = sketch(world, u, v)
    deep = depth > walls.RIM_DEEP_M
    widest = 0
    for row in deep:
        if row.any():
            gaps = np.flatnonzero(~row)
            runs = np.diff(np.append(gaps, gaps[0] + len(row))) - 1
            widest = max(widest, int(runs.max()))
    return (float(depth.min()), float((depth > walls.RIM_NEAR_M).mean(axis=1).max()),
            float(deep.mean(axis=1).max()), widest * AROUND_M / len(across))
