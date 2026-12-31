"""The lands of the turned world, one module each, such as w01.py. Plain Python.

To add a land, add its module here and a line to LANDS: see "Land of the turned world" in
docs/assets.md.
"""

# World: how many models of each part.
LANDS = {"w01": {"ground": 4, "far": 2, "piece": 8, "hold": 3}}

FACTS = "place"  # The list of facts, w01_place.json.


def models(world):
    """The models of a land, without the name of its world: ground_01, far_01 and so on."""
    return [f"{part}_{n:02d}" for part, count in LANDS[world].items() for n in range(1, count + 1)]


def outputs(world):
    """{asset name: extension} of everything in the land of a world."""
    return {**{f"{world}_{part}": ".glb" for part in models(world)}, f"{world}_{FACTS}": ".json"}
