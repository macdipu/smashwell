"""Shared Blender steps for the make_*.py scripts. Blender's Z axis is up.

    job = start(__file__, add_args)      # arguments, style, seed and an empty scene
    obj = mesh_object(job.name, points, faces)
    set_material(obj, style_material(job))
    finish(obj)                          # transforms, triangles, centre point, face direction
    export_glb([obj], job.output(".glb"))
"""

import argparse
import random
import sys
from dataclasses import dataclass
from pathlib import Path

import bmesh
import bpy
from mathutils import Matrix, Vector

import asset_config
import geometry


@dataclass
class Job:
    name: str  # The asset's name in manifest.json.
    args: argparse.Namespace
    style: dict
    seed: int
    random: random.Random  # The only source of random choices.
    folder: Path

    def output(self, extension):
        return self.folder / (self.name + extension)


def script_args():
    """Arguments after `--`, which Blender itself ignores."""
    return sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []


def folder(text):
    """A full path for a folder argument. Blender saves relative ones at the root of the drive."""
    return Path(text).resolve()


def start(script, add_args):
    """Reads the arguments and settings, checks the Blender version and empties the scene.

    add_args(parser) adds the script's own arguments, as used in manifest.json.
    --seed and --out are added here. The seed is the manifest's unless --seed is given.
    """
    script = Path(script).name
    parser = argparse.ArgumentParser(prog=script)
    add_args(parser)
    parser.add_argument("--seed", type=int)
    parser.add_argument("--out", type=folder, default=asset_config.REPO / "build" / "assets")
    args = parser.parse_args(script_args())

    try:
        style, manifest = asset_config.load()
        asset_config.require_blender(manifest)
    except asset_config.ConfigError as error:
        sys.exit(f"ERROR: {error}")

    def own(values):
        return {k: v for k, v in vars(values).items() if k not in ("seed", "out")}
    entry = next((a for a in manifest["assets"] if a["script"] == script
                  and own(parser.parse_args(a["args"])) == own(args)), None)
    if entry is None:
        sys.exit(f"ERROR: {script}: no asset in manifest.json has the arguments {own(args)}")
    seed = entry["seed"] if args.seed is None else args.seed

    clear_scene()
    args.out.mkdir(parents=True, exist_ok=True)
    return Job(entry["name"], args, style, seed, random.Random(seed), args.out)


def clear_scene():
    """Removes the default cube, camera, light and everything else."""
    bpy.ops.wm.read_factory_settings(use_empty=True)


def mesh_object(name, points, faces, smooth=False):
    """Makes an object from points and faces. List each face anticlockwise seen from outside."""
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(points, [], faces)
    if mesh.validate():
        sys.exit(f"ERROR: {name}: the points or faces are not a valid mesh")
    mesh.shade_smooth() if smooth else mesh.shade_flat()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    return obj


def crease(obj, edges):
    """Keeps edges sharp on a smooth object. edges holds pairs of point numbers."""
    wanted = {tuple(sorted(edge)) for edge in edges}
    for edge in obj.data.edges:
        if tuple(sorted(edge.vertices)) in wanted:
            edge.use_edge_sharp = True


def bevel(obj, width, segments=1):
    """Cuts every edge and corner back by `width` metres."""
    shape = bmesh.new()
    shape.from_mesh(obj.data)
    bmesh.ops.bevel(shape, geom=shape.edges[:] + shape.verts[:], offset=width,
                    offset_type="OFFSET", segments=segments, profile=0.5, affect="EDGES",
                    clamp_overlap=True)
    shape.to_mesh(obj.data)
    shape.free()


def style_material(job, **changes):
    """Makes the material that style.json gives for this asset.

    Change single values with keywords: colour, opacity, metallic, roughness, glow.
    """
    values = {**asset_config.material_values(job.style, job.name), **changes}
    return material(job.name, **values)


def material(name, colour, opacity=1.0, metallic=0.0,
             roughness=asset_config.DEFAULT_ROUGHNESS, glow=0.0):
    """Makes a material. colour is #RRGGBB. glow is the share of the colour it gives off."""
    result = bpy.data.materials.new(name)
    result.use_nodes = True
    result.use_backface_culling = True  # Faces are drawn from outside only.
    if opacity < 1:
        result.surface_render_method = "BLENDED"
    shader = result.node_tree.nodes["Principled BSDF"].inputs
    linear = (*asset_config.linear(colour), 1.0)
    shader["Base Color"].default_value = linear
    shader["Alpha"].default_value = opacity
    shader["Metallic"].default_value = metallic
    shader["Roughness"].default_value = roughness
    if glow:
        shader["Emission Color"].default_value = linear
    shader["Emission Strength"].default_value = glow
    return result


def set_material(obj, *materials):
    obj.data.materials.clear()
    for item in materials:
        obj.data.materials.append(item)


def points_and_triangles(obj):
    return [tuple(v.co) for v in obj.data.vertices], [tuple(p.vertices) for p in obj.data.polygons]


def finish(obj, centre=None, stay=False, shell=None):
    """Makes an object ready for export, or stops with its name and the reason.

    Applies rotation and scale, turns faces into triangles, then puts the centre point at
    `centre`, or at the centre of its volume if None. The object ends at the world origin.
    With stay=True it stays in place instead, for shards that must fit together.
    shell is (points, triangles) that close a shape with a side nobody sees. It is only used to
    look for holes, and is not added to the object.
    """
    obj.data.transform(obj.matrix_basis)
    obj.matrix_basis = Matrix()

    shape = bmesh.new()
    shape.from_mesh(obj.data)
    bmesh.ops.triangulate(shape, faces=shape.faces[:])
    shape.to_mesh(obj.data)
    shape.free()

    problems = geometry.surface_problems(*geometry.joined(points_and_triangles(obj), shell))
    if problems:
        sys.exit(f"ERROR: {obj.name}: {'; '.join(problems)}")
    if centre is None:
        centre = geometry.volume_and_centre(*points_and_triangles(obj))[1]
    elif geometry.bad_points([centre]):
        sys.exit(f"ERROR: {obj.name}: centre {tuple(centre)} is not a finite number")
    obj.data.transform(Matrix.Translation(-Vector(centre)))
    if stay:
        obj.location = centre
    obj.data.update()


def set_surface(obj, triangles, normals, uvs, shades=None):
    """Gives every corner its own normal, texture position and shade. Call it after finish().

    normals, uvs and shades hold one entry for each corner of each triangle, in the same order.
    """
    mesh = obj.data
    if [tuple(p.vertices) for p in mesh.polygons] != [tuple(t) for t in triangles]:
        sys.exit(f"ERROR: {obj.name}: finish() changed the triangles, so normals cannot be set")
    layer = mesh.uv_layers.new(name="UVMap")
    for loop, uv in zip(layer.data, uvs, strict=True):
        loop.uv = uv
    if shades:
        set_shades(obj, shades)
    mesh.normals_split_custom_set(normals)
    mesh.update()


def set_shades(obj, shades):
    """Stores how open each corner is, from 0 to 1, as a grey vertex colour. Its alpha is 1."""
    layer = obj.data.color_attributes.new("Shade", "FLOAT_COLOR", "CORNER")
    for loop, shade in zip(layer.data, shades, strict=True):
        loop.color = (shade, shade, shade, 1.0)
    obj.data.color_attributes.active_color = layer
    obj.data.color_attributes.render_color_index = 0


def triangle_normals(obj):
    """The normal of each corner of each triangle, after finish()."""
    return [tuple(n.vector) for n in obj.data.corner_normals]


def export_glb(objects, path):
    """Writes the objects to one GLB file with +Y up. Stops first if any number is bad."""
    bpy.context.view_layer.update()
    for obj in objects:
        problem = geometry.bad_points([*points_and_triangles(obj)[0], *obj.matrix_world])
        if problem:
            sys.exit(f"ERROR: {obj.name}: {problem}")
    bpy.ops.object.select_all(action="DESELECT")
    for obj in objects:
        obj.select_set(True)
    bpy.ops.export_scene.gltf(filepath=str(path), export_format="GLB", use_selection=True,
                              export_yup=True, export_animations=False,
                              export_vertex_color="ACTIVE", export_all_vertex_colors=False)
    triangles = sum(len(obj.data.polygons) for obj in objects)
    print(f"Wrote {path}: {len(objects)} objects, {triangles} triangles")
