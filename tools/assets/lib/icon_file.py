"""Writes menu icons, for make_icon.py and the script of the same name in fallback/."""

import sys

import blender_tools as tools
import icons
import png


def main(script, drawings):
    """drawings: a function for each --type, which draws on an icons.Drawing."""
    def add_args(parser):
        parser.add_argument("--type", required=True, choices=[*drawings, "all"])
    if tools.script_args()[:2] == ["--type", "all"]:
        own = sys.argv.index("--") + 2
        for kind in drawings:
            sys.argv[own] = kind
            _write(tools.start(script, add_args), drawings[kind])
        return
    job = tools.start(script, add_args)
    _write(job, drawings[job.args.type])


def _write(job, drawing):
    choices, path = job.style["choices"], job.output(".png")
    alpha = icons.draw(drawing, choices["uiIconPx"], choices["uiIconLinePx"])
    png.write_colour(path, icons.picture(alpha, choices["uiIconColour"]))
    print(f"Wrote {path}")
