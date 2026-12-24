"""Plants on a wall of stones: moss that hangs over their upper edges, and ivy.

Each piece is a small closed shape of its own that sits in or on the stones. Their shades are
fixed: rays from so small shapes would only give specks. Plants stay out of niches, where props
stand, and off the ends of a section, which must fit every other section.

Places are (x, z) on the wall, as in stones.py.
"""

import math

import walls

END_M = 0.04  # Plants stay this far from the ends of a section.
NEAREST_M = 0.026

MOSS_LOBE_M = 0.4  # The width of one hanging lobe.
MOSS_DEEP_M = 0.158  # Its upper edge is this deep in the joint.
MOSS_CREST_M = 0.036  # It stands out from the stone by this.
MOSS_SHADES = 0.6, 1.0, 1.0, 0.72  # Behind, crest, tip and between two lobes.
# How much its light leans up, by how far down the stone it is.
MOSS_DOWN_M, MOSS_UP = (-0.05, 0.08, 0.3, 0.8), (1.2, 0.95, 0.6, 0.3)
MOSS_ROUND = 0.34  # How much the light of a lobe leans to its sides.

LEAF_OUT_M = 0.003, 0.012, 0.036, 0.03  # Before the stone: base, sides, middle and tip.
LEAF_SHADES = 0.55, 0.95, 1.0, 1.0  # The same places.
LEAF_SIDE = (0.04, 0.4), (0.4, 0.46)  # Shoulders of an ivy leaf: shares of its length and width.
LEAF_FOLD, LEAF_UP = 0.5, 0.42  # How much the halves of a leaf lean apart, and all of it up.
STEM_M, STEM_OUT_M = 0.024, 0.024  # Half its width, and how far it stands out.


class Plants:
    def __init__(self, mesh, ground, rng):
        self.mesh, self.ground, self.random = mesh, ground, rng
        self.niches = [stone for stone in ground.stones if stone.seed.niche]

    def allowed(self, place, reach=0.0):
        """Whether something `reach` metres long may grow here."""
        if abs(place[1]) > self.ground.size.height / 2 - END_M:
            return False
        return all(stone.inside((self.ground.near(place[0], stone.middle[0]), place[1]))
                   < -reach for stone in self.niches)

    def corner(self, place, depth, shade, around, up):
        radius, (x, z) = self.ground.size.radius, place
        return self.mesh.corner(radius + max(NEAREST_M, depth), x / radius, z,
                                walls.normal(x / radius, around, up), shade, shade)

    def _back(self, places):
        """Corners of the side that nobody sees. Its normals point away from the shaft."""
        radius = self.ground.size.radius
        return [self.mesh.corner(radius + max(NEAREST_M, depth), x / radius, z,
                                 (math.cos(x / radius), math.sin(x / radius), 0.0), 0.5, 0.5)
                for (x, z), depth in places]

    def leaf(self, base, turn, length, width, sides=((0.3, 0.5),)):
        """A pointed leaf, folded along its middle. turn is its direction, 0 to the side.

        sides holds the corners of one half: (share of the length, share of the width)."""
        ahead = math.cos(turn), math.sin(turn)
        side = -ahead[1], ahead[0]

        def at(along, across):
            return tuple(b + along * length * a + across * width * s
                         for b, a, s in zip(base, ahead, side))
        # The corners of one half after the other, then the base, the tip and the middle.
        places = [at(a, b * sign) for sign in (1, -1) for a, b in sides]
        places += at(0, 0), at(1, 0), at(0.42, 0)
        if not all(self.allowed(p, 0.03) for p in places):
            return False
        ground, count = min(self.ground.surface(p) for p in places), len(sides)
        depths, shades = [], []
        for part in [1] * 2 * count + [0, 3, 2]:  # As LEAF_OUT_M has them.
            depths.append(max(NEAREST_M + (0.03, 0.022, 0.0, 0.002)[part],
                              ground - LEAF_OUT_M[part]))
            shades.append(LEAF_SHADES[part])
        root, tip, middle = (2 * count + n for n in range(3))
        halves = [[root, *range(n, n + count), tip] for n in (0, count)]
        for sign, half in zip((1, -1), halves):
            slopes = sign * LEAF_FOLD * side[0], sign * LEAF_FOLD * side[1] + LEAF_UP
            corners = [self.corner(p, d, s, *slopes) for p, d, s in zip(places, depths, shades)]
            for a, b in zip(half, half[1:]):
                self.mesh.triangle(corners[a], corners[b], corners[middle])
        back = self._back(zip(places, depths))
        self.mesh.between(*[[(n, back[i]) for n, i in enumerate(half)] for half in halves])
        return True

    def ivy(self, start, length, leaf, step=0.46):
        """A stem that winds down from a place, with leaves on both sides in turn."""
        rng, x, z = self.random, *start
        nodes, sway = [], rng.uniform(0, math.tau)
        for n in range(round(length / step) + 1):
            place = (x + 0.16 * math.sin(sway + n * 0.9), z - n * step)
            if not self.allowed(place, 0.16):
                break
            nodes.append((place, min(self.ground.surface((place[0], place[1] + up))
                                     for up in (-0.1, 0.0, 0.1))))
        if len(nodes) < 3:
            return False
        rows = [[], [], []]
        for n, ((px, pz), depth) in enumerate(nodes):
            wide = STEM_M * (1 - 0.6 * n / len(nodes))
            for row, across, out in ((0, -1, 0.0), (1, 0, STEM_OUT_M), (2, 1, 0.0)):
                rows[row].append((pz, (px + across * wide, pz), depth - out))
        for left, lean in ((0, -0.6), (1, 0.6)):
            self.mesh.between(*[[(-z, self.corner(p, d, 0.7, lean, 0.3)) for z, p, d in row]
                                for row in rows[left:left + 2]])
        back = [[(-row[0], corner) for row, corner in zip(rows[n], self._back(
            (p, d) for _, p, d in rows[n]))] for n in (0, 2)]
        self.mesh.between(*back)
        for end, up in ((0, 1.0), (-1, -1.0)):
            corners = [self.corner(*rows[n][end][1:], 0.6, 0.0, 40 * up) for n in (0, 1, 2)]
            self.mesh.triangle(*corners)
        side = rng.choice((-1, 1))
        for n, ((px, pz), _) in enumerate(nodes):
            for more in (0, 1):
                size = rng.uniform(*leaf) * (1.15 - 0.4 * n / len(nodes))
                turn = -math.pi / 2 + side * rng.uniform(0.35, 1.25)
                down = (more + rng.uniform(-0.3, 0.3)) * step / 2
                self.leaf((px, pz - down), turn, size, size, LEAF_SIDE)
                side = -side
        self.leaf((nodes[-1][0][0], nodes[-1][0][1]), -math.pi / 2, leaf[0], leaf[0],
                  LEAF_SIDE)
        return True

    def tuft(self, place, count, leaf, middle=math.pi / 2, spread=2.4):
        """Leaves that fan out from one place."""
        for n in range(count):
            turn = middle + spread * ((n + 0.5) / count - 0.5) + self.random.uniform(-0.12, 0.12)
            size = self.random.uniform(*leaf)
            self.leaf(place, turn, size, 0.42 * size)

    def moss(self, stone, side, first, last, hang):
        """Lobes along the upper side of a stone, from share `first` to `last` of its length."""
        along = tuple((e - s) / side.length for s, e in zip(side.start, side.end))
        rng, wide = self.random, (last - first) * side.length
        count = max(2, round(wide / MOSS_LOBE_M))

        def at(share, down):
            far = (first + (last - first) * share) * side.length
            return tuple(s + far * a - down * o for s, a, o in zip(side.start, along, side.out))
        cuts = [0.0]
        for n in range(1, count):
            cuts.append((n + rng.uniform(-0.28, 0.28)) / count)
        cuts.append(1.0)
        lobes = []
        for n, (a, b) in enumerate(zip(cuts, cuts[1:])):
            # Longer towards the middle.
            drape = 0.55 + 0.45 * math.sin(math.pi * (a + b) / 2)
            lobes.append((a, b, drape * rng.uniform(*hang)))
        # Everything it needs must be free before the first triangle is made.
        for a, b, down in lobes:
            if not all(self.allowed(at(s, d), 0.02) for s in (a, b) for d in (-0.05, down)):
                return False
        rows = {}

        def valley(share):
            """How far down the moss reaches between two lobes."""
            return 0.62 * min(down for a, b, down in lobes if share in (a, b))

        def corner(row, share, middle, half):
            """row is 0 behind, 1 on the crest and 2 at the tip."""
            down, depth, shade = rows[row, share]
            lean = MOSS_ROUND * (share - middle) / half
            up = walls.between(down, MOSS_DOWN_M, MOSS_UP)
            return self.corner(at(share, down), depth, shade, *(
                lean * a + up * o for a, o in zip(along, side.out)))

        def front(share, down):
            return stone.depth(at(share, down))
        for a, b, down in lobes:
            behind, crest, tip, between = MOSS_SHADES
            for share in (a, b):
                rows[0, share] = -0.05, MOSS_DEEP_M, behind
                rows[1, share] = 0.045, front(share, 0.05) - 0.4 * MOSS_CREST_M, between
                low = valley(share)
                rows[2, share] = low, front(share, low) + 0.004, between
            half = (b - a) / 2
            middle, lower, upper = a + half, a + 0.34 * half, a + 1.66 * half
            rows[1, middle] = 0.075, front(middle, 0.08) - MOSS_CREST_M, crest
            for share, less in ((lower, 0.88), (middle, 1.0), (upper, 0.88)):
                rows[2, share] = down * less, front(share, down * less) + 0.002, tip
            lines = [[(share, corner(row, share, middle, half)) for share in shares]
                     for row, shares in enumerate(((a, b), (a, middle, b),
                                                   (a, lower, middle, upper, b)))]
            self.mesh.between(lines[0], lines[1])
            self.mesh.between(lines[1], lines[2])
            back = [self._back((at(share, rows[row, share][0]), rows[row, share][1])
                               for share, _ in lines[row]) for row in (0, 2)]
            self.mesh.between(*[[(share, c) for (share, _), c in zip(lines[row], corners)]
                                for row, corners in zip((0, 2), back)])
        for share, sign in ((0.0, -1), (1.0, 1)):
            ends = []
            for row in (0, 1, 2):
                down, depth, shade = rows[row, share]
                ends.append(self.corner(at(share, down), depth, shade, *(
                    sign * 40 * a for a in along)))
            self.mesh.triangle(*ends)
        return True
