"""Makes the glass panes: flat, gap, rotating, thick, frosted, iris, linked and Heart ones.

    blender --background --factory-startup --python-exit-code 1 \
        --python tools/assets/make_pane.py -- --type flat --state whole --out build/assets
    blender --background --factory-startup --python-exit-code 1 \
        --python tools/assets/make_pane.py -- --type gap --state break --pattern 1

A broken pane is one GLB with an object for each shard, plus a JSON file for the game rules.
The cutting, the shapes and the JSON format are in lib/shards.py. All shards share one plain
glass material, because the game draws the colour and the white edges itself.
"""

import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent / "lib"))
import asset_config  # noqa: E402
import blender_tools as tools  # noqa: E402
import shards  # noqa: E402


def whole(job, pane):
    """Only its top and bevel, and the side of an opening: all that the game ever sees of it.

    An iris pane is one object for each blade, all with their origin in the middle of the pane.
    """
    parts = [(job.name, shards.whole_pane(pane), shards.whole_pane_shell(pane))]
    if pane.blades:
        parts = [(shards.blade_name(blade), shape, shards.blade_shell(pane, blade))
                 for blade, shape in enumerate(shards.whole_blades(pane))]
    objects = []
    for name, shape, (points, faces) in parts:
        obj = tools.mesh_object(name, *shape)
        tools.finish(obj, centre=(0, 0, 0), shell=(
            points, [(f[0], *f[i:i + 2]) for f in faces for i in range(1, len(f) - 1)]))
        objects.append(obj)
    return objects


def broken(job, pane):
    """Each shard's origin is the centre in the JSON, so the game can place and spin it."""
    pieces = shards.cut_pane(pane, job.seed, job.args.pattern)
    objects = []
    for shard in pieces:
        obj = tools.mesh_object(shards.object_name(shard.id), *shards.shard_prism(shard, pane))
        tools.finish(obj, centre=(0, 0, 0))
        obj.location = (*shard.centre, 0)
        objects.append(obj)
    data = shards.to_data(pieces, pane, job.name, job.args.type, job.args.pattern, job.seed)
    path = job.output(".json")
    path.write_text(shards.to_json_text(data), encoding="utf-8", newline="\n")
    print(f"Wrote {path}: {len(pieces)} shards")
    return objects


def add_args(parser):
    parser.add_argument("--type", required=True, choices=asset_config.PANES)
    parser.add_argument("--state", required=True, choices=("whole", "break"))
    parser.add_argument("--pattern", type=int, choices=sorted(shards.PATTERNS))


def main():
    job = tools.start(__file__, add_args)
    try:
        pane = shards.pane_settings(job.style, job.args.type)
        objects = (whole if job.args.state == "whole" else broken)(job, pane)
    except shards.ShardError as error:
        sys.exit(f"ERROR: {job.name}: {error}")
    glass = tools.style_material(job)
    for obj in objects:
        tools.set_material(obj, glass)
    tools.export_glb(objects, job.output(".glb"))


main()
