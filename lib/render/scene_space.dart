/// The one place that turns depth into scene position.
///
/// Depth is positive metres going down. The scene uses `y = -depth`, measured
/// from [originDepth], which moves down so scene numbers stay small.
class SceneSpace {
  double originDepth = 0;

  double yFromDepth(double depth) => originDepth - depth;
}
