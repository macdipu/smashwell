"""Makes one part of an open kit: the far ground, a landmark, the frame, a prop or the picture of
Home. The shapes of a world are in lib/kits/<world>.py, and the shared tools in lib/kit.py.

    blender --background --factory-startup --python-exit-code 1 \
        --python tools/assets/make_kit.py -- --world w02 --part mark --number 1 --out build/assets

--all makes every part of the world that its module has, in one run of Blender.
"""

import argparse
import importlib
import random
import sys
from pathlib import Path

sys.path[:0] = [str(Path(__file__).resolve().parent), str(Path(__file__).resolve().parent / "lib")]
import asset_config  # noqa: E402
import blender_tools as tools  # noqa: E402
import kit  # noqa: E402


def builder(world, part, number):
    """The function that makes this part, from the module of the world."""
    module = importlib.import_module(f"kits.{world}")
    if part in ("mark", "thing"):
        return (module.LANDMARKS if part == "mark" else module.PROPS)[number - 1]
    return getattr(module, part.upper())


def export(job, model):
    model = kit.seen_from_above(model)
    faults = kit.problems(model)
    if faults:
        sys.exit(f"ERROR: {job.name}: {'; '.join(faults)}")
    obj = tools.mesh_object(job.name, model.points, model.triangles, smooth=True)
    tools.set_material(obj, tools.style_material(job))
    obj.data.normals_split_custom_set(model.normals)
    layer = obj.data.color_attributes.new("Kit", "FLOAT_COLOR", "CORNER")
    for loop, colour in zip(layer.data, model.colours(), strict=True):
        loop.color = colour
    obj.data.color_attributes.active_color = layer
    obj.data.color_attributes.render_color_index = 0
    obj.data.update()
    tools.export_glb([obj], job.output(".glb"))


def add_args(parser):
    parser.add_argument("--world", choices=asset_config.WORLDS, required=True)
    parser.add_argument("--part", choices=list(asset_config.KIT_PARTS), required=True)
    parser.add_argument("--number", type=int, required=True)


def make(job):
    build = builder(job.args.world, job.args.part, job.args.number)
    if job.args.part == "home":
        build(job)
    else:
        export(job, build(job.random))


def main():
    if "--all" not in sys.argv:
        make(tools.start(__file__, add_args))
        return
    parser = argparse.ArgumentParser(prog="make_kit.py")
    parser.add_argument("--world", choices=asset_config.WORLDS, required=True)
    parser.add_argument("--all", action="store_true")
    parser.add_argument("--parts", nargs="+", choices=list(asset_config.KIT_PARTS),
                        default=list(asset_config.KIT_PARTS))
    parser.add_argument("--out", type=tools.folder, default=asset_config.REPO / "build" / "assets")
    args = parser.parse_args(tools.script_args())
    style, manifest = asset_config.load()
    asset_config.require_blender(manifest)
    args.out.mkdir(parents=True, exist_ok=True)
    for entry in manifest["assets"]:
        name = asset_config.KIT_NAME.fullmatch(entry["name"])
        if not name or name[1] != args.world or name[2] not in args.parts:
            continue
        tools.clear_scene()
        own = argparse.Namespace(world=name[1], part=name[2], number=int(name[3]))
        make(tools.Job(entry["name"], own, style, entry["seed"], random.Random(entry["seed"]),
                       args.out))


if __name__ == "__main__":
    main()
