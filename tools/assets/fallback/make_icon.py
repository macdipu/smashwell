"""Makes the plain version of a menu icon, for one that asset-checker rejected three times.

    blender --background --factory-startup --python-exit-code 1 \
        --python tools/assets/fallback/make_icon.py -- --type worlds --out build/assets

It takes the same arguments and writes the same file as ../make_icon.py, and check.py has the same
rules for it. These are lines only, with fewer parts and no thin fill. Where a sign itself could be
what is unclear, the plain one is another sign. docs/assets.md lists them all.
"""

import math
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "lib"))
import icon_file  # noqa: E402
import icons  # noqa: E402
from icons import arc, box, curve, rounded  # noqa: E402


def closed(d, *outlines):
    d.line(*([*points, points[0]] for points in outlines))


def play(d):
    closed(d, [(5.4, 3.2), (20.2, 12), (5.4, 20.8)])


def pause(d):
    closed(d, box(5, 3.5, 9.4, 20.5, 0.4), box(14.6, 3.5, 19, 20.5, 0.4))


def restart(d):
    """Two arrows that follow each other."""
    upper = arc(12, 12, 8.2, 195, 330)
    x, y = upper[-1]
    lines = [upper, [(x + 0.4, y - 4.6), (x, y), (x - 4.6, y)]]
    d.line(*lines, *([(24 - a, 24 - b) for a, b in points] for points in lines))


def home(d):
    closed(d, [(12, 3), (20.4, 10.6), (20.4, 20.8), (3.6, 20.8), (3.6, 10.6)])


def worlds(d):
    """Four round worlds in a square."""
    closed(d, *(arc(x, y, 3.8, 0, 360)[:-1] for x in (6.7, 17.3) for y in (6.7, 17.3)))


def settings(d):
    """A cog with 8 teeth."""
    teeth = []
    for i in range(8):
        for away, turn in ((6.6, -15), (9.1, -9), (9.1, 9), (6.6, 15)):
            way = math.radians(45 * i + turn)
            teeth.append((12 + away * math.cos(way), 12 + away * math.sin(way)))
    closed(d, teeth, arc(12, 12, 2.7, 0, 360)[:-1])


def back(d):
    d.line([(15.6, 2.9), (6.6, 12), (15.6, 21.1)])


def close(d):
    """A smaller cross in a circle."""
    closed(d, arc(12, 12, 9.1, 0, 360)[:-1])
    d.line([(8.6, 8.6), (15.4, 15.4)], [(15.4, 8.6), (8.6, 15.4)])


def lock(d):
    closed(d, box(4.6, 10.6, 19.4, 21, 0.4))
    d.line([(7.8, 10.6), *arc(12, 7.2, 4.2, 180, 360), (16.2, 10.6)])


def best(d):
    """A crown."""
    closed(d, [(4.6, 19), (2.9, 6.4), (8.2, 11), (12, 4.6), (15.8, 11), (21.1, 6.4), (19.4, 19)])


def sound(d):
    closed(d, [(2.9, 9), (6.6, 9), (11.6, 4.4), (11.6, 19.6), (6.6, 15), (2.9, 15)])
    d.line(arc(10.6, 12, 10.2, -45, 45))


def music(d):
    """One note with a flag."""
    closed(d, arc(8.6, 17.3, 3.8, 0, 360)[:-1])
    d.line([(12.4, 17.3), (12.4, 2.9), *curve((12.4, 2.9), (12.6, 6), (18, 6.4), (17.4, 11.4))])


def vibration(d):
    closed(d, box(8.1, 2.9, 15.9, 21.1, 0.4))
    d.line([(4, 7.4), (4, 16.6)], [(20, 7.4), (20, 16.6)])


def motion(d):
    """The same sign with one line behind the ball."""
    closed(d, arc(15, 12, 6.1, 0, 360)[:-1])
    d.line([(2.9, 10.6), (5.3, 10.6)])
    across = [(6.6, 20.8), (21.1, 3.2)]
    d.clear(across, 1.4)
    d.line(across)


def privacy(d):
    """An eye that is crossed out."""
    lid = curve((2.9, 12), (6.6, 4.4), (17.4, 4.4), (21.1, 12))
    closed(d, [*lid, *((x, 24 - y) for x, y in lid[-2:0:-1])])
    closed(d, arc(12, 12, 3.2, 0, 360)[:-1])
    slash = [(4.6, 19.6), (19.4, 4.4)]
    d.clear(slash, 0.7)
    d.line(slash)


def credits(d):
    """A star above two lines in the middle, like the names at the end of a film."""
    star = [(12 + away * math.sin(math.pi * i / 5), 8.2 - away * math.cos(math.pi * i / 5))
            for i in range(10) for away in [2.7 if i % 2 else 5.2]]
    closed(d, rounded(star, 0.3))
    d.line([(5, 16.4), (19, 16.4)], [(8, 20.8), (16, 20.8)])


def ad(d):
    """A strip of film with a sign for playing."""
    closed(d, box(2.9, 4.4, 21.1, 19.6, 0.4), rounded([(9, 7.8), (16.4, 12), (9, 16.2)], 0.4))


def feather(d):
    """Without the splits."""
    vane, quill = icons.feather_lines(split=False)
    closed(d, vane)
    d.line(quill)


def burst(d):
    closed(d, icons.burst_outline())


def rain(d):
    closed(d, icons.rain_outline())


DRAWINGS = {drawing.__name__: drawing for drawing in (
    play, pause, restart, home, worlds, settings, back, close, lock, best, sound, music, vibration,
    motion, privacy, credits, ad, feather, burst, rain)}

if __name__ == "__main__":
    icon_file.main(__file__, DRAWINGS)
