"""Makes the shaft wall sections. Only the smooth rounded blocks of world 1 are written so far.

    blender --background --factory-startup --python-exit-code 1 \
        --python tools/assets/make_wall.py -- --world w01 --variant 1 --out build/assets

Also writes a JSON file next to the model with the places where props can stand. The shape and
the rules it keeps are in lib/walls.py.
"""

import json
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent / "lib"))
import asset_config  # noqa: E402
import blender_tools as tools  # noqa: E402
import shadow  # noqa: E402
import walls  # noqa: E402

ROUNDED_BLOCKS = ["w01"]


def add_args(parser):
    parser.add_argument("--world", required=True, choices=asset_config.WORLDS)
    parser.add_argument("--variant", required=True, type=int, choices=sorted(walls.RECIPES))


def main():
    job = tools.start(__file__, add_args)
    if job.args.world not in ROUNDED_BLOCKS:
        sys.exit(f"ERROR: {job.name}: make_wall.py cannot make this world's walls yet")
    radius = job.style["sharedSizes"]["shaftRadiusM"]["value"]
    height = job.style["choices"]["wallSectionHeightM"]
    blocks = walls.layout(job.args.variant, job.seed)
    thickness = job.style["choices"]["wallThicknessM"]
    made = walls.section(blocks, radius, height, thickness)
    # Whichever sections come above and below, they are the same near the ends.
    plain = walls.section(walls.plain_layout(), radius, height, thickness)
    shades = shadow.bake(made.points, made.triangles, made.normals, around=[
        (shadow.turned(plain.points, -up * walls.TWIST_DEGREES, up * height), plain.triangles)
        for up in (1, -1)])
    shades = walls.finish_shades(made, shades, radius, height)
    made, shell = walls.without_shell(made)
    shades = shades[:len(made.normals)]

    obj = tools.mesh_object(job.name, made.points, made.triangles, smooth=True)
    # The centre point is the middle of the shaft, halfway up, and not the centre of volume.
    tools.finish(obj, centre=(0, 0, 0), shell=shell)
    tools.set_surface(obj, made.triangles, made.normals, made.uvs, shades)
    tools.set_material(obj, tools.style_material(job))
    tools.export_glb([obj], job.output(".glb"))

    data = {"name": job.name, "seed": job.seed, "twistDegrees": walls.TWIST_DEGREES,
            "turnDegrees": walls.TURN_DEGREES, "propSpots": walls.prop_spots(blocks, radius, height)}
    job.output(".json").write_text(json.dumps(data, indent=2) + "\n", encoding="utf-8",
                                   newline="\n")
    print(f"{len(blocks)} blocks, {len(data['propSpots'])} places for props")


main()
