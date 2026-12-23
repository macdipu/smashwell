import 'dart:math' as math;
import 'dart:typed_data';

/// The numbers for one stretch of time.
class FrameSummary {
  const FrameSummary({
    required this.seconds,
    required this.frames,
    required this.averageFps,
    required this.lowestFps,
    required this.onePercentWorstMs,
    required this.worstMs,
    required this.framesOver22Ms,
    required this.averageBuildMs,
    required this.averageRasterMs,
  });

  final double seconds;
  final int frames;
  final double averageFps;

  /// The fewest frames finished in any 1-second window, wherever it starts.
  /// Null if the stretch is shorter than 1 second.
  final int? lowestFps;

  /// 99% of frames took this long or less.
  final double onePercentWorstMs;

  /// The longest wait for a frame, including a wait that began in this stretch
  /// and ended after it.
  final double worstMs;

  /// 22 ms is one frame at 45 fps, the lowest rate gate 1 allows.
  final int framesOver22Ms;

  /// Time spent on Flutter's UI thread and raster thread.
  final double averageBuildMs;
  final double averageRasterMs;
}

/// Remembers every frame, so nothing is worked out while the test runs.
///
/// All times are microseconds on the clock of Flutter's `FrameTiming`. A frame
/// time is the gap between two frames being finished, so it includes frames
/// that were skipped.
class FrameLog {
  static const _second = 1000000;
  static const _slowUs = 22000;

  // Room for 5 minutes at 120 Hz and the warm-up. Grows if that is too small.
  Int64List _finish = Int64List(48000);
  Int32List _build = Int32List(48000);
  Int32List _raster = Int32List(48000);
  int _length = 0;

  int get length => _length;

  int? get lastFinish => _length == 0 ? null : _finish[_length - 1];

  void clear() => _length = 0;

  void add({required int finish, required int build, required int raster}) {
    if (_length == _finish.length) {
      _finish = Int64List(_length * 2)..setAll(0, _finish);
      _build = Int32List(_length * 2)..setAll(0, _build);
      _raster = Int32List(_length * 2)..setAll(0, _raster);
    }
    _finish[_length] = finish;
    _build[_length] = build;
    _raster[_length] = raster;
    _length++;
  }

  /// The first frame that finished after [time].
  int _firstAfter(int time) {
    var low = 0;
    var high = _length;
    while (low < high) {
      final middle = (low + high) >> 1;
      if (_finish[middle] > time) {
        high = middle;
      } else {
        low = middle + 1;
      }
    }
    return low;
  }

  /// Frames finished after [from] and up to [to], per second.
  double averageFps(int from, int to) => to <= from
      ? 0
      : (_firstAfter(to) - _firstAfter(from)) * _second / (to - from);

  /// See [FrameSummary.lowestFps]. A freeze counts too, because the window
  /// may hold no frames at all.
  int? lowestFps(int from, int to) {
    if (to - from < _second) return null;
    final first = _firstAfter(from);
    final end = _firstAfter(to);
    // The count is lowest in windows that start right after a frame, or right
    // at the beginning.
    var windowEnd = first;
    int? lowest;
    for (var i = first - 1; i < end; i++) {
      final start = i < first ? from : _finish[i];
      if (start + _second > to) break;
      while (windowEnd < end && _finish[windowEnd] <= start + _second) {
        windowEnd++;
      }
      final count = windowEnd - i - 1;
      if (lowest == null || count < lowest) lowest = count;
    }
    return lowest;
  }

  FrameSummary summary(int from, int to) {
    final first = _firstAfter(from);
    final end = _firstAfter(to);
    final frames = end - first;
    // The first frame ever has no frame before it to measure from.
    final gapStart = math.max(first, 1);
    final gaps = Int32List(math.max(0, end - gapStart));
    var over = 0;
    for (var i = 0; i < gaps.length; i++) {
      final gap = _finish[gapStart + i] - _finish[gapStart + i - 1];
      gaps[i] = gap;
      if (gap > _slowUs) over++;
    }
    gaps.sort();
    var worst = gaps.isEmpty ? 0 : gaps.last;
    if (end > 0 && end < _length) {
      worst = math.max(worst, _finish[end] - _finish[end - 1]);
    }
    var build = 0;
    var raster = 0;
    for (var i = first; i < end; i++) {
      build += _build[i];
      raster += _raster[i];
    }
    return FrameSummary(
      seconds: (to - from) / _second,
      frames: frames,
      averageFps: averageFps(from, to),
      lowestFps: lowestFps(from, to),
      onePercentWorstMs: gaps.isEmpty
          ? 0
          : gaps[(gaps.length * 0.99).ceil() - 1] / 1000,
      worstMs: worst / 1000,
      framesOver22Ms: over,
      averageBuildMs: frames == 0 ? 0 : build / frames / 1000,
      averageRasterMs: frames == 0 ? 0 : raster / frames / 1000,
    );
  }
}
