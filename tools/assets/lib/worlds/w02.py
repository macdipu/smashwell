"""World 2, Moss Shaft: uneven stone blocks with moss and ivy, and leaves, vines and mushrooms."""

import math
import random

import growth
import stones
from stones import Recipe, SeamStone, Style

STYLE = Style(front_shade=0.78, seam=(
    SeamStone(0.6, 0.12, 0.075, 0.16, (0.05, 0.2)),
    SeamStone(2.05, -0.14, 0.118, 0.2, (-0.1, 0.02)),
    SeamStone(3.05, 0.1, 0.09, 0.14, (0.1, 0.14)),
    SeamStone(4.6, -0.08, 0.072, 0.19, (-0.06, 0.24)),
    SeamStone(5.65, 0.06, 0.122, 0.15, (0.04, 0.05))))
END_SHADES = ((0.0, 0.78), (0.128, 0.78), (0.17, 0.26))  # (depth, shade), going back.

GABLE = (-0.71, 0.0), (0.71, 0.0), (0.77, 0.72), (0.25, 1.22), (-0.5, 1.1), (-0.76, 0.66)
LINTEL = (-0.72, 0.0), (0.71, 0.0), (0.77, 0.6), (0.64, 1.06), (-0.68, 1.16), (-0.76, 0.75)

TRIANGLES = 2780  # The most in one section.
IVY = 3  # Stems in one section.

WALLS = {
    1: Recipe(((2.2, 1.7, 5), (1.3, 1.1, 5)), (GABLE,), (0.9, 0.75)),  # Boulders.
    2: Recipe(((1.1, 2.0, 7), (1.0, 1.4, 8)), (LINTEL, GABLE), (0.85, 0.8)),  # Tall.
    3: Recipe(((2.4, 0.9, 7), (1.6, 0.8, 8)), (GABLE, LINTEL), (1.1, 0.7)),  # Wide and low.
    4: Recipe(((2.0, 1.8, 3), (0.9, 0.8, 14)), (LINTEL, GABLE), (0.85, 0.7)),  # Large and small.
}


def wall(variant, seed, size):
    ground = stones.layout(STYLE, WALLS[variant], seed, size)
    return stones.section(ground, STYLE, lambda mesh: plants(mesh, ground, seed))


def plants(mesh, ground, seed):
    """Moss on the upper edges of stones, ivy and tufts of leaves, until TRIANGLES are used."""
    rng = random.Random(seed + 7)
    growing, half = growth.Plants(mesh, ground, rng), ground.size.height / 2
    placed = []

    def apart(place, least):
        """Whether nothing else grows near here. Remembers the place if so."""
        near = any(math.hypot((place[0] - x + ground.around / 2) % ground.around
                              - ground.around / 2, 0.8 * (place[1] - z)) < least
                   for x, z in placed)
        if not near:
            placed.append(place)
        return not near

    for n in range(IVY):
        for _ in range(40):
            place = (ground.around * (n + rng.uniform(0.1, 0.9)) / IVY,
                     rng.uniform(-0.4, half - 0.2))
            if growing.ivy(place, rng.uniform(1.5, 2.6), (0.27, 0.44)):
                placed += [(place[0], place[1] - down) for down in (0.0, 0.7, 1.4)]
                break
    ledges = [(stone, side) for stone in ground.stones for side in stone.sides
              if side.other is not None and side.out[1] > 0.75 and side.length > 0.7
              and not stone.seed.niche and not stone.seed.sill]
    # Large stones first, or they look bare.
    ledges.sort(key=lambda ledge: -ledge[0].area * rng.uniform(0.6, 1.0))
    for stone, side in ledges:
        middle = tuple((a + b) / 2 for a, b in zip(side.start, side.end))
        if len(mesh.triangles) < TRIANGLES - 220 and apart(middle, 0.9):
            growing.moss(stone, side, rng.uniform(0.0, 0.1), rng.uniform(0.86, 1.0), (0.5, 0.85))
    corners = [side.start for stone in ground.stones for side in stone.sides
               if side.other is not None]
    rng.shuffle(corners)
    for place in corners:
        if len(mesh.triangles) < TRIANGLES - 36 and apart(place, 0.8):
            growing.tuft(place, 5, (0.36, 0.54))


def ends(size):
    return stones.section(stones.plain_layout(STYLE, size), STYLE)


def leaves(shape):
    """A clump of broad leaves that hang over to all sides."""
    rng = shape.random
    for ring, count, reach, high, hang in (
            (0, 5, 0.17, 0.71, 0.2), (1, 7, 0.27, 0.62, 0.7),
            (2, 9, 0.42, 0.45, 1.0), (3, 7, 0.49, 0.22, 1.0)):
        for n in range(count):
            turn = math.tau * (n + 0.5 * (ring % 2) + rng.uniform(-0.2, 0.2)) / count
            far, up = reach * rng.uniform(0.85, 1.05), high * rng.uniform(0.88, 1.0)
            # Wide and shallow, as a niche is. There is no room to hang over to the front.
            aside = math.cos(turn), 0.3 * math.sin(turn)
            over = hang * min(1.0, 1.4 * abs(aside[0]))
            path = [(0.09 * aside[0] + far * share * aside[0], 0.09 * aside[1]
                     + 0.1 * share * aside[1], up * rise)
                    for share, rise in ((0.0, 0.0), (0.18, 0.5), (0.42, 0.86), (0.7, 1.0),
                                        (0.92, 1.0 - 0.1 * over), (1.08, 1.0 - 0.34 * over))]
            wide = rng.uniform(0.18, 0.24)
            shape.blade(path, [wide * w for w in (0.5, 0.9, 1.0, 0.66)], 0.022)


def vines(shape):
    """Two stems that wind around each other in an arch, with leaves."""
    rng = shape.random
    arch = [(-0.42 * math.cos(math.pi * t) + 0.03 * math.sin(9 * t), 0.02 * math.cos(7 * t),
             0.02 + 0.6 * math.sin(math.pi * t) ** 0.8) for t in (n / 18 for n in range(19))]
    shape.tube(arch, [0.05 - 0.018 * n / 18 for n in range(19)], 6)
    twine = []
    for n in range(27):
        t = n / 26 * 17.9
        a, b = arch[int(t)], arch[int(t) + 1]
        turn, share = 1.05 * t, t % 1
        out = 0.062 * math.cos(turn)
        middle = [p + share * (q - p) for p, q in zip(a, b)]
        side = math.atan2(middle[2], middle[0])
        twine.append((middle[0] + out * math.cos(side), middle[1] + 0.062 * math.sin(turn),
                      max(0.025, middle[2] + out * math.sin(side))))
    shape.tube(twine, [0.022] * 27, 4)
    for n in range(17):
        x, y, z = arch[1 + n]
        outward = math.atan2(z, x) + rng.uniform(-0.35, 0.35) + (n % 3 - 1) * 0.7
        size, near = rng.uniform(0.2, 0.26), -0.05 if n % 2 else 0.03
        path = [(x + size * share * math.cos(outward), y + near * (0.6 + share),
                 max(0.03, min(0.74, z + size * share * math.sin(outward) - drop)))
                for share, drop in ((0.0, 0.0), (0.25, -0.012), (0.6, -0.008), (1.0, 0.04))]
        shape.blade(path, [0.7 * size, 0.6 * size], 0.02)
    shape.stand()


def mushrooms(shape):
    """Four with round caps, large beside small."""
    v, shape.least = shape.vary, 0.3
    for x, y, wide, high, around, lean in (
            (-0.15, 0.02, 0.25, 0.68, 20, (-0.04, 0.0)), (0.35, 0.0, 0.19, 0.46, 16, (0.08, -0.03)),
            (-0.45, -0.02, 0.135, 0.3, 12, (-0.1, 0.0)),
            (0.125, -0.06, 0.08, 0.2, 9, (0.05, -0.06))):
        wide, high = v(wide), v(high, 0.03)
        cap = 0.55 * wide + 0.03
        foot = high - cap
        flat = min(1.0, 0.14 / wide)  # Caps may not stick out of the niche.
        shape.turned((x, y, 0.0), (
            (0.0, 0.0), (0.27 * wide, 0.0), (0.18 * wide, foot + 0.02),
            (0.9 * wide, foot - 0.03), (wide, foot + 0.02), (0.86 * wide, foot + 0.5 * cap),
            (0.5 * wide, high - 0.12 * cap), (0.0, high)), around, lean, flat)


PROPS = {1: leaves, 2: vines, 3: mushrooms}
