import 'dart:math' as math;

import 'package:flame_3d/core.dart';
import 'package:flame_3d/resources.dart';
import 'package:smashwell/render/scene_renderer.dart';
import 'package:smashwell/render/scene_space.dart';

/// One shape from a GLB file, with its place in that file already worked out.
class ModelShape {
  ModelShape({
    required this.name,
    required this.surface,
    required this.restTransform,
  }) : center = surface.aabb.center {
    radius = _measureRadius();
  }

  final String name;
  final Surface surface;
  final Matrix4 restTransform;
  final Vector3 center;

  /// Reach from [center] in the scene, with the file's own scale applied.
  late final double radius;

  int get triangleCount => surface.indexCount ~/ 3;

  double _measureRadius() {
    final positions = surface.positions;
    final arm = Vector3.zero();
    var longest = 0.0;
    for (var i = 0; i < positions.length; i += 3) {
      arm
        ..setValues(positions[i], positions[i + 1], positions[i + 2])
        ..sub(center);
      restTransform.rotate3(arm);
      longest = math.max(longest, arm.length2);
    }
    return math.sqrt(longest);
  }
}

class LoadedModel implements SceneModel {
  LoadedModel(this.shapes);

  final List<ModelShape> shapes;

  @override
  List<String> get partNames => [for (final shape in shapes) shape.name];

  @override
  int get triangleCount =>
      shapes.fold(0, (sum, shape) => sum + shape.triangleCount);
}

class PlacedPart implements ScenePart {
  PlacedPart(this.shape, this.space);

  final ModelShape shape;
  final SceneSpace space;

  final Vector3 _offset = Vector3.zero();
  final Quaternion _turn = Quaternion.identity();
  final Vector3 _unit = Vector3.all(1);
  final Matrix4 _matrix = Matrix4.identity();
  bool _dirty = true;

  @override
  String get name => shape.name;

  @override
  bool visible = true;

  @override
  double fade = 1;

  @override
  void moveTo({required double x, required double depth, required double z}) {
    _offset.setValues(x, space.yFromDepth(depth), z);
    _dirty = true;
  }

  /// Turns around the part's own origin, in radians.
  @override
  void turnTo({required double x, required double y, required double z}) {
    _turn.setEuler(y, x, z);
    _dirty = true;
  }

  Matrix4 get matrix {
    if (_dirty) {
      final rest = shape.restTransform;
      _matrix
        ..setFromTranslationRotationScale(_offset, _turn, _unit)
        ..setEntry(0, 3, _offset.x + rest.entry(0, 3))
        ..setEntry(1, 3, _offset.y + rest.entry(1, 3))
        ..setEntry(2, 3, _offset.z + rest.entry(2, 3));
      _matrix.multiply(_restWithoutMove);
      _dirty = false;
    }
    return _matrix;
  }

  late final Matrix4 _restWithoutMove = shape.restTransform.clone()
    ..setTranslationRaw(0, 0, 0);

  void writeCenter(Vector3 out) {
    out.setFrom(shape.center);
    matrix.transform3(out);
  }
}
