"""Makes the door, its button and the rods.

    blender --background --factory-startup --python-exit-code 1 \
        --python tools/assets/make_mech.py -- --type door --out build/assets

The shapes are in lib/mech.py. Every object keeps the origin that the game moves or turns it by:
see "Door, button and rods" in docs/assets.md.
"""

import math
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent / "lib"))
import asset_config  # noqa: E402
import blender_tools as tools  # noqa: E402
import mech  # noqa: E402

ROUND_DEGREES = 35  # Edges that bend less than this look round. Not for the door, which is flat.


def add_args(parser):
    parser.add_argument("--type", required=True, choices=asset_config.MECHANICAL)


def main():
    job = tools.start(__file__, add_args)
    objects = []
    shapes = mech.PARTS[job.args.type](job.style, asset_config.load_balance()[0])
    for name, (points, faces, position) in shapes.items():
        smooth = job.args.type != "door"
        obj = tools.mesh_object(name, points, faces, smooth=smooth)
        if smooth:
            obj.data.set_sharp_from_angle(angle=math.radians(ROUND_DEGREES))
        tools.finish(obj, centre=(0, 0, 0))
        obj.location = position
        tools.set_material(obj, tools.material(
            f"{job.name} {name}" if name == "glass" else job.name,
            **asset_config.material_values(job.style, job.name, name)))
        objects.append(obj)
    # Objects of one look share one material.
    for obj in objects[1:]:
        if obj.active_material.name.startswith(job.name + "."):
            tools.set_material(obj, objects[0].active_material)
    tools.export_glb(objects, job.output(".glb"))


main()
