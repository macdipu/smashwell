// flame_3d 0.3.2 reads a GLB file but leaves out its vertex colours: see
// toFlameVertices in src/parser/gltf/primitive.dart. This asks the same parser
// for them. After an upgrade, read it again.
// ignore_for_file: implementation_imports
import 'dart:math' as math;

import 'package:flame_3d/core.dart';
import 'package:flame_3d/model.dart';
import 'package:flame_3d/parser.dart';
import 'package:flame_3d/resources.dart' show Surface;
import 'package:flame_3d/src/parser/gltf/accessor.dart';
import 'package:flame_3d/src/parser/gltf/component_type.dart';
import 'package:flame_3d/src/parser/gltf/gltf_root.dart';
import 'package:flame_3d/src/parser/gltf/primitive.dart';
import 'package:smashwell/render/flame3d/scene_part.dart';

/// A GLB file with the shadow that is baked into its vertices.
class ShadedModel {
  ShadedModel._(this._root) : model = _root.toFlameModel();

  final GltfRoot _root;
  final Model model;

  static Future<ShadedModel> read(String path) async =>
      ShadedModel._(await ModelParser.glb.parseRoot(path));

  Primitive _primitive(int node, int surface) =>
      _root.nodes[node].mesh!.get().primitives[surface];

  /// The red channel of the vertex colour, or null if the file has none.
  List<double>? shadesOf(int node, int surface) {
    final index = _primitive(node, surface).attributes['COLOR_0'];
    if (index == null) return null;
    final accessor = _root.accessors[index];
    final full = switch (accessor.componentType) {
      ComponentType.unsignedByte => 255,
      ComponentType.unsignedShort => 65535,
      _ => 1,
    };
    final colors = accessor.type.size == 3
        ? Vector3Accessor(root: _root, accessor: accessor).typedData()
        : Vector4Accessor(root: _root, accessor: accessor).typedData();
    return [
      for (final color in colors)
        switch (color) {
              Vector3(:final x) => x,
              Vector4(:final x) => x,
              _ => throw StateError('no other type is asked for'),
            } /
            full,
    ];
  }

  /// The surface again, with [shades] in its vertices. Without the faces that
  /// lie flat on its top or bottom, if [openEnds].
  Surface rebuild(
    int node,
    int surface, {
    required List<double>? shades,
    required bool openEnds,
  }) {
    final primitive = _primitive(node, surface);
    final (vertices, indices) = primitive.toFlameVertices(
      primitive.computeJointData(),
      Matrix4.identity(),
    );
    final heights = [for (final vertex in vertices) vertex.position.y];
    final (low, high) = (heights.reduce(math.min), heights.reduce(math.max));
    bool isEnd(int first) => [low, high].any(
      (end) => [
        0,
        1,
        2,
      ].every((i) => (heights[indices[first + i]] - end).abs() < 1e-4),
    );
    return Surface(
      vertices: [
        for (final (i, vertex) in vertices.indexed)
          if (shades == null)
            vertex
          else
            vertex.copyWith(color: ModelShape.shadeAsColor(shades[i])),
      ],
      indices: [
        for (var i = 0; i < indices.length; i += 3)
          if (!openEnds || !isEnd(i)) ...indices.getRange(i, i + 3),
      ],
    );
  }
}
