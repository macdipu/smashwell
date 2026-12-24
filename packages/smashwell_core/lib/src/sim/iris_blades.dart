import 'dart:math' as math;
import 'dart:typed_data';

/// The blades of an iris pane and how they move.
///
/// Closed, the pane is a full circle, cut by straight lines from its middle
/// into equal blades. Blade 0 lies between +x and the first line towards +z,
/// and the others follow in that direction. Every shard belongs to one blade.
///
/// To open, each blade slides without turning, at a right angle to its own
/// middle line and towards +z of it. Neighbours then keep touching along their
/// whole common line, and never overlap. What opens in the middle is a regular
/// polygon with one side for each blade.
class IrisBlades {
  IrisBlades(this.count) : _x = Float64List(count), _z = Float64List(count) {
    final half = math.pi / count;
    for (var blade = 0; blade < count; blade++) {
      final direction = (2 * blade + 1) * half + math.pi / 2;
      _x[blade] = math.cos(direction) / math.cos(half);
      _z[blade] = math.sin(direction) / math.cos(half);
    }
  }

  final int count;

  /// How far each blade slides for an opening of 1.
  final Float64List _x;
  final Float64List _z;

  /// The blade at ([x], [z]) in a closed pane that is not turned.
  int bladeAt(double x, double z) {
    final angle = math.atan2(z, x);
    final turn = angle < 0 ? angle + 2 * math.pi : angle;
    return math.min(count - 1, (turn * count / (2 * math.pi)).floor());
  }

  /// How far a blade has moved from its closed place, before the pane is
  /// turned. The [opening] is that of `PaneState.opening`, from the middle to
  /// each side of the polygon.
  double shiftX(int blade, double opening) => opening * _x[blade];
  double shiftZ(int blade, double opening) => opening * _z[blade];
}
