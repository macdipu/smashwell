// flame_3d 0.3.2 has no public way to read a GLB file from its bytes, and its
// own reader leaves out the vertex colours. This asks its parser for both.
// After an upgrade, read it again.
// ignore_for_file: implementation_imports
import 'dart:isolate';
import 'dart:typed_data';

import 'package:flame_3d/core.dart';
import 'package:flame_3d/src/parser/glb_parser.dart';
import 'package:flame_3d/src/parser/gltf/accessor.dart';
import 'package:flame_3d/src/parser/gltf/component_type.dart';
import 'package:flame_3d/src/parser/gltf/glb_chunk.dart';
import 'package:flame_3d/src/parser/gltf/gltf_root.dart';
import 'package:flame_3d/src/parser/gltf/primitive.dart';
import 'package:smashwell/render/flame3d/raw_surface.dart';
import 'package:smashwell/render/flame3d/scene_part.dart';

typedef _Shape = ({String name, Float32List corners, Uint16List order});

/// Reads the models of open worlds. On the way from a file to numbers packed
/// for the GPU, only the last step runs beside the frames.
abstract final class LandReader {
  static Future<List<LoadedModel>> read(List<Uint8List> files) async {
    final shapes = await Isolate.run(
      () => Future.wait(files.map(_parse)),
      debugName: 'land reader',
    );
    return [
      for (final (:name, :corners, :order) in shapes)
        LoadedModel([
          ModelShape(
            name: name,
            surface: RawSurface(corners, order),
            restTransform: Matrix4.identity(),
          ),
        ]),
    ];
  }

  /// Everything in the file as one shape.
  static Future<_Shape> _parse(Uint8List file) async {
    final root = await _glb(file).parse();
    final corners = <double>[];
    final order = <int>[];
    String? name;
    void add(Primitive primitive, Matrix4 transform) {
      final first = corners.length ~/ RawSurface.floats;
      final (vertices, indices) = primitive.toFlameVertices(
        primitive.computeJointData(),
        Matrix4.identity(),
      );
      final paint = _paint(root, primitive);
      if (paint.length < vertices.length) {
        throw const FormatException('Not every corner has a colour');
      }
      for (final (i, vertex) in vertices.indexed) {
        final at = transform.transformed3(vertex.position.mutable);
        final normal = transform.rotated3(vertex.normal!.mutable)..normalize();
        corners
          ..addAll(at.storage)
          ..addAll(const [0, 0])
          ..addAll(paint[i].storage)
          ..add(1)
          ..addAll(normal.storage)
          ..addAll(const [0, 0, 0, 0, 0, 0, 0, 0]);
      }
      order.addAll(indices.map((index) => first + index));
    }

    void visit(int node, Matrix4 above) {
      final own = root.nodes[node];
      final transform = above.multiplied(own.transform);
      if (own.mesh case final mesh?) {
        name ??= own.name;
        for (final primitive in mesh.get().primitives) {
          add(primitive, transform);
        }
      }
      for (final child in own.children) {
        visit(child.index, transform);
      }
    }

    for (final node in root.scenes[root.scene].nodes) {
      visit(node.index, Matrix4.identity());
    }
    if (order.isEmpty) throw const FormatException('The file has no shape');
    if (corners.length ~/ RawSurface.floats > 65535) {
      throw const FormatException('The file has over 65,535 corners');
    }
    return (
      name: name ?? 'land',
      corners: Float32List.fromList(corners),
      order: Uint16List.fromList(order),
    );
  }

  /// As `GlbParser.parseGlb`, which only takes the name of an asset.
  static Glb _glb(Uint8List file) {
    final data = ByteData.sublistView(file);
    String text(int at) => String.fromCharCodes(file, at, at + 4);
    if (file.length < 12 || text(0) != 'glTF') {
      throw const FormatException('Not a GLB file');
    }
    final chunks = <GlbChunk>[];
    for (var at = 12; at < file.length;) {
      final length = data.getUint32(at, Endian.little);
      chunks.add(
        GlbChunk(
          length: length,
          type: text(at + 4),
          data: file.sublist(at + 8, at + 8 + length),
        ),
      );
      at += 8 + length;
    }
    return Glb(
      prefix: '',
      version: data.getUint32(4, Endian.little),
      length: file.length,
      chunks: chunks,
    );
  }

  /// Red, green and blue of every corner, from 0 to 1.
  static List<Vector3> _paint(GltfRoot root, Primitive primitive) {
    final index = primitive.attributes['COLOR_0'];
    if (index == null) throw const FormatException('The file has no COLOR_0');
    final accessor = root.accessors[index];
    final full = switch (accessor.componentType) {
      ComponentType.unsignedByte => 255.0,
      ComponentType.unsignedShort => 65535.0,
      _ => 1.0,
    };
    return accessor.type.size == 3
        ? [
            for (final color in Vector3Accessor(
              root: root,
              accessor: accessor,
            ).typedData())
              color / full,
          ]
        : [
            for (final color in Vector4Accessor(
              root: root,
              accessor: accessor,
            ).typedData())
              Vector3(color.x, color.y, color.z) / full,
          ];
  }
}
