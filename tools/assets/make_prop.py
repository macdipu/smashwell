"""Makes the background props. The shapes are in lib/props.py and the module of each world.

    blender --background --factory-startup --python-exit-code 1 \
        --python tools/assets/make_prop.py -- --world w01 --prop 1 --out build/assets

A prop stands in a niche of the wall, behind the shaft radius, where no ball reaches it. Its
centre point is the middle of its base, and its front is Blender's -Y, which is +z in the game.
make_wall.py lists the places. A prop fits in PROP_BOX_M of lib/walls.py.
"""

import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent / "lib"))
import asset_config  # noqa: E402
import blender_tools as tools  # noqa: E402
import props  # noqa: E402
import shadow  # noqa: E402
import worlds  # noqa: E402

LIMIT = 768
SHADE_STEP = 0.28  # The most that the baked shadow changes inside one triangle.
FLOOR_M = 1.5  # A floor this wide under a prop gives shadow to its lower parts.


def add_args(parser):
    parser.add_argument("--world", required=True, choices=asset_config.WORLDS)
    parser.add_argument("--prop", required=True, type=int, choices=(1, 2, 3))


def main():
    job = tools.start(__file__, add_args)
    world = worlds.get(job.args.world)
    if world is None:
        sys.exit(f"ERROR: {job.name}: lib/worlds has no {job.args.world}.py yet")
    shape = props.Shape(job.random)
    world.PROPS[job.args.prop](shape)
    low, high = ([pick(p[axis] for p in shape.points) for axis in range(2)] for pick in (min, max))
    obj = tools.mesh_object(job.name, shape.points, shape.faces, smooth=True)
    tools.crease(obj, shape.creases)
    tools.finish(obj, centre=((low[0] + high[0]) / 2, (low[1] + high[1]) / 2, 0))
    if len(obj.data.polygons) > LIMIT:
        sys.exit(f"ERROR: {job.name}: {len(obj.data.polygons)} triangles, limit {LIMIT}")
    points, triangles = tools.points_and_triangles(obj)
    around = [(x, y, -0.01) for x, y in ((-FLOOR_M, -FLOOR_M), (FLOOR_M, -FLOOR_M),
                                         (FLOOR_M, FLOOR_M), (-FLOOR_M, FLOOR_M))]
    normals, floor = tools.triangle_normals(obj), (around, [(0, 1, 2), (0, 2, 3)])
    if shape.stones:
        # Each stone alone on the floor, times the creases between them.
        corners, shades = [i for t in triangles for i in t], [1.0] * len(normals)
        for first, end, *_ in shape.stones:
            mine = [n for n, i in enumerate(corners) if first <= i < end]
            alone = [tuple(corners[n] for n in mine[k:k + 3]) for k in range(0, len(mine), 3)]
            baked = shadow.bake(points, alone, [normals[n] for n in mine], around=[floor])
            for n, shade in zip(mine, baked, strict=True):
                shades[n] = shade * shape.crease(corners[n])
    else:
        shades = shadow.bake(points, triangles, normals, around=[floor])
    shades = [max(shade, shape.least) for shade in shades]
    tools.set_shades(obj, shadow.soften(triangles, shades, SHADE_STEP))
    tools.set_material(obj, tools.style_material(job))
    tools.export_glb([obj], job.output(".glb"))


main()
