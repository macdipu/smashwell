"""Makes the shaft wall sections. The shapes are in the module of each world in lib/worlds.

    blender --background --factory-startup --python-exit-code 1 \
        --python tools/assets/make_wall.py -- --world w01 --variant 1 --out build/assets

Also writes a JSON file next to the model with the places where props can stand. The rules
that every wall keeps are in lib/walls.py.
"""

import json
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent / "lib"))
import asset_config  # noqa: E402
import blender_tools as tools  # noqa: E402
import shadow  # noqa: E402
import walls  # noqa: E402
import worlds  # noqa: E402


def add_args(parser):
    parser.add_argument("--world", required=True, choices=asset_config.WORLDS)
    parser.add_argument("--variant", required=True, type=int, choices=(1, 2, 3, 4))


def baked_shades(made, world, size):
    """A shade for each corner, as if the section stood between two others."""
    casting = made.casting
    drawn = [t for t, casts in zip(made.triangles, casting) if casts]
    normals = [v for n, casts in enumerate(casting) if casts for v in made.normals[3 * n:3 * n + 3]]
    # Whichever sections come above and below, they are the same near the ends.
    ends = world.ends(size)
    found = iter(shadow.bake(made.points, drawn, normals, around=[
        (shadow.turned(ends.points, -up * walls.TWIST_DEGREES, up * size.height), ends.triangles)
        for up in (1, -1)]))
    shades = [next(found) if casts else 1.0 for casts in casting for _ in range(3)]
    return walls.finish_shades(made, shades, world.END_SHADES, size)


def main():
    job = tools.start(__file__, add_args)
    world = worlds.get(job.args.world)
    if world is None:
        sys.exit(f"ERROR: {job.name}: lib/worlds has no {job.args.world}.py yet")
    size = walls.size(job.style)
    made = world.wall(job.args.variant, job.seed, size)
    shades = baked_shades(made, world, size)
    made, shell = walls.without_shell(made)
    shades = shades[:len(made.normals)]

    obj = tools.mesh_object(job.name, made.points, made.triangles, smooth=True)
    # The centre point is the middle of the shaft, halfway up, and not the centre of volume.
    tools.finish(obj, centre=(0, 0, 0), shell=shell)
    tools.set_surface(obj, made.triangles, made.normals, made.uvs, shades)
    tools.set_material(obj, tools.style_material(job))
    tools.export_glb([obj], job.output(".glb"))

    data = {"name": job.name, "seed": job.seed, "twistDegrees": walls.TWIST_DEGREES,
            "turnDegrees": walls.TURN_DEGREES, "propSpots": made.spots}
    job.output(".json").write_text(json.dumps(data, indent=2) + "\n", encoding="utf-8",
                                   newline="\n")
    print(f"{len(made.spots)} places for props")


main()
