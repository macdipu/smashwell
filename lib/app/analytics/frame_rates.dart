import 'dart:ui' show FramePhase, FrameTiming;

import 'package:flutter/scheduler.dart' show SchedulerBinding;
import 'package:smashwell/render/engine_test/frame_log.dart';
import 'package:smashwell_core/smashwell_core.dart' show stepsPerSecond;

/// Measures how smoothly one run is drawn.
///
/// During the run it only notes the times that Flutter hands over anyway. All
/// is worked out in [result]. Time in which the run stood still is left out.
class FrameRates {
  /// Starts to listen. Call [stop] at the end.
  FrameRates() {
    SchedulerBinding.instance.addTimingsCallback(_onTimings);
  }

  final FrameLog _log = FrameLog();

  /// The first and the last frame of each stretch without a pause.
  final List<({int first, int last})> _stretches = [];
  int _start = 0;

  /// The one of the newest frame whose times are in.
  int _timedStretch = 0;

  bool _standsStill = true;

  /// Time in pauses so far, taken off the clock of the frames.
  int _paused = 0;

  /// The run stands still until the next [frame].
  void pause() => _standsStill = true;

  /// Call for each frame that the run plays in, with Flutter's own number. It
  /// leaves out numbers when the phone is slow, so a gap is not a pause.
  void frame(int number) {
    if (_standsStill) {
      _standsStill = false;
      _stretches.add((first: number, last: number));
    } else {
      _stretches.last = (first: _stretches.last.first, last: number);
    }
  }

  void _onTimings(List<FrameTiming> timings) {
    for (final timing in timings) {
      final number = timing.frameNumber;
      final stretch = _stretches.indexWhere(
        (stretch) => number >= stretch.first && number <= stretch.last,
      );
      if (stretch < 0) continue;
      _add(
        timing.timestampInMicroseconds(FramePhase.rasterFinish),
        // Its first frame may never get times.
        startsStretch: stretch != _timedStretch,
      );
      _timedStretch = stretch;
    }
  }

  void _add(int finish, {required bool startsStretch}) {
    final before = _log.lastFinish;
    if (before == null) {
      _start = finish;
    } else if (startsStretch) {
      // As if it came right after the last frame before the pause.
      _paused =
          finish - before - Duration.microsecondsPerSecond ~/ stepsPerSecond;
    }
    _log.add(finish: finish - _paused, build: 0, raster: 0);
  }

  void stop() => SchedulerBinding.instance.removeTimingsCallback(_onTimings);

  /// Of the frames whose times are in. Flutter hands them over up to a second
  /// late, so the last ones are missing. Null without a whole second.
  ({double average, int lowest})? get result {
    final last = _log.lastFinish;
    if (last == null) return null;
    final lowest = _log.lowestFps(_start, last);
    if (lowest == null) return null;
    return (average: _log.averageFps(_start, last), lowest: lowest);
  }
}
