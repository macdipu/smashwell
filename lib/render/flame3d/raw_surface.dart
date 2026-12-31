import 'dart:typed_data';

import 'package:flame_3d/core.dart';
import 'package:flame_3d/graphics.dart';
import 'package:flame_3d/resources.dart';

/// A [Surface] whose numbers are packed already.
///
/// flame_3d 0.3.2 packs them in the constructor of [Surface], one object for
/// each corner, which takes milliseconds for a model of an open world. This one
/// gives it nothing to pack and answers for it. After an upgrade, read
/// `lib/src/resources/mesh/surface.dart` and `GraphicsDevice.bindGeometry`
/// again.
class RawSurface extends Surface {
  RawSurface(this._corners, this._order, [this._ends = const []])
    : assert(_corners.length % floats == 0, 'whole corners only'),
      super(vertices: const [], indices: const []);

  /// Each three corners are a face.
  factory RawSurface.of(List<Vertex> corners) {
    final packed = Float32List(corners.length * floats);
    for (final (i, corner) in corners.indexed) {
      packed.setAll(i * floats, corner.storage);
    }
    return RawSurface(
      packed,
      Uint16List.fromList([for (var i = 0; i < corners.length; i++) i]),
    );
  }

  /// All of them as one, each with its number as the joint of its corners.
  factory RawSurface.merge(List<RawSurface> surfaces) {
    final corners = surfaces.fold(0, (sum, s) => sum + s.vertexCount);
    if (corners > 65535) {
      throw StateError('A merged batch may hold at most 65,535 vertices');
    }
    final packed = Float32List(corners * floats);
    final order = Uint16List(
      surfaces.fold(0, (sum, surface) => sum + surface.indexCount),
    );
    final ends = <int>[];
    var corner = 0;
    var place = 0;
    for (final (number, surface) in surfaces.indexed) {
      packed.setAll(corner * floats, surface._corners);
      for (var i = 0; i < surface.vertexCount; i++) {
        packed[(corner + i) * floats + _joint] = number.toDouble();
      }
      for (final index in surface._order) {
        order[place++] = corner + index;
      }
      corner += surface.vertexCount;
      ends.add(place);
    }
    return RawSurface(packed, order, ends);
  }

  /// How many numbers a corner has: see `Vertex.storage` in flame_3d. Position,
  /// texture place, colour, normal, joints and weights.
  static const floats = 20;
  static const paint = 5;
  static const normal = 9;
  static const _joint = 12;

  final Float32List _corners;
  final Uint16List _order;

  /// Where each part ends in [_order], if this was made by [RawSurface.merge].
  final List<int> _ends;

  /// Draws only the first [count] parts of a merged surface from now on.
  void showParts(int count) => indexCount = _ends[count - 1];

  @override
  Float32List get positions => _positions;
  late final Float32List _positions = Float32List.fromList([
    for (var i = 0; i < _corners.length; i += floats) ...[
      _corners[i],
      _corners[i + 1],
      _corners[i + 2],
    ],
  ]);

  @override
  Uint16List get indices => _order;

  @override
  Aabb3 get aabb => _aabb;
  late final Aabb3 _aabb = _box();

  Aabb3 _box() {
    final at = positions;
    final box = Aabb3.minMax(
      Vector3(at[0], at[1], at[2]),
      Vector3(at[0], at[1], at[2]),
    );
    for (var i = 3; i < at.length; i += 3) {
      box.hullPoint(Vector3(at[i], at[i + 1], at[i + 2]));
    }
    return box;
  }

  @override
  int get verticesBytes => _corners.lengthInBytes;
  @override
  int get vertexCount => _corners.length ~/ floats;
  @override
  int get indicesBytes => _order.lengthInBytes;

  /// How many corners of faces the next draw call goes through.
  @override
  late int indexCount = _order.length;

  bool _made = false;

  @override
  bool get recreateResource => !_made;

  @override
  GpuBuffer createResource() {
    final buffer =
        GpuBackend.instance.createBuffer(
            storageMode: GpuStorageMode.hostVisible,
            sizeInBytes: verticesBytes + indicesBytes,
          )
          ..write(ByteData.sublistView(_corners))
          ..write(
            ByteData.sublistView(_order),
            destinationOffsetInBytes: verticesBytes,
          );
    _made = true;
    return buffer;
  }
}
