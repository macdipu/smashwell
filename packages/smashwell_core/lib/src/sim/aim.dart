import 'dart:math' as math;

/// The direction of a throw, seen from the camera. Always has length 1.
///
/// `x` and `z` run across the shaft and `depth` runs down, as in level data.
class Aim {
  /// Points towards an offset from the camera, of any length. [depth] must be
  /// above 0, because the camera only sees what is below it.
  factory Aim({required double x, required double depth, required double z}) {
    final length = math.sqrt(x * x + depth * depth + z * z);
    if (!length.isFinite || depth <= 0) {
      throw ArgumentError('An aim must be finite and point down: $x $depth $z');
    }
    return Aim._(x / length, depth / length, z / length);
  }

  const Aim._(this.x, this.depth, this.z);

  final double x;
  final double depth;
  final double z;
}
