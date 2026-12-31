"""Writes the shaders of preview pictures as plain sums instead of single nodes. Needs Blender.

    s = Shader("snow")
    wrap = 0.5 + 0.5 * s.dot(s.normal, (0, 0, 1))
    s.emit(s.mix(wrap, "#7D9CD3", "#F6F8FC"))

All colours are display colours, as in the shaders of the game, so render with the view transform
"Raw". Then blending gives the same result as on the phone.
"""

import bpy

from colours import rgb


class Value:
    """A number or a vector that a node gives."""

    def __init__(self, shader, socket):
        self.shader, self.socket = shader, socket

    def __add__(self, other): return self.shader.maths("ADD", self, other)
    def __radd__(self, other): return self.shader.maths("ADD", other, self)
    def __sub__(self, other): return self.shader.maths("SUBTRACT", self, other)
    def __rsub__(self, other): return self.shader.maths("SUBTRACT", other, self)
    def __mul__(self, other): return self.shader.maths("MULTIPLY", self, other)
    def __rmul__(self, other): return self.shader.maths("MULTIPLY", other, self)
    def __truediv__(self, other): return self.shader.maths("DIVIDE", self, other)
    def __pow__(self, other): return self.shader.maths("POWER", self, other)
    def __neg__(self): return self.shader.maths("MULTIPLY", self, -1.0)


def _is_vector(value):
    if isinstance(value, Value):
        return value.socket.type in ("VECTOR", "RGBA")
    return isinstance(value, (tuple, list, str))


class Shader:
    def __init__(self, name, tree=None):
        if tree is None:
            self.material = bpy.data.materials.new(name)
            self.material.use_nodes = True
            tree = self.material.node_tree
        self.tree = tree
        tree.nodes.clear()
        self.kept = {}

    def node(self, kind, **settings):
        node = self.tree.nodes.new("ShaderNode" + kind)
        for key, value in settings.items():
            setattr(node, key, value)
        return node

    def put(self, value, socket):
        if isinstance(value, Value):
            self.tree.links.new(value.socket, socket)
            return
        if isinstance(value, str):
            value = tuple(rgb(value))
        if isinstance(value, (tuple, list)):
            value = tuple(value) + ((1.0,) if socket.type == "RGBA" and len(value) == 3 else ())
        elif socket.type in ("VECTOR", "RGBA"):
            value = (value,) * (3 if socket.type == "VECTOR" else 4)
        socket.default_value = value

    def maths(self, operation, *values):
        vector = any(_is_vector(v) for v in values)
        if vector and operation == "POWER":
            parts = [self.maths("POWER", part, values[1]) for part in self.split(values[0])]
            return self.vector(*parts)
        if vector and operation == "MULTIPLY" and not all(_is_vector(v) for v in values):
            a, b = values if _is_vector(values[0]) else values[::-1]
            node = self.node("VectorMath", operation="SCALE")
            self.put(a, node.inputs[0])
            self.put(b, node.inputs["Scale"])
            return Value(self, node.outputs[0])
        node = self.node("VectorMath" if vector else "Math", operation=operation)
        for value, socket in zip(values, node.inputs):
            self.put(value, socket)
        return Value(self, node.outputs[0])

    def _from(self, key, kind, output, **settings):
        if key not in self.kept:
            self.kept[key] = Value(self, self.node(kind, **settings).outputs[output])
        return self.kept[key]

    # What a shader of the game knows about a point.
    @property
    def normal(self): return self._from("normal", "NewGeometry", "Normal")
    @property
    def position(self): return self._from("position", "NewGeometry", "Position")
    @property
    def to_camera(self): return self._from("incoming", "NewGeometry", "Incoming")
    @property
    def is_back(self): return self._from("back", "NewGeometry", "Backfacing")
    @property
    def own_place(self): return self._from("object", "TexCoord", "Object")
    @property
    def far(self): return self._from("far", "CameraData", "View Distance")

    def attribute(self, name, part="Color"):
        return self._from("a " + name + part, "Attribute", part, attribute_name=name)

    def dot(self, a, b):
        node = self.node("VectorMath", operation="DOT_PRODUCT")
        self.put(a, node.inputs[0])
        self.put(b, node.inputs[1])
        return Value(self, node.outputs["Value"])

    def length(self, a):
        node = self.node("VectorMath", operation="LENGTH")
        self.put(a, node.inputs[0])
        return Value(self, node.outputs["Value"])

    def split(self, a):
        node = self.node("SeparateXYZ")
        self.put(a, node.inputs[0])
        return [Value(self, node.outputs[n]) for n in range(3)]

    def vector(self, x, y, z):
        node = self.node("CombineXYZ")
        for value, socket in zip((x, y, z), node.inputs):
            self.put(value, socket)
        return Value(self, node.outputs[0])

    def clamp(self, a, least=0.0, most=1.0):
        return self.maths("MINIMUM", self.maths("MAXIMUM", a, least), most)

    def step(self, low, high, a):
        """Rises smoothly from 0 to 1 between low and high."""
        node = self.node("MapRange", interpolation_type="SMOOTHSTEP")
        self.put(a, node.inputs["Value"])
        self.put(low, node.inputs["From Min"])
        self.put(high, node.inputs["From Max"])
        return Value(self, node.outputs[0])

    def mix(self, share, a, b):
        if not (_is_vector(a) or _is_vector(b)):
            return a + (b - a) * share if isinstance(a, Value) or isinstance(b, Value) else (
                share * (b - a) + a)
        node = self.node("Mix", data_type="VECTOR")
        self.put(share, node.inputs[0])
        self.put(a, node.inputs[4])
        self.put(b, node.inputs[5])
        return Value(self, node.outputs[1])

    def noise(self, place, scale, detail=2.0, rough=0.5):
        node = self.node("TexNoise")
        self.put(place, node.inputs["Vector"])
        node.inputs["Scale"].default_value = scale
        node.inputs["Detail"].default_value = detail
        node.inputs["Roughness"].default_value = rough
        return Value(self, node.outputs[0])

    def bump(self, height, strength, distance):
        node = self.node("Bump")
        node.inputs["Strength"].default_value = strength
        node.inputs["Distance"].default_value = distance
        self.put(height, node.inputs["Height"])
        return Value(self, node.outputs[0])

    # What comes out.
    def _end(self, socket):
        self.tree.links.new(socket, self.node("OutputMaterial").inputs[0])
        return self.material

    def _emission(self, colour):
        node = self.node("Emission")
        self.put(colour, node.inputs[0])
        return node.outputs[0]

    def emit(self, colour, opacity=None, sun=None, sun_normal=None, shine=None):
        """Shows a colour as it is. `sun` is what the sun lamp adds where no shadow falls, and
        `shine` how much of what lies around is mirrored."""
        out = self._emission(colour)
        if sun is not None:
            diffuse, add = self.node("BsdfDiffuse"), self.node("AddShader")
            self.put(sun, diffuse.inputs["Color"])
            if sun_normal is not None:
                self.put(sun_normal, diffuse.inputs["Normal"])
            self.tree.links.new(out, add.inputs[0])
            self.tree.links.new(diffuse.outputs[0], add.inputs[1])
            out = add.outputs[0]
        if shine is not None:
            gloss, mix = self.node("BsdfGlossy"), self.node("MixShader")
            gloss.inputs["Roughness"].default_value = 0.12
            if sun_normal is not None:
                self.put(sun_normal, gloss.inputs["Normal"])
            self.put(shine, mix.inputs[0])
            self.tree.links.new(out, mix.inputs[1])
            self.tree.links.new(gloss.outputs[0], mix.inputs[2])
            out = mix.outputs[0]
        if opacity is not None:
            clear, mix = self.node("BsdfTransparent"), self.node("MixShader")
            self.put(opacity, mix.inputs[0])
            self.tree.links.new(clear.outputs[0], mix.inputs[1])
            self.tree.links.new(out, mix.inputs[2])
            out = mix.outputs[0]
        return self._end(out)
