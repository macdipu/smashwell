"""One module for each world with its own walls and props.

"How to add a world" is in docs/assets.md.

A world module has:

    WALLS             the recipe of each of its 4 wall variants
    wall(variant, seed, size)   the walls.Section of one variant
    ends(size)        the simplest section with the ends that all its sections have
    END_SHADES        (depth, shade) at the ends, for walls.end_shade
    PROPS             for each prop number the function that draws it on a props.Shape
"""

import importlib
from pathlib import Path

MADE = sorted(path.stem for path in Path(__file__).parent.glob("w[0-9][0-9].py"))


def get(name):
    """The module of a world such as "w02", or None if it has no kit of its own yet."""
    return importlib.import_module(f"worlds.{name}") if name in MADE else None
