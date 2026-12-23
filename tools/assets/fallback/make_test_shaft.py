"""Makes the plain shaft section and ring for the engine test (T005).

    blender --background --factory-startup --python-exit-code 1 \
        --python tools/assets/fallback/make_test_shaft.py -- --out build/assets

These are not world assets, so they are not in manifest.json and nobody has reviewed them.
The game draws them in any world's colours. Real walls come from make_wall.py.
"""

import argparse
import math
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "lib"))
import asset_config  # noqa: E402
import blender_tools as tools  # noqa: E402

SIDES = 24  # The same as the panes, so a pane's rim follows the wall.
ROWS = 5
GROOVE_M = 0.08  # How far the gaps between blocks are cut back.
MARGIN_M = 0.06  # Width of the slope around each block.

RING_AROUND = 32
RING_ACROSS = 12
RING_TUBE_M = 0.1


def wall(style):
    """A closed tube whose inside is a grid of raised blocks."""
    choices = style["choices"]
    height, radius = choices["wallSectionHeightM"], style["sharedSizes"]["shaftRadiusM"]["value"]
    outer = radius + choices["wallThicknessM"]
    points, faces = [], []

    def spot(at_radius, angle, z):
        points.append((at_radius * math.cos(angle), at_radius * math.sin(angle), z))
        return len(points) - 1

    turn = 2 * math.pi / SIDES
    row = height / ROWS
    lean = MARGIN_M / radius
    levels = [r * row - height / 2 for r in range(ROWS + 1)]
    grid = [[spot(radius + GROOVE_M, i * turn, z) for i in range(SIDES)] for z in levels]
    shell = [[spot(outer, i * turn, z) for i in range(SIDES)] for z in (levels[0], levels[-1])]

    for i in range(SIDES):
        j = (i + 1) % SIDES
        for r in range(ROWS):
            # Anticlockwise as seen from the middle of the shaft.
            edge = [grid[r][j], grid[r][i], grid[r + 1][i], grid[r + 1][j]]
            low, high = levels[r] + MARGIN_M, levels[r + 1] - MARGIN_M
            left, right = i * turn + lean, (i + 1) * turn - lean
            face = [spot(radius, right, low), spot(radius, left, low),
                    spot(radius, left, high), spot(radius, right, high)]
            faces.append(face)
            faces += [[edge[k], edge[(k + 1) % 4], face[(k + 1) % 4], face[k]] for k in range(4)]
        faces.append([shell[0][i], shell[0][j], shell[1][j], shell[1][i]])
        faces.append([shell[0][j], shell[0][i], grid[0][i], grid[0][j]])
        faces.append([shell[1][i], shell[1][j], grid[-1][j], grid[-1][i]])
    return tools.mesh_object("test_wall", points, faces)


def ring(style):
    """A 768-triangle ring that stands in for a prop, which may have 800."""
    middle = style["choices"]["propMaxSizeM"] / 2 - RING_TUBE_M
    points, faces = [], []
    for i in range(RING_AROUND):
        a = 2 * math.pi * i / RING_AROUND
        for j in range(RING_ACROSS):
            b = 2 * math.pi * j / RING_ACROSS
            reach = middle + RING_TUBE_M * math.cos(b)
            points.append((reach * math.cos(a), reach * math.sin(a), RING_TUBE_M * math.sin(b)))
            i2, j2 = (i + 1) % RING_AROUND, (j + 1) % RING_ACROSS
            faces.append([i * RING_ACROSS + j, i2 * RING_ACROSS + j,
                          i2 * RING_ACROSS + j2, i * RING_ACROSS + j2])
    return tools.mesh_object("test_ring", points, faces, smooth=True)


def main():
    parser = argparse.ArgumentParser(prog=Path(__file__).name)
    parser.add_argument("--out", type=tools.folder, default=asset_config.REPO / "build" / "assets")
    out = parser.parse_args(tools.script_args()).out
    out.mkdir(parents=True, exist_ok=True)
    style, manifest = asset_config.load()
    asset_config.require_blender(manifest)
    for make, limit in ((wall, 1500), (ring, 800)):
        tools.clear_scene()
        obj = make(style)
        tools.finish(obj, centre=(0, 0, 0))
        if len(obj.data.polygons) > limit:
            sys.exit(f"ERROR: {obj.name}: {len(obj.data.polygons)} triangles, limit {limit}")
        tools.set_material(obj, tools.material(obj.name, "#808080"))
        tools.export_glb([obj], out / f"{obj.name}.glb")


main()
