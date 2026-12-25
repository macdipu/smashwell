"""The open worlds that have a kit, one module each, such as w02.py. Plain Python.

To add a world, add its module here and a line to KITS: see "Adding a world" in docs/assets.md.
"""

# World: (landmarks, props). asset_config.py compares them with the lists in style.json.
KITS = {"w02": (3, 4)}

HOME, FACTS = "home_01", "kit"  # The two parts that are not models.


def models(world):
    """The models of a kit, without the name of its world: ground_01, mark_01 and so on."""
    marks, things = KITS[world]
    return ["ground_01", *(f"mark_{n:02d}" for n in range(1, marks + 1)), "frame_01",
            *(f"thing_{n:02d}" for n in range(1, things + 1))]


def outputs(world):
    """{asset name: extension} of everything in the kit of a world."""
    return {**{f"{world}_{part}": ".glb" for part in models(world)},
            f"{world}_{HOME}": ".webp", f"{world}_{FACTS}": ".json"}
