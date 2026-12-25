"""Draws panes side by side as the game's camera sees them, to judge whether they can be told apart.

    blender --background --factory-startup --python-exit-code 1 \
        --python tools/assets/preview_panes.py -- glass_flat_whole glass_heart_whole --world w12
    blender --background --factory-startup --python-exit-code 1 \
        --python tools/assets/preview_panes.py -- glass_iris_whole glass_iris_whole:0.9 \
        glass_iris_break_02:0.9 --hit 1.2 0.3 --name iris

Writes panes_<name>.png: a row for each of --distances, and in it one phone screen for each pane, in
the order given. `:0.9` opens an iris pane by that many metres, whole or broken. --hit takes the
shards out of the broken panes that a hit at this x and z releases, in the coordinates of the game.

The light and the glass are those of the game. The background is that of preview_gems.py: the ground
colours and lights of the open world, not its kit.
"""

import argparse
import math
import sys
from pathlib import Path

import numpy as np

sys.path[:0] = [str(Path(__file__).resolve().parent), str(Path(__file__).resolve().parent / "lib")]
import asset_config  # noqa: E402
import blender_tools as tools  # noqa: E402
import glb  # noqa: E402
import preview  # noqa: E402
import preview_gems  # noqa: E402
import preview_play  # noqa: E402
import shards  # noqa: E402

BLADES = shards.BLADES["iris"]


def blade_shift(blade, opening):
    """How far a blade of an open iris pane is from its closed place, in Blender's x and y.

    From the table in docs/assets.md, "Iris, moving". Angles there go towards +z, Blender's -y.
    """
    way = math.radians((blade + 0.5) * 360 / BLADES + 90)
    far = opening / math.cos(math.pi / BLADES)
    return far * math.cos(way), -far * math.sin(way)


def blade_of(obj, pane):
    """The blade that an object of an iris pane is, or that it lies in."""
    if obj.name.startswith("blade_"):
        return int(obj.name.split("_")[1].split(".")[0])
    return shards.blade_at(obj.location, pane)


def fallen(folder, name, opening, hit, pane):
    """Names of the shards that a hit releases, where the blades are at this opening."""
    pieces = shards.from_data(glb.strict_json((folder / f"{name}.json").read_text("utf-8")))
    hit = hit[0], -hit[1]

    def distance(shard):
        shift = blade_shift(shards.blade_at(shard.centre, pane), opening) if opening else (0, 0)
        return shards.distance_to(shard.outline, (hit[0] - shift[0], hit[1] - shift[1]))
    radius = asset_config.load_balance()[0]["physics"]["breakRadius"]
    standing = {s.id for s in pieces if distance(s) > radius}
    return {shards.object_name(s.id) for s in pieces} - {
        shards.object_name(i) for i in shards._held(pieces, standing)}


def main():
    parser = argparse.ArgumentParser(prog="preview_panes.py")
    parser.add_argument("panes", nargs="+", metavar="name[:opening]")
    parser.add_argument("--world", choices=asset_config.WORLDS, default="w12")
    parser.add_argument("--distances", type=float, nargs="+", default=[4, 10, 20])
    parser.add_argument("--hit", type=float, nargs=2, metavar=("X", "Z"))
    parser.add_argument("--name", help="of the picture, default the world")
    parser.add_argument("--samples", type=int, default=16)
    parser.add_argument("--dir", type=tools.folder, default=asset_config.REPO / "build" / "assets")
    parser.add_argument("--out", type=tools.folder,
                        default=asset_config.REPO / "build" / "previews")
    args = parser.parse_args(tools.script_args())
    style, manifest = asset_config.load()
    asset_config.require_blender(manifest)
    args.out.mkdir(parents=True, exist_ok=True)

    def show(entry):
        name, _, opening = entry.partition(":")
        opening = float(opening or 0)
        path = preview_gems.find(args.dir, name)
        pane = shards.pane_settings(style, name.split("_")[1])
        if opening and not pane.blades:
            parser.error(f"{name} has no blades to open")

        def fill(distance):
            objects, _ = preview.add_asset(path)
            gone = (fallen(path.parent, name, opening, args.hit, pane)
                    if args.hit and "_break_" in name else ())
            preview.draw_as_game(objects, style, asset_config.material_values(style, name))
            for obj in objects:
                if obj.name in gone:
                    obj.hide_render = True
                x, y = blade_shift(blade_of(obj, pane), opening) if opening else (0, 0)
                obj.location = obj.location.x + x, obj.location.y + y, -distance
        return fill

    world, gap = style["openWorlds"]["worlds"][args.world], preview_play.GAP
    wide, high, rows = preview_play.WIDE, preview_play.HIGH, []
    for distance in args.distances:
        row = np.full((high, (wide + gap) * len(args.panes) - gap, 3), 24, np.uint8)
        for i, entry in enumerate(args.panes):
            row[:, i * (wide + gap):i * (wide + gap) + wide] = preview_play.picture(
                args, style, world, distance, show(entry), args.out)
        rows.append(row)
    preview_gems.stack(rows, args.out / f"panes_{args.name or args.world}.png", gap)
    (args.out / "part.png").unlink()


if __name__ == "__main__":
    main()
