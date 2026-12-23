"""Makes the gems. Only the whole amber gem is written so far.

    blender --background --factory-startup --python-exit-code 1 \
        --python tools/assets/make_gem.py -- --type amber --state whole --out build/assets
"""

import math
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent / "lib"))
import asset_config  # noqa: E402
import blender_tools as tools  # noqa: E402


def pyramid(name, sides, radius, bevel):
    """A pyramid pointing up, with its base corners and tip on a sphere.

    With the base a third of the radius below the centre, the centre of the volume and the
    centre of the sphere are the same point, so the gem spins evenly.
    """
    base = radius * math.sqrt(8) / 3
    points = [(base * math.cos(2 * math.pi * i / sides), base * math.sin(2 * math.pi * i / sides),
               -radius / 3) for i in range(sides)] + [(0, 0, radius)]
    faces = [tuple(reversed(range(sides)))]
    faces += [(i, (i + 1) % sides, sides) for i in range(sides)]
    obj = tools.mesh_object(name, points, faces)
    tools.bevel(obj, bevel)
    tools.finish(obj)
    return obj


def amber_whole(job):
    """Bevels shorten the corners, so start larger until the gem reaches its full radius."""
    radius, bevel = job.style["sharedSizes"]["gemRadiusM"]["value"], job.style["choices"]["bevelWidthM"]
    size = radius
    for _ in range(4):
        obj = pyramid(job.name, job.style["gems"]["amber"]["sides"], size, bevel)
        reach = max(math.dist((0, 0, 0), v.co) for v in obj.data.vertices)
        if abs(reach - radius) < 1e-5:
            break
        size += radius - reach
        tools.clear_scene()
    else:
        sys.exit(f"ERROR: {job.name}: could not reach a radius of {radius} m")
    return obj


SHAPES = {("amber", "whole"): amber_whole}


def add_args(parser):
    parser.add_argument("--type", required=True, choices=asset_config.GEMS)
    parser.add_argument("--state", required=True, choices=("whole", "break"))


def main():
    job = tools.start(__file__, add_args)
    shape = SHAPES.get((job.args.type, job.args.state))
    if shape is None:
        sys.exit(f"ERROR: {job.name}: make_gem.py cannot make this gem yet")
    obj = shape(job)
    tools.set_material(obj, tools.style_material(job))
    tools.export_glb([obj], job.output(".glb"))


main()
