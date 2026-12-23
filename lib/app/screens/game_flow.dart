import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:smashwell/app/save/save_store.dart';
import 'package:smashwell/app/screens/game_over_screen.dart';
import 'package:smashwell/app/screens/playing_screen.dart';
import 'package:smashwell/app/screens/replay_counts_dialog.dart';
import 'package:smashwell/app/screens/start_screen.dart';
import 'package:smashwell_core/smashwell_core.dart';

enum _Stage { start, playing, gameOver }

/// Moves between start, playing and game over, and counts replays.
class GameFlow extends StatefulWidget {
  const GameFlow({
    required this.save,
    required this.newSim,
    required this.buildPlayingView,
    super.key,
  });

  final SaveStore save;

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
    widget.save.addReplay();
    _startRun(sim);
  }

  void _startRun(GameSim sim) => setState(() {
    _sim = sim;
    _stage = _Stage.playing;
  });

  void _onEvents(GameSim sim, List<GameEvent> events) {
    for (final event in events) {
      if (event is RunEnded) _endRun(sim, event.depth);
    }
  }

  /// Also called when the run broke down, because the player must never be
  /// stuck on a picture that stands still. Such a run counts like any other.
  void _endRun(GameSim sim, double depth) {
    if (_stage != _Stage.playing || !identical(sim, _sim)) return;
    setState(() {
      _depth = depth;
      _stage = _Stage.gameOver;
    });
    widget.save.runFinished();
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
        final sim = _sim!;
        return PlayingScreen(
          // A new run gets a new view.
          key: ObjectKey(sim),
          sim: sim,
          buildView: widget.buildPlayingView,
          onEvents: (events) => _onEvents(sim, events),
          onFailed: () => _endRun(sim, sim.state.cameraDepth),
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
