"""World 1, Dawn Well: smooth rounded blocks, with small clouds, rings and pebbles."""

import blocks
from blocks import END_SHADES, Recipe  # noqa: F401

WALLS = {
    1: Recipe((4, 6, 7, 8, 9, 10), (8, 9, 10, 11, 12), 14, 1, 9, 11),  # Large and calm.
    2: Recipe((3, 4, 5, 6), (8, 10, 11, 12, 14), 16, 2, 8, 14),  # Tall.
    3: Recipe((4, 7, 8, 9, 10), (4, 5, 6, 7, 8), 16, 2, 10, 8),  # Wide and low.
    4: Recipe((3, 4, 8, 9), (3, 4, 7, 10, 11), 15, 2, 9, 11),  # Large beside small.
}


def wall(variant, seed, size):
    return blocks.section(blocks.layout(WALLS[variant], seed), size)


def ends(size):
    return blocks.section(blocks.plain_layout(), size)


def cloud(shape):
    v = shape.vary
    shape.stone((0.0, 0.03, 0.34), (v(0.27), v(0.13), v(0.31)), 4)
    shape.stone((-0.33, 0.02, 0.18), (v(0.24), v(0.13), v(0.22)), 4)
    shape.stone((0.33, 0.02, 0.2), (v(0.25), v(0.13), v(0.24)), 4)
    shape.stone((0.12, -0.04, 0.11), (v(0.2), v(0.1), v(0.14)), 4)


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


PROPS = {1: cloud, 2: rings, 3: pebbles}
