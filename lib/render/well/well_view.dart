import 'dart:async';

import 'package:flutter/scheduler.dart' show Ticker;
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter/widgets.dart';
import 'package:smashwell/render/flame3d/flame3d_scene_renderer.dart';
import 'package:smashwell/render/scene_renderer.dart';
import 'package:smashwell/render/well/frame_clock.dart';
import 'package:smashwell/render/well/well_models.dart';
import 'package:smashwell/render/well/well_scene.dart';
import 'package:smashwell/render/well/world_look.dart';
import 'package:smashwell_core/smashwell_core.dart';

/// Plays [sim] at 60 steps a second and draws it.
///
/// Give it a new [sim] to start a new run. The run waits while the models load,
/// while the app is in the background, and inside a [TickerMode] that is off.
/// Time spent waiting is not caught up. It shakes at a crash unless
/// [MediaQueryData.disableAnimations] is on.
class WellView extends StatefulWidget {
  const WellView({
    required this.sim,
    required this.onEvents,
    this.renderer,
    this.onFrame,
    super.key,
  });

  final GameSim sim;

  /// Called right after each step in which something happened, before the next
  /// step, so what the events name can still be looked up in the state. Never
  /// called while widgets are building, so it may call `setState`.
  final void Function(List<GameEvent> events) onEvents;

  /// Only read once. The view makes its own if this is null.
  final SceneRenderer? renderer;

  /// Called after each frame is placed, with the number of flying shards.
  final void Function(int liveShards)? onFrame;

  @override
  State<WellView> createState() => _WellViewState();
}

class _WellViewState extends State<WellView>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_onTick);
  late final AppLifecycleListener _lifecycle;
  late final SceneRenderer _renderer =
      widget.renderer ?? Flame3dSceneRenderer();
  final FrameClock _clock = FrameClock();

  WellScene? _scene;
  Duration? _lastTick;
  bool _inBackground = false;
  bool _tickerMode = true;

  @override
  void initState() {
    super.initState();
    _inBackground = _isBackground(WidgetsBinding.instance.lifecycleState);
    _lifecycle = AppLifecycleListener(
      onStateChange: (state) {
        _inBackground = _isBackground(state);
        _update();
      },
    );
    unawaited(_load());
  }

  /// An inactive app is still on the screen, so it keeps playing.
  static bool _isBackground(AppLifecycleState? state) => switch (state) {
    null || AppLifecycleState.resumed || AppLifecycleState.inactive => false,
    AppLifecycleState.hidden ||
    AppLifecycleState.paused ||
    AppLifecycleState.detached => true,
  };

  Future<void> _load() async {
    try {
      final balance = Balance.parse(
        await rootBundle.loadString('assets/config/balance.json'),
      );
      await _renderer.initialize();
      final models = await WellModels.load(_renderer);
      if (!mounted) return;
      setState(() {
        _scene = WellScene(_renderer, models, balance)
          ..reducedMotion = MediaQuery.disableAnimationsOf(context)
          ..draw(widget.sim.state, 0);
      });
      _update();
    } catch (error, stack) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stack,
          library: 'smashwell render',
          context: ErrorDescription('while loading the well'),
        ),
      );
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _scene?.reducedMotion = MediaQuery.disableAnimationsOf(context);
    _tickerMode = TickerMode.valuesOf(context).enabled;
    _update();
  }

  @override
  void didUpdateWidget(WellView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (identical(oldWidget.sim, widget.sim)) return;
    _clock.reset();
    _lastTick = null;
    _scene
      ?..restart()
      ..draw(widget.sim.state, 0);
  }

  @override
  void dispose() {
    _ticker.dispose();
    _lifecycle.dispose();
    super.dispose();
  }

  /// Runs or stops, whichever fits now.
  void _update() {
    final run = _scene != null && !_inBackground && _tickerMode;
    // Flame's own loop ignores TickerMode, so it must be stopped as well.
    if (_scene != null) _renderer.paused = !run;
    if (run == _ticker.isActive) return;
    if (run) {
      _lastTick = null;
      _ticker.start();
    } else {
      _ticker.stop();
    }
  }

  void _onTick(Duration elapsed) {
    final steps = _clock.advance(elapsed - (_lastTick ?? elapsed));
    _lastTick = elapsed;
    final sim = widget.sim;
    final scene = _scene!;
    for (var i = 0; i < steps; i++) {
      final events = sim.step();
      scene.afterStep(sim.state, events);
      if (events.isNotEmpty) widget.onEvents(events);
    }
    scene.draw(sim.state, _clock.alpha);
    widget.onFrame?.call(scene.liveShards);
  }

  @override
  Widget build(BuildContext context) {
    if (_scene == null) {
      final state = widget.sim.state;
      return ColoredBox(
        color: WorldLook.of(world: state.world, room: state.room).dark,
        child: const SizedBox.expand(),
      );
    }
    return RepaintBoundary(child: _renderer.buildView());
  }
}
