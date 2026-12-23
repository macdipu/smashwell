import 'dart:math' as math;

import 'package:smashwell_core/smashwell_core.dart';
import 'package:smashwell_core/src/sim/well_game_sim.dart';
import 'package:test/test.dart';

import 'support/balance_file.dart';
import 'support/well.dart';

void main() {
  final balance = Balance.parse(balanceText());
  final physics = balance.physics;

  WellGameSim newRun([Balance? other]) => newWell(other ?? balance);

  group('start of run', () {
    test('gives the starting balls and enters world 1, room 1', () {
      final sim = newRun();
      expect(sim.state.ballCount, 30);
      expect(sim.state.phase, RunPhase.playing);
      expect(sim.state.roomEndDepth, balance.roomDepth(1));
      expect(sim.step(), const [
        WorldEntered(world: 1),
        RoomEntered(world: 1, room: 1),
      ]);
      expect(sim.step(), isEmpty);
    });

    test('the starting balls come from the balance', () {
      final sim = newRun(balanceWith(top: {'startBalls': 7}));
      expect(sim.state.ballCount, 7);
    });
  });

  test('camera depth is worked out from the step count, without drift', () {
    final sim = newRun();
    final steps = stepsIn(balance.roomSeconds);
    var before = 0.0;
    for (var step = 1; step <= steps; step++) {
      sim.step();
      expect(sim.state.step, step);
      expect(sim.state.cameraDepth, step * balance.roomDepth(1) / steps);
      expect(sim.state.previousCameraDepth, before);
      before = sim.state.cameraDepth;
    }
    expect(sim.state.cameraDepth, balance.roomDepth(1));
    expect(sim.state.fallSpeed, balance.worldSpeed(1));
  });

  group('throw', () {
    for (final level in [0, 1, 2, 3]) {
      test('costs 1 ball and throws ${level + 1} at streak level $level', () {
        final sim = newRun()..step();
        inside(sim).streakLevel = level;
        expect(throwNow(sim, straightDown), [
          BallThrown(ballsInThrow: level + 1, cost: 1, ballsLeft: 29),
        ]);
        expect(sim.state.ballCount, 29);
        expect(liveBalls(sim), hasLength(level + 1));
      });
    }

    test('costs what the balance says', () {
      final sim = newRun(balanceWith(top: {'throwCost': 4}))..step();
      expect(throwNow(sim, straightDown), const [
        BallThrown(ballsInThrow: 1, cost: 4, ballsLeft: 26),
      ]);
    });

    test('is ignored without enough balls, and uses none of the limit', () {
      final sim = newRun(balanceWith(top: {'startBalls': 3, 'throwCost': 2}))
        ..step();
      expect(throwNow(sim, straightDown), hasLength(1));
      for (var i = 0; i < 20; i++) {
        expect(throwNow(sim, straightDown), isEmpty);
      }
      expect(sim.state.ballCount, 1);
      expect(liveBalls(sim), hasLength(1));
      inside(sim).ballCount = 100;
      var thrown = 0;
      for (var i = 0; i < 20; i++) {
        thrown += throwNow(sim, straightDown).length;
      }
      expect(thrown, balance.maxThrowsPerSecond - 1);
    });

    test('happens in the next step, from the middle of the camera', () {
      final sim = newRun()
        ..step()
        ..throwBall(Aim(x: 0.3, depth: 1, z: -0.2));
      expect(liveBalls(sim), isEmpty);
      sim.step();
      final ball = liveBalls(sim).single;
      expect((ball.x, ball.depth, ball.z), (0, sim.state.cameraDepth, 0));
      expect(
        (ball.previousX, ball.previousDepth, ball.previousZ),
        (ball.x, ball.depth, ball.z),
      );
    });

    test('extra balls are even on a circle around the aimed line', () {
      for (final count in [2, 3, 4]) {
        final sim = newRun()..step();
        inside(sim).streakLevel = count - 1;
        final aim = Aim(x: 0.2, depth: 1, z: 0.1);
        throwNow(sim, aim);
        for (var step = 0; step < 5; step++) {
          final balls = liveBalls(sim);
          final x = step * aim.x * physics.ballSpeedRelativeToCamera / 60;
          final z = step * aim.z * physics.ballSpeedRelativeToCamera / 60;
          for (var i = 0; i < count; i++) {
            final (dx, dz) = (balls[i].x - x, balls[i].z - z);
            expect(
              math.sqrt(dx * dx + dz * dz),
              closeTo(physics.extraBallSpread, 1e-9),
            );
            final next = balls[(i + 1) % count];
            final (gapX, gapZ) = (next.x - balls[i].x, next.z - balls[i].z);
            expect(
              math.sqrt(gapX * gapX + gapZ * gapZ),
              closeTo(
                2 * physics.extraBallSpread * math.sin(math.pi / count),
                1e-9,
              ),
            );
            expect(balls[i].depth, balls.first.depth);
          }
          sim.step();
        }
      }
    });
  });

  group('fast tapping', () {
    /// Steps of the throws made when tapping [fingers] times before each step.
    List<int> throwSteps(Balance balance, {int fingers = 1, int steps = 600}) {
      final sim = newRun(balance);
      final thrown = <int>[];
      for (var step = 1; step <= steps; step++) {
        for (var i = 0; i < fingers; i++) {
          sim.throwBall(straightDown);
        }
        for (final event in sim.step().whereType<BallThrown>()) {
          thrown.add(step);
          expect(event.ballsLeft, balance.startBalls - thrown.length);
        }
        // Ignored taps cost nothing.
        expect(sim.state.ballCount, balance.startBalls - thrown.length);
      }
      return thrown;
    }

    void expectLimit(List<int> thrown, int limit, {int steps = 600}) {
      for (var from = 1; from + 59 <= steps; from++) {
        final inWindow = thrown.where((s) => s >= from && s < from + 60);
        expect(inWindow.length, limit, reason: 'second from step $from');
      }
    }

    test('gives at most 8 throws in any second', () {
      final many = balanceWith(top: {'startBalls': 1000});
      expect(many.maxThrowsPerSecond, 8);
      expectLimit(throwSteps(many), 8);
    });

    test('two or ten fingers share the same limit', () {
      final many = balanceWith(top: {'startBalls': 1000});
      expectLimit(throwSteps(many, fingers: 2), 8);
      expectLimit(throwSteps(many, fingers: 10), 8);
    });

    test('the limit comes from the balance', () {
      for (final limit in [1, 3, 60]) {
        final other = balanceWith(
          top: {'startBalls': 1000, 'maxThrowsPerSecond': limit},
        );
        expectLimit(throwSteps(other, fingers: 2), limit);
      }
    });

    test('a steady 8 taps per second all throw', () {
      final sim = newRun();
      var thrown = 0;
      for (var step = 0; step < 180; step++) {
        // Taps 7 and 8 steps apart, 8 in every 60 steps.
        if (step * 8 ~/ 60 != (step - 1) * 8 ~/ 60 || step == 0) {
          sim.throwBall(straightDown);
        }
        thrown += sim.step().whereType<BallThrown>().length;
      }
      expect(thrown, 24);
    });

    test('ignored taps are forgotten, not thrown later', () {
      final sim = newRun()..step();
      for (var i = 0; i < 20; i++) {
        sim.throwBall(straightDown);
      }
      expect(sim.step(), hasLength(8));
      for (var i = 0; i < 120; i++) {
        expect(sim.step(), isEmpty);
      }
      expect(sim.state.ballCount, 22);
    });
  });

  test('two fingers: touches in the same step both throw, in order', () {
    final sim = newRun()
      ..step()
      ..throwBall(Aim(x: 0.2, depth: 1, z: 0))
      ..throwBall(Aim(x: -0.2, depth: 1, z: 0));
    expect(sim.step(), const [
      BallThrown(ballsInThrow: 1, cost: 1, ballsLeft: 29),
      BallThrown(ballsInThrow: 1, cost: 1, ballsLeft: 28),
    ]);
    sim.step();
    expect(liveBalls(sim).map((ball) => ball.x.sign), [1, -1]);
  });

  group('ball pool', () {
    test('holds 24, and a new ball replaces the oldest', () {
      final sim = newRun(balanceWith(physics: {'ballLifeSeconds': 60}))..step();
      inside(sim).streakLevel = 3;
      var newest = -1;
      for (var i = 0; i < 300; i++) {
        final thrown = throwNow(sim, straightDown).length;
        newest += thrown * 4;
        final ids = [for (final ball in liveBalls(sim)) ball.id]..sort();
        final count = math.min(newest + 1, maxLiveBalls);
        expect(ids, [for (var id = newest - count + 1; id <= newest; id++) id]);
      }
      expect(newest + 1, greaterThan(2 * maxLiveBalls));
    });

    test('a replacing ball starts at the camera, without a jump to draw', () {
      final sim = newRun(balanceWith(physics: {'ballLifeSeconds': 60}))..step();
      inside(sim).streakLevel = 3;
      while (sim.state.ballCount > 23) {
        throwNow(sim, straightDown);
      }
      expect(liveBalls(sim), hasLength(maxLiveBalls));
      final newest = liveBalls(sim).reduce((a, b) => a.id > b.id ? a : b);
      expect(newest.depth, sim.state.cameraDepth);
      expect(newest.previousDepth, newest.depth);
    });
  });

  group('events', () {
    test('the returned list is safe to keep and cannot be changed', () {
      final sim = newRun();
      final first = throwNow(sim, straightDown);
      expect(first, hasLength(3));
      throwNow(sim, straightDown);
      expect(first, hasLength(3));
      expect(first.clear, throwsUnsupportedError);
    });

    test('same seed and same inputs give the same run', () {
      (List<GameEvent>, List<double>) play(int seed, int glassSeed) {
        final random = SeededRandom(seed);
        double across() => random.nextDouble() * 4 - 2;
        final sim = newWell(
          balance,
          seed: glassSeed,
          panes: [
            for (var d = 12.0; d < 110; d += 13)
              PanePlacement(type: PaneType.flat, depth: d),
          ],
          gems: [
            for (var d = 8.0; d < 110; d += 7)
              GemPlacement(
                kind: GemKind.amber,
                x: across(),
                depth: d + random.nextDouble(),
                z: across(),
                radius: 0.45,
              ),
          ],
        );
        final events = <GameEvent>[];
        final places = <double>[];
        for (var step = 0; step < 1800; step++) {
          if (random.nextDouble() < 0.1) {
            sim.throwBall(Aim(x: across(), depth: 4, z: across()));
          }
          events.addAll(sim.step());
          for (final ball in liveBalls(sim)) {
            places.addAll([ball.x, ball.depth, ball.z]);
          }
        }
        return (events, places);
      }

      final (events, places) = play(5, 1);
      expect(events.whereType<BallThrown>(), hasLength(30));
      expect(events.whereType<PaneBroken>(), isNotEmpty);
      expect(play(5, 1).$1, events);
      expect(play(5, 1).$2, places);
      // Other inputs, and the same inputs with other glass.
      expect(play(6, 1).$2, isNot(places));
      expect(play(5, 2).$1, isNot(events));
    });
  });
}
