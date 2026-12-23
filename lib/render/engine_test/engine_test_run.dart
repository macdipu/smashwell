import 'dart:math' as math;

import 'package:smashwell/render/engine_test/frame_log.dart';

enum RunPhase { ready, warmUp, measuring, interrupted, finished }

/// The least and most that was on screen during a stretch.
class SceneCount {
  int? fewestShards;
  int? fewestDrawCalls;
  int mostDrawCalls = 0;
  int mostTriangles = 0;

  bool get isEmpty => fewestShards == null;

  void add({
    required int shards,
    required int drawCalls,
    required int triangles,
  }) {
    fewestShards = math.min(fewestShards ?? shards, shards);
    fewestDrawCalls = math.min(fewestDrawCalls ?? drawCalls, drawCalls);
    mostDrawCalls = math.max(mostDrawCalls, drawCalls);
    mostTriangles = math.max(mostTriangles, triangles);
  }
}

/// Times one engine test: a warm-up, then a measured stretch without a break.
///
/// Leaving the app throws the run away and starts again from the warm-up. A
/// break would let the phone cool down, so a run with a gap in it says less
/// about heat than its length suggests.
///
/// All times are microseconds on one clock: the frame times Flutter gives to
/// tickers, which is also the clock of `FrameTiming`.
class EngineTestRun {
  EngineTestRun({this.warmUpSeconds = 10, this.measureSeconds = 300});

  static const _second = 1000000;
  static const _minute = 60;

  final int warmUpSeconds;
  final int measureSeconds;
  final FrameLog log = FrameLog();

  RunPhase _phase = RunPhase.ready;
  RunPhase get phase => _phase;

  bool get isRunning =>
      _phase == RunPhase.warmUp || _phase == RunPhase.measuring;

  /// Times the run had to start again because the app was left.
  int interruptions = 0;

  /// Times something covered the app without stopping it while measuring, such
  /// as the notification shade. Frames still count.
  int focusLosses = 0;

  int? _start;
  int _now = 0;

  int get _from => (_start ?? 0) + warmUpSeconds * _second;
  int get _to => _from + measureSeconds * _second;

  /// Seconds since the warm-up began. This is the clock of the scene.
  double get sceneSeconds => _start == null ? 0 : (_now - _start!) / _second;

  /// Negative during the warm-up.
  double get measuredSeconds => sceneSeconds - warmUpSeconds;

  int get minutes => (measureSeconds / _minute).ceil();

  /// The minute being measured, from 0. Null outside the measured stretch.
  int? get currentMinute {
    final seconds = measuredSeconds;
    if (_phase != RunPhase.measuring || seconds >= measureSeconds) return null;
    return seconds ~/ _minute;
  }

  List<SceneCount> _scenes = const [];

  /// What was on screen in each minute.
  List<SceneCount> get sceneByMinute => _scenes;

  /// What was on screen in the whole measured stretch.
  SceneCount get scene => _scenes.fold(SceneCount(), (all, minute) {
    if (!minute.isEmpty) {
      all
        ..add(
          shards: minute.fewestShards!,
          drawCalls: minute.fewestDrawCalls!,
          triangles: minute.mostTriangles,
        )
        ..add(
          shards: minute.fewestShards!,
          drawCalls: minute.mostDrawCalls,
          triangles: minute.mostTriangles,
        );
    }
    return all;
  });

  List<int> _peakMemory = const [];

  /// The highest memory seen in each minute, in bytes. 0 if none was seen.
  List<int> get peakMemoryByMinute => _peakMemory;

  int _lowestChecked = 0;
  int? _lowestSoFar;

  /// Back to the state before the first [start].
  void reset() => _phase = RunPhase.ready;

  void start() {
    interruptions = 0;
    _begin();
  }

  void _begin() {
    log.clear();
    _start = null;
    _now = 0;
    focusLosses = 0;
    _peakMemory = List.filled(minutes, 0);
    _scenes = List.generate(minutes, (_) => SceneCount());
    _lowestChecked = 0;
    _lowestSoFar = null;
    _phase = RunPhase.warmUp;
  }

  void interrupt() {
    if (!isRunning) return;
    interruptions++;
    _phase = RunPhase.interrupted;
  }

  /// Starts again after [interrupt]. False if there is nothing to restart.
  bool resume() {
    if (_phase != RunPhase.interrupted) return false;
    _begin();
    return true;
  }

  void loseFocus() {
    if (_phase == RunPhase.measuring) focusLosses++;
  }

  /// Call at the start of each frame.
  void tick(int now) {
    if (!isRunning) return;
    _start ??= now;
    _now = now;
    if (now >= _from) _phase = RunPhase.measuring;
  }

  /// Call after the scene has moved for this frame.
  void countScene({
    required int shards,
    required int drawCalls,
    required int triangles,
  }) {
    final minute = currentMinute;
    if (minute == null) return;
    _scenes[minute].add(
      shards: shards,
      drawCalls: drawCalls,
      triangles: triangles,
    );
  }

  void sampleMemory(int bytes) {
    final minute = currentMinute;
    if (minute == null) return;
    _peakMemory[minute] = math.max(_peakMemory[minute], bytes);
  }

  /// Flutter reports finished frames in groups, up to a second late. The run
  /// ends when a frame from after its end arrives, so no frame is missed.
  void addFrame({
    required int finish,
    required int build,
    required int raster,
  }) {
    final start = _start;
    // Frames from before the start or an interruption can still arrive.
    if (!isRunning || start == null || finish < start) return;
    log.add(finish: finish, build: build, raster: raster);
    if (finish > _to) _phase = RunPhase.finished;
  }

  /// The end of the part that has been reported so far.
  int get _known => math.min(log.lastFinish ?? 0, _to);

  /// Average fps of the measured part so far.
  double? get averageSoFar =>
      _known <= _from ? null : log.averageFps(_from, _known);

  /// Lowest fps of the measured part so far. Only looks at new frames.
  int? get lowestSoFar {
    final known = _known;
    if (known > _lowestChecked) {
      final from = math.max(_from, _lowestChecked - _second);
      final lowest = log.lowestFps(from, known);
      if (lowest != null) {
        _lowestSoFar = math.min(_lowestSoFar ?? lowest, lowest);
        _lowestChecked = known;
      }
    }
    return _lowestSoFar;
  }

  FrameSummary get summary => log.summary(_from, _to);

  List<FrameSummary> get summaryByMinute => [
    for (var minute = 0; minute < minutes; minute++)
      log.summary(
        _from + minute * _minute * _second,
        math.min(_from + (minute + 1) * _minute * _second, _to),
      ),
  ];
}
