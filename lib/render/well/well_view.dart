import 'dart:async';
import 'dart:developer' show Timeline;

import 'package:flutter/scheduler.dart' show Ticker;
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter/widgets.dart';
import 'package:smashwell/render/flame3d/flame3d_scene_renderer.dart';
import 'package:smashwell/render/open_world/kit_library.dart';
import 'package:smashwell/render/open_world/surroundings.dart';
import 'package:smashwell/render/scene_renderer.dart';
import 'package:smashwell/render/turned_world/turned_style.dart';
import 'package:smashwell/render/well/frame_clock.dart';
import 'package:smashwell/render/well/run_log.dart';
import 'package:smashwell/render/well/throw_area.dart';
import 'package:smashwell/render/well/well_models.dart';
import 'package:smashwell/render/well/well_scene.dart';
import 'package:smashwell_core/smashwell_core.dart';

/// Plays [sim] at 60 steps a second and draws it.
///
/// Give it a new [sim] to start a new run. The run waits while the models load,
/// while the app has no focus, and inside a [TickerMode] that is off.
/// Time spent waiting is not caught up. After an error the run stays still and
/// [onFailed] is called, but a new [sim] still starts. It shakes at a crash
/// unless [MediaQueryData.disableAnimations] is on.
///
/// Every tap throws a ball at what is drawn under the finger.
class WellView extends StatefulWidget {
  const WellView({
    required this.sim,
    required this.onEvents,
    required this.seed,
    this.onFailed,
    this.renderer,
    this.kits,
    this.turned,
    this.onFrame,
    this.log,
    super.key,
  });

  /// Loads the models and shaders that a run needs, and draws each once. Call
  /// it before the first run, or that run starts late. It is quick after the
  /// first time.
  static Future<WellModels> prepare(SceneRenderer renderer) async {
    await renderer.initialize();
    final models = await WellModels.load(renderer);
    renderer.warmUp();
    return models;
  }

  /// A load that takes longer than this counts as failed. A cheap phone needs
  /// a few seconds at most.
  static const loadLimit = Duration(seconds: 10);

  final GameSim sim;

  /// The seed of [sim], from which the worlds of Endless follow. Nothing else
  /// is drawn by it. Read when a run starts.
  final int seed;

  /// Called right after each step in which something happened, before the next
  /// step, so what the events name can still be looked up in the state. Never
  /// called while widgets are building, so it may call `setState`.
  ///
  /// `stepBegan` is `Timeline.now` from just before the step, for measuring how
  /// late a sound is.
  final void Function(List<GameEvent> events, int stepBegan) onEvents;

  /// Called once if this run can never go on, whether [onEvents], the rules,
  /// loading or drawing failed. The error is already reported. Never called
  /// while widgets are building.
  final VoidCallback? onFailed;

  /// Measures the run, if given.
  final RunLog? log;

  /// Only read once. The view makes its own if this is null.
  final SceneRenderer? renderer;

  /// Only read once. Those of the app if this is null.
  final KitLibrary? kits;

  /// Shows open land that the flight goes forward over. Only read once. If this
  /// is null, the build decides: see [TurnedStyle.ofBuild].
  final TurnedStyle? turned;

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
  late final TurnedStyle? _turned = widget.turned ?? TurnedStyle.ofBuild;
  late final KitLibrary _kits = widget.kits ?? KitLibrary.shared;
  final FrameClock _clock = FrameClock();

  WellScene? _scene;
  Duration? _lastTick;
  bool _unfocused = false;
  bool _tickerMode = true;

  /// Whether this run met an error. It stays still until there is a new sim.
  bool _broken = false;
  bool _loadFailed = false;

  /// How long the first run of this view may wait for the kit of its world.
  late final Duration _firstLimit;

  /// Whether this run waits for the kit of its world.
  bool _waiting = false;

  @override
  void initState() {
    super.initState();
    _unfocused = _isUnfocused(WidgetsBinding.instance.lifecycleState);
    _lifecycle = AppLifecycleListener(
      onStateChange: (state) {
        _unfocused = _isUnfocused(state);
        _update();
      },
    );
    _renderer.onDrawFailed = _onDrawFailed;
    _firstLimit = _kits.enter(this);
    unawaited(_load());
  }

  /// An inactive app may still be on the screen, but does not get touches.
  /// The state is null until the system sends the first one.
  static bool _isUnfocused(AppLifecycleState? state) =>
      state != null && state != AppLifecycleState.resumed;

  Future<void> _load() async {
    _loadFailed = false;
    try {
      final balance = Balance.parse(
        await rootBundle.loadString(
          'assets/config/balance.json',
          // So that a retry after a failed load can work.
          cache: false,
        ),
      );
      final models = await WellView.prepare(_renderer)
          .timeout(WellView.loadLimit);
      if (!mounted) return;
      setState(() {
        _scene = WellScene(
          _renderer,
          models,
          balance,
          kits: _kits,
          turned: _turned,
        )..reducedMotion = MediaQuery.disableAnimationsOf(context);
      });
      _begin(limit: _firstLimit);
    } on Object catch (error, stack) {
      _loadFailed = true;
      if (error is TimeoutException) _renderer.abandonLoading();
      _report(error, stack, 'while loading the well');
      _tellFailed();
    }
  }

  /// Starts the current sim, whatever happened to the one before. If its world
  /// is open and not in memory, only the haze is shown for at most [limit].
  void _begin({Duration limit = KitLibrary.againLimit}) {
    final scene = _scene;
    if (scene == null) {
      if (_loadFailed) unawaited(_load());
      return;
    }
    _clock.reset();
    _lastTick = null;
    _broken = false;
    final sim = widget.sim;
    scene.seed = widget.seed;
    final ready = scene.prepare(sim.state, limit: limit);
    _waiting = ready != null;
    if (ready == null) {
      _play(scene);
      return;
    }
    _update();
    unawaited(
      ready.then((_) {
        if (!mounted || !identical(sim, widget.sim)) return;
        setState(() => _waiting = false);
        _play(scene);
      }),
    );
  }

  void _play(WellScene scene) {
    try {
      scene
        ..restart()
        ..draw(widget.sim.state, 0);
    } on Object catch (error, stack) {
      _broken = true;
      _report(error, stack, 'while starting a run');
      _tellFailed();
    }
    _update();
  }

  /// The callback may rebuild the screen, so it waits until this frame is done.
  void _tellFailed() {
    final sim = widget.sim;
    scheduleMicrotask(() {
      if (mounted && identical(sim, widget.sim)) widget.onFailed?.call();
    });
  }

  void _onDrawFailed() {
    if (_broken) return;
    _broken = true;
    // Not while painting.
    scheduleMicrotask(() {
      if (mounted) _update();
    });
    _tellFailed();
  }

  static void _report(Object error, StackTrace stack, String when) =>
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stack,
          library: 'smashwell render',
          context: ErrorDescription(when),
        ),
      );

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
    if (!identical(oldWidget.sim, widget.sim)) _begin();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _lifecycle.dispose();
    _kits.leave(this);
    super.dispose();
  }

  /// Runs or stops, whichever fits now.
  void _update() {
    final run =
        _scene != null && !_waiting && !_broken && !_unfocused && _tickerMode;
    // Flame's own loop ignores TickerMode, so it must be stopped as well.
    if (_scene != null) _renderer.paused = !run;
    if (run == _ticker.isActive) return;
    if (run) {
      _lastTick = null;
      _ticker.start();
    } else {
      _ticker.stop();
      widget.log?.paused();
    }
  }

  /// A tap counts from the next step. Taps on a run that stands still or is
  /// over are ignored.
  void _throwAt(Offset point) {
    if (!_ticker.isActive || widget.sim.state.phase == RunPhase.ended) return;
    final slope = _renderer.slopeAt(point);
    widget.sim.throwBall(Aim(x: slope.x, depth: 1, z: slope.z));
  }

  void _onTick(Duration elapsed) {
    try {
      _playFrame(elapsed);
    } on Object {
      // Flutter plans no more ticks after an error, but still calls the ticker
      // active. Stopped properly, it can start again for the next run.
      _broken = true;
      _update();
      _tellFailed();
      rethrow;
    }
  }

  void _playFrame(Duration elapsed) {
    final steps = _clock.advance(elapsed - (_lastTick ?? elapsed));
    _lastTick = elapsed;
    final sim = widget.sim;
    final scene = _scene!;
    for (var i = 0; i < steps; i++) {
      final stepBegan = Timeline.now;
      final events = sim.step();
      scene.afterStep(sim.state, events);
      if (events.isEmpty) continue;
      widget.log?.events(events, stepBegan: stepBegan);
      widget.onEvents(events, stepBegan);
    }
    scene.draw(sim.state, _clock.alpha);
    widget.log?.frame(
      number: WidgetsBinding.instance.platformDispatcher.frameData.frameNumber,
      state: sim.state,
      stats: _renderer.stats,
      liveShards: scene.liveShards,
      shaking: scene.shaking,
    );
    widget.onFrame?.call(scene.liveShards);
  }

  @override
  Widget build(BuildContext context) {
    final haze = _scene == null || _waiting
        ? ColoredBox(
            color:
                _turned?.haze ??
                Surroundings.lookOf(
                  widget.sim.state,
                  _kits,
                  seed: widget.seed,
                ).fog,
            child: const SizedBox.expand(),
          )
        : null;
    if (_scene == null) return haze!;
    return Stack(
      alignment: Alignment.topLeft,
      fit: StackFit.expand,
      children: [
        ThrowArea(
          onThrow: _throwAt,
          child: RepaintBoundary(child: _renderer.buildView()),
        ),
        // Over the last picture of the run before.
        ?haze,
      ],
    );
  }
}
