import 'dart:math' as math;

typedef LandPoint = ({double x, double y, double z});

/// One corner of a face: where it is, its normal, its baked shadow from 0 to 1
/// (in the open) and which of the four colours of a look it has.
typedef LandCorner = ({
  double x,
  double y,
  double z,
  LandPoint normal,
  double shade,
  int slot,
});

/// A simple shape made in code, in metres, with y up and -z ahead. Every three
/// [corners] are a face, against the clock seen from outside.
class LandMesh {
  final List<LandCorner> corners = [];

  int get faces => corners.length ~/ 3;

  /// Adds a face with the slot of one of the colours. Without [normals] it is
  /// flat.
  void face(
    LandPoint a,
    LandPoint b,
    LandPoint c, {
    required int slot,
    List<LandPoint>? normals,
    List<double> shades = const [1, 1, 1],
  }) {
    final flat = normals == null ? normalOf(a, b, c) : null;
    for (final (i, at) in [a, b, c].indexed) {
      corners.add((
        x: at.x,
        y: at.y,
        z: at.z,
        normal: flat ?? normals![i],
        shade: shades[i],
        slot: slot,
      ));
    }
  }

  /// Two faces. Its corners go around it.
  void quad(
    LandPoint a,
    LandPoint b,
    LandPoint c,
    LandPoint d, {
    required int slot,
    List<double> shades = const [1, 1, 1, 1],
  }) {
    face(a, b, c, slot: slot, shades: [shades[0], shades[1], shades[2]]);
    face(a, c, d, slot: slot, shades: [shades[0], shades[2], shades[3]]);
  }

  /// A bar with four sides and no ends, [width] thick.
  void bar(LandPoint from, LandPoint to, double width, {required int slot}) {
    final way = unit(_minus(to, from));
    // Anything that is not along the bar.
    final helper = way.y.abs() > 0.9
        ? (x: 1.0, y: 0.0, z: 0.0)
        : (x: 0.0, y: 1.0, z: 0.0);
    final side = unit(cross(way, helper));
    final other = cross(way, side);
    LandPoint edge(LandPoint at, int i) {
      final (s, o) = const [(1, 1), (-1, 1), (-1, -1), (1, -1)][i % 4];
      final half = width / 2;
      return (
        x: at.x + half * (s * side.x + o * other.x),
        y: at.y + half * (s * side.y + o * other.y),
        z: at.z + half * (s * side.z + o * other.z),
      );
    }

    for (var i = 0; i < 4; i++) {
      quad(
        edge(from, i),
        edge(from, i + 1),
        edge(to, i + 1),
        edge(to, i),
        slot: slot,
      );
    }
  }

  /// The side of a cone with its tip up.
  void cone(
    LandPoint foot, {
    required double radius,
    required double height,
    required int sides,
    required int slot,
    double footShade = 1,
    double turn = 0,
  }) {
    final tip = (x: foot.x, y: foot.y + height, z: foot.z);
    LandPoint around(int i) {
      final angle = turn + i * 2 * math.pi / sides;
      return (
        x: foot.x + radius * math.cos(angle),
        y: foot.y,
        z: foot.z - radius * math.sin(angle),
      );
    }

    for (var i = 0; i < sides; i++) {
      face(
        around(i),
        around(i + 1),
        tip,
        slot: slot,
        shades: [footShade, footShade, 1],
      );
    }
  }

  static LandPoint normalOf(LandPoint a, LandPoint b, LandPoint c) =>
      unit(cross(_minus(b, a), _minus(c, a)));

  static LandPoint unit(LandPoint v) {
    final length = math.sqrt(v.x * v.x + v.y * v.y + v.z * v.z);
    return (x: v.x / length, y: v.y / length, z: v.z / length);
  }

  static LandPoint cross(LandPoint a, LandPoint b) => (
    x: a.y * b.z - a.z * b.y,
    y: a.z * b.x - a.x * b.z,
    z: a.x * b.y - a.y * b.x,
  );

  static LandPoint _minus(LandPoint a, LandPoint b) =>
      (x: a.x - b.x, y: a.y - b.y, z: a.z - b.z);
}
