"""Makes the ball and the power-ups. The ball and the Feather are written so far.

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

# Squares along each edge of the cube below. 6 gives 432 triangles. 24 balls can be live.
BALL_SQUARES = 6


def ball(job):
    """A cube whose sides are split into squares and pushed out to a sphere.

    Its triangles are more even than on a ball with poles, so the outline stays round.
    """
    n, radius = BALL_SQUARES, job.style["sharedSizes"]["ballRadiusM"]["value"]
    steps = [math.tan(math.pi / 4 * (2 * i / n - 1)) for i in range(n + 1)]  # Equal angles.
    points, index, faces = [], {}, []

    def point(side, sign, i, j):
        cube = [0, 0, 0]
        cube[side], cube[(side + 1) % 3], cube[(side + 2) % 3] = sign * n, 2 * i - n, 2 * j - n
        if tuple(cube) not in index:
            index[tuple(cube)] = len(points)
            place = [0, 0, 0]
            place[side], place[(side + 1) % 3], place[(side + 2) % 3] = sign, steps[i], steps[j]
            points.append(tuple(radius * v / math.hypot(*place) for v in place))
        return index[tuple(cube)]

    for side in range(3):
        for sign in (1, -1):
            for i in range(n):
                for j in range(n):
                    corners = [(i, j), (i + 1, j), (i + 1, j + 1), (i, j + 1)][::sign]
                    faces.append(tuple(point(side, sign, *c) for c in corners))
    obj = tools.mesh_object(job.name, points, faces, smooth=True)
    tools.finish(obj)
    return obj


def feather(job):
    """Its hit radius is that of a gem, so its furthest point is there."""
    obj = tools.mesh_object(job.name,
                            *items.feather(job.style["sharedSizes"]["gemRadiusM"]["value"]))
    tools.finish(obj, centre=(0, 0, 0))
    return obj


SHAPES = {"ball": ball, "feather": feather}


def add_args(parser):
    parser.add_argument("--type", required=True, choices=asset_config.ITEMS)


def main():
    job = tools.start(__file__, add_args)
    shape = SHAPES.get(job.args.type)
    if shape is None:
        sys.exit(f"ERROR: {job.name}: make_item.py cannot make this item yet")
    obj = shape(job)
    tools.set_material(obj, tools.style_material(job))
    tools.export_glb([obj], job.output(".glb"))


main()
