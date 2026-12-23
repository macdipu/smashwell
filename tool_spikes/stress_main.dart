// T004a: how many separately moving meshes can be drawn. Throwaway.
//
// flutter build apk --release -t tool_spikes/stress_main.dart
//
// Tap the bottom row to change the scene. "sweep" runs every step by itself
// and prints one SPIKE line per step to the log. Add
// --dart-define=SWEEP=true to start it at launch.
// Emulator numbers never count for gate 1.
import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show FramePhase;

import 'package:flame/flame.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:smashwell/render/flame3d/flame3d_scene_renderer.dart';
import 'package:smashwell/render/scene_renderer.dart';

typedef Step = ({int parts, bool batched, bool glass});

const List<Step> _sweep = [
  (parts: 60, batched: false, glass: false),
  (parts: 240, batched: false, glass: false),
  (parts: 480, batched: false, glass: false),
  (parts: 960, batched: false, glass: false),
  (parts: 60, batched: false, glass: true),
  (parts: 240, batched: false, glass: true),
  (parts: 480, batched: false, glass: true),
  (parts: 60, batched: true, glass: true),
  (parts: 240, batched: true, glass: true),
  (parts: 960, batched: true, glass: true),
  (parts: 1920, batched: true, glass: true),
];

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  Flame.assets.prefix = '';
  // Fallback check: 50 draws half as many pixels each way.
  const percent = int.fromEnvironment('SCALE', defaultValue: 100);
  // The analyzer only sees the default of 100, so it calls this redundant.
  // ignore: avoid_redundant_argument_values
  final renderer = Flame3dSceneRenderer(renderScale: percent / 100);
  try {
    await renderer.initialize();
    final shard = await renderer.loadModel('tool_spikes/fixtures/pane.glb');
    final gem = await renderer.loadModel('tool_spikes/fixtures/gem.glb');
    debugPrint(
      'SPIKE ready: GPU works, models ${shard.partNames} '
      '${gem.partNames}, build ${kReleaseMode ? 'release' : 'not release'}',
    );
    runApp(StressApp(renderer: renderer, shard: shard, gem: gem));
  } on Object catch (error) {
    debugPrint('SPIKE failed: $error');
    runApp(Center(child: Text('$error', textDirection: TextDirection.ltr)));
  }
}

class StressApp extends StatefulWidget {
  const StressApp({
    required this.renderer,
    required this.shard,
    required this.gem,
    super.key,
  });

  final SceneRenderer renderer;
  final SceneModel shard;
  final SceneModel gem;

  @override
  State<StressApp> createState() => _StressAppState();
}

class _StressAppState extends State<StressApp>
    with SingleTickerProviderStateMixin {
  late final Widget _view = widget.renderer.buildView();
  late final Ticker _ticker;
  final List<FrameTiming> _timings = [];
  List<ScenePart> _parts = [];
  Step _step = (parts: 60, batched: false, glass: true);
  String _text = '';
  bool _sweeping = false;

  @override
  void initState() {
    super.initState();
    widget.renderer
      ..placeCamera(depth: 0)
      ..setFog(color: const Color(0xFF35566E), start: 30, end: 60);
    SchedulerBinding.instance.addTimingsCallback(_timings.addAll);
    _build(_step);
    _ticker = createTicker(_move);
    _ticker.start();
    Timer.periodic(const Duration(seconds: 1), (_) {
      if (!_sweeping) setState(() => _text = _report());
    });
    if (const bool.fromEnvironment('SWEEP')) unawaited(_runSweep());
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  void _build(Step step) {
    _step = step;
    final renderer = widget.renderer..clear();
    final look = SceneLook(
      color: step.glass ? const Color(0x40E6F7FF) : const Color(0xFFA9D3EE),
      edgeStrength: step.glass ? 1 : 0,
    );
    final copies = step.parts ~/ 4;
    _parts = step.batched
        ? renderer.addBatched(widget.shard, look, copies: copies)
        : [
            for (var i = 0; i < copies; i++)
              ...renderer.add(widget.shard, look),
          ];
    // One solid gem behind the shards shows that glass is see-through.
    renderer
        .add(widget.gem, const SceneLook(color: Color(0xFFFFB000)))
        .first
        .moveTo(x: 0, depth: 14, z: -2);
    _move(Duration.zero);
  }

  /// Every part moves and turns in every frame, the worst case.
  void _move(Duration time) {
    final t = time.inMicroseconds / 1e6;
    for (var i = 0; i < _parts.length; i++) {
      final angle = i * 2.4 + t * 0.2;
      final depth = 8 + 32 * i / _parts.length;
      final radius = 0.5 + (i % 7) * 0.45;
      _parts[i]
        ..moveTo(
          x: math.cos(angle) * radius,
          depth: depth,
          z: math.sin(angle) * radius * 1.6,
        )
        ..turnTo(x: t + i, y: 0, z: t * 0.7 + i);
    }
  }

  String _report() {
    final frames = List.of(_timings);
    _timings.clear();
    if (frames.length < 2) return 'no frames';
    int start(FrameTiming f) =>
        f.timestampInMicroseconds(FramePhase.vsyncStart);
    final gaps = [
      for (var i = 1; i < frames.length; i++)
        (start(frames[i]) - start(frames[i - 1])) / 1000,
    ]..sort();
    double mean(Iterable<double> v) => v.reduce((a, b) => a + b) / v.length;
    final fps = 1000 / mean(gaps);
    final p99 = gaps[((gaps.length - 1) * 0.99).round()];
    final ui = mean(frames.map((f) => f.buildDuration.inMicroseconds / 1000));
    final raster = mean(
      frames.map((f) => f.rasterDuration.inMicroseconds / 1000),
    );
    final stats = widget.renderer.stats;
    return 'parts ${_step.parts} ${_step.batched ? 'batched' : 'separate'} '
        '${_step.glass ? 'glass' : 'solid'} | '
        'calls ${stats.drawCalls} tris ${stats.triangles} | '
        'fps ${fps.toStringAsFixed(1)} '
        'p99 ${p99.toStringAsFixed(1)} ms | '
        'ui ${ui.toStringAsFixed(1)} raster ${raster.toStringAsFixed(1)} ms | '
        'frames ${frames.length}';
  }

  Future<void> _runSweep() async {
    if (_sweeping) return;
    _sweeping = true;
    for (final step in _sweep) {
      setState(() => _build(step));
      await Future<void>.delayed(const Duration(milliseconds: 1500));
      _timings.clear();
      await Future<void>.delayed(const Duration(seconds: 4));
      final line = _report();
      debugPrint('SPIKE $line');
      setState(() => _text = line);
    }
    debugPrint('SPIKE sweep done');
    _sweeping = false;
  }

  void _change({int? parts, bool? batched, bool? glass}) => setState(
    () => _build((
      parts: (parts ?? _step.parts).clamp(4, 7680),
      batched: batched ?? _step.batched,
      glass: glass ?? _step.glass,
    )),
  );

  @override
  Widget build(BuildContext context) {
    Widget button(String label, VoidCallback onTap) => GestureDetector(
      onTap: _sweeping ? null : onTap,
      child: Container(
        color: const Color(0xAA000000),
        padding: const EdgeInsets.all(14),
        child: Text(label),
      ),
    );
    return Directionality(
      textDirection: TextDirection.ltr,
      child: MediaQuery.fromView(
        view: View.of(context),
        child: DefaultTextStyle(
          style: const TextStyle(fontSize: 14, color: Color(0xFFFFFFFF)),
          child: ColoredBox(
            color: const Color(0xFF35566E),
            child: Stack(
              children: [
                Positioned.fill(child: _view),
                Positioned(
                  left: 12,
                  right: 12,
                  top: 60,
                  child: Text('SPIKE, not a gate result\n$_text'),
                ),
                Positioned(
                  left: 12,
                  right: 12,
                  bottom: 60,
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      button('half', () => _change(parts: _step.parts ~/ 2)),
                      button('double', () => _change(parts: _step.parts * 2)),
                      button(
                        _step.batched ? 'batched' : 'separate',
                        () => _change(batched: !_step.batched),
                      ),
                      button(
                        _step.glass ? 'glass' : 'solid',
                        () => _change(glass: !_step.glass),
                      ),
                      button('sweep', () => unawaited(_runSweep())),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
