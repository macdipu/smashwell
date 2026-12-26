import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:smashwell/app/audio/feedback_service.dart';
import 'package:smashwell/app/audio/menu_sounds.dart';
import 'package:smashwell/app/save/save_store.dart';
import 'package:smashwell/app/screens/game_over_screen.dart';
import 'package:smashwell/app/screens/home_screen.dart';
import 'package:smashwell/app/screens/playing_screen.dart';
import 'package:smashwell/app/screens/replay_counts_dialog.dart';
import 'package:smashwell/app/screens/screen_look.dart';
import 'package:smashwell/app/screens/settings_screen.dart';
import 'package:smashwell/app/screens/whole_metres.dart';
import 'package:smashwell_core/smashwell_core.dart';

/// While `ending`, the run is over but the player still sees how it ended.
enum _Stage { home, settings, playing, ending, gameOver }

/// Moves between Home, Settings, playing and game over, and counts replays.
/// Pausing is up to the [PlayingScreen].
///
/// A run that the player gives up while paused counts for nothing: not for the
/// best depth, the world reached, or any of the counts.
class GameFlow extends StatefulWidget {
  const GameFlow({
    required this.save,
    required this.newSim,
    required this.seedOf,
    required this.buildPlayingView,
    required this.motionReducedByPhone,
    required this.onSettingsChanged,
    super.key,
  });

  /// How long the end of a run stays in view, so that a last crash is seen.
  static const endHold = Duration(milliseconds: 800);

  final SaveStore save;

  /// Makes the simulation for one run. It comes later only if Play is tapped
  /// while the app still reads what every run needs.
  final FutureOr<GameSim> Function() newSim;

  /// The seed of a run that [newSim] made. The looks of Endless follow from it.
  /// Null if nobody knows it.
  final int? Function(GameSim sim) seedOf;
  final PlayingViewBuilder buildPlayingView;

  /// Whether the phone itself asks for less motion, whatever the player chose.
  final bool motionReducedByPhone;

  /// Saves the settings, makes them work and builds this again.
  final ChangeSettings onSettingsChanged;

  @override
  State<GameFlow> createState() => _GameFlowState();
}

class _GameFlowState extends State<GameFlow> {
  _Stage _stage = _Stage.home;

  /// Where Settings goes back to.
  _Stage _settingsFrom = _Stage.home;
  GameSim? _sim;
  double _depth = 0;

  /// Where the last run ended.
  int _world = 1;

  /// The same if that was in Endless.
  EndlessRoom? _endless;

  /// Whether the last run was deeper than all before it, as the player sees
  /// it: in whole metres.
  bool _newBest = false;
  Timer? _endTimer;

  /// Whether the last run broke down.
  bool _broken = false;

  /// Whether the last run began in the first world. Only then its depth counts.
  bool _fromTop = true;

  /// Whether a simulation was asked for and is not there yet.
  bool _waiting = false;

  // The stage changes at once, not at the next frame, so a second tap or a
  // second RunEnded finds the wrong stage and does nothing.

  /// Gives [use] a new simulation: at once if there is one, or else as soon as
  /// it is ready, if the player has not gone to another screen by then.
  void _withNewSim(void Function(GameSim sim) use) {
    if (_waiting) return;
    final sim = widget.newSim();
    if (sim is GameSim) {
      use(sim);
      return;
    }
    _waiting = true;
    final stage = _stage;
    unawaited(
      sim.then((sim) {
        _waiting = false;
        if (mounted && _stage == stage) use(sim);
      }),
    );
  }

  void _play() {
    if (_stage != _Stage.home) return;
    _withNewSim((sim) {
      if (widget.save.players.last.finishedRun) widget.save.addReopened();
      _startRun(sim);
    });
  }

  void _playAgain() {
    if (_stage != _Stage.gameOver) return;
    // First, so that nothing is counted if there is no run to play.
    _withNewSim((sim) {
      // The player did not get to choose after a run that broke down.
      if (!_broken) widget.save.addReplay();
      _startRun(sim);
    });
  }

  /// Gives up [sim], which is paused, for a new run.
  void _restart(GameSim sim) {
    if (_stage != _Stage.playing || !identical(sim, _sim)) return;
    _withNewSim(_startRun);
  }

  /// Gives up [sim], which is paused.
  void _leaveRun(GameSim sim) {
    if (_stage != _Stage.playing || !identical(sim, _sim)) return;
    setState(() => _stage = _Stage.home);
  }

  void _leaveGameOver() {
    if (_stage != _Stage.gameOver) return;
    setState(() => _stage = _Stage.home);
  }

  void _openSettings() {
    if (_stage != _Stage.home && _stage != _Stage.gameOver) return;
    _settingsFrom = _stage;
    setState(() => _stage = _Stage.settings);
  }

  void _closeSettings() {
    if (_stage != _Stage.settings) return;
    setState(() => _stage = _settingsFrom);
  }

  void _startRun(GameSim sim) => setState(() {
    _sim = sim;
    _broken = false;
    _fromTop = sim.state.world == 1;
    _newBest = false;
    _stage = _Stage.playing;
  });

  @override
  void dispose() {
    _endTimer?.cancel();
    super.dispose();
  }

  void _onEvents(GameSim sim, List<GameEvent> events) {
    for (final event in events) {
      if (event is RunEnded) _endRun(sim, event);
    }
  }

  void _endRun(GameSim sim, RunEnded end) {
    if (_stage != _Stage.playing || !identical(sim, _sim)) return;
    final depth = _depth = end.depth;
    _endedIn(sim, end.world, end.room);
    // Nobody knows the best depth in a file that could not be read.
    _newBest =
        _fromTop &&
        !widget.save.unreadable &&
        wholeMetres(depth) > wholeMetres(widget.save.bestDepth);
    setState(() => _stage = _Stage.ending);
    // Not a ticker, which would wait while another app is in front.
    _endTimer = Timer(GameFlow.endHold, _showGameOver);
    widget.save.runFinished(
      depth,
      world: end.world,
      endless: _endless,
      fromTop: _fromTop,
    );
  }

  void _endedIn(GameSim sim, int world, int room) {
    _world = world;
    final seed = widget.seedOf(sim);
    _endless = world == 0 && seed != null ? (seed: seed, room: room) : null;
  }

  /// The player must never be stuck on a picture that stands still.
  void _onFailed(GameSim sim) {
    if (!identical(sim, _sim)) return;
    if (_stage == _Stage.playing) {
      _depth = sim.state.cameraDepth;
      _endedIn(sim, sim.state.world, sim.state.room);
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
    // Here and not on the screen, which also comes back from Settings.
    if (_newBest) MenuSounds.of(context)(MenuSound.record);
    setState(() => _stage = _Stage.gameOver);
  }

  Future<void> _showReplayCounts() async {
    final look = _look;
    final nextPlayerStarted = await showDialog<bool>(
      context: context,
      builder: (_) => LookScope(
        look: look,
        child: ReplayCountsDialog(save: widget.save),
      ),
    );
    if (!mounted || nextPlayerStarted != true) return;
    // Not game over, where the new player's first tap would be Play again.
    setState(() => _stage = _Stage.home);
  }

  /// Home and Settings look like the world where the last finished run ended.
  /// The counters follow the run by themselves, from world to world.
  ScreenLook get _look => _stage == _Stage.gameOver
      ? ScreenLook.of(_world, endless: _endless)
      : ScreenLook.of(
          widget.save.worldReached,
          endless: widget.save.endlessReached,
        );

  @override
  Widget build(BuildContext context) {
    final (stage, sim) = (_stage, _sim);
    return MenuSounds.onlyIf(
      () => _stage == stage && identical(_sim, sim),
      context: context,
      child: LookScope(look: _look, child: _screen()),
    );
  }

  Widget _screen() {
    void showReplayCounts() => unawaited(_showReplayCounts());
    switch (_stage) {
      case _Stage.home:
        return HomeScreen(
          bestDepth: widget.save.bestDepth,
          onPlay: _play,
          onOpenSettings: _openSettings,
          onShowReplayCounts: showReplayCounts,
        );
      case _Stage.settings:
        return SettingsScreen(
          settings: widget.save.settings,
          motionReducedByPhone: widget.motionReducedByPhone,
          notSaved: widget.save.notSaved,
          onChanged: widget.onSettingsChanged,
          onClose: _closeSettings,
        );
      case _Stage.playing:
      case _Stage.ending:
        final sim = _sim!;
        return PlayingScreen(
          // A new run gets a new view.
          key: ObjectKey(sim),
          sim: sim,
          seed: widget.seedOf(sim) ?? 0,
          buildView: widget.buildPlayingView,
          onEvents: (events) => _onEvents(sim, events),
          onFailed: () => _onFailed(sim),
          ended: _stage == _Stage.ending,
          settings: widget.save.settings,
          onSettingsChanged: widget.onSettingsChanged,
          onRestart: () => _restart(sim),
          onHome: () => _leaveRun(sim),
        );
      case _Stage.gameOver:
        return GameOverScreen(
          depth: _depth,
          bestDepth: widget.save.unreadable ? 0 : widget.save.bestDepth,
          newBest: _newBest,
          world: _world,
          endless: _endless,
          onPlayAgain: _playAgain,
          onHome: _leaveGameOver,
          onOpenSettings: _openSettings,
          onShowReplayCounts: showReplayCounts,
        );
    }
  }
}
