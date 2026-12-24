"""Writes and reads 8-bit PNG files, in grey or in colour, in plain Python.

Blender can save images too, but it adds details of its own to the file. Here the same pixels
always give the same bytes.
"""

import struct
import zlib
from pathlib import Path

SIGNATURE = b"\x89PNG\r\n\x1a\n"
KINDS = {0: ("grey", 1), 2: ("red, green and blue", 3), 6: ("red, green, blue and alpha", 4)}


class PngError(Exception):
    """The file is missing, damaged or not the wanted kind."""


def _write(path, width, rows, kind):
    """rows: the bytes of each row, from the top down."""
    def chunk(name, body):
        return (struct.pack(">I", len(body)) + name + body
                + struct.pack(">I", zlib.crc32(name + body)))
    header = struct.pack(">IIBBBBB", width, len(rows), 8, kind, 0, 0, 0)
    data = zlib.compress(b"".join(b"\0" + bytes(row) for row in rows), 9)
    Path(path).write_bytes(SIGNATURE + chunk(b"IHDR", header) + chunk(b"IDAT", data)
                           + chunk(b"IEND", b""))


def write_grey(path, rows):
    """rows: from the top down, each with one value from 0 to 255 for every pixel."""
    _write(path, len(rows[0]), rows, 0)


def write_colour(path, pixels):
    """pixels: a numpy array of rows from the top down, with red, green, blue and maybe alpha."""
    _write(path, pixels.shape[1], [row.tobytes() for row in pixels], {3: 2, 4: 6}[pixels.shape[2]])


def read_grey(path):
    """Returns the rows of pixels, or raises PngError with the reason."""
    return _read(path, 0)


def read_colour(path, alpha=False):
    """The same for a picture in colour. Each pixel is 3 values in its row, or 4 with alpha."""
    return _read(path, 6 if alpha else 2)


def _read(path, wanted):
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
        if (depth, colour, interlaced) != (8, wanted, 0):
            raise PngError(f"must be 8-bit {KINDS[wanted][0]}, without interlacing")
        if any(kind not in (b"IHDR", b"IDAT", b"IEND") for kind, _ in chunks):
            raise PngError("has parts that can change how it looks")
        data = zlib.decompress(b"".join(body for kind, body in chunks if kind == b"IDAT"))
        size = KINDS[wanted][1]
        if len(data) != height * (width * size + 1):
            raise PngError("has the wrong number of pixels")
        return _unfilter(data, width * size, size)
    except PngError:
        raise
    except Exception as error:  # Damage can show up as almost any error.
        raise PngError(f"not a readable PNG file: {error!r}") from None


def _unfilter(data, width, size=1):
    """width is the number of values in a row, and size how many belong to one pixel."""
    rows, above = [], [0] * width
    for start in range(0, len(data), width + 1):
        kind, row = data[start], list(data[start + 1:start + 1 + width])
        if kind > 4:
            raise PngError(f"unknown row filter {kind}")
        for x in range(width if kind else 0):
            left, corner = (row[x - size], above[x - size]) if x >= size else (0, 0)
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
