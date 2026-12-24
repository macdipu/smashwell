import 'dart:math' as math;
import 'dart:ui' show Color;

import 'package:smashwell/render/scene_renderer.dart';
import 'package:smashwell_core/smashwell_core.dart' show SeededRandom;

/// A place in a model, in metres, with y up as in a GLB file.
typedef Spot = ({double x, double y, double z});

Spot spot(double x, double y, double z) => (x: x, y: y, z: z);

/// Which of the three colours of its [SceneLook] a face has.
enum Paint {
  /// [SceneLook.color].
  main,

  /// [SceneLook.shadeColor].
  second,

  /// [SceneLook.edgeColor].
  third,
}

/// One level cut through a rounded shape. Its colour goes on up to the next.
class Hoop {
  const Hoop(
    this.y,
    this.radius, {
    this.x = 0,
    this.z = 0,
    this.radiusZ,
    this.open = 1,
    this.paint = Paint.main,
    this.rough = 0,
  });

  final double x;
  final double y;
  final double z;
  final double radius;

  /// If it is not round.
  final double? radiusZ;

  /// The baked shadow, from 0 in the shade to 1 in the open.
  final double open;
  final Paint paint;

  /// How uneven it is, as a share of the radius.
  final double rough;
}

/// Corners and faces of one simple stand-in model. No engine type is in here.
class MeshMaker {
  MeshMaker([int seed = 0]) : random = SeededRandom(seed, stream: 0x3e54);

  final SeededRandom random;

  final List<double> positions = [];
  final List<double> normals = [];
  final List<double> opens = [];
  final List<int> paints = [];
  final List<int> indices = [];

  int get triangles => indices.length ~/ 3;

  /// From 0 up to 1.
  double next() => random.nextDouble();

  double between(double least, double most) => least + (most - least) * next();

  int _corner(Spot at, Spot normal, double open, Paint paint) {
    positions.addAll([at.x, at.y, at.z]);
    normals.addAll([normal.x, normal.y, normal.z]);
    opens.add(open);
    paints.add(paint.index);
    return opens.length - 1;
  }

  /// A flat face. Its corners go around against the clock, seen from outside.
  void face(
    Spot a,
    Spot b,
    Spot c, {
    double open = 1,
    Paint paint = Paint.main,
  }) {
    final normal = _normal(a, b, c);
    for (final corner in [a, b, c]) {
      indices.add(_corner(corner, normal, open, paint));
    }
  }

  static Spot _minus(Spot a, Spot b) => spot(a.x - b.x, a.y - b.y, a.z - b.z);

  static Spot _cross(Spot a, Spot b) =>
      spot(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x);

  static Spot _unit(Spot a) {
    final length = math.sqrt(a.x * a.x + a.y * a.y + a.z * a.z);
    if (length < 1e-9) return spot(0, 1, 0);
    return spot(a.x / length, a.y / length, a.z / length);
  }

  static Spot _normal(Spot a, Spot b, Spot c) =>
      _unit(_cross(_minus(b, a), _minus(c, a)));

  /// Skin around [hoops], which go from low to high.
  void loft(
    List<Hoop> hoops, {
    int sides = 10,
    bool smooth = true,
    bool top = true,
    bool bottom = false,
    double turn = 0,
  }) {
    final rows = [
      for (final hoop in hoops)
        [
          for (var i = 0; i < sides; i++)
            () {
              final angle = turn + i * 2 * math.pi / sides;
              final reach = 1 + hoop.rough * (2 * next() - 1);
              return spot(
                hoop.x + math.cos(angle) * hoop.radius * reach,
                hoop.y,
                hoop.z +
                    math.sin(angle) * (hoop.radiusZ ?? hoop.radius) * reach,
              );
            }(),
        ],
    ];
    void quad(int row, int i) {
      final j = (i + 1) % sides;
      final low = hoops[row];
      final high = hoops[row + 1];
      if (!smooth) {
        final open = (low.open + high.open) / 2;
        final (p, q) = (rows[row][i], rows[row][j]);
        final (s, t) = (rows[row + 1][i], rows[row + 1][j]);
        if (low.radius > 0) face(p, s, q, open: open, paint: low.paint);
        if (high.radius > 0) face(q, s, t, open: open, paint: low.paint);
        return;
      }
      Spot normalAt(int r, int k) {
        final down = rows[math.max(r - 1, 0)][k];
        final up = rows[math.min(r + 1, rows.length - 1)][k];
        final back = rows[r][(k - 1 + sides) % sides];
        final ahead = rows[r][(k + 1) % sides];
        if (hoops[r].radius < 1e-6) {
          return spot(0, r == 0 ? -1 : 1, 0);
        }
        return _unit(_cross(_minus(up, down), _minus(ahead, back)));
      }

      final p = _corner(rows[row][i], normalAt(row, i), low.open, low.paint);
      final q = _corner(rows[row][j], normalAt(row, j), low.open, low.paint);
      final s = _corner(
        rows[row + 1][i],
        normalAt(row + 1, i),
        high.open,
        low.paint,
      );
      final t = _corner(
        rows[row + 1][j],
        normalAt(row + 1, j),
        high.open,
        low.paint,
      );
      if (low.radius > 0) indices.addAll([p, s, q]);
      if (high.radius > 0) indices.addAll([q, s, t]);
    }

    for (var row = 0; row + 1 < rows.length; row++) {
      for (var i = 0; i < sides; i++) {
        quad(row, i);
      }
    }
    void cap(int row, {required bool up}) {
      final hoop = hoops[row];
      if (hoop.radius <= 0) return;
      final middle = spot(hoop.x, hoop.y, hoop.z);
      for (var i = 0; i < sides; i++) {
        final (p, q) = (rows[row][i], rows[row][(i + 1) % sides]);
        face(
          middle,
          up ? q : p,
          up ? p : q,
          open: hoop.open,
          paint: hoop.paint,
        );
      }
    }

    if (top) cap(rows.length - 1, up: true);
    if (bottom) cap(0, up: false);
  }

  /// A rounded lump. Its lower part lies in the shade.
  void lump(
    Spot at,
    double wide, {
    double? high,
    double? deep,
    int sides = 8,
    int rows = 4,
    bool smooth = true,
    Paint paint = Paint.main,
    double low = 0.45,
    double rough = 0,

    /// Leaves out the part under this share of its height, from -1 to 1.
    double from = -1,
  }) {
    final tall = high ?? wide;
    loft(
      [
        for (var i = 0; i <= rows; i++)
          () {
            final start = math.asin(from);
            final angle = start + (math.pi / 2 - start) * i / rows;
            final ends = i == rows || (i == 0 && from <= -1);
            return Hoop(
              at.y + math.sin(angle) * tall,
              ends ? 0 : math.cos(angle) * wide,
              radiusZ: math.cos(angle) * (deep ?? wide),
              x: at.x,
              z: at.z,
              open: low + (1 - low) * (0.5 + 0.5 * math.sin(angle)),
              paint: paint,
              rough: rough,
            );
          }(),
      ],
      sides: sides,
      smooth: smooth,
      top: false,
      turn: at.x * 7,
    );
  }

  /// A straight bar between two places.
  void bar(
    Spot from,
    Spot to,
    double thick, {
    double? thickEnd,
    int sides = 5,
    double open = 1,
    Paint paint = Paint.main,
  }) {
    final along = _unit(_minus(to, from));
    final side = _unit(
      _cross(along, along.y.abs() > 0.9 ? spot(1, 0, 0) : spot(0, 1, 0)),
    );
    final other = _cross(along, side);
    Spot at(Spot middle, double reach, int i) {
      final angle = i * 2 * math.pi / sides;
      final (c, s) = (math.cos(angle) * reach, math.sin(angle) * reach);
      return spot(
        middle.x + side.x * c + other.x * s,
        middle.y + side.y * c + other.y * s,
        middle.z + side.z * c + other.z * s,
      );
    }

    for (var i = 0; i < sides; i++) {
      final (p, q) = (at(from, thick, i), at(from, thick, i + 1));
      final end = thickEnd ?? thick;
      final (s, t) = (at(to, end, i), at(to, end, i + 1));
      face(p, q, s, open: open, paint: paint);
      if (end > 0) face(q, t, s, open: open, paint: paint);
    }
  }
}

/// A renderer that can also draw shapes made in code, and what open worlds
/// need. Only the prototype of the open worlds uses it.
abstract interface class MeshRenderer implements SceneRenderer {
  SceneModel mesh(MeshMaker shape);

  /// A dark line beside the bright edges of glass and around metal, for bright
  /// places. 0 leaves both as they are. Down to -1 it draws no line, but makes
  /// the flat glass clearer, for dark places.
  void setGlassContour(Color color, double strength);
}
