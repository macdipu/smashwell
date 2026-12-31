"""Makes one part of a land of the turned world: a model or the list of facts.

    blender --background --factory-startup --python-exit-code 1 \
        --python tools/assets/make_land.py -- --world w01 --part piece_01 --out build/assets

--part all makes everything of the world at once, each with its own seed from manifest.json.

The shapes of a world are in lib/lands/<world>.py and what they are built from in
lib/land_shapes.py. "Land of the turned world" in docs/assets.md has the limits.
"""

import importlib
import json
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent / "lib"))
import blender_tools as tools  # noqa: E402
import glb  # noqa: E402
import land_facts  # noqa: E402
import lands  # noqa: E402
from land_shapes import Land  # noqa: E402


def make(job, module):
    part = job.args.part
    if part == lands.FACTS:
        path = job.output(".json")
        text = json.dumps(land_facts.facts(job.style, job.args.world, module), indent=1) + "\n"
        path.write_text(text, encoding="utf-8", newline="\n")
        print(f"Wrote {path}")
        return
    land = Land(job.random)
    module.PARTS[part](land)
    obj = land.build(job.name, **module.SHADOW[part.split("_")[0]])
    tools.set_material(obj, tools.style_material(job))
    tools.export_glb([obj], job.output(".glb"))
    glb.pack_colours(job.output(".glb"))


def add_args(parser):
    parser.add_argument("--world", required=True, choices=list(lands.LANDS))
    parser.add_argument("--part", required=True)


def main():
    own = tools.script_args()
    world = own[own.index("--world") + 1] if "--world" in own[:-1] else ""
    parts = [*lands.models(world), lands.FACTS] if world in lands.LANDS and "all" in own else [None]
    for part in parts:
        if part:
            sys.argv[sys.argv.index("--") + 1:] = [part if a == "all" else a for a in own]
        job = tools.start(__file__, add_args)
        make(job, importlib.import_module(f"lands.{job.args.world}"))


main()
