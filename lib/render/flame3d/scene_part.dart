import 'dart:math' as math;
import 'dart:ui' show Color;

import 'package:flame_3d/core.dart';
import 'package:flame_3d/resources.dart';
import 'package:smashwell/render/open_world/mesh_maker.dart';
import 'package:smashwell/render/scene_renderer.dart';
import 'package:smashwell/render/scene_space.dart';

/// One shape from a GLB file, with its place in that file already worked out.
class ModelShape {
  ModelShape({
    required this.name,
    required this.surface,
    required this.restTransform,
    this.shades,
  }) : center = surface.aabb.center {
    radius = _measureRadius();
  }

  /// A thin dart with 8 faces, made here because it is too simple for a file.
  factory ModelShape.spark(double length) {
    final wide = length * 0.05;
    final front = Vector3(length * 0.3, 0, 0);
    final back = Vector3(length * -0.7, 0, 0);
    final around = [
      Vector3(0, wide, 0),
      Vector3(0, 0, wide),
      Vector3(0, -wide, 0),
      Vector3(0, 0, -wide),
    ];
    // Every face has its own corners, so it gets its own normal.
    final corners = [
      for (var i = 0; i < 4; i++) ...[
        front, around[i], around[(i + 1) % 4], //
        back, around[(i + 1) % 4], around[i],
      ],
    ];
    return ModelShape(
      name: 'spark',
      surface: Surface(
        vertices: [
          for (final corner in corners)
            Vertex(position: corner, texCoord: Vector2.zero()),
        ],
        indices: [for (var i = 0; i < corners.length; i++) i],
      ),
      restTransform: Matrix4.identity(),
    );
  }

  /// A shape made in code.
  factory ModelShape.made(MeshMaker mesh) => ModelShape(
    name: 'made',
    surface: Surface(
      vertices: [
        for (var i = 0; i < mesh.opens.length; i++)
          Vertex(
            position: Vector3(
              mesh.positions[3 * i],
              mesh.positions[3 * i + 1],
              mesh.positions[3 * i + 2],
            ),
            normal: Vector3(
              mesh.normals[3 * i],
              mesh.normals[3 * i + 1],
              mesh.normals[3 * i + 2],
            ),
            texCoord: Vector2.zero(),
            color: paintAsColor(mesh.opens[i], mesh.paints[i]),
          ),
      ],
      indices: mesh.indices,
    ),
    restTransform: Matrix4.identity(),
    shades: mesh.opens,
  );

  final String name;
  final Surface surface;
  final Matrix4 restTransform;
  final Vector3 center;

  /// The baked shadow at each vertex of [surface], from 0 in the shade to 1 in
  /// the open. Null if the file has none, which counts as open.
  final List<double>? shades;

  /// How a vertex holds a shade. Its opacity must stay 1.
  static Color shadeAsColor(double shade) =>
      Color.from(alpha: 1, red: shade, green: 1, blue: 1);

  /// Green says which of three colours a vertex has: 1, 0.5 or 0.
  static Color paintAsColor(double shade, int paint) =>
      Color.from(alpha: 1, red: shade, green: 1 - paint / 2, blue: 1);

  /// Reach from [center] in the scene, with the file's own scale applied.
  late final double radius;

  /// [restTransform] without its move.
  late final Matrix4 restTurn = restTransform.clone()
    ..setTranslationRaw(0, 0, 0);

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

  /// All shapes as one surface, once it was needed. Every batch that holds the
  /// model once can use the same one.
  Surface? joined;

  /// Whether every surface has been drawn before a run needed it.
  bool warm = false;

  @override
  List<String> get partNames => [for (final shape in shapes) shape.name];

  @override
  int get triangleCount =>
      shapes.fold(0, (sum, shape) => sum + shape.triangleCount);

  @override
  ({double x, double z}) originOf(int part) {
    final rest = shapes[part].restTransform;
    return (x: rest.entry(0, 3), z: rest.entry(2, 3));
  }
}

class PlacedPart implements ScenePart {
  PlacedPart(this._shape, this.space);

  ModelShape _shape;
  ModelShape get shape => _shape;

  final SceneSpace space;

  final Vector3 _offset = Vector3.zero();
  final Quaternion _turn = Quaternion.identity();
  final Vector3 _unit = Vector3.all(1);
  final Matrix4 _matrix = Matrix4.identity();
  bool _dirty = true;
  double _depth = 0;
  double _placedOrigin = 0;

  @override
  String get name => shape.name;

  @override
  bool visible = true;

  @override
  double fade = 1;

  @override
  void moveTo({required double x, required double depth, required double z}) {
    _offset
      ..x = x
      ..z = z;
    _depth = depth;
    _dirty = true;
  }

  /// Turns around the part's own origin, in radians.
  @override
  void turnTo({required double x, required double y, required double z}) {
    _turn.setEuler(y, x, z);
    _dirty = true;
  }

  Matrix4 get matrix {
    // A part that never moves must still follow the scene's origin.
    if (_dirty || _placedOrigin != space.originDepth) {
      _offset.y = space.yFromDepth(_depth);
      _placedOrigin = space.originDepth;
      final rest = shape.restTransform;
      _matrix
        ..setFromTranslationRotationScale(_offset, _turn, _unit)
        ..setEntry(0, 3, _offset.x + rest.entry(0, 3))
        ..setEntry(1, 3, _offset.y + rest.entry(1, 3))
        ..setEntry(2, 3, _offset.z + rest.entry(2, 3));
      _matrix.multiply(shape.restTurn);
      _dirty = false;
    }
    return _matrix;
  }

  void writeCenter(Vector3 out) {
    out.setFrom(shape.center);
    matrix.transform3(out);
  }
}

class SlotPart extends PlacedPart implements SceneSlot {
  SlotPart(super._shape, super.space, this.look) {
    visible = false;
  }

  SceneLook look;

  @override
  void show(SceneModel model, SceneLook look, {int part = 0}) {
    this.look = look;
    final next = (model as LoadedModel).shapes[part];
    if (identical(next, _shape)) return;
    _shape = next;
    _dirty = true;
  }
}
