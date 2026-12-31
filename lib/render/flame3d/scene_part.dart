import 'dart:math' as math;
import 'dart:ui' show Color;

import 'package:flame_3d/core.dart';
import 'package:flame_3d/resources.dart';
import 'package:smashwell/render/flame3d/raw_surface.dart';
import 'package:smashwell/render/land_mesh.dart';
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

  /// A level star with a reach of 1 m, white in the middle and with every other
  /// tip shorter. Made here for the same reason.
  factory ModelShape.star() {
    const tips = 12;
    // Tips and the notches between them, all as dark as a spark at its ends.
    final around = [
      for (var i = 0; i < 2 * tips; i++)
        if ((i.isOdd ? 0.2 : (i % 4 == 0 ? 1.0 : 0.7), i * math.pi / tips)
            case (final reach, final angle))
          Vector3(reach * math.cos(angle), 0, reach * math.sin(angle)),
    ];
    // The shader makes what is this high all white. See vertex_inputs.glsl.
    final middle = Vector3(0, 0.025, 0);
    return ModelShape(
      name: 'star',
      surface: Surface(
        vertices: [
          for (final corner in [middle, ...around])
            Vertex(position: corner, texCoord: Vector2.zero()),
        ],
        indices: [
          for (var i = 0; i < around.length; i++) ...[
            0, 1 + (i + 1) % around.length, 1 + i, //
          ],
        ],
      ),
      restTransform: Matrix4.identity(),
    );
  }

  /// A level disc around light that ends at [radius].
  factory ModelShape.halo(double radius) => ModelShape(
    name: 'halo',
    surface: Surface(
      vertices: [
        for (var i = 0; i < _haloCorners; i++)
          Vertex(
            position: Vector3(
              radius * haloReach * math.cos(i * 2 * math.pi / _haloCorners),
              0,
              -radius * haloReach * math.sin(i * 2 * math.pi / _haloCorners),
            ),
            texCoord: Vector2.zero(),
          ),
      ],
      indices: [
        for (var i = 1; i < _haloCorners - 1; i++) ...[0, i, i + 1],
      ],
    ),
    restTransform: Matrix4.identity(),
  );

  /// Eight faces around a point, all of them glowing.
  factory ModelShape.grain(double width) {
    final reach = width / 2;
    final corners = [
      for (final x in [reach, -reach])
        for (final y in [reach, -reach])
          for (final z in [reach, -reach])
            ...(x * y * z > 0)
                ? [Vector3(x, 0, 0), Vector3(0, y, 0), Vector3(0, 0, z)]
                : [Vector3(x, 0, 0), Vector3(0, 0, z), Vector3(0, y, 0)],
    ];
    return ModelShape(
      name: 'grain',
      surface: RawSurface.of([
        for (final corner in corners)
          Vertex(
            position: corner,
            texCoord: Vector2.zero(),
            normal: Vector3(0, 1, 0),
            // In the open, no light on it, and the slot of what glows.
            color: const Color(0xFFFF00FF),
          ),
      ]),
      restTransform: Matrix4.identity(),
    );
  }

  /// Land without a file.
  factory ModelShape.land(LandMesh mesh) => ModelShape(
    name: 'land',
    surface: RawSurface.of([
      for (final (:x, :y, :z, :normal, :shade, :slot) in mesh.corners)
        Vertex(
          position: Vector3(x, y, z),
          texCoord: Vector2.zero(),
          normal: Vector3(normal.x, normal.y, normal.z),
          color: Color.from(alpha: 1, red: shade, green: 0, blue: slot / 3),
        ),
    ]),
    restTransform: Matrix4.identity(),
  );

  /// One face across the view, just in front of the end of what the camera
  /// draws. Wide enough for a square picture, and more, for the shake.
  factory ModelShape.sky() {
    const ahead = 960.0;
    const wide = 1000.0;
    Vertex corner(double x, double y) => Vertex(
      position: Vector3(x * wide, y * wide, -ahead),
      texCoord: Vector2.zero(),
      normal: Vector3(0, 0, 1),
      color: const Color(0xFFFFFFFF),
    );
    return ModelShape(
      name: 'sky',
      surface: RawSurface.of([
        for (final (x, y) in const [
          (-1.0, -1.0), (1.0, -1.0), (1.0, 1.0), //
          (-1.0, -1.0), (1.0, 1.0), (-1.0, 1.0),
        ])
          corner(x, y),
      ]),
      restTransform: Matrix4.identity(),
    );
  }

  /// A level ring of one face, made here for the same reason.
  factory ModelShape.ring({required double radius, required double width}) {
    const steps = 48;
    final outer = radius + width;
    return ModelShape(
      name: 'ring',
      surface: Surface(
        vertices: [
          for (var i = 0; i < steps; i++)
            for (final reach in [radius, outer])
              Vertex(
                position: Vector3(
                  reach * math.cos(i * 2 * math.pi / steps),
                  0,
                  reach * math.sin(i * 2 * math.pi / steps),
                ),
                texCoord: Vector2.zero(),
              ),
        ],
        indices: [
          for (var i = 0; i < steps; i++)
            if ((2 * i, 2 * ((i + 1) % steps)) case (
              final here,
              final next,
            )) ...[
              here, next + 1, here + 1, //
              here, next, next + 1,
            ],
        ],
      ),
      restTransform: Matrix4.identity(),
    );
  }

  /// Level pieces of a ring, made here for the same reason.
  factory ModelShape.arcs({
    required double radius,
    required double width,
    required double span,
    required List<double> directions,
  }) {
    const steps = 6;
    return ModelShape(
      name: 'arcs',
      surface: Surface(
        vertices: [
          for (final direction in directions)
            for (var i = 0; i <= steps; i++)
              for (final reach in [radius, radius + width])
                Vertex(
                  position: Vector3(
                    reach * math.cos(direction + (i / steps - 0.5) * span),
                    0,
                    reach * math.sin(direction + (i / steps - 0.5) * span),
                  ),
                  texCoord: Vector2.zero(),
                ),
        ],
        indices: [
          for (var arc = 0; arc < directions.length; arc++)
            for (var i = 0; i < steps; i++)
              for (final corner in [0, 3, 1, 0, 2, 3])
                2 * (arc * (steps + 1) + i) + corner,
        ],
      ),
      restTransform: Matrix4.identity(),
    );
  }

  /// Upright strips that face the axis, made here for the same reason. They are
  /// lit like something level, so that they glow evenly all the way down.
  factory ModelShape.hangingLines(
    double length, {
    required double radius,
    required double width,
    required List<double> directions,
  }) => ModelShape(
    name: 'line',
    surface: Surface(
      vertices: [
        for (final direction in directions)
          for (final (side, y) in [
            (-1, 0.0),
            (1, 0.0),
            (1, -length),
            (-1, -length),
          ])
            Vertex(
              position: Vector3(
                radius * math.cos(direction) -
                    side * width / 2 * math.sin(direction),
                y,
                radius * math.sin(direction) +
                    side * width / 2 * math.cos(direction),
              ),
              texCoord: Vector2.zero(),
              normal: Vector3(0, 1, 0),
            ),
      ],
      indices: [
        for (var i = 0; i < directions.length; i++)
          for (final corner in [0, 2, 1, 0, 3, 2]) 4 * i + corner,
      ],
    ),
    restTransform: Matrix4.identity(),
  );

  /// How much further than its light the corners of a [ModelShape.halo] are.
  static final double haloReach = 1 / math.cos(math.pi / _haloCorners);
  static const _haloCorners = 8;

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

  /// Reach from [center] in the scene, with the file's own scale applied.
  late final double radius;

  /// [restTransform] without its move.
  late final Matrix4 restTurn = restTransform.clone()
    ..setTranslationRaw(0, 0, 0);

  /// Where the light of a gem is, and how far it reaches. The pieces of a gem
  /// share the light of the whole one: see [LoadedModel].
  late Vector3 heart = center;
  late double glowReach = radius;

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
  LoadedModel(this.shapes) {
    if (shapes.length > 1) _shareHeart();
  }

  /// Gives all shapes one [ModelShape.heart], the middle of the whole file.
  /// Each piece of a gem then keeps the colours it had before the gem broke.
  void _shareHeart() {
    final box = Aabb3();
    final corner = Vector3.zero();
    void eachCorner(void Function() use) {
      for (final shape in shapes) {
        final at = shape.surface.positions;
        for (var i = 0; i < at.length; i += 3) {
          corner.setValues(at[i], at[i + 1], at[i + 2]);
          shape.restTransform.transform3(corner);
          use();
        }
      }
    }

    var isFirst = true;
    eachCorner(() {
      if (isFirst) box.setCenterAndHalfExtents(corner, Vector3.zero());
      isFirst = false;
      box.hullPoint(corner);
    });
    final middle = box.center;
    var longest = 0.0;
    eachCorner(() {
      longest = math.max(longest, corner.distanceToSquared(middle));
    });
    for (final shape in shapes) {
      shape
        ..heart = Matrix4.inverted(shape.restTransform)
            .transform3(middle.clone())
        ..glowReach = math.sqrt(longest);
    }
  }

  final List<ModelShape> shapes;

  /// All shapes as one surface, once it was needed. Every batch that holds the
  /// model once can use the same one.
  Surface? joined;

  /// Many copies as one surface, by their number. See [joined].
  final Map<int, Surface> repeated = {};

  @override
  double standOff({required double turn, required double free}) {
    final (sin, cos) = (math.sin(turn), math.cos(turn));
    var most = 0.0;
    for (final shape in shapes) {
      final at = shape.surface.positions;
      for (var i = 0; i < at.length; i += 3) {
        final out = at[i] * cos + at[i + 2] * sin;
        final beside = at[i + 2] * cos - at[i] * sin;
        final square = free * free - beside * beside;
        if (square > 0) most = math.max(most, math.sqrt(square) - out);
      }
    }
    return most;
  }

  @override
  late final ({double height, double radius}) reach = _reach();

  ({double height, double radius}) _reach() {
    var (height, square) = (double.negativeInfinity, 0.0);
    for (final shape in shapes) {
      final at = shape.surface.positions;
      for (var i = 0; i < at.length; i += 3) {
        height = math.max(height, at[i + 1]);
        square = math.max(square, at[i] * at[i] + at[i + 2] * at[i + 2]);
      }
    }
    return (height: height, radius: math.sqrt(square));
  }

  @override
  double? heightAt(double x, double z) {
    double? highest;
    for (final shape in shapes) {
      final at = shape.surface.positions;
      final order = shape.surface.indices;
      for (var i = 0; i < order.length; i += 3) {
        final (a, b, c) = (3 * order[i], 3 * order[i + 1], 3 * order[i + 2]);
        final (ax, az) = (at[a] - x, at[a + 2] - z);
        final (bx, bz) = (at[b] - x, at[b + 2] - z);
        final (cx, cz) = (at[c] - x, at[c + 2] - z);
        // Twice the areas of the three faces with the place as a corner.
        final toA = bx * cz - cx * bz;
        final toB = cx * az - ax * cz;
        final toC = ax * bz - bx * az;
        final all = toA + toB + toC;
        // On edge, or not above each other.
        if (all.abs() < 1e-9) continue;
        const slack = -1e-6;
        if (toA / all < slack || toB / all < slack || toC / all < slack) {
          continue;
        }
        final y = (at[a + 1] * toA + at[b + 1] * toB + at[c + 1] * toC) / all;
        if (highest == null || y > highest) highest = y;
      }
    }
    return highest;
  }

  /// Whether every surface has been drawn before a run needed it.
  bool warm = false;

  @override
  List<String> get partNames => [for (final shape in shapes) shape.name];

  @override
  int get triangleCount =>
      shapes.fold(0, (sum, shape) => sum + shape.triangleCount);

  @override
  ({double x, double up, double z}) originOf(int part) {
    final rest = shapes[part].restTransform;
    return (x: rest.entry(0, 3), up: rest.entry(1, 3), z: rest.entry(2, 3));
  }
}

class PlacedPart implements ScenePart {
  PlacedPart(this._shape, this.space);

  ModelShape _shape;
  ModelShape get shape => _shape;

  final SceneSpace space;

  final Vector3 _offset = Vector3.zero();

  /// What [turnTo] says, and the same after the lean of [slope].
  final Quaternion _own = Quaternion.identity();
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
  double get size => _unit.x;

  @override
  set size(double value) {
    _unit.setValues(value, value, value);
    _dirty = true;
  }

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
    _own.setEuler(y, x, z);
    _lean();
  }

  double? _slope;

  @override
  double? get slope => _slope;

  @override
  set slope(double? value) {
    if (value == _slope) return;
    _slope = value;
    _lean();
  }

  void _lean() {
    _turn.setFrom(_own);
    if (_slope case final slope?) {
      _turn.setFrom(
        Quaternion.axisAngle(_acrossAxis, SceneSpace.leanOf(slope)) * _own,
      );
    }
    _dirty = true;
  }

  static final Vector3 _acrossAxis = Vector3(1, 0, 0);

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

  void writeHeart(Vector3 out) {
    out.setFrom(shape.heart);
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
