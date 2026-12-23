import 'package:smashwell_core/smashwell_core.dart' show stepsPerSecond;

/// Turns frame times into fixed steps, and says how far between the last two
/// steps to draw.
///
/// It counts in whole units, 1/60 of a microsecond, so nothing drifts.
class FrameClock {
  /// More than this in one frame and the game slows down instead.
  static const maxStepsPerFrame = 5;

  static const int _unitsPerStep = Duration.microsecondsPerSecond;

  int _left = 0;

  /// How many steps to run for a frame that took [time].
  int advance(Duration time) {
    _left += time.inMicroseconds * stepsPerSecond;
    final due = _left ~/ _unitsPerStep;
    _left %= _unitsPerStep;
    return due > maxStepsPerFrame ? maxStepsPerFrame : due;
  }

  /// From 0, at the step before the last, to just under 1, at the last one.
  double get alpha => _left / _unitsPerStep;

  void reset() => _left = 0;
}
