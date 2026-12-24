import 'dart:typed_data';

import 'package:flame_3d/core.dart';
import 'package:flame_3d/graphics.dart';
import 'package:flame_3d/resources.dart';
import 'package:smashwell/render/scene_mesh.dart';

/// A [SceneMesh] as flame_3d draws it.
///
/// flame_3d 0.3.2 makes one object for every corner, which takes a phone too
/// long in the middle of a run. This writes the same bytes itself, and only
/// when the surface is first drawn. After an upgrade, compare it with [Vertex] and
/// [Surface.createResource]. A test does that for the order of the numbers.
class MeshSurface extends Surface {
  MeshSurface(SceneMesh mesh) : this._([mesh]);

  /// All of them as one surface. The joint of a corner is the number of its
  /// mesh, which scene_batch.vert looks up.
  MeshSurface.merge(List<MeshSurface> surfaces)
    : this._([for (final surface in surfaces) ...surface._meshes]);

  MeshSurface._(this._meshes)
    : vertexCount = _meshes.fold(0, (n, m) => n + m.positions.length ~/ 3),
      indexCount = _meshes.fold(0, (n, m) => n + m.indices.length),
      super(vertices: const [], indices: const []) {
    if (vertexCount > 65535) {
      throw StateError('A merged batch may hold at most 65,535 vertices');
    }
    if (_meshes.length == 1) {
      positions = _meshes.single.positions;
      indices = _meshes.single.indices;
    }
  }

  final List<SceneMesh> _meshes;

  @override
  final int vertexCount;
  @override
  final int indexCount;

  // Only known for a single mesh. Nothing asks a merged one.
  @override
  // The parent fills its own with nothing.
  // ignore: overridden_fields
  Float32List positions = Float32List(0);
  @override
  // As above.
  // ignore: overridden_fields
  Uint16List indices = Uint16List(0);

  static const _numbers = 20;

  @override
  int get verticesBytes => vertexCount * _numbers * 4;

  @override
  int get indicesBytes => indexCount * 2;

  @override
  bool get recreateResource => !_made;
  bool _made = false;
  @override
  set recreateResource(bool value) => _made = !value;

  @override
  Aabb3 get aabb => _box;
  late final Aabb3 _box = () {
    final box = Aabb3.minMax(
      Vector3.all(double.infinity),
      Vector3.all(double.negativeInfinity),
    );
    final point = Vector3.zero();
    for (final mesh in _meshes) {
      for (var i = 0; i < mesh.positions.length; i += 3) {
        box.hullPoint(point..copyFromArray(mesh.positions, i));
      }
    }
    return box;
  }();

  /// Position, texture place, colour, normal, joints and weights of a corner.
  Float32List interleaved() {
    final all = Float32List(vertexCount * _numbers);
    var at = 0;
    for (final (number, mesh) in _meshes.indexed) {
      for (var i = 0; i < mesh.positions.length; i += 3) {
        for (var k = 0; k < 3; k++) {
          all[at + k] = mesh.positions[i + k];
          all[at + 5 + k] = mesh.colors[i + k];
          all[at + 9 + k] = mesh.normals[i + k];
        }
        all[at + 8] = 1;
        all[at + 12] = number.toDouble();
        at += _numbers;
      }
    }
    return all;
  }

  Uint16List _allIndices() {
    if (_meshes.length == 1) return _meshes.single.indices;
    final all = Uint16List(indexCount);
    var at = 0;
    var first = 0;
    for (final mesh in _meshes) {
      for (final index in mesh.indices) {
        all[at++] = first + index;
      }
      first += mesh.positions.length ~/ 3;
    }
    return all;
  }

  @override
  GpuBuffer createResource() =>
      GpuBackend.instance.createBuffer(
          storageMode: GpuStorageMode.hostVisible,
          sizeInBytes: verticesBytes + indicesBytes,
        )
        ..write(ByteData.sublistView(interleaved()))
        ..write(
          ByteData.sublistView(_allIndices()),
          destinationOffsetInBytes: verticesBytes,
        );
}
