"""Makes the gems, whole and broken. The shapes are in lib/gems.py.

    blender --background --factory-startup --python-exit-code 1 \
        --python tools/assets/make_gem.py -- --type amber --state whole --out build/assets

A broken gem has one object for each piece, named like the shards of a pane, with its centre point
at the centre of its volume. In place they are exactly the whole gem.
"""

import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent / "lib"))
import asset_config  # noqa: E402
import blender_tools as tools  # noqa: E402
import gems  # noqa: E402
import shards  # noqa: E402


def whole(job):
    obj = tools.mesh_object(job.name, *gems.cut(job.style, job.args.type))
    tools.finish(obj, centre=(0, 0, 0))
    return [obj]


def broken(job):
    radius = job.style["sharedSizes"]["gemRadiusM"]["value"]
    pieces = gems.break_up(*gems.cut(job.style, job.args.type), radius, job.random)
    objects = []
    for number, (points, faces) in enumerate(pieces):
        obj = tools.mesh_object(shards.object_name(number), points, faces)
        tools.finish(obj, stay=True)
        objects.append(obj)
    return objects


def add_args(parser):
    parser.add_argument("--type", required=True, choices=asset_config.GEMS)
    parser.add_argument("--state", required=True, choices=("whole", "break"))


def main():
    job = tools.start(__file__, add_args)
    objects = (whole if job.args.state == "whole" else broken)(job)
    material = tools.style_material(job)
    for obj in objects:
        tools.set_material(obj, material)
    tools.export_glb(objects, job.output(".glb"))


main()
