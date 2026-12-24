"""Writes and reads 8-bit grey PNG files in plain Python.

Blender can save images too, but it adds details of its own to the file. Here the same pixels
always give the same bytes.
"""

import struct
import zlib
from pathlib import Path

SIGNATURE = b"\x89PNG\r\n\x1a\n"


class PngError(Exception):
    """The file is missing, damaged or not 8-bit grey."""


def write_grey(path, rows):
    """rows: from the top down, each with one value from 0 to 255 for every pixel."""
    def chunk(kind, body):
        return (struct.pack(">I", len(body)) + kind + body
                + struct.pack(">I", zlib.crc32(kind + body)))
    header = struct.pack(">IIBBBBB", len(rows[0]), len(rows), 8, 0, 0, 0, 0)
    data = zlib.compress(b"".join(b"\0" + bytes(row) for row in rows), 9)
    Path(path).write_bytes(SIGNATURE + chunk(b"IHDR", header) + chunk(b"IDAT", data)
                           + chunk(b"IEND", b""))


def read_grey(path):
    """Returns the rows of pixels, or raises PngError with the reason."""
    try:
        raw = Path(path).read_bytes()
        if raw[:8] != SIGNATURE:
            raise PngError("not a PNG file")
        chunks, at = [], 8
        while at < len(raw):
            size, kind = struct.unpack_from(">I4s", raw, at)
            body = raw[at + 8:at + 8 + size]
            if zlib.crc32(kind + body) != struct.unpack_from(">I", raw, at + 8 + size)[0]:
                raise PngError(f"damaged {kind.decode('latin-1')} part")
            chunks.append((kind, body))
            at += 12 + size
        width, height, depth, colour, _, _, interlaced = struct.unpack(">IIBBBBB", chunks[0][1])
        if (depth, colour, interlaced) != (8, 0, 0):
            raise PngError("must be 8-bit grey, without interlacing")
        if any(kind not in (b"IHDR", b"IDAT", b"IEND") for kind, _ in chunks):
            raise PngError("has parts that can change how it looks")
        data = zlib.decompress(b"".join(body for kind, body in chunks if kind == b"IDAT"))
        if len(data) != height * (width + 1):
            raise PngError("has the wrong number of pixels")
        return _unfilter(data, width)
    except PngError:
        raise
    except Exception as error:  # Damage can show up as almost any error.
        raise PngError(f"not a readable PNG file: {error!r}") from None


def _unfilter(data, width):
    rows, above = [], [0] * width
    for start in range(0, len(data), width + 1):
        kind, row = data[start], list(data[start + 1:start + 1 + width])
        if kind > 4:
            raise PngError(f"unknown row filter {kind}")
        for x in range(width if kind else 0):
            left, corner = (row[x - 1], above[x - 1]) if x else (0, 0)
            up = above[x]
            if kind == 4:
                guess = left + up - corner
                near = min((left, up, corner), key=lambda v: abs(guess - v))
            else:
                near = (0, left, up, (left + up) // 2)[kind]
            row[x] = (row[x] + near) & 255
        rows.append(row)
        above = row
    return rows
