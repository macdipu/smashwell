import 'package:flutter/foundation.dart' show debugPrint;
import 'package:smashwell/app/analytics/analytics_sink.dart';
import 'package:smashwell/app/analytics/frame_rates.dart';
import 'package:smashwell_core/smashwell_core.dart';

/// Turns what happens in runs into the events of `docs/release.md`. One for the
/// whole app. An error in the sink or the count is only logged.
class RunAnalytics {
  RunAnalytics({required this.sink, required this.countRun});

  final AnalyticsSink sink;

  /// Counts a run that starts, also over restarts of the app, and returns its
  /// number.
  final int Function() countRun;

  /// Set when Android has answered.
  String phoneModel = 'unknown';

  /// A run starts, and [state] is that before its first step.
  RunRecord start(GameState state) {
    try {
      _send(RunStartEvent(world: state.world, run: countRun()));
    } on Object catch (error) {
      debugPrint('Could not count the run: $error');
    }
    return RunRecord._(this, state.world, state.room);
  }

  void _send(AnalyticsEvent event) {
    try {
      sink.add(event);
    } on Object catch (error) {
      debugPrint('Analytics failed: $error');
    }
  }
}

/// What is sent of one run. It has one end: whatever comes later is ignored.
///
/// A run whose app is killed has no end.
class RunRecord {
  RunRecord._(this._analytics, this._world, this._room);

  final RunAnalytics _analytics;
  final FrameRates _rates = FrameRates();

  /// Where the run is, by the events so far. The state is already that of the
  /// end of a step, in which the run may have changed rooms.
  int _world;
  int _room;
  bool _over = false;

  /// Call after each step in which something happened, with the state after it.
  void onEvents(List<GameEvent> events, GameState state) {
    if (_over) return;
    for (final event in events) {
      switch (event) {
        case RoomEntered(:final world, :final room):
          _world = world;
          _room = room;
        case RoomEnded():
          _analytics._send(
            RoomEndEvent(
              world: event.world,
              room: event.room,
              ballsAtStart: event.ballsAtStart,
              ballsAtEnd: event.ballsAtEnd,
            ),
          );
        case Crashed(:final obstacle):
          _analytics._send(
            CrashEvent(world: _world, room: _room, obstacle: obstacle),
          );
        case PowerUpUsed(:final kind):
          _analytics._send(PowerUpUsedEvent(kind: kind, world: _world));
        case RunEnded(:final depth, :final steps):
          _end(depth, steps, switch (state.endReason) {
            RunEndReason.outOfBalls => RunEndCause.outOfBalls,
            RunEndReason.crash || null => RunEndCause.crash,
          });
        default:
      }
    }
  }

  /// The run stands still until the next [onFrame].
  void onPause() => _rates.pause();

  /// Call for each frame that the run plays in, with Flutter's own number.
  void onFrame(int number) {
    if (!_over) _rates.frame(number);
  }

  /// The player gave up the run.
  void left(GameState state) =>
      _end(state.cameraDepth, state.step, RunEndCause.left);

  /// The run can never go on.
  void failed(GameState state) =>
      _end(state.cameraDepth, state.step, RunEndCause.failed);

  void _end(double depth, int steps, RunEndCause cause) {
    if (_over) return;
    _over = true;
    _rates.stop();
    if (_rates.result case (:final average, :final lowest)) {
      _analytics._send(
        PerfSampleEvent(
          averageFps: average,
          lowestFps: lowest,
          phoneModel: _analytics.phoneModel,
        ),
      );
    }
    _analytics._send(
      RunEndEvent(
        world: _world,
        room: _room,
        depth: depth,
        duration: Duration(
          microseconds:
              steps * Duration.microsecondsPerSecond ~/ stepsPerSecond,
        ),
        cause: cause,
      ),
    );
  }
}
