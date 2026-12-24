import 'dart:async';
import 'dart:io' show ProcessInfo;
import 'dart:ui' show FramePhase, FrameTiming;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:smashwell/render/engine_test/engine_test_run.dart' as measure;
import 'package:smashwell/render/engine_test/frame_log.dart';
import 'package:smashwell/render/engine_test/performance_display.dart';
import 'package:smashwell/render/flame3d/flame3d_scene_renderer.dart';
import 'package:smashwell/render/scene_renderer.dart';
import 'package:smashwell/render/well/surroundings.dart';
import 'package:smashwell/render/well/well_view.dart';
import 'package:smashwell_core/smashwell_core.dart';

/// Shows a run with the performance display. A tap pauses it, and starts a new
/// run after the end. Only the numbers of a run without a pause mean anything.
/// Players never see it, so its text is not translated.
class ScriptedScreen extends StatefulWidget {
  const ScriptedScreen({required this.newSim, this.surroundings, super.key});

  final GameSim Function() newSim;

  /// See [WellView.surroundings].
  final Surroundings Function(SceneRenderer renderer)? surroundings;

  @override
  State<ScriptedScreen> createState() => _ScriptedScreenState();
}

class _ScriptedScreenState extends State<ScriptedScreen> {
  SceneRenderer _renderer = Flame3dSceneRenderer();

  /// From asking for a run to its first frame.
  final Stopwatch _loading = Stopwatch()..start();
  late GameSim _sim = widget.newSim();
  final ValueNotifier<PerformanceNumbers> _numbers = ValueNotifier(
    const PerformanceNumbers(phase: measure.RunPhase.measuring),
  );
  late final Timer _everySecond;

  bool _playing = true;
  bool _ended = false;

  final FrameLog _log = FrameLog();

  /// When the first frame of this run finished.
  int? _start;
  int _liveShards = 0;
  int _mostShards = 0;
  int _mostCalls = 0;
  int _mostCallsStep = 0;
  int _mostTriangles = 0;
  int _mostTrianglesStep = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addTimingsCallback(_onTimings);
    _everySecond = Timer.periodic(
      const Duration(seconds: 1),
      (_) => _updateNumbers(),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeTimingsCallback(_onTimings);
    _everySecond.cancel();
    _numbers.dispose();
    super.dispose();
  }

  void _onTimings(List<FrameTiming> timings) {
    if (_ended || !_playing || _sim.state.step == 0) return;
    for (final timing in timings) {
      final finish = timing.timestampInMicroseconds(FramePhase.rasterFinish);
      _start ??= finish;
      _log.add(
        finish: finish,
        build: timing.buildDuration.inMicroseconds,
        raster: timing.rasterDuration.inMicroseconds,
      );
    }
  }

  void _onFrame(int liveShards) {
    if (_loading.isRunning) {
      _loading.stop();
      debugPrint(
        'SMASHWELL SCRIPTED RUN: first frame after '
        '${_loading.elapsedMilliseconds} ms',
      );
    }
    _liveShards = liveShards;
    if (liveShards > _mostShards) _mostShards = liveShards;
    // These are the numbers of the frame before, which has been drawn.
    final stats = _renderer.stats;
    if (stats.drawCalls > _mostCalls) {
      _mostCalls = stats.drawCalls;
      _mostCallsStep = _sim.state.step;
    }
    if (stats.triangles > _mostTriangles) {
      _mostTriangles = stats.triangles;
      _mostTrianglesStep = _sim.state.step;
    }
  }

  void _updateNumbers() {
    final start = _start;
    final last = _log.lastFinish;
    final hasFrames = start != null && last != null;
    final state = _sim.state;
    _numbers.value = PerformanceNumbers(
      phase: _ended ? measure.RunPhase.finished : measure.RunPhase.measuring,
      // At this speed.
      secondsLeft: state.fallSpeed > 0
          ? (state.roomEndDepth - state.cameraDepth) / state.fallSpeed
          : 0,
      averageFps: hasFrames ? _log.averageFps(start, last) : null,
      lowestFps: hasFrames ? _log.lowestFps(start, last) : null,
      memoryBytes: ProcessInfo.currentRss,
      liveShards: _liveShards,
    );
  }

  void _onEvents(List<GameEvent> events, int _) {
    if (events.last is! RunEnded) return;
    _updateNumbers();
    final start = _start;
    final last = _log.lastFinish;
    if (start != null && last != null) {
      final sum = _log.summary(start, last);
      debugPrint(
        'SMASHWELL SCRIPTED RUN (${kReleaseMode ? 'release' : 'not release'}): '
        'average ${sum.averageFps.toStringAsFixed(1)} fps, '
        'lowest ${sum.lowestFps}, '
        'UI ${sum.averageBuildMs.toStringAsFixed(1)} ms, '
        'raster ${sum.averageRasterMs.toStringAsFixed(1)} ms, '
        'over 22 ms ${sum.framesOver22Ms} of ${sum.frames}, '
        'most draw calls $_mostCalls at step $_mostCallsStep, '
        'most triangles $_mostTriangles at step $_mostTrianglesStep, '
        'most shards $_mostShards',
      );
      // Glass fills the screen just before the crashes at 22 s and 30 s.
      final raster = [
        for (var from = start; from < last; from += 1000000)
          _log.summary(from, from + 1000000).averageRasterMs.toStringAsFixed(1),
      ];
      debugPrint(
        'SMASHWELL SCRIPTED RUN: raster ms in each second: '
        '${raster.join(' ')}',
      );
    }
    setState(() => _ended = true);
  }

  void _onTap() {
    setState(() {
      if (!_ended) {
        _playing = !_playing;
        return;
      }
      _ended = false;
      _playing = true;
      _sim = widget.newSim();
      // A whole new view, as when the player taps Play again.
      _renderer = Flame3dSceneRenderer();
      _loading
        ..reset()
        ..start();
      _log.clear();
      _start = null;
      _mostShards = _mostCalls = _mostTriangles = 0;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _onTap,
        child: Stack(
          fit: StackFit.expand,
          children: [
            TickerMode(
              enabled: _playing,
              child: WellView(
                key: ObjectKey(_sim),
                sim: _sim,
                renderer: _renderer,
                surroundings: widget.surroundings,
                onEvents: _onEvents,
                onFrame: _onFrame,
              ),
            ),
            SafeArea(
              child: Align(
                alignment: Alignment.topLeft,
                child: RepaintBoundary(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      PerformanceDisplay(numbers: _numbers),
                      ValueListenableBuilder(
                        valueListenable: _numbers,
                        builder: (context, _, _) => ColoredBox(
                          color: const Color(0xCC000000),
                          child: Padding(
                            padding: const EdgeInsets.all(8),
                            child: Text(
                              'Step ${_sim.state.step}\n'
                              'Draw calls: ${_renderer.stats.drawCalls}, '
                              'most $_mostCalls\n'
                              'Triangles: ${_renderer.stats.triangles}, '
                              'most $_mostTriangles',
                              style: const TextStyle(color: Colors.white),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
