import 'dart:async';
import 'dart:io' show ProcessInfo;
import 'dart:ui' show FramePhase, FrameTiming;

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart' show Ticker;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:smashwell/render/engine_test/engine_test_report.dart';
import 'package:smashwell/render/engine_test/engine_test_run.dart';
import 'package:smashwell/render/engine_test/engine_test_scene.dart';
import 'package:smashwell/render/engine_test/performance_display.dart';
import 'package:smashwell/render/engine_test/test_device.dart';
import 'package:smashwell/render/scene_renderer.dart';

/// The gate 1 test. Players never see it, so its text is not translated.
class EngineTestScreen extends StatefulWidget {
  const EngineTestScreen({
    required this.renderer,
    required this.device,
    required this.newRun,
    this.commit = 'unknown',
    super.key,
  });

  final SceneRenderer renderer;
  final TestDevice device;
  final EngineTestRun Function() newRun;
  final String commit;

  @override
  State<EngineTestScreen> createState() => _EngineTestScreenState();
}

class _EngineTestScreenState extends State<EngineTestScreen>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_onFrame);
  late final AppLifecycleListener _lifecycle;
  late final EngineTestRun _run = widget.newRun();
  final ValueNotifier<PerformanceNumbers> _numbers = ValueNotifier(
    const PerformanceNumbers(),
  );
  final List<String> _errors = [];
  FlutterExceptionHandler? _oldErrorHandler;

  EngineTestModels? _models;
  DeviceInfo _info = DeviceInfo.unknown;
  EngineTestScene? _scene;
  TestWorld _world = TestWorld.w03;
  Timer? _everySecond;
  int _runNumber = 0;
  List<DeviceStatus?> _statuses = [];
  String? _failure;
  String? _report;

  @override
  void initState() {
    super.initState();
    _oldErrorHandler = FlutterError.onError;
    FlutterError.onError = (details) {
      if (_errors.length < 5) _errors.add(details.exceptionAsString());
      _oldErrorHandler?.call(details);
    };
    _lifecycle = AppLifecycleListener(
      onStateChange: (state) {
        switch (state) {
          case AppLifecycleState.resumed:
            if (_run.resume()) _beginScene();
          case AppLifecycleState.inactive:
            _run.loseFocus();
          case AppLifecycleState.hidden:
          case AppLifecycleState.paused:
          case AppLifecycleState.detached:
            _run.interrupt();
        }
      },
    );
    WidgetsBinding.instance.addTimingsCallback(_onTimings);
    unawaited(_load());
  }

  @override
  void dispose() {
    _ticker.dispose();
    _everySecond?.cancel();
    _lifecycle.dispose();
    WidgetsBinding.instance.removeTimingsCallback(_onTimings);
    FlutterError.onError = _oldErrorHandler;
    _numbers.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      _info = await widget.device.describe();
      await widget.renderer.initialize();
      final models = await EngineTestModels.load(widget.renderer);
      widget.renderer.paused = true;
      if (mounted) setState(() => _models = models);
      // Any failure must reach the owner, because the phone may be the cause.
      // ignore: avoid_catches_without_on_clauses
    } catch (error, stack) {
      final text =
          'SMASHWELL ENGINE TEST\nFAILED TO START\n'
          'Phone: ${_info.model}\nSystem: ${_info.system}\n'
          'GPU: ${_info.gpu}\nGraphics: ${_info.backend}\n$error\n$stack';
      _print(text);
      if (mounted) setState(() => _failure = text);
    }
  }

  void _start() {
    _errors.clear();
    _runNumber++;
    _scene = EngineTestScene(widget.renderer, _models!, _world);
    _run.start();
    setState(() => _report = null);
    _beginScene();
    unawaited(widget.device.keepScreenOn(on: true));
    _everySecond = Timer.periodic(
      const Duration(seconds: 1),
      (_) => _updateNumbers(),
    );
    _ticker.start();
    widget.renderer.paused = false;
  }

  /// At the start, and again after an interruption.
  void _beginScene() {
    _scene!.restart();
    _statuses = List.filled(_run.minutes + 1, null);
    unawaited(_readStatus(0));
    _updateNumbers();
  }

  Future<void> _readStatus(int index) async {
    final into = _statuses;
    try {
      into[index] = await widget.device.status();
    } on PlatformException catch (error) {
      _errors.add('status: ${error.message}');
    }
  }

  void _onFrame(Duration _) {
    // The raw time, on the same clock as FrameTiming.
    _run.tick(
      WidgetsBinding.instance.currentSystemFrameTimeStamp.inMicroseconds,
    );
    if (!_run.isRunning) return;
    _scene!.update(_run.sceneSeconds);
    _run.countShards(_scene!.liveShards);
  }

  void _onTimings(List<FrameTiming> timings) {
    if (!_run.isRunning) return;
    for (final timing in timings) {
      _run.addFrame(
        finish: timing.timestampInMicroseconds(FramePhase.rasterFinish),
        build: timing.buildDuration.inMicroseconds,
        raster: timing.rasterDuration.inMicroseconds,
      );
    }
    if (_run.phase == RunPhase.finished) unawaited(_finish());
  }

  void _updateNumbers() {
    final memory = ProcessInfo.currentRss;
    _run.sampleMemory(memory);
    // Minute n ends when minute n + 1 starts. The last one ends in _finish.
    final minute = _run.currentMinute;
    if (minute != null && minute > 0 && _statuses[minute] == null) {
      unawaited(_readStatus(minute));
    }
    _numbers.value = PerformanceNumbers(
      phase: _run.phase,
      secondsLeft: _run.measuredSeconds < 0
          ? -_run.measuredSeconds
          : _run.measureSeconds - _run.measuredSeconds,
      averageFps: _run.averageSoFar,
      lowestFps: _run.lowestSoFar,
      memoryBytes: memory,
      liveShards: _scene?.liveShards ?? 0,
      interruptions: _run.interruptions,
    );
  }

  Future<void> _finish() async {
    _ticker.stop();
    _everySecond?.cancel();
    final stats = widget.renderer.stats;
    final drawCalls = stats.drawCalls;
    final triangles = stats.triangles;
    widget.renderer.paused = true;
    final view = View.of(context);
    await _readStatus(_run.minutes);
    MemoryTotals? memory;
    try {
      memory = await widget.device.memory();
    } on PlatformException catch (error) {
      _errors.add('memory: ${error.message}');
    }
    final report = EngineTestReport(
      finishedAt: DateTime.now(),
      buildMode: kReleaseMode
          ? 'release'
          : kProfileMode
          ? 'profile'
          : 'debug',
      commit: widget.commit,
      runNumber: _runNumber,
      world: _world.label,
      device: _info,
      width: view.physicalSize.width.round(),
      height: view.physicalSize.height.round(),
      warmUpSeconds: _run.warmUpSeconds,
      interruptions: _run.interruptions,
      focusLosses: _run.focusLosses,
      panes: _scene!.panes,
      fewestShards: _run.fewestShards,
      drawCalls: drawCalls,
      triangles: triangles,
      total: _run.summary,
      minutes: _run.summaryByMinute,
      memoryByMinute: _run.peakMemoryByMinute,
      statuses: _statuses,
      memory: memory,
      errors: List.of(_errors),
    ).toString();
    _print(report);
    await widget.device.keepScreenOn(on: false);
    if (mounted) setState(() => _report = report);
  }

  /// One log entry for each line, because Android cuts long entries.
  void _print(String text) => text.split('\n').forEach(debugPrintSynchronously);

  @override
  Widget build(BuildContext context) {
    final report = _report;
    final failure = _failure;
    final Widget front;
    if (failure != null) {
      front = _ResultPage(
        title: 'The test could not start',
        text: failure,
        share: widget.device.share,
      );
    } else if (report != null) {
      front = _ResultPage(
        title: 'Test finished',
        text: report,
        share: widget.device.share,
        onAgain: () => setState(() {
          _report = null;
          _run.reset();
        }),
      );
    } else if (_models == null) {
      front = const Center(child: Text('Loading'));
    } else if (_run.phase == RunPhase.ready) {
      front = _StartPage(
        minutes: _run.measureSeconds / 60,
        warmUpSeconds: _run.warmUpSeconds,
        world: _world,
        onWorld: (world) => setState(() => _world = world),
        onStart: _start,
      );
    } else {
      front = Align(
        alignment: Alignment.topLeft,
        child: RepaintBoundary(child: PerformanceDisplay(numbers: _numbers)),
      );
    }
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          if (_models != null) widget.renderer.buildView(),
          SafeArea(child: front),
        ],
      ),
    );
  }
}

class _StartPage extends StatelessWidget {
  const _StartPage({
    required this.minutes,
    required this.warmUpSeconds,
    required this.world,
    required this.onWorld,
    required this.onStart,
  });

  final double minutes;
  final int warmUpSeconds;
  final TestWorld world;
  final ValueChanged<TestWorld> onWorld;
  final VoidCallback onStart;

  @override
  Widget build(BuildContext context) {
    final length = minutes == minutes.roundToDouble()
        ? minutes.toStringAsFixed(0)
        : minutes.toStringAsFixed(1);
    return ColoredBox(
      color: Colors.black,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 16,
          children: [
            Text(
              'Engine test',
              style: Theme.of(context).textTheme.headlineMedium,
            ),
            Text(
              'The test takes $length minutes after a $warmUpSeconds second '
              'warm-up. The screen stays on.\n\n'
              'Before you start: unplug the charger, turn battery saver off '
              'and close other apps.\n\n'
              'Do not touch the phone or leave the app. If you leave, the test '
              'starts again.',
            ),
            for (final choice in TestWorld.values)
              OutlinedButton(
                onPressed: () => onWorld(choice),
                child: Text(
                  choice == world
                      ? 'Look: ${choice.label} (chosen)'
                      : 'Look: ${choice.label}',
                ),
              ),
            FilledButton(onPressed: onStart, child: const Text('Start')),
          ],
        ),
      ),
    );
  }
}

class _ResultPage extends StatelessWidget {
  const _ResultPage({
    required this.title,
    required this.text,
    required this.share,
    this.onAgain,
  });

  final String title;
  final String text;
  final Future<void> Function(String) share;
  final VoidCallback? onAgain;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: Colors.black,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: [
            Text(title, style: Theme.of(context).textTheme.headlineMedium),
            const Text('Send this text back. Tap Share or Copy.'),
            Wrap(
              spacing: 8,
              children: [
                FilledButton(
                  onPressed: () => unawaited(share(text)),
                  child: const Text('Share'),
                ),
                OutlinedButton(
                  onPressed: () =>
                      unawaited(Clipboard.setData(ClipboardData(text: text))),
                  child: const Text('Copy'),
                ),
                if (onAgain != null)
                  OutlinedButton(
                    onPressed: onAgain,
                    child: const Text('Run again'),
                  ),
              ],
            ),
            Expanded(
              child: SingleChildScrollView(
                child: Text(text, style: const TextStyle(fontSize: 12)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
