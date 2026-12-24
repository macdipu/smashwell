"""Moss Valley: giant mushrooms over a stream between moss cushions, deep in the night."""

import math

from mathutils import Matrix, Vector

from kit import GLOW, MAIN, PALE, PLANT, SECTION_M, Shape, curve, leaning, mix, place

TURN = 2 * math.pi


# --- Pieces ---------------------------------------------------------------------------------

def cap(rng, wide, gills, rays=False, high=0.5, spots=0, fine=1, below=False, wavy=1.0):
    """The cap of a large mushroom, with its underside at the origin. Its gills run over the rim,
    as short lines of light that show from above. rays: they also shine through the outer half
    of the top. below: with the underside, which only the picture of Home sees."""
    k = Shape(rng)
    phase, bend = rng.uniform(0, TURN), rng.uniform(0, TURN)
    sector = TURN / gills

    def at(far, up, angle, lit=0.0, tone=1.0):
        wave = far ** 3 * wavy
        r = wide * far * (1 + 0.035 * wave * math.sin(2 * angle + phase))
        z = wide * (up + 0.045 * wave * math.sin(3 * angle + bend))
        return k.point((r * math.cos(angle), r * math.sin(angle), z), tone, lit)

    def slits(far, up, share, lit):
        """Two points for each gill, to both sides of it."""
        return [at(far, up, sector * (i + 0.5 + side * share), lit)
                for i in range(gills) for side in (-1, 1)]

    def gill(side):
        return GLOW if side % 2 == 0 else MAIN

    def long_gill(side):
        return GLOW if side % 4 == 0 else MAIN

    if rays:
        profile = [(0.17, 0.90), (0.42, 0.72)]
        rows = [slits(0.60, 0.50 * high, 0.04, 0.12), slits(0.77, 0.27 * high, 0.09, 0.22),
                slits(0.97, 0.01, 0.17, 0.42)]
        kinds = [long_gill, gill]
    else:
        profile = [(0.30, 0.93), (0.58, 0.72)]
        rows = [slits(0.80, 0.42 * high, 0.05, 0.2), slits(0.985, 0.03, 0.17, 0.42)]
        kinds = [gill]
    # Dark in the middle, with soft folds that run out to the rim.
    inner = [[at(far, up * high, sector * (i + 0.5), 0.05 * n + 0.10 * n * (i % 2),
                 0.35 + 0.25 * n + 0.3 * (i % 2)) for i in range(gills)]
             for n, (far, up) in enumerate(profile)]
    k.fan((0, 0, high * wide), inner[0], MAIN, 0.45, 0.1)
    for a, b in zip(inner, inner[1:]):
        k.stitch(a, b, MAIN)
    k.stitch(inner[-1], rows[0], MAIN)
    for a, b, kind in zip(rows, rows[1:], kinds):
        k.band(a, b, kind)
    lip = slits(1.0, -0.075, 0.19, 0.5)
    k.band(rows[-1], lip, gill)
    if below:
        k.smooth()
        edge, middle = slits(0.98, -0.08, 0.26, 0.7), slits(0.55, 0.06, 0.24, 0.7)
        k.band(lip, edge, gill)
        k.band(edge, middle, gill)
        k.band(middle, slits(0.16, 0.12, 0.2, 0.7), gill)
    # Pale patches that lie on the dome. They are too large to glow: they would look like gems.
    for i in range(spots):
        ring = 0 if i == 0 else 1 + (i % 2)
        far = (0.05, 0.36, 0.68)[ring] + (rng.uniform(-0.04, 0.05) if i else 0)
        size = wide * (rng.uniform(0.085, 0.14) if i else 0.17)
        spot(k, wide, high, [(0.30, 0.93), (0.58, 0.72), (0.80, 0.42), (0.985, 0.03)], far,
             i * 2.4 + rng.uniform(-0.2, 0.2) + phase, size,
             8 if fine == 1 else 16, PALE)
    for i in range(5):
        angle = TURN * i / 5 + phase
        k.lamp((0.62 * wide * math.cos(angle), 0.62 * wide * math.sin(angle), -0.28 * wide),
               1.1, 0.8 * wide)
    return k


def spot(k, wide, high, dome, far, angle, size, sides, slot):
    """A flat patch on a dome, a little above it. dome: its (distance out, height) points."""
    dome = [(0.0, 1.0), *dome]
    n = next(n for n in range(1, len(dome)) if far <= dome[n][0])
    (r0, z0), (r1, z1) = dome[n - 1], dome[n]
    slope = math.atan(high * (z0 - z1) / (r1 - r0))
    up = (high * mix(z0, z1, (far - r0) / (r1 - r0)) + 0.028) * wide
    middle = Vector((wide * far * math.cos(angle), wide * far * math.sin(angle), up))
    patch = Shape(k.random)
    patch.face(patch.ring((0, 0, 0), lambda a: size * (1 + 0.1 * math.sin(2 * a + 9 * far)), sides,
                          lit=0.8), slot)
    k.add(patch, leaning(middle, math.degrees(slope), angle))


def small_cap(rng, wide, sides, spots=5, high=0.55, fine=1, below=False, largest=0.145):
    """A cap up to about 1.2 m wide each way. Only its spots glow. A glowing rim would look like
    the ring in the opening of a gap pane."""
    k = Shape(rng)
    phase = rng.uniform(0, TURN)
    rings = [k.ring((0, 0, up * high * wide), far * wide, sides, tone, lit)
             for far, up, tone, lit in ((0.52, 0.84, 0.75, 0.06), (0.87, 0.38, 1, 0.26),
                                        (1.0, -0.06, 1, 0.5))]
    k.fan((0, 0, high * wide), rings[0], MAIN, 0.4)
    for a, b in zip(rings, rings[1:]):
        k.band(a, b, MAIN)
    if below:
        k.smooth()
        k.band(rings[-1], k.ring((0, 0, 0.05 * wide), 0.15 * wide, sides, lit=0.7), PALE)
    for i in range(spots):
        far = 0.08 if i == 0 else 0.45 + 0.24 * (i % 2)
        size = min(largest, wide * (0.16 if i == 0 else rng.uniform(0.10, 0.14)))
        spot(k, wide, high, [(0.52, 0.84), (0.87, 0.38), (1.0, -0.06)], far, phase + i * 2.4, size,
             (5 if i % 2 else 6) if fine == 1 else 14, GLOW)
    k.lamp((0, 0, -0.35 * wide), 0.9, 0.9 * wide)
    k.lamp((0, 0, 1.3 * high * wide), 0.16, 1.1 * wide)
    return k


def leaf(k, start, towards, long, wide, up=0.0, slot=PLANT, lit=0.0, fold=0.25):
    """Two triangles that meet at a raised middle line. towards is an angle in the plan."""
    start, along = Vector(start), Vector((math.cos(towards), math.sin(towards), 0))
    side = Vector((-along.y, along.x, 0))
    tip = start + along * long + Vector((0, 0, up * long))
    belly = start + along * long * 0.42 + Vector((0, 0, up * long * 0.6 - fold * wide))
    k.smooth()
    a, b = k.point(start, 0.6, lit), k.point(tip, 1.0, lit)
    left, right = k.point(belly + side * wide / 2, 1, lit), k.point(belly - side * wide / 2, 1, lit)
    k.face((a, b, left), slot)
    k.smooth()
    k.face((a, right, b), slot)


def frond(rng, long, pairs, rise=0.42, droop=0.8, wide=0.24, dots=True):
    """A leaf of a fern along +x, from the origin. Leaflets on both sides, light dots on top."""
    k = Shape(rng)
    bend = rng.uniform(-0.12, 0.12)

    def at(s):
        return Vector((long * s * (1 - 0.1 * s), long * bend * s * s,
                       long * (rise * s - droop * s ** 2.1)))
    for n in range(pairs):
        s = 0.13 + 0.80 * n / (pairs - 1)
        here, step = at(s), 0.80 / (pairs - 1)
        far = long * wide * math.sin(math.pi * (0.16 + 0.80 * s)) ** 0.8
        front, back = at(min(s + 0.55 * step, 1)), at(s - 0.42 * step)
        along = (front - back).normalized()
        for side in (1, -1):
            out = Vector((-along.y, along.x, 0)).normalized() * side
            tip = here + out * far + along * far * 0.42 + Vector((0, 0, -0.32 * far))
            belly = here + out * far * 0.45 + along * (far * 0.02 - 0.5 * step * long) \
                + Vector((0, 0, -0.1 * far))
            k.smooth()
            a, b = k.point(back, 0.55), k.point(front, 0.7)
            c, d = k.point(tip), k.point(belly, 0.9)
            if side > 0:
                k.face((a, b, c), PLANT)
                k.face((a, c, d), PLANT)
            else:
                k.face((a, c, b), PLANT)
                k.face((a, d, c), PLANT)
    k.smooth()
    end = at(1.0)
    before = at(0.93)
    side = Vector((0, 0.035 * long, 0))
    k.face((k.point(before - side), k.point(end), k.point(before + side)), PLANT)
    k.smooth()
    steps = 6
    left, right = [], []
    for n in range(steps + 1):
        s = 0.95 * n / steps
        half = long * 0.017 * (1 - 0.8 * s)
        left.append(k.point(at(s) + Vector((0, half, 0.02 * long))))
        right.append(k.point(at(s) + Vector((0, -half, 0.02 * long))))
    k.band(left, right, PALE, closed=False)
    if dots:
        k.smooth()
        for s in (0.46, 0.62, 0.77, 0.90):
            half = min(0.095, long * 0.026)
            middle = at(s) + Vector((0, 0, 0.034 * long))
            k.face([k.point(middle + Vector(v) * half) for v in
                    ((1.5, 0, 0), (0, 1, 0), (-1.5, 0, 0), (0, -1, 0))], GLOW)
            if s in (0.62, 0.90):
                k.lamp(middle + Vector((0, 0, 0.35)), 0.55, 1.0)
    return k


def spiral(k, matrix, wide, turns, thick, steps, slot=PLANT, stalk=(), teeth=True,
           sides=(6, -1, 2)):
    """A rolled-up young fern leaf that lies in the x-y plane of matrix, as a tube that gets
    thinner towards the middle. stalk: points it starts from. sides: of the tube, then the first
    one that is made and how many, because nobody sees the lower half."""
    path, radii = [Vector(p) for p in stalk], [thick] * len(stalk)
    for n in range(steps + 1):
        s = n / steps
        angle = TURN * turns * s
        far = wide * (1 - s) ** 0.85 + 0.10 * wide
        path.append(matrix @ Vector((far * math.cos(angle), far * math.sin(angle),
                                     0.35 * wide * s)))
        radii.append(thick * (1 - 0.72 * s))
    up = matrix.to_3x3() @ Vector((0, 0, 1))
    k.smooth()
    k.tube(path, radii, sides[0], slot, part=sides[1:], cap=False, up=up)
    if teeth:
        first = len(stalk)
        for n in range(first, first + int(steps * 0.72), 1):
            here, after = path[n], path[n + 1]
            out = (here - matrix.translation)
            out = (out - up * out.dot(up)).normalized()
            along = (after - here)
            k.smooth()
            base = here + out * radii[n] * 0.7
            size = radii[n] * 1.9
            k.face((k.point(base, 0.7), k.point(base + out * size + along * 0.75 - up * 0.1),
                    k.point(base + along * 0.8, 0.7)), slot)
    return path


def moss(rng, wide, high, sides, slot=PLANT, foot=-0.05, lit=0.0, fine=1):
    """A cushion of moss with an uneven edge."""
    k = Shape(rng)
    phase = [rng.uniform(0, TURN) for _ in range(3)]

    def edge(share):
        return lambda a: wide * share * (1 + 0.13 * math.sin(2 * a + phase[0])
                                         + 0.09 * math.sin(3 * a + phase[1])
                                         + 0.05 * math.sin(5 * a + phase[2]))
    if fine > 1:
        rings = [k.ring((0, 0, mix(foot, high, math.sin(a) ** 0.9)), edge(math.cos(a) ** 0.8), sides,
                        mix(0.35, 1, math.sin(a)), lit)
                 for a in [math.pi / 2 * n / 7 for n in range(7)]]
        for a, b in zip(rings, rings[1:]):
            k.band(b, a, slot)
        k.fan((0, 0, high), rings[-1], slot, lit=lit)
        return k
    upper = k.ring((0, 0, high * 0.74), edge(0.6), sides, lit=lit)
    lower = k.ring((0, 0, foot), edge(1), sides, 0.55, turn=0)
    k.fan((0.1 * wide * math.cos(phase[0]), 0.1 * wide * math.sin(phase[0]), high), upper, slot,
          lit=1.6 * lit)
    k.band(upper, lower, slot)
    return k


def mushroom(rng, wide, sides, bend, foot, spots=5, high=0.55, rows=1, thick=0.17, fine=1,
             below=False, stem_sides=4, tones=None):
    """A small cap at the origin on a stem from `foot`, which bends through the point `bend`."""
    k = small_cap(rng, wide, sides, spots, high, fine, below)
    k.smooth()
    line = curve([foot, bend, (0, 0, 0.1 * wide)], rows)
    count = len(line)
    k.tube(line, [wide * thick * mix(1.25, 0.9, n / (count - 1)) for n in range(count)],
           stem_sides, PALE, tones=tones, cap=False)
    return k


# --- Landmarks -------------------------------------------------------------------------------

def giant_mushroom(rng, fine=1, below=False, crown=False):
    """A stem that goes on through the valley. Three great caps grow from it on side stems.
    crown: for Home, where it stands alone and the largest cap ends the stem."""
    k = Shape(rng)
    sides, rows = 10 * fine, 13 * fine

    def middle(z):
        swing = math.sin(math.pi * z / SECTION_M) ** 2
        return Vector((0.55 * swing * math.sin(TURN * z / SECTION_M + 0.6),
                       0.7 * swing * math.cos(TURN * z / SECTION_M), z))

    heights = [SECTION_M * n / rows for n in range(rows + 1)]

    def ribs(row, angle):
        calm = math.sin(math.pi * row / rows) ** 0.5 if 0 < row < rows else 0
        return 1 + 0.085 * calm * math.cos(5 * angle)
    def veins(angle, z):
        """Light that winds up the stem. It ends before the ends, which are the same all around."""
        calm = min(1, 5 * math.sin(math.pi * z / SECTION_M))
        wave = [max(0, math.cos(angle * n + turns * TURN * z / SECTION_M + at)) ** 3
                for n, turns, at in ((1, -2, 0.5), (1, 3, 2.6))]
        return 0.16 + (0.22 if crown else 0.5) * calm * max(wave)
    radii = [0.86 + 0.13 * math.sin(math.pi * z / SECTION_M) ** 2 * math.sin(5 * z / SECTION_M * TURN)
             for z in heights]
    if crown:
        radii = [mix(1.15, 0.52, min(1, z / 18) ** 0.7) for z in heights]
    line = [middle(z) for z in heights]
    rings = k.tube(line, radii, sides, PALE, cap=False, wave=ribs, up=(1, 0, 0))
    for ring, z in zip(rings, heights):
        for n, i in enumerate(ring):
            k.lit[i] = veins(TURN * n / sides, z)
    for ring, z in ((rings[0], 0.0), (rings[-1], SECTION_M)):
        for n, i in enumerate(ring):
            # Exactly round and upright, so that the next section joins.
            angle = TURN * n / sides
            out = Vector((math.cos(angle), math.sin(angle), 0))
            k.points[i] = out * 0.86 + Vector((0, 0, z))
            k.fixed[i] = out

    def grow(foot, bend, top, wide, gills, lean, towards, thick, **looks):
        """A side stem from the great stem, with its cap."""
        k.smooth()
        start = middle(foot)
        line = curve([start, start + Vector(bend), Vector(top)], 3 * fine)
        count = len(line)
        k.tube(line, [thick * mix(1.7, 0.8, (n / (count - 1)) ** 0.6) for n in range(count)],
               7 * fine, PALE, cap=False)
        k.add(cap(rng, wide, gills * fine if fine == 1 else gills + 12, fine=fine, below=below,
                  **looks), leaning(Vector(top), lean, towards))
        # A frill around the side stem, below the cap.
        k.smooth()
        at, along = line[-2 * fine], (line[-1] - line[-2 * fine]).normalized()
        frame = place(at + along * 0.2 * thick, along)
        upper = k.ring((0, 0, 0), thick * 0.95, 8 * fine, matrix=frame, lit=0.4)
        lower = k.ring((0, 0, -0.18 * wide), thick * 1.05 + 0.09 * wide, 8 * fine, matrix=frame,
                       lit=0.3)
        k.band(upper, lower, PALE)

    if crown:
        # Cut the stem off below the cap.
        end = Vector(middle(18.0))
        gone = {i for i, p in enumerate(k.points) if p.z > 18.9}
        k.faces = [f for f in k.faces if not gone & set(f[0])]
        k.fixed = {}
        k.add(cap(rng, 4.0, 40, rays=True, high=0.42, fine=fine, below=below), leaning(end, 5, 2.4))
        grow(6.5, (0.1, 1.5, 1.6), (0.3, 3.4, 12.4), 2.3, 14, 9, 1.4, 0.36, spots=9, high=0.55)
        grow(3.9, (0.0, -1.4, 1.5), (-0.2, -2.9, 9.0), 1.7, 10, 10, -1.7, 0.28, spots=7, high=0.6)
        return k.finish(reach=2.6, strength=1.25, floor=0.06)
    grow(10.5, (0.9, -1.5, 2.6), (0.6, -3.3, 18.6), 3.3, 20, 9, -1.3, 0.50, rays=True, high=0.42)
    grow(5.0, (0.7, 1.4, 1.6), (1.7, 3.3, 11.6), 2.5, 14, 12, 1.1, 0.40, spots=8, high=0.55)
    grow(1.8, (0.2, -1.2, 1.0), (-1.0, -2.7, 6.0), 1.75, 12, 14, -2.0, 0.30, spots=6, high=0.6)

    # Small caps that sit on the great stem like steps.
    for z, angle, wide in ((14.6, 2.1, 0.95), (8.2, -2.4, 0.8)):
        k.add(small_cap(rng, wide, 9 * fine, 4, 0.5, fine, below),
              leaning(middle(z) + Vector((math.cos(angle), math.sin(angle), 0)) * 1.25, 16, angle))
    return k.finish(reach=2.6, strength=1.25, repeat=SECTION_M, floor=0.06)


def fallen_trunk(rng, fine=1):
    """A hollow trunk that hangs aslant, with its roots below. It holds light in its open end."""
    k = Shape(rng)
    sides = 14
    low, high = Vector((0.4, -5.2, 2.4)), Vector((0.2, 5.6, 15.0))
    line = curve([low, low.lerp(high, 0.35) + Vector((0.5, 0, 0.5)),
                  low.lerp(high, 0.7) + Vector((0.1, 0, 0.35)), high], 3)
    along = (line[-1] - line[-2]).normalized()
    count = len(line)
    radii = [mix(1.55, 1.18, n / (count - 1)) for n in range(count)]
    lumps = [rng.uniform(0.93, 1.05) for _ in range(sides)]

    def bark(row, angle):
        n = round(angle / TURN * sides) % sides
        return lumps[n] * (1 + (0.06 if n % 2 else -0.05)) * (1 + 0.03 * math.sin(row * 2.1 + n))
    rings = k.tube(line, radii, sides, PALE, cap=False, wave=bark, up=(0, 0, 1),
                   tones=[mix(0.6, 0.85, n / (count - 1)) for n in range(count)])
    # The broken end: teeth of wood, and a hollow with light deep inside.
    last, teeth = rings[-1], []
    for n, i in enumerate(last):
        push = rng.uniform(0.7, 1.5) if n % 2 else rng.uniform(-0.1, 0.25)
        teeth.append(k.point(k.points[i] + along * push, 1.0, 0.25))
    k.band(teeth, last, PALE)
    k.smooth()
    centre = line[-1]
    inside = [k.point(centre + (k.points[i] - centre) * 0.99 - along * 0.9, 0.7, 0.55) for i in last]
    mouth = [k.point(k.points[i], 0.9, 0.3) for i in teeth]
    k.band(list(reversed(mouth)), list(reversed(inside)), MAIN)
    k.smooth()
    glow_at = centre - along * 0.9
    disc = [k.point(k.points[i], 1, 0.8) for i in inside]
    k.fan(glow_at - along * 0.2, disc, PALE, lit=0.8)
    k.lamp(centre - along * 0.3, 0.7, 1.2)
    k.lamp(centre + along * 1.1, 0.35, 1.6)

    # The plate of roots.
    k.smooth()
    down = (line[0] - line[1]).normalized()
    plate = place(line[0] + down * 0.25, down)
    knot = [k.point(line[0] + down * 0.25 + (k.points[i] - line[0]) * 1.26, 0.6)
            for i in rings[0]]
    k.band(rings[0], knot, PALE)
    for n in range(7):
        angle = TURN * n / 7 + rng.uniform(-0.2, 0.2)
        out = plate.to_3x3() @ Vector((math.cos(angle), math.sin(angle), 0))
        long = rng.uniform(1.6, 2.7)
        wander = Vector((rng.uniform(-0.5, 0.5), rng.uniform(-0.3, 0.3), rng.uniform(-0.2, 0.5)))
        start = line[0] + out * 1.2
        k.smooth()
        k.tube(curve([start, start + out * long * 0.5 + wander * 0.5 - down * 0.1,
                      start + out * long + down * 0.7 + wander], 2),
               [0.52, 0.42, 0.30, 0.19, 0.08], 4, PALE, tones=[0.7, 0.8, 0.9, 1, 1])

    def on_top(s, aside=0.0):
        """A place on the upper side of the trunk: s along it, aside in radians around it."""
        at = s * (count - 1)
        n = min(int(at), count - 2)
        spot, way = line[n].lerp(line[n + 1], at - n), (line[n + 1] - line[n]).normalized()
        up = (Vector((0, 0, 1)) - way * way.z).normalized()
        out = up * math.cos(aside) + way.cross(up) * math.sin(aside)
        return spot + out * mix(radii[n], radii[n + 1], at - n), out, way

    # Blankets of moss along the top.
    for start, end, half in ((0.10, 0.44, 0.75), (0.58, 0.86, 0.62)):
        k.smooth()
        grid, length = [], 5
        for i in range(length + 1):
            s = mix(start, end, i / length)
            width = half * (0.35 + 0.65 * math.sin(math.pi * (0.1 + 0.8 * i / length)) ** 0.6)
            row = []
            for j in range(-2, 3):
                spot, out, _ = on_top(s + rng.uniform(-0.012, 0.012),
                                      j / 2 * width * rng.uniform(0.85, 1.15))
                edge = abs(j) == 2 or i in (0, length)
                row.append(k.point(spot + out * (-0.06 if edge else 0.26), 0.8 if edge else 1.0,
                                   0.05 if edge else 0.2 * rng.random()))
            grid.append(row)
        for a, b in zip(grid, grid[1:]):
            k.band(b, a, PLANT, closed=False)

    # Shelves of fungus, larger towards the open end.
    for n, (s, aside, wide) in enumerate(((0.30, 1.05, 0.95), (0.40, 1.25, 1.2), (0.50, 0.95, 0.9),
                                          (0.55, -1.0, 1.25), (0.66, -1.2, 1.0), (0.74, 1.1, 1.3),
                                          (0.86, 1.3, 1.0))):
        spot, out, way = on_top(s, aside)
        flat = Vector((out.x, out.y, 0)).normalized()
        shelf(k, spot - out * 0.25, flat, wide)
    # Small mushrooms on the moss, and two broken branches.
    for s, aside, wide, tall in ((0.20, 0.1, 0.75, 1.5), (0.27, -0.35, 0.5, 1.0),
                                 (0.70, 0.15, 0.8, 1.7), (0.77, -0.25, 0.5, 1.05)):
        spot, out, way = on_top(s, aside)
        foot = Vector((rng.uniform(-0.3, 0.3), rng.uniform(-0.3, 0.3), -tall))
        k.add(mushroom(rng, wide, 8, (0.1, 0.12, -tall * 0.45), foot, spots=4),
              leaning(spot + Vector((0, 0, tall)) - Vector((foot.x, foot.y, 0)), 10, n * 1.7 + s * 9))
    for s, aside, long in ((0.47, -1.15, 2.6), (0.36, 1.5, 1.5)):
        spot, out, way = on_top(s, aside)
        k.smooth()
        k.tube(curve([spot - out * 0.3, spot + out * long * 0.5 + way * 0.3,
                      spot + out * long + way * 1.2], 2), [0.34, 0.28, 0.24, 0.2, 0.13], 4, PALE)
    return k.finish(reach=1.6, strength=0.95, floor=0.15)


def shelf(k, spot, out, wide, teeth=6, tilt=0.12):
    """Half a cap that grows from a wall, with short lines of light at its rim."""
    side = Vector((-out.y, out.x, 0))

    def arc(far, up, tone, lit, share=None):
        """Points around the rim: one between two teeth, or two for each tooth."""
        turns = ([i / teeth for i in range(teeth + 1)] if share is None else
                 [0, *((i + 0.5 + k * share) / teeth for i in range(teeth) for k in (-1, 1)), 1])
        return [k.point(spot + (out * math.cos(a) + side * math.sin(a)) * far * wide
                        * (1 + 0.05 * math.sin(3 * a + wide * 9))
                        + Vector((0, 0, (up - tilt * far * math.cos(a)) * wide)), tone, lit)
                for a in [math.radians(mix(-105, 105, turn)) for turn in turns]]
    k.smooth()
    inner, rim = arc(0.55, 0.26, 0.85, 0.12), arc(0.80, 0.17, 1.0, 0.25, 0.10)
    hub = k.point(spot + Vector((0, 0, 0.30 * wide)), 0.4)
    for a, b in zip(inner, inner[1:]):
        k.face((hub, a, b), MAIN)
    for i in range(teeth):
        a, b, c, d = inner[i], inner[i + 1], rim[2 * i], rim[2 * i + 1]
        k.face((a, c, d), MAIN)
        k.face((a, d, rim[2 * i + 2]), MAIN)
        k.face((a, rim[2 * i + 2], b), MAIN)
    k.face((inner[-1], rim[-2], rim[-1]), MAIN)
    k.band(rim, arc(1.0, 0.02, 1, 0.5, 0.19), lambda n: GLOW if n % 2 else MAIN, closed=False)
    k.lamp(spot + out * 0.7 * wide - Vector((0, 0, 0.35 * wide)), 0.8, 1.1 * wide)
    k.lamp(spot + out * 1.25 * wide + Vector((0, 0, 0.3 * wide)), 0.4, 1.0 * wide)


def fern_crown(rng, fine=1):
    """A tree of fern. From above it is a star of long leaves around rolled-up young ones."""
    k = Shape(rng)
    top = Vector((1.9, 0.3, 13.2))
    line = curve([(0.2, -0.9, 0), (0.5, -0.7, 5.0), top], 4)
    count = len(line)
    k.tube(line, [mix(0.62, 0.42, n / (count - 1)) * (1.12 if n % 2 else 0.94) for n in range(count)],
           8, PALE, tones=[mix(0.45, 0.9, n / (count - 1)) for n in range(count)], cap=False)
    # Stubs of old leaves around the stem.
    for n in range(12):
        angle, at = n * 2.4, line[min(1 + n * (count - 2) // 12, count - 2)]
        out = Vector((math.cos(angle), math.sin(angle), 0))
        side = Vector((-out.y, out.x, 0)) * 0.22
        k.smooth()
        k.face((k.point(at + out * 0.4 + side, 0.7), k.point(at + out * 0.4 - side, 0.7),
                k.point(at + out * 1.05 + Vector((0, 0, 0.55)))), PALE)
    long_ones = 10
    for n in range(long_ones):
        angle = TURN * n / long_ones + rng.uniform(-0.13, 0.13)
        # Shorter towards the shaft, which is on the side of -x.
        long = rng.uniform(5.2, 5.9) * (1 - 0.17 * max(0, -math.cos(angle)))
        k.add(frond(rng, long, 12, rise=rng.uniform(0.32, 0.45), droop=rng.uniform(0.68, 0.82)),
              Matrix.Translation(top + Vector((0, 0, -0.1))) @ Matrix.Rotation(angle, 4, "Z"))
    for n in range(6):
        angle = TURN * (n + 0.5) / 6 + rng.uniform(-0.2, 0.2)
        k.add(frond(rng, rng.uniform(2.7, 3.3), 8, rise=0.85, droop=0.95, wide=0.22, dots=False),
              Matrix.Translation(top + Vector((0, 0, 0.15))) @ Matrix.Rotation(angle, 4, "Z"))
    for n, wide in enumerate((0.62, 0.5, 0.42)):
        angle = TURN * n / 3 + 0.5
        out = Vector((math.cos(angle), math.sin(angle), 0))
        spot = top + out * 0.75 + Vector((0, 0, 1.55 + 0.25 * n))
        spiral(k, leaning(spot, 28, angle, turn=angle + 2.0), wide, 1.45, 0.17 * wide / 0.5, 12,
               slot=PLANT, stalk=[top + out * 0.15], teeth=False)
        k.lamp(spot + Vector((0, 0, 0.6)), 0.7, 1.1)
    k.lamp(top + Vector((0, 0, 1.6)), 0.9, 2.4)
    return k.finish(reach=2.2, strength=1.2, floor=0.1)


# --- Frame -----------------------------------------------------------------------------------

def bent_vine(rng, fine=1):
    """A vine around two thirds of the pane, tied to two slender mushrooms. It opens to +x."""
    k = Shape(rng)
    first, last, steps = math.radians(66), math.radians(294), 21

    def along(share, wobble, far=3.17, deep=-0.28, phase=0.0):
        angle = mix(first, last, share)
        return Vector(((far + wobble * math.sin(9 * angle + phase)) * math.cos(angle),
                       (far + wobble * math.sin(9 * angle + phase)) * math.sin(angle),
                       deep + 0.04 * math.sin(7 * angle + phase)))

    def strand(line, thick, slot, tone):
        """The two upper sides of a vine, as a roof, with its ridge towards the middle."""
        count, rows = len(line), []
        for n, here in enumerate(line):
            half = thick * (0.25 + 0.75 * math.sin(math.pi * (0.06 + 0.88 * n / (count - 1))) ** 0.5)
            out = Vector((here.x, here.y, 0)).normalized()
            rows.append((k.point(here - out * half - Vector((0, 0, half * 0.6)), 0.75 * tone),
                         k.point(here + Vector((0, 0, half)), tone, 0.10),
                         k.point(here + out * half - Vector((0, 0, half * 0.6)), 0.75 * tone)))
        for a, b in zip(rows, rows[1:]):
            k.face((a[0], a[1], b[1], b[0]), slot)
            k.face((a[1], a[2], b[2], b[1]), slot)
    strand([along(n / steps, 0.02) for n in range(steps + 1)], 0.115, PALE, 1.0)
    k.smooth()
    # A thinner one winds around it, as a flat band.
    left, right = [], []
    turns = 18
    for n in range(turns + 1):
        here = along(mix(0.04, 0.96, n / turns), 0.09, 3.21, -0.175, 1.3)
        out = Vector((here.x, here.y, 0)).normalized() * 0.035
        left.append(k.point(here - out, 0.9))
        right.append(k.point(here + out, 0.9))
    k.band(left, right, PLANT, closed=False)
    for n in range(15):
        angle = mix(first + 0.04, last - 0.04, n / 14)
        out = 0.45 if n % 2 else -0.2
        spot = Vector((3.22 * math.cos(angle), 3.22 * math.sin(angle), -0.16))
        long = rng.uniform(0.30, 0.36)
        # Along the vine, turned a little outwards, so that no leaf reaches the glass.
        way = angle + math.pi / 2 * (1 if n % 3 else -1) + (-1 if n % 3 else 1) * rng.uniform(0.35, 0.55)
        leaf(k, spot, way, long + 0.05 * out, 0.2, up=-0.12, lit=0.3 if n % 3 == 0 else 0.12)

    # What holds it: two bent stems with a small cap, and a vine to each.
    for angle, far, up, wide in ((math.radians(118), 5.0, 0.9, 0.85), (math.radians(238), 4.8, 0.5, 0.75)):
        out = Vector((math.cos(angle), math.sin(angle), 0))
        head = out * far + Vector((0, 0, up))
        k.add(small_cap(rng, wide, 8, 3, largest=0.074), leaning(head, 12, angle))
        k.smooth()
        k.tube(curve([head - out * 0.3 - Vector((0, 0, 4.2)), head + out * 0.25 - Vector((0, 0, 2)),
                      head + Vector((0, 0, 0.1))], 1), [0.03, 0.13, 0.11], 4, PALE,
               tones=[0.3, 0.7, 1], cap=False)
        start, end = out * 3.2 + Vector((0, 0, -0.2)), head - Vector((0, 0, 0.55))
        k.smooth()
        line = curve([start, start.lerp(end, 0.5) - Vector((0, 0, 0.35)), end], 2)
        side = Vector((-out.y, out.x, 0)) * 0.05
        k.band([k.point(p + side) for p in line], [k.point(p - side) for p in line], PLANT, closed=False)
    return k.finish(reach=0.6, strength=1.0, floor=0.25)


# --- Props -----------------------------------------------------------------------------------

def small_mushrooms(rng, fine=1):
    k = Shape(rng)
    k.add(moss(rng, 1.5, 0.45, 9 * fine, fine=fine))
    for x, y, wide, tall, gills, lean, towards, spots in (
            (-0.15, 0.15, 1.05, 2.3, 12, 8, 2.2, 6), (0.95, -0.55, 0.72, 1.45, 10, 14, -0.5, 5),
            (-0.95, -0.75, 0.55, 1.0, 8, 16, -2.4, 3)):
        k.add(mushroom(rng, wide, gills * fine, (-0.06, 0.1, -tall * 0.5), (0.1, -0.05, -tall),
                       spots=spots, rows=3 * fine - 2, fine=fine, below=fine > 1,
                       stem_sides=4 if fine == 1 else 16),
              leaning((x, y, tall + 0.2), lean, towards))
    return k.finish(reach=1.0, floor=0.1)


def curled_fern(rng, fine=1):
    k = Shape(rng)
    spiral(k, leaning((-0.1, 0.35, 1.7), 24, -1.2, turn=-1.9), 0.95, 1.75, 0.2, 19,
           stalk=[(-0.55, -1.0, 0.0)], sides=(8, -2, 4))
    spiral(k, leaning((0.95, -0.65, 1.0), 26, 0.4, turn=-2.4), 0.48, 1.4, 0.13, 12,
           stalk=[(0.1, -1.0, 0.0), (0.4, -1.1, 0.5)], teeth=False)
    for n in range(7):
        angle = TURN * n / 7 + 0.3
        leaf(k, (-0.25 + 0.1 * math.cos(angle), -0.85 + 0.1 * math.sin(angle), 0.15), angle,
             rng.uniform(1.0, 1.4), 0.42, up=0.05)
    k.smooth()
    for x, y, z, half in ((-0.06, 0.42, 2.18, 0.11), (0.97, -0.62, 1.3, 0.08)):
        ring = k.ring((x, y, z), half, 5)
        k.fan((x, y, z + half * 0.7), ring, GLOW)
        k.lamp((x, y, z + 0.35), 0.6, 0.7)
    return k.finish(reach=0.8, floor=0.12)


def moss_stone(rng, fine=1):
    k = Shape(rng)

    def stone(x, y, wide, high, sides):
        lumps = [rng.uniform(0.86, 1.12) for _ in range(sides)]
        rows = [(0.0, 0.80, 0.4), (0.42, 1.0, 0.8), (0.70, 0.76, 1.0)]
        rings = []
        for up, far, tone in rows:
            rings.append([k.point((x + wide * far * lumps[n] * math.cos(TURN * n / sides),
                                   y + wide * far * lumps[n] * math.sin(TURN * n / sides),
                                   high * (up + 0.06 * math.sin(n * 2.3))), tone)
                          for n in range(sides)])
        for a, b in zip(rings[1:], rings):
            k.band(a, b, PALE)
        k.smooth()
        # Moss hangs over the top edge in tongues.
        edge = [k.point((x + wide * (0.86 + 0.13 * (n % 2)) * lumps[n] * 1.02 * math.cos(TURN * n / sides),
                         y + wide * (0.86 + 0.13 * (n % 2)) * lumps[n] * 1.02 * math.sin(TURN * n / sides),
                         high * (0.80 - 0.26 * (n % 2) + 0.03)), 0.75) for n in range(sides)]
        crown = [k.point((x + wide * 0.56 * math.cos(TURN * n / sides),
                          y + wide * 0.56 * math.sin(TURN * n / sides),
                          high * (1.1 + 0.05 * math.sin(n * 1.7)))) for n in range(sides)]
        k.band(crown, edge, PLANT)
        k.fan((x, y, high * 1.24), crown, PLANT)
        k.smooth()
    stone(-0.25, 0.1, 1.25, 1.15, 12)
    stone(1.25, -0.75, 0.62, 0.6, 8)
    # Stalks of the moss, each with a point of light, and one small cap.
    for n in range(9):
        angle, far = n * 2.4 + 0.4, 0.25 + 0.075 * n
        x, y = -0.25 + far * math.cos(angle), 0.1 + far * math.sin(angle)
        tall = 1.75 - 0.35 * far + rng.uniform(-0.1, 0.12)
        k.smooth()
        k.face((k.point((x - 0.03, y, 1.25), 0.7), k.point((x + 0.03, y, 1.25), 0.7),
                k.point((x + 0.07, y + 0.06, tall))), PLANT)
        k.smooth()
        k.fan((x + 0.07, y + 0.06, tall + 0.1), k.ring((x + 0.07, y + 0.06, tall), 0.075, 4), GLOW)
    k.lamp((-0.25, 0.1, 2.0), 0.5, 1.1)
    k.add(mushroom(rng, 0.5, 7, (0.05, 0, -0.4), (0, 0, -0.8), spots=3),
          leaning((0.85, 0.85, 1.35), 15, 0.8))
    return k.finish(reach=0.9, floor=0.1)


def seed_pod(rng, fine=1):
    """A pod that has split open, with a row of small lights in it, on a curled stalk."""
    k = Shape(rng)
    steps, long, half = 10, 3.4, 0.62

    def spine(s):
        return Vector((long * (s - 0.5), 0.35 * math.sin(math.pi * s) - 0.15, 0.25 * math.cos(TURN * s)))

    def open_at(s):
        return half * math.sin(math.pi * min(1, max(0, s))) ** 0.75
    for side in (1, -1):
        lip, belly, inner = [], [], []
        for n in range(steps + 1):
            s = n / steps
            wide, here = open_at(s), spine(s)
            lip.append(k.point(here + Vector((0, side * wide * 0.62, 0.30 * wide)), 1.0, 0.25))
            belly.append(k.point(here + Vector((0, side * wide * 1.0, -0.35 * wide)), 0.8))
            inner.append(k.point(here + Vector((0, side * wide * 0.12, -0.5 * wide)), 0.5, 0.45))
        k.band(lip, belly, PLANT, closed=False) if side < 0 else k.band(belly, lip, PLANT, closed=False)
        k.smooth()
        rim = [k.point(k.points[i], 1.0, 0.35) for i in lip]
        k.band(inner, rim, MAIN, closed=False) if side < 0 else k.band(rim, inner, MAIN, closed=False)
        k.smooth()
    for n in range(7):
        s = 0.17 + 0.66 * n / 6
        size = 0.13 * math.sin(math.pi * s) ** 0.5
        here = spine(s) + Vector((0, 0, -0.33 * open_at(s)))
        k.smooth()
        k.fan(here + Vector((0, 0, size)), k.ring(here, size, 6), GLOW)
        k.lamp(here + Vector((0, 0, 0.35)), 0.28, 0.6)
    k.smooth()
    k.tube(curve([spine(0) + Vector((0.12, 0, 0)), (-2.15, 0.15, 0.55), (-2.35, 0.8, 0.95),
                  (-1.9, 1.05, 1.0)], 2), [0.12, 0.10, 0.09, 0.08, 0.07, 0.06, 0.04], 4, PALE)
    for towards, size in ((2.4, 0.9), (-2.5, 0.8), (1.5, 0.6)):
        leaf(k, (-1.75, 0.1, 0.42), towards, size, 0.42 * size, up=0.1)
    return k.finish(reach=0.7, floor=0.12)


# --- Far ground ------------------------------------------------------------------------------

def stream_line():
    """The middle of the stream, from far above to far below in the picture."""
    points = [(60, 345), (95, 270), (40, 215), (-48, 170), (-62, 112), (-8, 74), (48, 40),
              (52, -6), (6, -44), (-50, -78), (-58, -128), (6, -168), (62, -210), (40, -270),
              (-30, -345)]
    return curve([(x, y, 0) for x, y in points], 4)


def ground(rng, fine=1):
    """The far ground: a stream between cushions of moss, with villages of tiny mushrooms."""
    k = Shape(rng)
    line = stream_line()
    # Bare ground below everything, finer in the middle.
    rings, sides = [], (10, 14, 18, 20, 24, 48)
    for far, count in zip((16, 45, 85, 135, 205, 330), sides):
        rings.append([k.point((far * math.cos(TURN * i / count), far * math.sin(TURN * i / count),
                               rng.uniform(-3, 1.5) if far < 330 else -4.0), 0.75)
                      for i in range(count)])
    k.fan((0, 0, -1), rings[0], MAIN, 0.75)
    for a, b in zip(rings, rings[1:]):
        k.stitch(a, b, MAIN)

    def width(n):
        return 7.5 + 3.5 * math.sin(n * 0.9) + 0.012 * abs(line[n].y)

    # The water, brighter where it runs fast.
    k.smooth()
    banks = ([], [], [])
    for n, here in enumerate(line):
        if math.hypot(here.x, here.y) > 322:
            continue
        ahead = line[min(n + 1, len(line) - 1)] - line[max(n - 1, 0)]
        side = Vector((-ahead.y, ahead.x, 0)).normalized() * width(n)
        for bank, aside in zip(banks, (rng.uniform(0.85, 1.2), rng.uniform(-0.25, 0.25),
                                       -rng.uniform(0.85, 1.2))):
            deep = abs(aside) < 0.5
            bank.append(k.point(here + side * aside + Vector((0, 0, 3 if deep else 2)), 1,
                                0.8 - 0.25 * (n % 3 == 1) if deep else 0.12))
    k.band(banks[0], banks[1], PALE, closed=False)
    k.band(banks[1], banks[2], PALE, closed=False)

    def from_water(x, y):
        return min(math.hypot(x - p.x, y - p.y) - width(n) for n, p in enumerate(line))

    # Cushions, small in the middle and large outside, close but not on the water.
    cushions, tries = [], 0
    while len(cushions) < 42 and tries < 6000:
        tries += 1
        far, angle = 285 * math.sqrt(rng.random()), rng.uniform(0, TURN)
        if rng.random() > 1.25 - far / 260:
            continue
        x, y = 0.8 * far * math.cos(angle), far * math.sin(angle)
        wide = (8 + 0.075 * far) * rng.uniform(0.7, 1.3)
        bank = from_water(x, y)
        if bank < 0.75 * wide:
            continue
        if any(math.hypot(x - a, y - b) < 0.80 * (wide + c) for a, b, c in cushions):
            continue
        cushions.append((x, y, wide))
    for n, (x, y, wide) in enumerate(cushions):
        k.add(moss(rng, wide, wide * rng.uniform(0.34, 0.5), 9 if wide < 20 else 10, foot=-2.5,
                   slot=PLANT if n % 4 else MAIN,
                   lit=max(0.04, 0.2 - 0.004 * from_water(x, y))), Matrix.Translation((x, y, 0)))

    # Tiny mushrooms in groups at the water. Each is a glowing dot, and lights the moss.
    k.smooth()
    groups = 0
    for n in range(2, len(line) - 2, 3):
        here = line[n]
        if math.hypot(here.x, here.y) > 250:
            continue
        ahead = line[n + 1] - line[n - 1]
        side = Vector((-ahead.y, ahead.x, 0)).normalized() * (1 if groups % 2 else -1)
        middle = here + side * (width(n) + 7)
        for i in range(4):
            spot = middle + Vector((rng.uniform(-7, 7), rng.uniform(-7, 7), 9 + 2 * i))
            size = (1.0, 1.5, 2.1, 1.3)[i] * rng.uniform(0.85, 1.15)
            k.face(k.ring(spot, size, 6, turn=rng.random()), GLOW)
        k.lamp(middle + Vector((0, 0, 16)), 0.9, 24)
        groups += 1
    return k.finish(reach=22, strength=0.9, step=0.6, floor=0.25)


# --- Picture of Home -------------------------------------------------------------------------

def home(job):
    """The giant mushroom at night, seen across the stream. Dark above, for the name, and below,
    for the buttons."""
    from home import HomeView

    rng = job.random
    view = HomeView(job, camera=(0, -30, 12.0), look_at=(0, 0, 12.6), fov=46,
                    sky=[(-30, "#02191B"), (-10, "#062E33"), (-1, "#105855"), (5, "#0E4E50"),
                         (12, "#06282F"), (20, "#03161C")], fog=(24.0, 60.0))
    quarter = Matrix.Rotation(math.radians(-90), 4, "Z")
    view.put(giant_mushroom(rng, 3, True, True), quarter)

    # The valley floor: moss on both sides of the stream, which winds away behind the stem.
    def stream(y):
        return -4.6 + 6.5 * math.sin((y + 6) / 17) * min(1, (y + 40) / 60) + 0.03 * y

    k = Shape(rng)
    banks = ([], [], [])
    for n in range(180):
        y = -24 + 1.4 * n
        wide = 1.9 + 0.5 * math.sin(n * 0.4) + 0.02 * max(0, y)
        for bank, aside in zip(banks, (wide, 0.3 * math.sin(n * 0.7), -wide)):
            far = min(1, max(0, (y - 4) / 30))
            bank.append(k.point((stream(y) + aside, y, 0.3), 0.15 + 0.7 * far,
                                far * (0.75 if abs(aside) < 1 else 0.25)))
    k.band(banks[1], banks[0], PALE, closed=False)
    k.band(banks[2], banks[1], PALE, closed=False)
    for n in range(330):
        y = -21 + 215 * (n / 330) ** 1.6 + rng.uniform(-1.5, 1.5)
        side = 1 if n % 2 else -1
        wide = rng.uniform(1.3, 3.0) * (1 + max(0, y) / 60)
        x = stream(y) + side * (2.0 + 0.02 * max(0, y) + wide * 0.85
                                + rng.random() ** 1.4 * (10 + 0.6 * max(0, y + 20)))
        k.add(moss(rng, wide, wide * rng.uniform(0.4, 0.75), 26, foot=-0.8,
                   lit=0.03 + 0.10 * min(1, max(0, y) / 40), fine=2), Matrix.Translation((x, y, 0)))
    for x, y, wide in ((0.2, -1.4, 2.0), (-1.7, 0.2, 1.5), (1.9, 0.1, 1.7), (0.4, 1.6, 2.2)):
        k.add(moss(rng, wide, wide * 0.75, 30, foot=-0.8, lit=0.05, fine=2),
              Matrix.Translation((x, y, 0)))
    view.put(k.finish(reach=2.2, strength=1.0, floor=0.1))

    # Others of its kind, further and further into the mist.
    for x, y, z, size, turn, second in (
            (-10.5, 17, -3, 0.85, 0.6, False), (11.0, 24, -4.5, 0.95, 2.4, True),
            (-17, 44, -5, 1.15, 1.2, False), (6.5, 58, -9, 1.05, 4.0, False),
            (23, 66, -7, 1.35, 0.2, False), (-31, 88, -8, 1.6, 3.0, True),
            (-9, 112, -10, 1.7, 2.2, False), (34, 120, -9, 1.9, 5.0, False)):
        view.put(giant_mushroom(rng, 2, True, True), Matrix.Translation((x, y, z))
                 @ Matrix.Rotation(turn, 4, "Z") @ Matrix.Scale(size, 4), second)
        view.halo((x, y, z + 16.5 * size), 7.0 * size, second, 0.2)
    fern = fern_crown(rng)
    for x, y, z, turn, size in ((-9.0, 5, -4.6, 2.0, 0.66), (8.6, 8, -5.4, 0.7, 0.8),
                                (5.2, -9, -7.7, 1.4, 0.6)):
        view.put(fern, Matrix.Translation((x, y, z)) @ Matrix.Rotation(turn, 4, "Z")
                 @ Matrix.Scale(size, 4))
    # Small ones at the water, at the sides.
    for x, y, z, size, turn in ((3.9, 2, 0.9, 1.0, 0.4), (-6.9, 5, 0.9, 1.1, 2.2),
                                (-3.9, -13, 0.4, 0.6, 1.0)):
        view.put(small_mushrooms(rng, 3), Matrix.Translation((x, y, z))
                 @ Matrix.Rotation(turn, 4, "Z") @ Matrix.Scale(size, 4))
        view.halo((x, y + 1, z + 1.6 * size), 2.6 * size, strength=0.08)

    for n in range(70):  # Faint stars.
        x, z = rng.uniform(-62, 62), rng.uniform(70, 175)
        view.star((x, 260, z), rng.uniform(0.12, 0.3))
    view.halo((0, 0.5, 16.4), 6.6, strength=0.34)
    view.halo((3.5, 1.2, 11.4), 4.4, strength=0.26)
    view.halo((-2.9, 1.0, 8.6), 2.9, strength=0.16)
    for n in range(52):
        y = rng.uniform(-12, 40)
        x, z = rng.uniform(-0.17, 0.17) * (y + 30), rng.uniform(4.5, 12 + 0.12 * (y + 12))
        size = rng.uniform(0.03, 0.07)
        if view.height_of((x, y, z)) < 0.66:  # None behind the buttons.
            view.spark((x, y, z), size, second=n % 4 != 0, strength=0.42)
    view.save()


GROUND = ground
HOME = home
LANDMARKS = [giant_mushroom, fallen_trunk, fern_crown]
FRAME = bent_vine
PROPS = [small_mushrooms, curled_fern, moss_stone, seed_pod]


GOES_ON = {1}  # Numbers of the landmarks that join themselves above and below.
# Where a soft light lies under a glowing thing: x, y, z in Blender's axes, and its radius.
HALOS = {"mark_01": [(0.6, -3.3, 18.2, 5.2), (1.7, 3.3, 11.2, 4.4), (-1.0, -2.7, 5.6, 3.6)],
         "mark_02": [(0.2, 5.9, 14.8, 3.0)], "thing_01": [(0.1, -0.1, 1.2, 2.8)],
         "thing_04": [(0, 0, -0.6, 2.4)]}
