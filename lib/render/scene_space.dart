import 'dart:math' as math;

/// The one place that turns depth into scene position, and directions of the
/// turned world into those of the scene.
///
/// Depth is positive metres going down. The scene uses `y = -depth`, measured
/// from [originDepth], which moves down so scene numbers stay small.
class SceneSpace {
  double originDepth = 0;

  /// How often the origin moves.
  static const originStep = 1000.0;

  /// Keeps the origin less than [originStep] above [depth].
  void follow(double depth) =>
      originDepth = (depth / originStep).floorToDouble() * originStep;

  double yFromDepth(double depth) => originDepth - depth;

  /// Turns a direction's part along y into metres going down.
  static double downFromY(double y) => -y;

  /// How far something is turned around +x to stand in a land that the flight
  /// goes down through at [slope] radians below the horizon. In its file y is
  /// up and -z is ahead. With a slope of 0, ahead is the way of the flight and
  /// up is the top of the picture, -z of the scene.
  static double leanOf(double slope) => slope - math.pi / 2;

  /// A direction in that land as one of the scene.
  static ({double x, double y, double z}) fromLand({
    required double right,
    required double up,
    required double ahead,
    required double slope,
  }) {
    final (sin, cos) = (math.sin(slope), math.cos(slope));
    return (x: right, y: up * sin - ahead * cos, z: -up * cos - ahead * sin);
  }
}
