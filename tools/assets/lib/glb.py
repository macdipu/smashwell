"""Reads the meshes and materials of a GLB file in plain Python.

This does not use Blender's importer, so checks see exactly what the game will.
GLB axes: +Y up, metres.
"""

import json
import math
import struct
from dataclasses import dataclass, field
from pathlib import Path

_FORMATS = {5120: "b", 5121: "B", 5122: "h", 5123: "H", 5125: "I", 5126: "f"}
_COUNTS = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}


class GlbError(Exception):
    """The file is missing or cannot be read."""


@dataclass
class Part:
    """One object. Points are in its own space, before `node` moves it."""
    name: str
    node: dict
    top_level: bool
    points: list = field(default_factory=list)
    normals: list = field(default_factory=list)
    uvs: list = field(default_factory=list)  # Texture positions. Only 32-bit ones are read.
    colours: list = field(default_factory=list)  # Red, green, blue and alpha, from 0 to 1.
    triangles: list = field(default_factory=list)
    materials: set = field(default_factory=set)  # Indexes, None for no material.

    @property
    def position(self):
        return tuple(self.node.get("translation", (0.0, 0.0, 0.0)))


@dataclass
class Model:
    parts: list
    materials: list  # The file's own material entries.
    data: dict  # The whole JSON part of the file.


def read(path):
    """Reads a file, or raises GlbError with the reason, whatever is wrong with it.

    A model that is returned has only finite numbers, whole triangles that use existing
    points, and materials that exist. Values that are missing are left for check.py.
    """
    path = Path(path)
    if not path.is_file():
        raise GlbError("file is missing")
    try:
        return _parse(path.read_bytes())
    except GlbError as error:
        raise GlbError(f"not a readable GLB file: {error}") from None
    except Exception as error:  # Damage can show up as almost any error. None may stop a run.
        raise GlbError(f"not a readable GLB file: {error!r}") from None


def strict_json(text):
    """Reads JSON, but refuses NaN, infinity and repeated keys, which Python would accept."""
    def number(value):
        result = float(value)
        if not math.isfinite(result):
            raise GlbError(f"{value} is not a finite number")
        return result

    def unique(pairs):
        result = {}
        for key, value in pairs:
            if key in result:
                raise GlbError(f"key {key!r} is repeated")
            result[key] = value
        return result
    return json.loads(text, parse_float=number, parse_constant=number, object_pairs_hook=unique)


def _item(items, index, what):
    """Python would count a negative index from the end of the list, so check it first."""
    if type(index) is not int or not 0 <= index < len(items):
        raise GlbError(f"{what} {index!r} does not exist")
    return items[index]


def _size(value, what):
    if type(value) is not int or value < 0:
        raise GlbError(f"{what} is {value!r}")
    return value


def _chunks(raw):
    magic, version, length = struct.unpack_from("<4sII", raw)
    if magic != b"glTF" or version != 2:
        raise GlbError("bad header")
    if length != len(raw):
        raise GlbError(f"the file has {len(raw)} bytes, but should have {length}")
    chunks, at = {}, 12
    while at < length:
        size, kind = struct.unpack_from("<I4s", raw, at)
        if at + 8 + size > length:
            raise GlbError("the file ends too early")
        chunks.setdefault(kind, raw[at + 8:at + 8 + size])
        at += 8 + size
    if b"JSON" not in chunks:
        raise GlbError("the file has no JSON part")
    return chunks


def _values(data, binary, number):
    """All values of one accessor, as a list of tuples."""
    accessor = data["accessors"][number]
    what = f"accessor {number}"
    if "sparse" in accessor:
        raise GlbError(f"{what} is sparse, which is not supported")
    view = _item(data["bufferViews"], accessor["bufferView"], f"{what}: buffer view")
    if view["buffer"] != 0 or "uri" in data["buffers"][0]:
        raise GlbError(f"{what} is stored outside the file")
    layout = struct.Struct("<" + _FORMATS[accessor["componentType"]] * _COUNTS[accessor["type"]])
    count = _size(accessor["count"], f"{what}: count")
    inside = _size(accessor.get("byteOffset", 0), f"{what}: offset")
    start = _size(view.get("byteOffset", 0), f"{what}: view offset")
    length = _size(view["byteLength"], f"{what}: view length")
    stride = _size(view.get("byteStride", layout.size), f"{what}: stride")
    if stride < layout.size:
        raise GlbError(f"{what}: stride is {stride}, but one value is {layout.size}")
    if start + length > len(binary) or (
            count and inside + stride * (count - 1) + layout.size > length):
        raise GlbError(f"{what} reaches past the end of its data")
    values = [layout.unpack_from(binary, start + inside + i * stride) for i in range(count)]
    bad = sum(not all(map(math.isfinite, value)) for value in values)
    if bad:
        used = {name for mesh in data["meshes"] for p in mesh["primitives"]
                for name, index in p["attributes"].items() if index == number}
        raise GlbError(f"{bad} values of {', '.join(sorted(used)) or what} "
                       f"are not a finite number")
    return values


def _colours(values, data, index):
    """Vertex colours as numbers from 0 to 1, however the file stores them."""
    kind = _item(data["accessors"], index, "vertex colours: accessor")["componentType"]
    most = {5126: 1, 5123: 65535, 5121: 255}.get(kind)
    found = values(index, "vertex colours", "VEC4", [5126, 5123, 5121])
    if most > 1 and not data["accessors"][index].get("normalized"):
        raise GlbError("vertex colours are not normalized")
    return [tuple(v / most for v in colour) for colour in found]


def _check_node(node):
    for key, count in (("translation", 3), ("rotation", 4), ("scale", 3), ("matrix", 16)):
        if key in node and (len(node[key]) != count
                            or any(type(v) not in (int, float) for v in node[key])):
            raise GlbError(f"{key} is not {count} numbers")


def _parse(raw):
    chunks = _chunks(raw)
    data = strict_json(chunks[b"JSON"])
    binary = chunks.get(b"BIN\0", b"")
    # Read every accessor, used or not, so bad numbers cannot hide in any of them.
    accessors = [_values(data, binary, n) for n in range(len(data["accessors"]))]

    def values(index, what, kind, component_types):
        found = _item(accessors, index, f"{what}: accessor")
        accessor = data["accessors"][index]
        if accessor["type"] != kind or accessor["componentType"] not in component_types:
            raise GlbError(f"{what} have the wrong type")
        return found

    scene = _item(data["scenes"], data.get("scene", 0), "scene")
    top_level = set(scene["nodes"])
    materials = data.get("materials", [])
    parts = []
    for number, node in enumerate(data["nodes"]):
        _check_node(node)
        if "mesh" not in node:
            continue
        part = Part(node.get("name", f"node {number}"), node, number in top_level)
        for primitive in _item(data["meshes"], node["mesh"], "mesh")["primitives"]:
            if primitive.get("mode", 4) != 4:
                raise GlbError("only triangle meshes are supported")
            first = len(part.points)
            attributes = primitive["attributes"]
            points = values(attributes["POSITION"], "points", "VEC3", [5126])
            part.points += points
            if "NORMAL" in attributes:
                part.normals += values(attributes["NORMAL"], "normals", "VEC3", [5126])
            uvs = attributes.get("TEXCOORD_0")
            if uvs is not None and data["accessors"][uvs]["componentType"] == 5126:
                part.uvs += values(uvs, "texture positions", "VEC2", [5126])
            if "COLOR_0" in attributes:
                part.colours += _colours(values, data, attributes["COLOR_0"])
            order = ([v[0] for v in values(primitive["indices"], "indexes", "SCALAR",
                                           [5121, 5123, 5125])]
                     if "indices" in primitive else list(range(len(points))))
            if not order or len(order) % 3:
                raise GlbError(f"{len(order)} triangle corners, expected a multiple of 3 above 0")
            if max(order) >= len(points):
                raise GlbError(f"a triangle uses point {max(order)}, "
                               f"but there are only {len(points)}")
            part.triangles += [tuple(first + i for i in order[n:n + 3])
                               for n in range(0, len(order), 3)]
            material = primitive.get("material")
            if material is not None:
                _item(materials, material, "material")
            part.materials.add(material)
        if not part.triangles:
            raise GlbError(f"{part.name} has no triangles")
        parts.append(part)
    return Model(parts, materials, data)


def pack_colours(path):
    """Rewrites a file with its vertex colours in bytes instead of 16 bits, 4 bytes less for each
    corner. Slots in steps of 1/3 stay exact, and shades are rounded to 0.01 anyway."""
    path = Path(path)
    chunks = _chunks(path.read_bytes())
    data, binary = strict_json(chunks[b"JSON"]), chunks[b"BIN\0"]
    colours = {primitive["attributes"]["COLOR_0"] for mesh in data["meshes"]
               for primitive in mesh["primitives"]}
    packed = {}
    for number in colours:
        accessor = data["accessors"][number]
        values = [round(v * 255) for colour in _colours(
            lambda index, *_: _values(data, binary, index), data, number) for v in colour]
        accessor["componentType"], accessor["normalized"] = 5121, True
        packed[accessor["bufferView"]] = bytes(values)
    out = b""
    for number, view in enumerate(data["bufferViews"]):
        start = view.get("byteOffset", 0)
        own = packed.get(number, binary[start:start + view["byteLength"]])
        view["byteOffset"], view["byteLength"] = len(out), len(own)
        out += own + b"\0" * (-len(own) % 4)
    data["buffers"][0]["byteLength"] = len(out)
    text = json.dumps(data, separators=(",", ":")).encode()
    text += b" " * (-len(text) % 4)
    path.write_bytes(struct.pack("<4sII", b"glTF", 2, 28 + len(text) + len(out))
                     + struct.pack("<I4s", len(text), b"JSON") + text
                     + struct.pack("<I4s", len(out), b"BIN\0") + out)
