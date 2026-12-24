"""Reads pictures that only Blender can read, such as WebP."""

import bpy
import numpy as np


def lightness(path):
    """OKLCH light of every pixel of a picture, as rows from the top down."""
    image = bpy.data.images.load(str(path), check_existing=False)
    try:
        width, height = image.size
        if not width or not height:
            raise ValueError("cannot be read as a picture")
        image.colorspace_settings.name = "Non-Color"
        values = np.empty(width * height * 4, dtype=np.float32)
        image.pixels.foreach_get(values)
    finally:
        bpy.data.images.remove(image)
    rgb = values.reshape(height, width, 4)[::-1, :, :3].astype(np.float64)
    linear = np.where(rgb <= 0.04045, rgb / 12.92, ((rgb + 0.055) / 1.055) ** 2.4)
    # einsum: the matrix product of numpy on a Mac warns of errors that did not happen.
    cones = np.einsum("yxc,ck->yxk", linear, np.array([[0.4122214708, 0.2119034982, 0.0883024619],
                               [0.5363325363, 0.6806995451, 0.2817188376],
                               [0.0514459929, 0.1073969566, 0.6299787005]]))
    return np.einsum("yxk,k->yx", np.cbrt(cones),
                     np.array([0.2104542553, 0.7936177850, -0.0040720468]))
