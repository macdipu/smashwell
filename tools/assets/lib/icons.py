"""The drawings of the 20 menu icons, for make_icon.py, its fallback, check.py and the preview.

A drawing is made of lines of one width with round ends, on a square of 24 x 24 units with y down.
Closed shapes have a thin fill, like the marks that the app draws for power-ups. An icon has only
opacity: every pixel is white, so that the app can give it any colour. The glow of a button or of
the name is not in the file, because the app paints it.
"""

import math

import numpy as np

import items

GRID = 24
FILL = 0.28  # Opacity of the inside of a shape, as in _MarkPainter of power_up_button.dart.


# --- Points ----------------------------------------------------------------

def arc(x, y, radius, start, end, high=None, turn=0.0):
    """Degrees run clockwise from the right, because y is down. `high` makes it an ellipse, which
    `turn` then turns."""
    high = radius if high is None else high
    steps = max(8, round(abs(end - start) / 4))
    cos, sin = math.cos(math.radians(turn)), math.sin(math.radians(turn))
    places = []
    for i in range(steps + 1):
        way = math.radians(start + (end - start) * i / steps)
        a, b = radius * math.cos(way), high * math.sin(way)
        places.append((x + a * cos - b * sin, y + a * sin + b * cos))
    return places


def curve(a, b, c, d, steps=16):
    """A cubic curve from a to d."""
    weights = [((1 - t) ** 3, 3 * t * (1 - t) ** 2, 3 * t * t * (1 - t), t ** 3)
               for t in (i / steps for i in range(steps + 1))]
    return [tuple(sum(w * p[axis] for w, p in zip(row, (a, b, c, d))) for axis in (0, 1))
            for row in weights]


def rounded(corners, radius):
    """A closed outline whose corners are cut off softly, `radius` before and after each."""
    points = []
    for i, (x, y) in enumerate(corners):
        ends = []
        for ox, oy in (corners[i - 1], corners[(i + 1) % len(corners)]):
            away = math.hypot(ox - x, oy - y)
            share = min(radius, away / 2) / away
            ends.append((x + (ox - x) * share, y + (oy - y) * share))
        (ax, ay), (bx, by) = ends
        for t in (n / 8 for n in range(9)):
            points.append(tuple((1 - t) ** 2 * a + 2 * t * (1 - t) * c + t * t * b
                                for a, c, b in ((ax, x, bx), (ay, y, by))))
    return points


def box(left, top, right, bottom, radius):
    return rounded([(left, top), (right, top), (right, bottom), (left, bottom)], radius)


def mirrored(points):
    """The same line on the other side of the middle, in the opposite direction."""
    return [(GRID - x, y) for x, y in points[::-1]]


# --- Drawing ---------------------------------------------------------------

class Drawing:
    def __init__(self, size, line):
        """size: pixels of a side. line: pixels of the width of a line."""
        self.size, self.wide = size, line * GRID / size
        middle = (np.arange(size) + 0.5) * GRID / size
        self.x, self.y = np.meshgrid(middle, middle)
        self.alpha = np.zeros((size, size))

    def _cover(self, away):
        """1 inside and 0 outside, with a smooth edge of one pixel where `away` is 0."""
        return np.clip(0.5 - away * self.size / GRID, 0, 1)

    def _distance(self, points):
        """From each pixel to the nearest point of a line."""
        nearest = np.full(self.x.shape, np.inf)
        ends = zip(points, points[1:]) if len(points) > 1 else [(points[0], points[0])]
        for (ax, ay), (bx, by) in ends:
            dx, dy = bx - ax, by - ay
            along = ((self.x - ax) * dx + (self.y - ay) * dy) / (dx * dx + dy * dy or 1.0)
            along = np.clip(along, 0, 1)
            nearest = np.minimum(nearest, (self.x - ax - along * dx) ** 2
                                 + (self.y - ay - along * dy) ** 2)
        return np.sqrt(nearest)

    def inside(self, points):
        inside = np.zeros(self.x.shape, bool)
        for (ax, ay), (bx, by) in zip(points, [*points[1:], points[0]]):
            if ay != by:
                crossed = (ay > self.y) != (by > self.y)
                inside ^= crossed & (self.x < ax + (self.y - ay) * (bx - ax) / (by - ay))
        return inside

    def line(self, *lines):
        for points in lines:
            self.alpha = np.maximum(self.alpha,
                                    self._cover(self._distance(points) - self.wide / 2))

    def fill(self, points):
        away = self._distance([*points, points[0]])
        away = np.where(self.inside(points), -away, away)
        self.alpha = np.maximum(self.alpha, FILL * self._cover(away))

    def shape(self, points):
        """A closed line with a thin fill."""
        self.fill(points)
        self.line([*points, points[0]])

    def clear(self, points, gap):
        """Takes away what lies under a line and up to `gap` beside it."""
        self.alpha = self.alpha * (1 - self._cover(self._distance(points) - self.wide / 2 - gap))

    def clear_inside(self, points):
        away = self._distance([*points, points[0]])
        self.alpha = self.alpha * (1 - self._cover(np.where(self.inside(points), -away, away)))


# --- The 20 icons ----------------------------------------------------------

def play(d):
    d.shape(rounded([(5.4, 2.7), (21.9, 12), (5.4, 21.3)], 2.2))


def pause(d):
    d.shape(box(4.9, 3.5, 9.6, 20.5, 1.5))
    d.shape(box(14.4, 3.5, 19.1, 20.5, 1.5))


def restart(d):
    d.line(arc(12, 13, 7.9, 20, 315), [(17.59, 2.9), (17.59, 7.41), (13.08, 7.41)])


def home(d):
    d.fill([(5.2, 9.7), (12, 3.5), (18.8, 9.7), (18.8, 20.6), (5.2, 20.6)])
    door = [(9.5, 20.6), (9.5, 14.2), (14.5, 14.2), (14.5, 20.6)]
    d.clear_inside(door)
    d.line([(2.9, 11.8), (12, 3.5), (21.1, 11.8)],
           [(5.2, 9.7), (5.2, 20.6), (18.8, 20.6), (18.8, 9.7)], door)


def worlds(d):
    """A planet with a ring, whose far half is hidden."""
    d.shape(arc(12, 12, 6.7, 0, 360)[:-1])
    ring = {"radius": 9.8, "high": 3.1, "turn": -24}
    front = arc(12, 12, start=-14, end=194, **ring)
    d.clear(front, 1.0)
    d.line(front, arc(12, 12, start=194, end=214, **ring), arc(12, 12, start=-34, end=-14, **ring))


def settings(d):
    for y, x in ((5.4, 15.6), (12, 7.6), (18.6, 14.2)):
        knob = arc(x, y, 2.4, 0, 360)[:-1]
        d.line([(2.9, y), (21.1, y)])
        d.clear_inside(knob)
        d.shape(knob)


def back(d):
    d.line([(3.2, 12), (20.8, 12)], [(10.4, 4.8), (3.2, 12), (10.4, 19.2)])


def close(d):
    d.line([(4.2, 4.2), (19.8, 19.8)], [(19.8, 4.2), (4.2, 19.8)])


def lock(d):
    d.shape(box(4.6, 10.6, 19.4, 21, 2.2))
    d.line([(7.8, 10.6), *arc(12, 7.2, 4.2, 180, 360), (16.2, 10.6)], [(12, 14.4), (12, 17.2)])


def best(d):
    """A cup with two handles."""
    side = curve((17.6, 3.1), (17.6, 10), (16.2, 14.4), (12, 14.4))
    d.shape([(6.4, 3.1), *side, *mirrored(side)[1:]])
    handle = [(17.6, 5.2), *curve((20.4, 5.2), (21.6, 5.2), (21.2, 11.2), (16.6, 11.2))]
    d.line(handle, mirrored(handle), [(12, 14.4), (12, 20.8)], [(7.4, 20.8), (16.6, 20.8)])


def sound(d):
    d.shape(rounded([(2.9, 9), (6.6, 9), (11.6, 4.2), (11.6, 19.8), (6.6, 15), (2.9, 15)], 0.9))
    d.line(arc(10.6, 12, 5.4, -38, 38), arc(10.6, 12, 10.2, -45, 45))


def music(d):
    for x, y in ((6.1, 17.9), (17.3, 15.7)):
        d.shape(arc(x, y, 3, 0, 360)[:-1])
    d.line([(9.1, 17.9), (9.1, 5.6), (20.3, 3.4), (20.3, 15.7)])


def vibration(d):
    d.shape(box(8.1, 2.9, 15.9, 21.1, 1.9))
    d.line([(11.5, 17.6), (12.5, 17.6)])
    shake = [(4.6, 6.8), (2.9, 10.2), (4.6, 13.6), (2.9, 17)]
    d.line(shake, [(GRID - x, y) for x, y in shake])


def motion(d):
    """Less motion: a ball that flies, crossed out. The line across is part of the sign, whether the
    setting is on or off."""
    d.shape(arc(15, 12, 6.1, 0, 360)[:-1])
    d.line([(2.9, 8.2), (6.2, 8.2)], [(2.9, 13), (5.3, 13)])
    across = [(6.6, 20.8), (21.1, 3.2)]
    d.clear(across, 1.4)
    d.line(across)


def privacy(d):
    half = [(12, 2.9), *curve((14, 4.6), (16, 5.6), (18, 5.8), (19.8, 5.8), 6),
            *curve((19.8, 11), (19.8, 16.4), (16.4, 19.6), (12, 21.1))]
    d.shape([*half, *mirrored(half)[1:-1]])
    d.line([(8.2, 12), (11, 14.8), (15.8, 9.4)])


def credits(d):
    """The letter i in a circle: about this game."""
    d.shape(arc(12, 12, 9.1, 0, 360)[:-1])
    d.line([(12, 11.2), (12, 16.6)], [(12, 7.3), (12, 7.4)])


def ad(d):
    """A screen on a foot that shows a film."""
    d.shape(box(2.9, 3.4, 21.1, 17.2, 2.2))
    d.line([(8, 20.9), (16, 20.9)])
    film = rounded([(9.2, 6.4), (16.4, 10.3), (9.2, 14.2)], 0.8)
    d.clear_inside(film)
    d.line([*film, film[0]])


def feather_lines(split=True):
    """The outline of the vane of items.feather from above, and its quill. Of its splits only the
    two on the wide side are drawn, because three run into one another at 24 px. The bare quill is a
    little shorter, so that the vane is larger."""
    place = items.feather_place

    def edge(side, start, end):
        return [place(start + (end - start) * n / 16, side, 1.05) for n in range(17)]
    first, second = (number / items.BARBS for number in items.SPLITS[items.WIDE])
    gap = 0.13
    wide = [*edge(1, 0, first), place(first - 0.02, 1, 0.55),
            *edge(1, first + gap, second), place(second - 0.02, 1, 0.55),
            *edge(1, second + gap, 1)] if split else edge(1, 0, 1)
    vane = [*wide, *edge(-1, 1, 0)]
    quill = [place(t / 20, 1, 0) for t in range(1, 14)]
    across, up = zip(*vane, *quill)
    left, top = min(across), max(up)
    scale = 18.2 / max(max(across) - left, top - min(up))
    x, y = 12 - scale * (max(across) - left) / 2, 12 - scale * (top - min(up)) / 2
    return [[(x + scale * (a - left), y + scale * (top - b)) for a, b in points]
            for points in (vane, quill)]


def burst_outline():
    """items.burst from above: a core with 8 spikes. The 4 below are hidden."""
    radius, core = 9.7, items.BURST_CORE
    # How wide a spike is where it leaves the core.
    wide = items.SPIKE_WIDE * (1 - core) / (1 - items.SPIKE_FOOT)
    foot = math.degrees(math.asin(wide / core))
    points = []
    for way in sorted(math.degrees(math.atan2(-y, x)) % 360 for x, y, _ in items.spikes()[:8]):
        tip = math.radians(way)
        points += [(12 + radius * math.cos(tip), 12 + radius * math.sin(tip)),
                   *arc(12, 12, radius * core * 0.92, way + foot, way + 45 - foot)]
    return points


def rain_outline():
    """items.rain from above."""
    rings = [*items.DROP_NECK, *((math.sin(math.radians(a)), math.cos(math.radians(a)))
                                 for a in range(28, -90, -6))]
    scale, top = 5.85, 2.95
    side = [(12 + scale * wide, top + scale * (items.DROP_TIP - along)) for along, wide in rings]
    return [(12, top), *side, (12, top + scale * (items.DROP_TIP + 1)), *mirrored(side)]


def feather(d):
    vane, quill = feather_lines()
    d.shape(vane)
    d.line(quill)


def burst(d):
    d.shape(burst_outline())


def rain(d):
    d.shape(rain_outline())


DRAWINGS = {drawing.__name__: drawing for drawing in (
    play, pause, restart, home, worlds, settings, back, close, lock, best, sound, music, vibration,
    motion, privacy, credits, ad, feather, burst, rain)}


def draw(drawing, size, line):
    """The opacity of an icon: rows from the top down, from 0 to 1."""
    d = Drawing(size, line)
    drawing(d)
    return d.alpha


def picture(alpha, colour):
    """8-bit pixels of one colour, also where they are clear, so no other colour shows at an edge
    when the picture is drawn smaller."""
    pixels = np.empty((*alpha.shape, 4), np.uint8)
    pixels[..., :3] = [int(colour[i:i + 2], 16) for i in (1, 3, 5)]
    pixels[..., 3] = np.rint(alpha * 255)
    return pixels
