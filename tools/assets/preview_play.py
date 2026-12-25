"""Draws the door, its button, the rods and the power-ups as the game's camera sees them.

    blender --background --factory-startup --python-exit-code 1 \
        --python tools/assets/preview_play.py -- --worlds w05 w13 --out build/previews

Writes play_<world>.png: a row for each of --distances, and in it five phone screens: the closed
door with its button 3 m above it, the door 1 s after a hit, the rods, the rods at their widest
swing, and the three power-ups with a gem. The button is always at the row's distance.

The light and the glass are those of the game, and the background is that of preview_gems.py: the
ground colours and lights of the open world, not its kit. Nothing in lib/render draws the
mechanical parts yet. This moves them the way docs/assets.md asks for.
"""

import argparse
import math
import sys
from pathlib import Path

import bpy
import numpy as np
from mathutils import Matrix

sys.path[:0] = [str(Path(__file__).resolve().parent), str(Path(__file__).resolve().parent / "lib")]
import asset_config  # noqa: E402
import blender_tools as tools  # noqa: E402
import preview  # noqa: E402
import preview_gems  # noqa: E402

WIDE, HIGH = 540, 1170  # Half of the phone screen of preview_gems.py.
DOOR_BELOW_M = 3.0
ROD_TURN = 20  # Degrees, so that no rod lies along an edge of the screen.
GAP = 8


def load(folder, name, style):
    """The objects of a mechanical model by name, in the light of the game."""
    result = {}
    for obj in preview.add_asset(preview_gems.find(folder, name))[0]:
        own = asset_config.material_values(style, name, obj.name)
        tools.set_material(obj, preview.round_glass(style, own) if own["opacity"] < 1
                           else preview_gems.matte(own["colour"]))
        result[obj.name] = obj
    return result


def picture(args, style, world, distance, fill, folder):
    tools.clear_scene()
    preview.set_up_render(args.samples, see_through=True)
    preview_gems.add_camera(style)
    preview_gems.background(style, world, distance + preview_gems.GROUND_BEHIND_M, 20)
    fill(distance)
    path = folder / "part.png"
    preview.render(path, (WIDE, HIGH))
    image = bpy.data.images.load(str(path))
    image.colorspace_settings.name = "Non-Color"
    values = np.array(image.pixels[:]).reshape(HIGH, WIDE, -1)
    bpy.data.images.remove(image)
    return np.round(values[::-1, :, :3] * 255).astype(np.uint8)


def main():
    parser = argparse.ArgumentParser(prog="preview_play.py")
    parser.add_argument("--worlds", nargs="+", choices=asset_config.WORLDS,
                        default=["w05", "w13"])
    parser.add_argument("--distances", type=float, nargs="+", default=[4, 10, 20])
    parser.add_argument("--samples", type=int, default=16)
    parser.add_argument("--dir", type=tools.folder, default=asset_config.REPO / "build" / "assets")
    parser.add_argument("--out", type=tools.folder,
                        default=asset_config.REPO / "build" / "previews")
    args = parser.parse_args(tools.script_args())
    style, manifest = asset_config.load()
    asset_config.require_blender(manifest)
    balance = asset_config.load_balance()[0]
    args.out.mkdir(parents=True, exist_ok=True)

    def door(slide):
        def fill(distance):
            for name, half in load(args.dir, "mech_door_01", style).items():
                half.location = (slide if name == "half_right" else -slide, 0,
                                 -distance - DOOR_BELOW_M)
            if not slide:
                for part in load(args.dir, "mech_button_01", style).values():
                    part.location = (0.7, 0.9, -distance)
        return fill

    def rods(swing):
        def fill(distance):
            for number, rod in enumerate(load(args.dir, "mech_rods_01", style).values()):
                # The rules turn towards +z, which is Blender's -y.
                turn = -math.radians(ROD_TURN)
                rod.location = Matrix.Rotation(turn, 3, "Z") @ rod.location
                rod.location.z = -distance
                rod.rotation_mode = "XYZ"
                rod.rotation_euler = (0, 0, turn - math.radians(swing))
        return fill

    def things(distance):
        names = [*preview_gems.POWER_UPS, "gem_star_whole"]
        for number, name in enumerate(names):
            place = Matrix.Translation(((number % 2 - 0.5) * 1.3, (0.5 - number // 2) * 1.5,
                                        -distance))
            preview_gems.put(preview_gems.load(args.dir, name, style, None), place)

    open_gap = balance["physics"]["cameraRadius"]
    scenes = [door(0), door(open_gap), rods(0), rods(balance["rods"]["swingDegrees"]), things]
    for name in args.worlds:
        world = style["openWorlds"]["worlds"][name]
        rows = []
        for distance in args.distances:
            images = [picture(args, style, world, distance, fill, args.out) for fill in scenes]
            row = np.full((HIGH, (WIDE + GAP) * len(images) - GAP, 3), 24, np.uint8)
            for i, image in enumerate(images):
                row[:, i * (WIDE + GAP):i * (WIDE + GAP) + WIDE] = image
            rows.append(row)
        preview_gems.stack(rows, args.out / f"play_{name}.png", GAP)
    (args.out / "part.png").unlink()


if __name__ == "__main__":
    main()
