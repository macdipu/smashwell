/// The one place that turns depth into scene position.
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
}
