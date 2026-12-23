import 'dart:math' as math;

import 'package:smashwell_core/scripted.dart';
import 'package:smashwell_core/smashwell_core.dart';
import 'package:test/test.dart';

import 'support/balance_file.dart';
import 'support/shard_geometry.dart';

const _lastStep = 1800;

void main() {
  final balance = Balance.parse(balanceText());
  final physics = balance.physics;

  ScriptedGameSim newRun() => ScriptedGameSim(balance);

  /// Plays a whole run. [onStep] sees the state after every step.
  List<(int, GameEvent)> play({
    void Function(GameState state, List<GameEvent> events)? onStep,
    void Function(GameSim sim)? input,
  }) {
    final sim = newRun();
    final log = <(int, GameEvent)>[];
    for (var step = 1; step <= _lastStep; step++) {
      input?.call(sim);
      final events = sim.step();
      expect(sim.state.step, step);
      log.addAll(events.map((event) => (step, event)));
      onStep?.call(sim.state, events);
    }
    return log;
  }

  test('a run lasts 30 seconds and ends with 0 balls', () {
    final log = play();
    expect(log.last.$1, _lastStep);
    expect(log.last.$2, isA<RunEnded>());
    expect(log.map((entry) => entry.$2).whereType<RunEnded>(), hasLength(1));

    final sim = newRun();
    for (var step = 1; step < _lastStep; step++) {
      sim.step();
      expect(sim.state.phase, RunPhase.playing);
      expect(sim.state.ballCount, greaterThan(0));
    }
    sim.step();
    expect(sim.state.phase, RunPhase.ended);
    expect(sim.state.ballCount, 0);
    expect(sim.state.balls.where((ball) => ball.active), isEmpty);
  });

  test('every event type happens at least once', () {
    // A new event type stops this switch from compiling.
    String nameOf(GameEvent event) => switch (event) {
      BallThrown() => 'BallThrown',
      PaneCracked() => 'PaneCracked',
      PaneBroken() => 'PaneBroken',
      GemBroken() => 'GemBroken',
      GemMissed() => 'GemMissed',
      StreakLevelChanged() => 'StreakLevelChanged',
      Crashed() => 'Crashed',
      PowerUpCollected() => 'PowerUpCollected',
      PowerUpUsed() => 'PowerUpUsed',
      PowerUpEnded() => 'PowerUpEnded',
      RoomEntered() => 'RoomEntered',
      WorldEntered() => 'WorldEntered',
      RunEnded() => 'RunEnded',
    };
    final log = play().map((entry) => entry.$2).toList();
    expect(log.map(nameOf).toSet(), {
      'BallThrown',
      'PaneCracked',
      'PaneBroken',
      'GemBroken',
      'GemMissed',
      'StreakLevelChanged',
      'Crashed',
      'PowerUpCollected',
      'PowerUpUsed',
      'PowerUpEnded',
      'RoomEntered',
      'WorldEntered',
      'RunEnded',
    });
    expect(
      log.whereType<GemBroken>().map((event) => event.kind).toSet(),
      GemKind.values.toSet(),
    );
    expect(
      log.whereType<PaneBroken>().map((event) => event.cause).toSet(),
      BreakCause.values.toSet(),
    );
    expect(log.whereType<StreakLevelChanged>().map((e) => e.level), [1, 0]);
  });

  test('two runs are identical, and input changes nothing', () {
    final aim = Aim(x: 0, depth: 1, z: 0);
    expect(
      play(
        input: (sim) => sim
          ..throwBall(aim)
          ..usePowerUp()
          ..continueRun(),
      ),
      play(),
    );
  });

  test('ball count and streak follow the events', () {
    var count = balance.startBalls;
    var streak = 0;
    var gems = 0;
    play(
      onStep: (state, events) {
        for (final event in events) {
          switch (event) {
            case BallThrown():
              count -= 1;
              expect(event.cost, 1);
              expect(event.ballsLeft, count);
              expect(event.ballsInThrow, balance.streakLevel(streak) + 1);
            case GemBroken():
              count += balance.gemBalls(event.kind);
              streak++;
              gems++;
              expect(event.ballsGained, balance.gemBalls(event.kind));
              expect(event.ballsLeft, count);
              expect(event.streak, streak);
            case GemMissed():
              streak = 0;
            case Crashed():
              final before = count;
              count = math.max(0, count - balance.crashCost);
              streak = 0;
              expect(event.ballsLost, before - count);
              expect(event.ballsLeft, count);
            case StreakLevelChanged():
              expect(event.level, balance.streakLevel(streak));
              expect(event.ballsPerThrow, event.level + 1);
            case RunEnded():
              expect(event.depth, state.cameraDepth);
              expect(event.steps, _lastStep);
            case _:
          }
        }
        expect(state.ballCount, count);
        expect(state.streak, streak);
        expect(state.streakLevel, balance.streakLevel(streak));
        expect(state.ballsPerThrow, state.streakLevel + 1);
      },
    );
    expect(gems, greaterThanOrEqualTo(balance.streakLevels.first));
  });

  test('the count passes the low-ball warning before the run ends', () {
    var low = 0;
    play(
      onStep: (state, _) {
        if (state.ballCount > 0 && state.ballCount <= balance.lowBalls) low++;
      },
    );
    expect(low, greaterThanOrEqualTo(stepsPerSecond));
  });

  test('throws stay within the throw limit', () {
    final steps = [
      for (final (step, event) in play())
        if (event is BallThrown) step,
    ];
    for (var i = 1; i < steps.length; i++) {
      expect(
        (steps[i] - steps[i - 1]) * balance.maxThrowsPerSecond,
        greaterThanOrEqualTo(stepsPerSecond),
      );
    }
  });

  test('the camera falls at room speed, and at half speed under Feather', () {
    var previous = 0.0;
    var slow = 0;
    final log = play(
      onStep: (state, _) {
        final speed = state.activePowerUp == PowerUpKind.feather
            ? balance.worldSpeed(1) * balance.featherSpeedFactor
            : balance.worldSpeed(1);
        if (speed < balance.worldSpeed(1)) slow++;
        expect(state.fallSpeed, speed);
        expect(state.previousCameraDepth, previous);
        expect(state.cameraDepth - previous, closeTo(speed / 60, 1e-9));
        previous = state.cameraDepth;
      },
    );
    final used = log.firstWhere((entry) => entry.$2 is PowerUpUsed).$1;
    final ended = log.firstWhere((entry) => entry.$2 is PowerUpEnded).$1;
    expect(ended - used, stepsIn(balance.powerUpSeconds(PowerUpKind.feather)));
    expect(slow, ended - used);
  });

  test('the collected power-up is held until it is used', () {
    PowerUpKind? held;
    PowerUpKind? active;
    play(
      onStep: (state, events) {
        for (final event in events) {
          switch (event) {
            case PowerUpCollected():
              held = event.kind;
            case PowerUpUsed():
              expect(held, event.kind);
              (held, active) = (null, event.kind);
            case PowerUpEnded():
              expect(active, event.kind);
              active = null;
            case _:
          }
        }
        expect(state.heldPowerUp, held);
        expect(state.activePowerUp, active);
        expect(state.activePowerUpStepsLeft, active == null ? 0 : isPositive);
      },
    );
  });

  test('balls move smoothly from the camera, inside the shaft', () {
    final last = <int, (double, double, double)>{};
    play(
      onStep: (state, _) {
        expect(state.balls, hasLength(maxLiveBalls));
        for (final ball in state.balls.where((ball) => ball.active)) {
          final before = last[ball.id];
          final previous = (ball.previousX, ball.previousDepth, ball.previousZ);
          if (before == null) {
            expect(ball.previousDepth, state.cameraDepth);
          } else {
            expect(previous, before);
          }
          last[ball.id] = (ball.x, ball.depth, ball.z);
          expect(
            (ball.depth - ball.previousDepth).abs(),
            lessThan((physics.ballSpeedRelativeToCamera + 6) / 60),
          );
          expect(
            math.sqrt(ball.x * ball.x + ball.z * ball.z),
            lessThanOrEqualTo(physics.shaftRadius - physics.ballRadius + 1e-9),
          );
        }
      },
    );
    expect(last, isNotEmpty);
  });

  test('a throw reaches its target at the ball speed', () {
    final sim = newRun();
    int? thrownAt;
    for (var step = 1; step <= _lastStep; step++) {
      for (final event in sim.step()) {
        if (event is BallThrown) thrownAt ??= step;
        if (event is! GemBroken) continue;
        // Seen from the camera, which kept falling during the flight.
        final down = event.depth - sim.state.cameraDepth;
        final path = math.sqrt(
          event.x * event.x + event.z * event.z + down * down,
        );
        final seconds = (step - thrownAt!) / stepsPerSecond;
        expect(path / seconds, closeTo(physics.ballSpeedRelativeToCamera, 1.5));
        return;
      }
    }
    fail('no gem was hit');
  });

  test('hits release the shards the glass rules would, and no others', () {
    final geometry = ShardGeometry.load(1);
    final panes = <int, PaneState>{};
    final gone = <int, Set<int>>{};
    var crashes = 0;
    play(
      onStep: (state, events) {
        for (final event in events.whereType<PaneBroken>()) {
          final pane = panes[event.paneId]!;
          final before = gone.putIfAbsent(event.paneId, () => {});
          expect(pane.pattern, 1);
          expect(event.depth, pane.depth);
          final expected = event.cause == BreakCause.crash
              ? {for (var id = 0; id < geometry.count; id++) id}
              : geometry.released(
                  event.x,
                  event.z,
                  pane.angle,
                  physics.breakRadius,
                );
          expect(
            event.releasedShards.toSet(),
            expected.difference(before),
            reason: 'pane ${event.paneId}',
          );
          before.addAll(event.releasedShards);
          final blocked = [
            for (var id = 0; id < geometry.count; id++)
              if (!pane.isReleased(id) &&
                  geometry.distance(id, 0, 0, pane.angle) <
                      physics.cameraRadius)
                id,
          ];
          if (event.cause == BreakCause.crash) {
            crashes++;
            expect(events.whereType<Crashed>().single.paneId, event.paneId);
          } else if (event.paneId != _edgeHitPane) {
            expect(blocked, isEmpty, reason: 'pane ${event.paneId}');
          } else {
            expect(blocked, isNotEmpty);
          }
        }
        for (final pane in state.panes) {
          panes[pane.id] = pane;
          for (var id = 0; id < geometry.count; id++) {
            expect(pane.isReleased(id), gone[pane.id]?.contains(id) ?? false);
          }
          expect(pane.isWhole, !gone.containsKey(pane.id));
        }
      },
    );
    expect(crashes, 2);
  });

  test('no ball passes through glass that is still there', () {
    final geometry = ShardGeometry.load(1);
    play(
      onStep: (state, events) {
        for (final ball in state.balls.where((ball) => ball.active)) {
          for (final pane in state.panes) {
            final top = pane.depth - ball.previousDepth;
            final below = ball.depth - pane.depth;
            if (top <= 0 || below <= 0) continue;
            final part = top / (top + below);
            final x = ball.previousX + (ball.x - ball.previousX) * part;
            final z = ball.previousZ + (ball.z - ball.previousZ) * part;
            for (var id = 0; id < geometry.count; id++) {
              if (geometry.distance(id, x, z, pane.angle) == 0) {
                expect(
                  pane.isReleased(id),
                  isTrue,
                  reason:
                      'ball ${ball.id}, pane ${pane.id}, '
                      'step ${state.step}',
                );
              }
            }
          }
        }
      },
    );
  });

  test('things are listed by depth until the camera reaches them', () {
    final seen = <int>{};
    play(
      onStep: (state, _) {
        for (final depths in [
          [for (final pane in state.panes) pane.depth],
          [for (final gem in state.gems) gem.depth],
          [for (final item in state.powerUps) item.depth],
        ]) {
          expect(depths, orderedEquals([...depths]..sort()));
          expect(depths, everyElement(greaterThan(state.cameraDepth)));
        }
        seen.addAll([
          for (final pane in state.panes) pane.id,
          for (final gem in state.gems) gem.id,
          for (final item in state.powerUps) item.id,
        ]);
      },
    );
    // Panes, gems and power-ups share one set of IDs.
    final start = newRun().state;
    expect(
      seen,
      hasLength(start.panes.length + start.gems.length + start.powerUps.length),
    );
  });

  test('nothing blocks the first 3 s, and everything is in view for 2.5 s', () {
    final state = newRun().state;
    final clear = 3 * balance.worldSpeed(1);
    for (final depth in [
      ...state.panes.map((pane) => pane.depth),
      ...state.gems.map((gem) => gem.depth),
    ]) {
      expect(depth, greaterThan(clear));
    }
    expect(state.roomStartDepth, 0);
    expect(state.roomEndDepth, balance.roomDepth(1));
  });

  test('stepping after the end changes nothing and stops the motion', () {
    final sim = newRun();
    for (var step = 1; step <= _lastStep; step++) {
      sim.step();
    }
    final depth = sim.state.cameraDepth;
    expect(sim.step(), isEmpty);
    expect(sim.state.step, _lastStep);
    expect(sim.state.cameraDepth, depth);
    expect(sim.state.previousCameraDepth, depth);
  });

  test('readers cannot change the state lists or a quiet step', () {
    final sim = newRun();
    expect(sim.state.panes.clear, throwsUnsupportedError);
    expect(sim.state.gems.clear, throwsUnsupportedError);
    sim.step();
    final quiet = sim.step();
    expect(quiet, isEmpty);
    expect(quiet.clear, throwsUnsupportedError);
    expect(sim.step(), same(quiet));
  });
}

/// The pane hit near its edge, which still blocks the camera and causes a
/// crash.
const _edgeHitPane = 7;
