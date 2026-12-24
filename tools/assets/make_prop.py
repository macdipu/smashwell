"""Makes the background props. Only those of world 1 are written so far: 1 cloud, 2 rings, 3 pebbles.

    blender --background --factory-startup --python-exit-code 1 \
        --python tools/assets/make_prop.py -- --world w01 --prop 1 --out build/assets

A prop stands in a niche of the wall, behind the shaft radius, where no ball reaches it. Its
centre point is the middle of its base, and its front is Blender's -Y, which is +z in the game.
make_wall.py lists the places. A prop fits in PROP_BOX_M of lib/walls.py.
"""

import math
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent / "lib"))
import asset_config  # noqa: E402
import blender_tools as tools  # noqa: E402
import shadow  # noqa: E402

LIMIT = 720
FLOOR_M = 1.5  # A floor this wide under a prop gives shadow to its lower parts.


class Shape:
    def __init__(self, rng):
        self.points, self.faces, self.random = [], [], rng

    def vary(self, value, share=0.05):
        return value * self.random.uniform(1 - share, 1 + share)

    def stone(self, middle, radii, squares=3, turn=0.0):
        """A squashed ball, cut flat where it would go under the ground."""
        steps = [math.tan(math.pi / 4 * (2 * i / squares - 1)) for i in range(squares + 1)]
        index = {}

        def point(side, sign, i, j):
            cube = [0, 0, 0]
            cube[side] = sign * squares
            cube[(side + 1) % 3], cube[(side + 2) % 3] = 2 * i - squares, 2 * j - squares
            if tuple(cube) not in index:
                place = [0, 0, 0]
                place[side], place[(side + 1) % 3], place[(side + 2) % 3] = sign, steps[i], steps[j]
                x, y, z = (r * v / math.hypot(*place) for r, v in zip(radii, place))
                index[tuple(cube)] = len(self.points)
                self.points.append((middle[0] + x * math.cos(turn) - y * math.sin(turn),
                                    middle[1] + x * math.sin(turn) + y * math.cos(turn),
                                    max(0.0, middle[2] + z)))
            return index[tuple(cube)]

        for side in range(3):
            for sign in (1, -1):
                for i in range(squares):
                    for j in range(squares):
                        corners = [(i, j), (i + 1, j), (i + 1, j + 1), (i, j + 1)][::sign]
                        self.faces.append([point(side, sign, *c) for c in corners])

    def ring(self, x, y, reach, tube, lean, around, across):
        """A ring standing on the ground at (x, y), its top leaning back by `lean` degrees."""
        first, tilt = len(self.points), math.radians(lean)
        for i in range(around):
            a = math.tau * i / around
            for j in range(across):
                b = math.tau * j / across
                far, out = reach + tube * math.cos(b), tube * math.sin(b)
                up = far * math.sin(a)
                self.points.append((x + far * math.cos(a),
                                    y + up * math.sin(tilt) - out * math.cos(tilt),
                                    up * math.cos(tilt) + out * math.sin(tilt)))
        lowest = min(p[2] for p in self.points[first:])
        self.points[first:] = [(px, py, pz - lowest) for px, py, pz in self.points[first:]]
        for i in range(around):
            for j in range(across):
                i2, j2 = (i + 1) % around, (j + 1) % across
                self.faces.append([first + i * across + j, first + i2 * across + j,
                                   first + i2 * across + j2, first + i * across + j2])


def cloud(shape):
    v = shape.vary
    shape.stone((0.0, 0.03, 0.34), (v(0.27), v(0.13), v(0.31)), 4)
    shape.stone((-0.33, 0.02, 0.18), (v(0.24), v(0.13), v(0.22)), 4)
    shape.stone((0.33, 0.02, 0.2), (v(0.25), v(0.13), v(0.24)), 4)
    shape.stone((0.12, -0.04, 0.11), (v(0.2), v(0.1), v(0.14)), 3)


def rings(shape):
    v = shape.vary
    shape.ring(-0.2, 0.05, v(0.27), v(0.065), v(10), 24, 8)
    shape.ring(0.36, -0.01, v(0.155), v(0.05), v(14), 20, 7)


def pebbles(shape):
    v, turn = shape.vary, lambda: shape.random.uniform(-0.2, 0.2)
    shape.stone((-0.14, 0.02, 0.14), (v(0.32), v(0.145), v(0.15)), 4, turn=turn())
    shape.stone((-0.1, 0.02, 0.38), (v(0.23), v(0.13), v(0.115)), 4, turn=turn())
    shape.stone((-0.15, 0.02, 0.56), (v(0.14), v(0.1), v(0.08)), turn=turn())
    shape.stone((0.36, 0.0, 0.11), (v(0.2), v(0.135), v(0.125)), 4, turn=turn())


PROPS = {("w01", 1): cloud, ("w01", 2): rings, ("w01", 3): pebbles}


def add_args(parser):
    parser.add_argument("--world", required=True, choices=asset_config.WORLDS)
    parser.add_argument("--prop", required=True, type=int, choices=(1, 2, 3))


def main():
    job = tools.start(__file__, add_args)
    make = PROPS.get((job.args.world, job.args.prop))
    if make is None:
        sys.exit(f"ERROR: {job.name}: make_prop.py cannot make this prop yet")
    shape = Shape(job.random)
    make(shape)
    low, high = ([pick(p[axis] for p in shape.points) for axis in range(2)] for pick in (min, max))
    obj = tools.mesh_object(job.name, shape.points, shape.faces, smooth=True)
    tools.finish(obj, centre=((low[0] + high[0]) / 2, (low[1] + high[1]) / 2, 0))
    if len(obj.data.polygons) > LIMIT:
        sys.exit(f"ERROR: {job.name}: {len(obj.data.polygons)} triangles, limit {LIMIT}")
    points, triangles = tools.points_and_triangles(obj)
    around = [(x, y, -0.01) for x, y in ((-FLOOR_M, -FLOOR_M), (FLOOR_M, -FLOOR_M),
                                         (FLOOR_M, FLOOR_M), (-FLOOR_M, FLOOR_M))]
    tools.set_shades(obj, shadow.bake(points, triangles, tools.triangle_normals(obj),
                                      around=[(around, [(0, 1, 2), (0, 2, 3)])]))
    tools.set_material(obj, tools.style_material(job))
    tools.export_glb([obj], job.output(".glb"))


main()
