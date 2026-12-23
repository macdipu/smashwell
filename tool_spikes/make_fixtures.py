"""Throwaway GLB files for T004a. Not game assets. Delete after T004b.

Run: blender --background --factory-startup --python tool_spikes/make_fixtures.py
"""

import math
import os

import bpy

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "fixtures")

# What the game assets should use. Everything flame_3d ignores is turned off.
GOOD = dict(
    export_format="GLB",
    use_selection=False,
    export_apply=True,
    export_yup=True,
    export_normals=True,
    export_texcoords=True,
    export_tangents=False,
    export_materials="EXPORT",
    export_vertex_color="NONE",
    export_animations=False,
    export_skins=False,
    export_morph=False,
    export_cameras=False,
    export_lights=False,
    export_extras=False,
    export_draco_mesh_compression_enable=False,
)


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def material(name, rgba, blend=False, image=None):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    bsdf = m.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = rgba
    bsdf.inputs["Alpha"].default_value = rgba[3]
    bsdf.inputs["Metallic"].default_value = 0.0
    bsdf.inputs["Roughness"].default_value = 0.5
    if blend:
        m.surface_render_method = "BLENDED"
    if image:
        node = m.node_tree.nodes.new("ShaderNodeTexImage")
        node.image = image
        m.node_tree.links.new(node.outputs["Color"], bsdf.inputs["Base Color"])
    return m


def mesh_object(name, verts, faces, mat, location=(0, 0, 0), parent=None):
    me = bpy.data.meshes.new(name)
    me.from_pydata(verts, [], faces)
    me.uv_layers.new()
    for loop in me.loops:
        x, y, _ = me.vertices[loop.vertex_index].co
        me.uv_layers[0].data[loop.index].uv = (x + 0.5, y + 0.5)
    if mat:
        me.materials.append(mat)
    me.validate()
    ob = bpy.data.objects.new(name, me)
    ob.location = location
    ob.parent = parent
    bpy.context.scene.collection.objects.link(ob)
    return ob


def box(name, size, mat, **kw):
    x, y, z = (s / 2 for s in size)
    v = [(-x, -y, -z), (x, -y, -z), (x, y, -z), (-x, y, -z),
         (-x, -y, z), (x, -y, z), (x, y, z), (-x, y, z)]
    f = [(0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5),
         (2, 3, 7, 6), (3, 0, 4, 7)]
    return mesh_object(name, v, f, mat, **kw)


def export(name, **changes):
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, name), **{**GOOD, **changes})


os.makedirs(OUT, exist_ok=True)

# 1. A broken pane: four shards lying flat (thin along Blender Z), each with
# its origin at its own centre. Blender Z up becomes scene Y up.
reset()
glass = material("glass", (0.79, 0.93, 1.0, 0.25), blend=True)
for i, (x, y) in enumerate([(-1, -1), (1, -1), (-1, 1), (1, 1)]):
    box(f"shard_{i}", (1.9, 1.9, 0.05), glass, location=(x, y, 0))
export("pane.glb")

# 2. The same pane with Draco, to prove it fails.
export("pane_draco.glb", export_draco_mesh_compression_enable=True)

# 3. A solid gem under a moved, turned and scaled empty.
reset()
root = bpy.data.objects.new("root", None)
root.location = (0, 0, 2)
root.rotation_euler = (0, 0, math.pi / 2)
root.scale = (2, 2, 2)
bpy.context.scene.collection.objects.link(root)
amber = material("amber", (1.0, 0.4342, 0.0, 1.0))
s = 0.5
mesh_object("gem", [(-s, -s, 0), (s, -s, 0), (s, s, 0), (-s, s, 0), (0, 0, 1)],
            [(3, 2, 1, 0), (0, 1, 4), (1, 2, 4), (2, 3, 4), (3, 0, 4)],
            amber, location=(1, 0, 0), parent=root)
export("gem.glb")

# 4. An embedded image, no material, and a double-sided setting left at default.
reset()
img = bpy.data.images.new("tex", 4, 4)
img.pixels = [1.0, 0.0, 0.0, 1.0] * 16
img.pack()
box("textured", (1, 1, 1), material("textured", (1, 1, 1, 1), image=img))
box("no_material", (1, 1, 1), None, location=(3, 0, 0))
export("textured.glb")

print("fixtures written to", OUT)
