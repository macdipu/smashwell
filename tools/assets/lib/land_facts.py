"""The list of facts of a land, <world>_place.json: its colours, and where its models stand. Plain
Python. docs/assets.md explains the fields under "Land of the turned world".
"""

import lands
from colours import between, hexed, rgb

UNLIT = 3  # The slot that is shown as it is.


def paint(world, entry):
    """#RRGGBB of an entry of PAINTS: a colour of its own, or (land, tone) or (land, tone, shadow),
    where shadow is how far it goes towards the colour that this land has where no sun falls."""
    if isinstance(entry, str):
        return entry
    what, tone, *shadow = entry
    own = next(land["colour"] for land in world["land"] if land["what"] == what)
    colour = [min(1.0, v * (1 + tone)) for v in rgb(own)]
    if shadow:
        shade = between("#FFFFFF", world["shadow"], shadow[0])
        colour = [a * b for a, b in zip(colour, rgb(shade))]
    return hexed(colour)


def facts(style, key, module):
    world, count = style["daylight"]["worlds"][key], lands.LANDS[key]
    paints = {name: [paint(world, entry) for entry in own] for name, own in module.PAINTS.items()}
    return {
        "grounds": count["ground"],
        "holders": count["hold"],
        "light": dict(module.LIGHT),
        "paints": paints,
        "backdrops": [{"model": name, **own} for name, own in module.BACKDROPS.items()],
        "pieces": [{"model": name, **own} for name, own in module.PIECES.items()],
    }


def paint_name(part):
    """All grounds share their colours, and so do all holders."""
    kind = part.split("_")[0]
    return kind if kind in ("ground", "hold") else part
