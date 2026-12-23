import 'dart:async';
import 'dart:ui' show FramePhase, FrameTiming;

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart' show SchedulerPhase;
import 'package:flutter/widgets.dart'
    show AppLifecycleListener, AppLifecycleState, WidgetsBinding;
import 'package:smashwell/render/engine_test/frame_log.dart';
import 'package:smashwell/render/scene_renderer.dart';
import 'package:smashwell_core/smashwell_core.dart';

/// Measures one run, and writes a line to the phone's log when it is over, and
/// one for each shake. It works in release builds and shows nothing on the
/// screen.
///
/// Time in which the run stood still is left out. Read the lines with
///
///     adb logcat -d -s flutter | grep SMASHWELL
class RunLog {
  /// Starts measuring. [name] tells this run from others, such as its seed.
  RunLog(this.name, {void Function(String line)? write})
    : write = write ?? debugPrint {
    WidgetsBinding.instance.addTimingsCallback(_onTimings);
  }

  /// Flutter hands over frame times up to a second late in a release build.
  /// The line waits no longer than this for them.
  static const flushTime = Duration(milliseconds: 1500);

  static const _second = 1000000;

  final String name;
  final void Function(String line) write;

  final Stopwatch _waiting = Stopwatch()..start();
  final FrameLog _log = FrameLog();
  bool _over = false;
  bool _written = false;
  String _ending = '';
  Timer? _flush;
  AppLifecycleListener? _leaving;

  /// The first and the last frame of the run, by Flutter's own number.
  int? _firstFrame;
  int _lastFrame = 0;

  /// The newest frame whose times are in.
  int? _lastTimed;

  /// The frames around each pause: the last before it and the first after it.
  final List<(int, int)> _pauses = [];

  /// Shakes whose first frame has no time yet: the step of the crash, when it
  /// began, and when the frame was made.
  final List<({int step, int began, int made})> _shakes = [];
  bool _isPaused = false;
  int _start = 0;

  /// Paused time so far, taken off the clock of the frames.
  int _pausedTime = 0;

  double _depth = 0;
  int _steps = 0;
  int _room = 0;
  int _mostCalls = 0;
  int _mostTriangles = 0;
  int _mostShards = 0;
  int _throws = 0;
  int _gems = 0;
  int _missed = 0;
  int _crashes = 0;

  /// Call for each frame that the run plays in. [stats] are of the frame
  /// before.
  void frame({
    required int number,
    required GameState state,
    required SceneStats stats,
    required int liveShards,
  }) {
    if (_over) return;
    if (_firstFrame == null) {
      _firstFrame = number;
      write(
        'SMASHWELL RUN $name: first picture after '
        '${_waiting.elapsedMilliseconds} ms',
      );
    }
    _inFrame(number);
    _read(state);
    if (stats.drawCalls > _mostCalls) _mostCalls = stats.drawCalls;
    if (stats.triangles > _mostTriangles) _mostTriangles = stats.triangles;
    if (liveShards > _mostShards) _mostShards = liveShards;
  }

  void _inFrame(int number) {
    if (_isPaused) _pauses.add((_lastFrame, number));
    _isPaused = false;
    _lastFrame = number;
  }

  void _read(GameState state) {
    _depth = state.cameraDepth;
    _steps = state.step;
    _room = state.room;
  }

  void events(List<GameEvent> events) {
    for (final event in events) {
      switch (event) {
        case BallThrown():
          _throws++;
        case GemBroken():
          _gems++;
        case GemMissed():
          _missed++;
        case Crashed():
          _crashes++;
        default:
      }
    }
  }

  /// Call while the first frame that shows the shake of a crash is made, at
  /// the time [now]. The crash's [step] began at [stepBegan]. Both times are
  /// from `Timeline.now`, which is the clock of the frame times.
  void shaken({required int step, required int stepBegan, required int now}) {
    if (!_written) _shakes.add((step: step, began: stepBegan, made: now));
  }

  void paused() => _isPaused = _firstFrame != null;

  void _onTimings(List<FrameTiming> timings) {
    for (final timing in timings) {
      if (_written) return;
      addFrame(
        number: timing.frameNumber,
        built: timing.timestampInMicroseconds(FramePhase.buildFinish),
        finish: timing.timestampInMicroseconds(FramePhase.rasterFinish),
        build: timing.buildDuration.inMicroseconds,
        raster: timing.rasterDuration.inMicroseconds,
      );
    }
  }

  /// Adds the times of one frame, in microseconds, if the run played in it.
  /// [built] is when it was made, and [finish] when it was drawn.
  /// Writes the line if the run is over and this was its last frame,
  /// once every shake has its time.
  @visibleForTesting
  void addFrame({
    required int number,
    required int built,
    required int finish,
    required int build,
    required int raster,
  }) {
    _lastTimed = number;
    _timeShakes(built, finish);
    _add(number: number, finish: finish, build: build, raster: raster);
    if (_over && number >= _lastFrame && _shakes.isEmpty) _finish();
  }

  /// Goes by time, not by number: while a ticker runs, Flutter still gives the
  /// number of the frame before.
  void _timeShakes(int built, int finish) => _shakes.removeWhere((shake) {
    if (built < shake.made) return false;
    final ms = (finish - shake.began) / 1000;
    write(
      'SMASHWELL SHAKE $name: step ${shake.step}, drawn '
      '${ms.toStringAsFixed(1)} ms after the step began',
    );
    return true;
  });

  void _add({
    required int number,
    required int finish,
    required int build,
    required int raster,
  }) {
    final first = _firstFrame;
    if (first == null || number < first || number > _lastFrame) return;
    for (final (before, after) in _pauses) {
      if (number > before && number < after) return;
      final last = _log.lastFinish;
      if (number == after && last != null) {
        // As if it came right after the frame before the pause.
        _pausedTime = finish - last - _second ~/ stepsPerSecond;
      }
    }
    if (_log.length == 0) _start = finish;
    _log.add(finish: finish - _pausedTime, build: build, raster: raster);
  }

  /// Ends the run in [state]. [ending] says how it ended.
  ///
  /// The line is written as soon as the times of the last frame are in, or
  /// when the player leaves the app, which may then be closed.
  void end(String ending, GameState state) {
    if (_over) return;
    _over = true;
    _ending = ending;
    final binding = WidgetsBinding.instance;
    _read(state);
    if (_firstFrame == null) {
      _finish();
      return;
    }
    // [frame] comes after the steps, so it was not called for this one yet.
    if (binding.schedulerPhase == SchedulerPhase.transientCallbacks) {
      _inFrame(binding.platformDispatcher.frameData.frameNumber);
    }
    _flush = Timer(flushTime, _finish);
    _leaving = AppLifecycleListener(
      onStateChange: (state) {
        if (state != AppLifecycleState.resumed &&
            state != AppLifecycleState.inactive) {
          _finish();
        }
      },
    );
  }

  void _finish() {
    if (_written) return;
    _written = true;
    _flush?.cancel();
    _leaving?.dispose();
    WidgetsBinding.instance.removeTimingsCallback(_onTimings);
    for (final shake in _shakes) {
      write('SMASHWELL SHAKE $name: step ${shake.step}, not timed');
    }
    write(line(_ending));
  }

  @visibleForTesting
  String line(String ending) {
    final result =
        'SMASHWELL RUN $name: $ending at ${_depth.toStringAsFixed(1)} m, '
        'room $_room, ${(_steps / stepsPerSecond).toStringAsFixed(1)} s | '
        '$_throws throws, $_gems gems, $_missed missed, $_crashes crashes';
    final last = _log.lastFinish;
    if (last == null || last <= _start) return '$result | no frame times';
    final sum = _log.summary(_start, last);
    final late = _lastFrame - (_lastTimed ?? _lastFrame);
    final firstSecond = _log.averageFps(_start, _start + _second);
    String ms(double value) => '${value.toStringAsFixed(1)} ms';
    return '$result | ${_buildMode()} build, '
        'average ${sum.averageFps.toStringAsFixed(1)} fps, '
        'lowest ${sum.lowestFps ?? '-'}, '
        'first second ${firstSecond.round()}, '
        'slowest frame ${ms(sum.worstMs)}, '
        '1% over ${ms(sum.onePercentWorstMs)}, '
        '${sum.framesOver22Ms} of ${sum.frames} frames over 22 ms, '
        'UI ${ms(sum.averageBuildMs)}, raster ${ms(sum.averageRasterMs)} | '
        'most draw calls $_mostCalls, triangles $_mostTriangles, '
        'shards $_mostShards | ${_pauses.length} pauses'
        '${late > 0 ? ', last $late frames not timed' : ''}';
  }

  static String _buildMode() => kReleaseMode
      ? 'release'
      : kProfileMode
      ? 'profile'
      : 'debug';
}
