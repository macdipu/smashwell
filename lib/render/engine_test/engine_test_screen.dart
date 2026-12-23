import 'dart:async';
import 'dart:io' show ProcessInfo;
import 'dart:math' as math;
import 'dart:ui'
    show ErrorCallback, FramePhase, FrameTiming, PlatformDispatcher, Size;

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
    required this.commit,
    super.key,
  });

  final SceneRenderer renderer;
  final TestDevice device;
  final EngineTestRun Function() newRun;

  /// Empty if the build was not given one.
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
  ErrorCallback? _oldAsyncErrorHandler;

  EngineTestModels? _models;
  DeviceInfo _info = DeviceInfo.unknown;
  EngineTestScene? _scene;
  TestWorld _world = TestWorld.w03;
  Timer? _everySecond;
  Timer? _beforeStart;

  /// What would spoil a run that started now.
  List<String> _warnings = const [];
  Size? _smallestPicture;
  int _runNumber = 0;
  List<DeviceStatus?> _statuses = [];
  String? _failure;
  String? _report;

  @override
  void initState() {
    super.initState();
    _oldErrorHandler = FlutterError.onError;
    FlutterError.onError = (details) {
      _addError(details.exceptionAsString());
      _oldErrorHandler?.call(details);
    };
    // Errors that no code waited for, which FlutterError never sees.
    final dispatcher = PlatformDispatcher.instance;
    _oldAsyncErrorHandler = dispatcher.onError;
    dispatcher.onError = (error, stack) {
      _addError('$error');
      return _oldAsyncErrorHandler?.call(error, stack) ?? false;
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
    _beforeStart?.cancel();
    _lifecycle.dispose();
    WidgetsBinding.instance.removeTimingsCallback(_onTimings);
    FlutterError.onError = _oldErrorHandler;
    PlatformDispatcher.instance.onError = _oldAsyncErrorHandler;
    _numbers.dispose();
    super.dispose();
  }

  void _addError(String text) {
    if (_errors.length < 5) {
      _errors.add(text);
    } else if (_errors.length == 5) {
      _errors.add('and more');
    }
  }

  Future<void> _load() async {
    try {
      _info = await widget.device.describe();
      await widget.renderer.initialize();
      final models = await EngineTestModels.load(widget.renderer);
      widget.renderer.paused = true;
      if (!mounted) return;
      setState(() => _models = models);
      _watchPhone();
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

  /// While the start page is open, looks for things that would spoil a run.
  void _watchPhone() {
    unawaited(_updateWarnings());
    _beforeStart = Timer.periodic(
      const Duration(seconds: 2),
      (_) => unawaited(_updateWarnings()),
    );
  }

  Future<void> _updateWarnings() async {
    List<String> warnings;
    try {
      final status = await widget.device.status();
      if (!mounted) return;
      final size = View.of(context).physicalSize;
      warnings = phoneProblems(
        status,
        width: size.width.round(),
        height: size.height.round(),
      );
    } on PlatformException catch (error) {
      warnings = ['the phone did not answer: ${error.message}'];
    }
    if (mounted && !listEquals(warnings, _warnings)) {
      setState(() => _warnings = warnings);
    }
  }

  void _start() {
    _beforeStart?.cancel();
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
    _smallestPicture = null;
    unawaited(_readStatus(0));
    _updateNumbers();
  }

  Future<void> _readStatus(int index) async {
    final into = _statuses;
    try {
      into[index] = await widget.device.status();
    } on PlatformException catch (error) {
      _addError('status: ${error.message}');
    }
  }

  void _onFrame(Duration _) {
    // The raw time, on the same clock as FrameTiming.
    _run.tick(
      WidgetsBinding.instance.currentSystemFrameTimeStamp.inMicroseconds,
    );
    if (!_run.isRunning) return;
    _scene!.update(_run.sceneSeconds);
    // These are the numbers of the frame before, which has been drawn.
    final stats = widget.renderer.stats;
    _run.countScene(
      shards: _scene!.liveShards,
      drawCalls: stats.drawCalls,
      triangles: stats.triangles,
    );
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
    final size = View.of(context).physicalSize;
    final smallest = _smallestPicture ?? size;
    _smallestPicture = Size(
      math.min(smallest.width, size.width),
      math.min(smallest.height, size.height),
    );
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
    widget.renderer.paused = true;
    final picture = _smallestPicture!;
    await _readStatus(_run.minutes);
    MemoryTotals? memory;
    try {
      memory = await widget.device.memory();
    } on PlatformException catch (error) {
      _addError('memory: ${error.message}');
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
      width: picture.width.round(),
      height: picture.height.round(),
      warmUpSeconds: _run.warmUpSeconds,
      interruptions: _run.interruptions,
      focusLosses: _run.focusLosses,
      panes: _scene!.panes,
      scene: _run.scene,
      sceneByMinute: _run.sceneByMinute,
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
        onAgain: () {
          _errors.clear();
          setState(() {
            _report = null;
            _run.reset();
          });
          _watchPhone();
        },
      );
    } else if (_models == null) {
      front = const Center(child: Text('Loading'));
    } else if (_run.phase == RunPhase.ready) {
      front = _StartPage(
        minutes: _run.measureSeconds / 60,
        warmUpSeconds: _run.warmUpSeconds,
        world: _world,
        warnings: _warnings,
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
    required this.warnings,
    required this.onWorld,
    required this.onStart,
  });

  final double minutes;
  final int warmUpSeconds;
  final TestWorld world;
  final List<String> warnings;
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
            if (warnings.isNotEmpty)
              Text(
                'A run now would not count:\n'
                '${warnings.map((warning) => '- $warning').join('\n')}',
                style: const TextStyle(color: Colors.amber, fontSize: 18),
              ),
            FilledButton(
              onPressed: onStart,
              child: Text(warnings.isEmpty ? 'Start' : 'Start anyway'),
            ),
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
