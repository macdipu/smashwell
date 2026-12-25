import 'dart:math' as math;
import 'dart:typed_data';

/// The corners of a convex shape, in the order in which the sum of
/// (x1 z2 - x2 z1) over the edges is above 0.
class ConvexOutline {
  ConvexOutline(List<(double, double)> corners)
    : _x = Float64List.fromList([for (final (x, _) in corners) x]),
      _z = Float64List.fromList([for (final (_, z) in corners) z]);

  final Float64List _x;
  final Float64List _z;

  int _after(int corner) => corner + 1 == _x.length ? 0 : corner + 1;

  /// The edge nearest to a point outside, named by its first corner, or -1 if
  /// the point is inside or on the edge.
  int nearestEdge(double x, double z) {
    var isInside = true;
    var nearest = -1;
    var least = double.infinity;
    for (var i = 0; i < _x.length; i++) {
      final j = _after(i);
      final cross =
          (_x[j] - _x[i]) * (z - _z[i]) - (_z[j] - _z[i]) * (x - _x[i]);
      // A point is nearest to an edge that it is on the outer side of.
      if (cross >= 0) continue;
      isInside = false;
      final dx = x - nearestX(i, x, z);
      final dz = z - nearestZ(i, x, z);
      final square = dx * dx + dz * dz;
      if (square < least) {
        least = square;
        nearest = i;
      }
    }
    return isInside ? -1 : nearest;
  }

  /// How far along an edge the point nearest to ([x], [z]) is, from 0 to 1.
  double _along(int edge, double x, double z) {
    final next = _after(edge);
    final dx = _x[next] - _x[edge];
    final dz = _z[next] - _z[edge];
    final along =
        ((x - _x[edge]) * dx + (z - _z[edge]) * dz) / (dx * dx + dz * dz);
    return along.clamp(0.0, 1.0);
  }

  double nearestX(int edge, double x, double z) =>
      _x[edge] + (_x[_after(edge)] - _x[edge]) * _along(edge, x, z);

  double nearestZ(int edge, double x, double z) =>
      _z[edge] + (_z[_after(edge)] - _z[edge]) * _along(edge, x, z);

  /// 0 inside.
  double distance(double x, double z) {
    final edge = nearestEdge(x, z);
    if (edge < 0) return 0;
    final dx = x - nearestX(edge, x, z);
    final dz = z - nearestZ(edge, x, z);
    return math.sqrt(dx * dx + dz * dz);
  }

  /// The point on which the shape would balance.
  (double, double) get areaCentre {
    // Weighs triangles from the first corner, by twice their area.
    var total = 0.0;
    var x = 0.0;
    var z = 0.0;
    for (var i = 1; i + 1 < _x.length; i++) {
      final area =
          (_x[i] - _x[0]) * (_z[i + 1] - _z[0]) -
          (_x[i + 1] - _x[0]) * (_z[i] - _z[0]);
      total += area;
      x += area * (_x[0] + _x[i] + _x[i + 1]) / 3;
      z += area * (_z[0] + _z[i] + _z[i + 1]) / 3;
    }
    return (x / total, z / total);
  }

  /// Whether all of it is on the +z side of the line from the origin in the
  /// direction ([dx], [dz]), when that is +x. It must have length 1. A corner
  /// may be [slack] metres off.
  bool isBeside(double dx, double dz, double slack) {
    for (var i = 0; i < _x.length; i++) {
      if (dx * _z[i] - dz * _x[i] < -slack) return false;
    }
    return true;
  }

  /// Whether the corners run the right way and there is no dent. Corners are
  /// rounded in the file, so one may be [slack] metres off.
  bool isConvex(double slack) {
    for (var i = 0; i < _x.length; i++) {
      final j = _after(i);
      final dx = _x[j] - _x[i];
      final dz = _z[j] - _z[i];
      final length = math.sqrt(dx * dx + dz * dz);
      if (length == 0) return false;
      var widest = 0.0;
      for (var k = 0; k < _x.length; k++) {
        final side = (dx * (_z[k] - _z[i]) - dz * (_x[k] - _x[i])) / length;
        if (side < -slack) return false;
        widest = math.max(widest, side);
      }
      if (widest <= slack) return false;
    }
    return true;
  }
}
