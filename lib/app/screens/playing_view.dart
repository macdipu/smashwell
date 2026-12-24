import 'package:material_ui/material_ui.dart';
import 'package:smashwell/app/audio/feedback_service.dart';
import 'package:smashwell/app/screens/run_counters.dart';
import 'package:smashwell/render/scene_renderer.dart';
import 'package:smashwell/render/well/run_log.dart';
import 'package:smashwell/render/well/well_view.dart';
import 'package:smashwell_core/smashwell_core.dart';

/// One run on the screen: the well, with the counters above it. Plays its
/// sounds and vibrations. Writes how the run went, and how fast it was drawn,
/// to the phone's log.
class PlayingView extends StatefulWidget {
  const PlayingView({
    required this.sim,
    required this.name,
    required this.lowBalls,
    required this.feedback,
    required this.onEvents,
    required this.onFailed,
    this.renderer,
    this.writeLog,
    super.key,
  });

  final GameSim sim;

  /// Tells this run from others in the log.
  final String name;
  final int lowBalls;

  /// Outlives this view. An error in it does not stop the run.
  final FeedbackService feedback;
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
  bool _ended = false;

  /// A run never depends on its sounds, so an error in them is only reported.
  static void _guard(VoidCallback useFeedback) {
    try {
      useFeedback();
    } on Object catch (error, stack) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stack,
          library: 'smashwell feedback',
        ),
      );
    }
  }

  void _onEvents(List<GameEvent> events, int stepBegan) {
    // First, because saving the end of a run takes time.
    _guard(
      () => widget.feedback.onEvents(
        events,
        widget.sim.state,
        stepBegan: stepBegan,
      ),
    );
    if (events.last is RunEnded) {
      _ended = true;
      _log.end('ended', widget.sim.state);
    }
    widget.onEvents(events);
  }

  void _onFailed() {
    _log.end('FAILED', widget.sim.state);
    widget.onFailed();
  }

  @override
  void dispose() {
    _guard(() => widget.feedback.leaveRun(ended: _ended));
    // Does nothing if the run is over already.
    _log.end('left', widget.sim.state);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      WellView(
        // Until the rooms of all worlds are built, a run stays in one.
        worldsRepeat: true,
        sim: widget.sim,
        onEvents: _onEvents,
        onFailed: _onFailed,
        log: _log,
        renderer: widget.renderer,
      ),
      RunCounters(state: widget.sim.state, lowBalls: widget.lowBalls),
    ],
  );
}
