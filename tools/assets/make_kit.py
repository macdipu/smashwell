"""Makes one part of the kit of an open world: a model, the picture of Home or the list of facts.

    blender --background --factory-startup --python-exit-code 1 \
        --python tools/assets/make_kit.py -- --world w02 --part mark_01 --out build/assets

--part all makes everything of the world at once, each with its own seed from manifest.json.

The shapes of a world are in lib/kits/<world>.py and what they are built from in
lib/kit_shapes.py. "Kit of an open world" in docs/assets.md has the limits and the meaning of the
corner colours, "Adding a world" the steps for the next one.
"""

import importlib
import json
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent / "lib"))
import asset_config  # noqa: E402
import blender_tools as tools  # noqa: E402
import kit_home  # noqa: E402
import kits  # noqa: E402
from kit_shapes import Shape  # noqa: E402


def facts(world, module):
    """What the renderer has to know about a kit besides its models."""
    marks, things = kits.KITS[world]
    return {"landmarks": marks, "props": things, "goesOn": module.GOES_ON, "halos": module.HALOS}


def make(job, module):
    part = job.args.part
    if part == kits.FACTS:
        path = job.output(".json")
        text = json.dumps(facts(job.args.world, module), indent=1) + "\n"
        path.write_text(text, encoding="utf-8", newline="\n")
        print(f"Wrote {path}")
    elif part == kits.HOME:
        kit_home.make(job, module)
    else:
        shape = Shape(job.random)
        module.PARTS[part](shape)
        obj = shape.build(job.name, reach=module.SHADOW_M.get(part, 0.75))
        tools.set_material(obj, tools.style_material(job))
        tools.export_glb([obj], job.output(".glb"))


def add_args(parser):
    parser.add_argument("--world", required=True, choices=list(kits.KITS))
    parser.add_argument("--part", required=True)


def main():
    own = tools.script_args()
    world = own[own.index("--world") + 1] if "--world" in own[:-1] else ""
    if world in kits.KITS and "all" in own:
        parts = [*kits.models(world), kits.HOME, kits.FACTS]
    else:
        parts = [None]
    for part in parts:
        if part:
            sys.argv[sys.argv.index("--") + 1:] = [part if a == "all" else a for a in own]
        job = tools.start(__file__, add_args)
        make(job, importlib.import_module(f"kits.{job.args.world}"))


main()
