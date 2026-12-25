"""Makes the ball and the power-ups.

    blender --background --factory-startup --python-exit-code 1 \
        --python tools/assets/make_item.py -- --type ball --out build/assets
"""

import math
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent / "lib"))
import asset_config  # noqa: E402
import blender_tools as tools  # noqa: E402
import items  # noqa: E402

# Squares along each edge of the cube that becomes the ball. 6 gives 432 triangles. 24 balls can be
# live.
BALL_SQUARES = 6
ROUND_DEGREES = 40  # Edges that bend less than this look round.


def ball(job):
    radius = job.style["sharedSizes"]["ballRadiusM"]["value"]
    obj = tools.mesh_object(job.name, *items.ball(radius, BALL_SQUARES), smooth=True)
    tools.finish(obj)
    return obj


def power_up(shape, smooth):
    """The furthest point of every power-up is at the radius that the rules hit."""
    def make(job):
        radius = job.style["sharedSizes"]["powerUpRadiusM"]["value"]
        obj = tools.mesh_object(job.name, *shape(radius), smooth=smooth)
        if smooth:
            obj.data.set_sharp_from_angle(angle=math.radians(ROUND_DEGREES))
        tools.finish(obj, centre=(0, 0, 0))
        return obj
    return make


SHAPES = {"ball": ball, "feather": power_up(items.feather, smooth=False),
          "burst": power_up(items.burst, smooth=True), "rain": power_up(items.rain, smooth=True)}


def add_args(parser):
    parser.add_argument("--type", required=True, choices=asset_config.ITEMS)


def main():
    job = tools.start(__file__, add_args)
    obj = SHAPES[job.args.type](job)
    tools.set_material(obj, tools.style_material(job))
    tools.export_glb([obj], job.output(".glb"))


main()
