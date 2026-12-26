import 'package:material_ui/material_ui.dart';
import 'package:smashwell/app/analytics/run_analytics.dart';
import 'package:smashwell/app/audio/feedback_service.dart';
import 'package:smashwell/app/audio/menu_sounds.dart';
import 'package:smashwell/app/audio/music_service.dart';
import 'package:smashwell/app/screens/power_up_button.dart';
import 'package:smashwell/app/screens/run_counters.dart';
import 'package:smashwell/render/scene_renderer.dart';
import 'package:smashwell/render/well/run_log.dart';
import 'package:smashwell/render/well/well_view.dart';
import 'package:smashwell_core/smashwell_core.dart';

/// One run on the screen: the well, with the counters and the power-up button
/// above it. Plays its sounds, vibrations and music, and is silent while the
/// [TickerMode] around it is off. Writes how the run went, and how fast it was
/// drawn, to the phone's log.
class PlayingView extends StatefulWidget {
  const PlayingView({
    required this.sim,
    required this.name,
    required this.lowBalls,
    required this.streakLevels,
    required this.feedback,
    required this.music,
    required this.analytics,
    required this.onEvents,
    required this.onFailed,
    required this.seed,
    this.renderer,
    this.writeLog,
    super.key,
  });

  final GameSim sim;

  /// The seed of [sim], which gives the looks of Endless.
  final int seed;

  /// Tells this run from others in the log.
  final String name;
  final int lowBalls;
  final List<int> streakLevels;

  /// All three outlive this view. An error in them does not stop the run.
  final FeedbackService feedback;
  final MusicService music;
  final RunAnalytics analytics;
  final void Function(List<GameEvent>) onEvents;
  final VoidCallback onFailed;

  /// The well makes its own if this is null.
  final SceneRenderer? renderer;

  /// Takes the lines of the log, for tests. They go to the phone's log if this
  /// is null.
  final void Function(String line)? writeLog;

  @override
  State<PlayingView> createState() => _PlayingViewState();
}

class _PlayingViewState extends State<PlayingView> {
  late final RunLog _log = RunLog(widget.name, write: widget.writeLog);
  late final RunRecord _record;
  bool _ended = false;
  late final AppLifecycleListener _lifecycle;

  void _onEvents(List<GameEvent> events, int stepBegan) {
    // First, because saving the end of a run takes time.
    guardFeedback(
      () => widget.feedback.onEvents(
        events,
        widget.sim.state,
        stepBegan: stepBegan,
      ),
    );
    guardFeedback(() => widget.music.onEvents(events));
    guardFeedback(() => _record.onEvents(events, widget.sim.state));
    if (events.last is RunEnded) {
      _ended = true;
      _log.end('ended', widget.sim.state);
    }
    widget.onEvents(events);
  }

  void _onFrame() {
    guardFeedback(() => widget.music.onFrame(widget.sim.state));
    final data = WidgetsBinding.instance.platformDispatcher.frameData;
    guardFeedback(() => _record.onFrame(data.frameNumber));
  }

  void _onFailed() {
    _log.end('FAILED', widget.sim.state);
    guardFeedback(() => _record.failed(widget.sim.state));
    widget.onFailed();
  }

  bool get _standsStill => !TickerMode.valuesOf(context).enabled;

  void _setPaused({required bool paused}) {
    if (paused) _record.onPause();
    if (paused != widget.music.paused) {
      guardFeedback(() => widget.music.paused = paused);
    }
    if (paused != widget.feedback.paused) {
      guardFeedback(() => widget.feedback.paused = paused);
    }
  }

  @override
  void initState() {
    super.initState();
    _record = widget.analytics.start(widget.sim.state);
    guardFeedback(widget.feedback.startRun);
    // The screen around this view pauses the run when the app is left, but the
    // [TickerMode] changes only with the next frame. If the app is back before
    // that frame, nothing may sound in between.
    _lifecycle = AppLifecycleListener(
      onStateChange: (state) {
        if (state != AppLifecycleState.resumed) _setPaused(paused: true);
      },
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _setPaused(paused: _standsStill);
  }

  /// A tap while the run stands still must not wait until it goes on.
  void _usePowerUp() {
    if (!_standsStill) widget.sim.usePowerUp();
  }

  /// Not in [dispose], which comes after the view of the next run was made.
  /// That one would end the pause and make the old heartbeat beat once more.
  @override
  void deactivate() {
    guardFeedback(() => widget.feedback.leaveRun(ended: _ended));
    guardFeedback(() => widget.music.leaveRun(ended: _ended));
    // Does nothing if the run is over already.
    guardFeedback(() => _record.left(widget.sim.state));
    super.deactivate();
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    // Does nothing if the run is over already.
    _log.end('left', widget.sim.state);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      WellView(
        sim: widget.sim,
        seed: widget.seed,
        onEvents: _onEvents,
        onFailed: _onFailed,
        onFrame: (_) => _onFrame(),
        log: _log,
        renderer: widget.renderer,
      ),
      RunCounters(
        state: widget.sim.state,
        seed: widget.seed,
        lowBalls: widget.lowBalls,
        streakLevels: widget.streakLevels,
      ),
      MenuSounds.onlyIf(
        () => !_standsStill && widget.sim.state.heldPowerUp != null,
        context: context,
        child: PowerUpButton(state: widget.sim.state, onUse: _usePowerUp),
      ),
    ],
  );
}
