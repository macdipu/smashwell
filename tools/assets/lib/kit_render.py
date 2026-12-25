"""Shows models of open kits in Blender about as the game does, for previews and for Home.

A model has one material, and the slot in the blue channel of COLOR_0 picks its colour. `surface`
does the same with Blender's nodes, in screen colours, so it needs the "Raw" view of preview.py:

    colour = own colour * (0.55 + 0.45 * facing the light) * red + LIGHT_GAIN * green * large light
    a glowing face has the small light, whatever the light
    the haze covers HAZE_MOST of it far away, and half of that on a glowing face

The renderer has its own shader (T029c). Judge the finished look there, not here.
"""

import sys
from pathlib import Path

import bpy

import asset_config
import colours
import glb
import looks
from kit_shapes import SLOTS

sys.path.append(str(Path(__file__).resolve().parents[1]))
import preview  # noqa: E402

LIGHT_GAIN = 0.75
HAZE_MOST, HAZE_M = 0.62, 34.0


def load(path):
    """The model of a file as a Blender mesh. The file is read as the game reads it, without
    Blender's importer, which would change the corner colours."""
    part = glb.read(path).parts[0]

    def turned(p):
        return (p[0], -p[2], p[1])
    mesh = bpy.data.meshes.new(Path(path).stem)
    mesh.from_pydata([turned(p) for p in part.points], [], part.triangles)
    mesh.normals_split_custom_set_from_vertices([turned(n) for n in part.normals])
    layer = mesh.color_attributes.new("Shade", "FLOAT_COLOR", "POINT")
    for own, colour in zip(layer.data, part.colours, strict=True):
        own.color = colour
    return mesh


def put(mesh, material, matrix):
    obj = bpy.data.objects.new(mesh.name, mesh)
    obj.data.materials.clear()
    obj.data.materials.append(material)
    obj.matrix_world = matrix
    bpy.context.scene.collection.objects.link(obj)
    return obj


def screen(colour):
    return tuple(colours.rgb(colour))


def surface(style, world, name, haze=None, light=None, most=HAZE_MOST, over=HAZE_M,
            clear=0.0, gain=LIGHT_GAIN):
    """The material for a model. `haze` is a function that makes a colour socket from
    the nodes and links, or None for the haze of the world.
    `light` replaces the main light of the world, and the haze only starts `clear` metres away,
    both for Home, as is a higher `gain` of the light that things receive."""
    own = style["openWorlds"]["worlds"][world]
    light = light or own["light"]
    material = bpy.data.materials.new(f"{name} kit")
    material.use_nodes = True
    material.use_backface_culling = True
    nodes, links = material.node_tree.nodes, material.node_tree.links
    nodes.clear()
    calculate, vector, dot = preview.node_maths(nodes, links)
    layer = nodes.new("ShaderNodeVertexColor")
    layer.layer_name = "Shade"
    parts = nodes.new("ShaderNodeSeparateColor")
    links.new(layer.outputs["Color"], parts.inputs[0])
    shade, received, slot = (parts.outputs[n] for n in range(3))

    def mix(first, second, share):
        node = nodes.new("ShaderNodeMix")
        node.data_type = "RGBA"
        for value, socket in ((first, node.inputs["A"]), (second, node.inputs["B"])):
            if isinstance(value, tuple):
                socket.default_value = (*value, 1)
            else:
                links.new(value, socket)
        links.new(share, node.inputs["Factor"])
        return node.outputs["Result"]
    first, second, third = map(screen, asset_config.kit_colours(style, name))
    colour = mix(first, second, calculate("GREATER_THAN", slot, 0.5 / (SLOTS - 1)))
    colour = mix(colour, third, calculate("GREATER_THAN", slot, 1.5 / (SLOTS - 1)))
    glows = calculate("GREATER_THAN", slot, 2.5 / (SLOTS - 1))
    geometry = nodes.new("ShaderNodeNewGeometry")
    facing = calculate("MAXIMUM", dot(geometry.outputs["Normal"], tuple(
        preview.Vector(preview.GAME_LIGHT).normalized())), 0.0)
    lit = calculate("MULTIPLY", shade, calculate("MULTIPLY_ADD", facing, preview.LIGHT_SHARE,
                                                 preview.LIGHT_LEAST))
    glow = vector("SCALE", screen(looks.glow_seen(style, light)),
                  scale=calculate("MULTIPLY", received, gain))
    colour = vector("ADD", vector("SCALE", colour, scale=lit), glow)
    colour = mix(colour, screen(looks.glow_seen(style, light, True)), glows)
    away = nodes.new("ShaderNodeCameraData").outputs["View Distance"]
    away = calculate("MAXIMUM", calculate("SUBTRACT", away, clear), 0.0)
    far = calculate("SUBTRACT", 1.0, calculate("POWER", 2.718, calculate("DIVIDE", away, -over)))
    far = calculate("MULTIPLY", far, calculate("SUBTRACT", most,
                                               calculate("MULTIPLY", glows, most / 2)))
    colour = mix(colour, haze(nodes, links) if haze else screen(own["haze"]), far)
    emission = nodes.new("ShaderNodeEmission")
    links.new(colour, emission.inputs["Color"])
    # Cycles draws both sides of a face unless the material says otherwise.
    sides = nodes.new("ShaderNodeMixShader")
    links.new(geometry.outputs["Backfacing"], sides.inputs[0])
    links.new(emission.outputs[0], sides.inputs[1])
    links.new(nodes.new("ShaderNodeBsdfTransparent").outputs[0], sides.inputs[2])
    links.new(sides.outputs[0], nodes.new("ShaderNodeOutputMaterial").inputs[0])
    return material
