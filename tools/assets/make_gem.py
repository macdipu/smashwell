"""Makes the gems. Only the whole amber gem is written so far.

    blender --background --factory-startup --python-exit-code 1 \
        --python tools/assets/make_gem.py -- --type amber --state whole --out build/assets
"""

import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent / "lib"))
import asset_config  # noqa: E402
import blender_tools as tools  # noqa: E402
import gems  # noqa: E402


def amber_whole(job):
    points, faces = gems.cut_amber(job.style["gems"]["amber"]["sides"],
                                   job.style["sharedSizes"]["gemRadiusM"]["value"])
    obj = tools.mesh_object(job.name, points, faces)
    tools.finish(obj, centre=(0, 0, 0))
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
