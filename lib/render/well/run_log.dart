import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show FramePhase, FrameTiming;

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart' show SchedulerPhase;
import 'package:flutter/widgets.dart'
    show AppLifecycleListener, AppLifecycleState, WidgetsBinding;
import 'package:smashwell/render/engine_test/frame_log.dart';
import 'package:smashwell/render/scene_renderer.dart';
import 'package:smashwell_core/smashwell_core.dart';

/// Measures one run, and writes a line to the phone's log when it is over, and
/// one for each crash with the delay of its shake. It works in release builds
/// and shows nothing on the screen.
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

  /// The newest frame in [_log].
  int _lastAdded = 0;

  /// The frames around each pause: the last before it and the first after it.
  final List<(int, int)> _pauses = [];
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

  /// When the step of a crash began, until the next [frame].
  int? _crashBegan;

  /// The same for each frame that first showed a shake and has no times yet.
  final Map<int, int> _shakes = {};

  /// Call for each frame that the run plays in. [stats] are of the frame
  /// before. [shaking] says if a shake of the camera shows in it.
  void frame({
    required int number,
    required GameState state,
    required SceneStats stats,
    required int liveShards,
    bool shaking = false,
  }) {
    // Also when the crash ended the run.
    if (_crashBegan case final began? when shaking) _shakes[number] = began;
    _crashBegan = null;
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

  /// Call after each step in which something happened. [stepBegan] is
  /// `Timeline.now` from just before it, on the same clock as frame times.
  void events(List<GameEvent> events, {required int stepBegan}) {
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
          _crashBegan ??= stepBegan;
        default:
      }
    }
  }

  void paused() => _isPaused = _firstFrame != null;

  void _onTimings(List<FrameTiming> timings) {
    for (final timing in timings) {
      if (_written) return;
      addFrame(
        number: timing.frameNumber,
        finish: timing.timestampInMicroseconds(FramePhase.rasterFinish),
        build: timing.buildDuration.inMicroseconds,
        raster: timing.rasterDuration.inMicroseconds,
      );
    }
  }

  /// Adds the times of one frame, in microseconds, if the run played in it.
  /// Writes the line if the run is over and this was its last frame.
  @visibleForTesting
  void addFrame({
    required int number,
    required int finish,
    required int build,
    required int raster,
  }) {
    _lastTimed = number;
    if (_shakes.remove(number) case final began?) {
      write(
        'SMASHWELL RUN $name: shake drawn '
        '${((finish - began) / 1000).toStringAsFixed(1)} ms after its step '
        'began',
      );
    }
    _add(number: number, finish: finish, build: build, raster: raster);
    if (_over && number >= _lastFrame) _finish();
  }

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
      // The first frame after a pause may never get times.
      if (last != null && _lastAdded <= before && number >= after) {
        // As if it came right after the frame before the pause.
        _pausedTime = finish - last - _second ~/ stepsPerSecond;
      }
    }
    if (_log.length == 0) _start = finish;
    _lastAdded = number;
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
    // The rest of the sounds may still be loading then.
    final earlyEnd = math.min(last, _start + 10 * _second);
    final early = _log.lowestFps(_start, earlyEnd);
    String ms(double value) => '${value.toStringAsFixed(1)} ms';
    return '$result | ${_buildMode()} build, '
        'average ${sum.averageFps.toStringAsFixed(1)} fps, '
        'lowest ${sum.lowestFps ?? '-'}, '
        'first second ${firstSecond.round()}, '
        'lowest in the first 10 s ${early ?? '-'}, '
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
