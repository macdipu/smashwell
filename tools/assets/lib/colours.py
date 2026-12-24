"""Colour maths in plain Python: OKLab and OKLCH, contrast, and how the game shows a wall.

OKLCH says how light a colour looks (0 to 1), how strong it is (0 is grey) and its hue in
degrees. Equal steps in it look like equal steps, so rules for colours are written in it.
"""

import math

FOG_END_M = 64.0  # From lib/render/well/well_scene.dart.


def rgb(colour):
    return [int(colour[i:i + 2], 16) / 255 for i in (1, 3, 5)]


def hexed(values):
    return "#" + "".join(f"{round(min(max(v, 0.0), 1.0) * 255):02X}" for v in values)


def linear(colour):
    """#RRGGBB to linear red, green and blue from 0 to 1, as Blender and GLB store colours."""
    return tuple(_linear(v) for v in rgb(colour))


def _linear(v):
    return v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4


def oklab(values):
    """sRGB (0 to 1) to OKLab, using Bjorn Ottosson's published matrices."""
    r, g, b = (_linear(v) for v in values)
    l = (0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b) ** (1 / 3)
    m = (0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b) ** (1 / 3)
    s = (0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b) ** (1 / 3)
    return (0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s,
            1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
            0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s)


def oklch(colour):
    light, a, b = oklab(rgb(colour))
    return light, math.hypot(a, b), math.degrees(math.atan2(b, a)) % 360


def _screen(light, strength, hue):
    """OKLCH to sRGB, which may lie outside 0 to 1."""
    a, b = strength * math.cos(math.radians(hue)), strength * math.sin(math.radians(hue))
    l = (light + 0.3963377774 * a + 0.2158037573 * b) ** 3
    m = (light - 0.1055613458 * a - 0.0638541728 * b) ** 3
    s = (light - 0.0894841775 * a - 1.2914855480 * b) ** 3
    return [12.92 * v if v <= 0.0031308 else 1.055 * v ** (1 / 2.4) - 0.055 for v in (
        4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s,
        -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s,
        -0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s)]


def from_oklch(light, strength, hue):
    """The #RRGGBB colour. If a screen cannot show it, it gets weaker until it can."""
    low, high = 0.0, strength
    for step in range(20):
        middle = high if step == 0 else (low + high) / 2
        if all(-1e-4 <= v <= 1 + 1e-4 for v in _screen(light, middle, hue)):
            low = middle
            if step == 0:
                break
        else:
            high = middle
    return hexed(_screen(light, low, hue))


def between(first, second, share):
    """Mixes two colours in sRGB, as Dart's Color.lerp does."""
    return hexed(a + (b - a) * share for a, b in zip(rgb(first), rgb(second)))


def distance(first, second):
    """How different two colours look, in OKLab. Black to white is 1."""
    return math.dist(oklab(rgb(first)), oklab(rgb(second)))


def hue_gap(first, second):
    """Degrees between two hues, from 0 to 180."""
    return abs((first - second + 180) % 360 - 180)


def contrast(first, second):
    """The contrast of text by WCAG 2, from 1 to 21."""
    levels = sorted(0.2126 * r + 0.7152 * g + 0.0722 * b
                    for r, g, b in (linear(first), linear(second)))
    return (levels[1] + 0.05) / (levels[0] + 0.05)


def wall_seen(main, dark, fog_brightness, away_m=10.0, wrap=1.0, is_open=1.0):
    """A wall as the WALL part of shaders/smashwell/surface_color.glsl shows it, without the shine
    on edges. `wrap` is 1 where a wall faces the light, and 0 away from it."""
    near = (1 - min(away_m / FOG_END_M, 1)) ** 2
    shown = [(d + (m - d) * 0.85 * wrap * wrap * is_open) * (0.2 + 0.6 * is_open)
             for m, d in zip(rgb(main), rgb(dark))]
    grey = sum(shown) * 0.333
    return hexed(fog_brightness * d + (v + (v - grey) * 0.35 * near - fog_brightness * d) * near
                 for v, d in zip(shown, rgb(dark)))
