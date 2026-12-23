import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:smashwell/app/audio/run_feedback.dart';
import 'package:smashwell/app/save/save_store.dart';
import 'package:smashwell/app/screens/game_over_screen.dart';
import 'package:smashwell/app/screens/playing_screen.dart';
import 'package:smashwell/app/screens/replay_counts_dialog.dart';
import 'package:smashwell/app/screens/start_screen.dart';
import 'package:smashwell_core/smashwell_core.dart';

/// While `ending`, the run is over but the player still sees how it ended.
enum _Stage { start, playing, ending, gameOver }

/// Moves between start, playing and game over, counts replays, and turns the
/// sounds on for each run.
class GameFlow extends StatefulWidget {
  const GameFlow({
    required this.save,
    required this.feedback,
    required this.newSim,
    required this.buildPlayingView,
    super.key,
  });

  /// How long the end of a run stays in view, so that a last crash is seen.
  static const endHold = Duration(milliseconds: 800);

  final SaveStore save;
  final RunFeedback feedback;

  /// Makes the simulation for one run.
  final GameSim Function() newSim;
  final PlayingViewBuilder buildPlayingView;

  @override
  State<GameFlow> createState() => _GameFlowState();
}

class _GameFlowState extends State<GameFlow> {
  _Stage _stage = _Stage.start;
  GameSim? _sim;
  double _depth = 0;
  Timer? _endTimer;

  /// Whether the last run broke down.
  bool _broken = false;

  // The stage changes at once, not at the next frame, so a second tap or a
  // second RunEnded finds the wrong stage and does nothing.

  void _play() {
    if (_stage != _Stage.start) return;
    final sim = widget.newSim();
    if (widget.save.players.last.finishedRun) widget.save.addReopened();
    _startRun(sim);
  }

  void _playAgain() {
    if (_stage != _Stage.gameOver) return;
    // First, so that nothing is counted if there is no run to play.
    final sim = widget.newSim();
    // The player did not get to choose after a run that broke down.
    if (!_broken) widget.save.addReplay();
    _startRun(sim);
  }

  void _startRun(GameSim sim) {
    widget.feedback.runStarted();
    setState(() {
      _sim = widget.feedback.around(sim);
      _broken = false;
      _stage = _Stage.playing;
    });
  }

  @override
  void dispose() {
    _endTimer?.cancel();
    widget.feedback.stop();
    super.dispose();
  }

  void _onEvents(GameSim sim, List<GameEvent> events) {
    for (final event in events) {
      if (event is RunEnded) _endRun(sim, event.depth);
    }
  }

  void _endRun(GameSim sim, double depth) {
    if (_stage != _Stage.playing || !identical(sim, _sim)) return;
    _depth = depth;
    _stage = _Stage.ending;
    // Not a ticker, which would wait while another app is in front.
    _endTimer = Timer(GameFlow.endHold, _showGameOver);
    widget.save.runFinished();
  }

  /// The player must never be stuck on a picture that stands still.
  void _onFailed(GameSim sim) {
    if (!identical(sim, _sim)) return;
    if (_stage == _Stage.playing) {
      _depth = sim.state.cameraDepth;
      _broken = true;
      _showGameOver();
      widget.save.addBroken();
    } else if (_stage == _Stage.ending) {
      // The run itself was over already.
      _showGameOver();
    }
  }

  void _showGameOver() {
    _endTimer?.cancel();
    widget.feedback.runOver();
    setState(() => _stage = _Stage.gameOver);
  }

  Future<void> _showReplayCounts() async {
    final nextPlayerStarted = await showDialog<bool>(
      context: context,
      builder: (context) => ReplayCountsDialog(save: widget.save),
    );
    if (!mounted || nextPlayerStarted != true) return;
    // Not game over, where the new player's first tap would be Play again.
    setState(() => _stage = _Stage.start);
  }

  @override
  Widget build(BuildContext context) {
    void showReplayCounts() => unawaited(_showReplayCounts());
    switch (_stage) {
      case _Stage.start:
        return StartScreen(onPlay: _play, onShowReplayCounts: showReplayCounts);
      case _Stage.playing:
      case _Stage.ending:
        final sim = _sim!;
        return PlayingScreen(
          // A new run gets a new view.
          key: ObjectKey(sim),
          sim: sim,
          buildView: widget.buildPlayingView,
          onEvents: (events) => _onEvents(sim, events),
          onFailed: () => _onFailed(sim),
        );
      case _Stage.gameOver:
        return GameOverScreen(
          depth: _depth,
          onPlayAgain: _playAgain,
          onShowReplayCounts: showReplayCounts,
        );
    }
  }
}
