import 'dart:async';
import 'dart:developer' show Timeline;

import 'package:flutter/foundation.dart';
import 'package:smashwell/app/audio/feedback_service.dart';
import 'package:smashwell_core/smashwell_core.dart';

/// Gives the runs of the game their sounds and vibrations, and keeps silent
/// between them.
///
/// Nothing in here throws. An error in the sounds is only logged, because it
/// must never end a run.
class RunFeedback {
  RunFeedback(this._service) {
    _safely(() => _service.paused = true);
  }

  /// How long the start of the app waits for the first sounds.
  static const loadLimit = Duration(seconds: 1);

  final FeedbackService _service;

  /// Loads the first sounds, but takes no longer than [loadLimit]. Sounds that
  /// come later still play, from then on.
  Future<void> load() async {
    try {
      await _service.preload().timeout(loadLimit);
    } on TimeoutException {
      debugPrint('Sounds are still loading. Going on without them.');
    } on Object catch (error) {
      _log(error);
    }
  }

  /// The run [sim], with its sounds. They start inside `step()`, so they do
  /// not wait for the picture.
  GameSim around(GameSim sim) => _SimWithFeedback(sim, this);

  void runStarted() => _safely(() => _service.paused = false);

  /// The sounds that play now are heard to their end.
  void runOver() => _safely(_service.endRun);

  /// Ends every sound at once.
  void stop() => _safely(() => _service.paused = true);

  static void _safely(void Function() work) {
    try {
      work();
    } on Object catch (error) {
      _log(error);
    }
  }

  static void _log(Object error) => debugPrint('Sounds failed: $error');
}

class _SimWithFeedback implements GameSim {
  _SimWithFeedback(this._sim, this._feedback);

  final GameSim _sim;
  final RunFeedback _feedback;

  @override
  GameState get state => _sim.state;

  @override
  List<GameEvent> step() {
    final began = Timeline.now;
    final events = _sim.step();
    if (events.isNotEmpty) {
      RunFeedback._safely(
        () => _feedback._service.onEvents(events, state, stepBegan: began),
      );
    }
    return events;
  }

  @override
  void throwBall(Aim aim) => _sim.throwBall(aim);

  @override
  void usePowerUp() => _sim.usePowerUp();

  @override
  void continueRun() => _sim.continueRun();
}
