import 'dart:math' as math;

import 'package:smashwell_core/smashwell_core.dart';
import 'package:test/test.dart';

import 'support/balance_file.dart';
import 'support/obstacles.dart';
import 'support/well.dart';

void main() {
  final balance = Balance.parse(balanceText());
  final floating = balanceWith(physics: {'ballGravity': 0});
  final reach = balance.rodRadius + balance.physics.ballRadius;

  RodsPlacement rodsAt(double depth, [double turn = 0]) =>
      RodsPlacement(depth: depth, turn: turn);

  /// The middle line of a rod, by the description of RodsState alone.
  ((double, double), (double, double)) lineOf(RodsState rods, int rod) {
    final direction = rods.turn + rod * 2 * math.pi / 3;
    final x = 3 * math.cos(direction);
    final z = 3 * math.sin(direction);
    return (
      (x, z),
      (
        x - 2.5 * math.cos(direction + rods.swing),
        z - 2.5 * math.sin(direction + rods.swing),
      ),
    );
  }

  /// Metres from a place to the nearest middle line, by small steps.
  double toRods(RodsState rods, double x, double z) {
    var least = double.infinity;
    for (var rod = 0; rod < 3; rod++) {
      final ((ax, az), (bx, bz)) = lineOf(rods, rod);
      for (var i = 0; i <= 500; i++) {
        final dx = x - ax - (bx - ax) * i / 500;
        final dz = z - az - (bz - az) * i / 500;
        least = math.min(least, math.sqrt(dx * dx + dz * dz));
      }
    }
    return least;
  }

  /// Hits the first rod of [rodsAt] in the middle, 1.75 m from the axis.
  List<GameEvent> hitFirst(WellGameSim sim) {
    final rods = sim.state.rods.first;
    final ((ax, az), (bx, bz)) = lineOf(rods, 0);
    ballAt(sim, (ax + bx) / 2, rods.depth - 0.4, (az + bz) / 2);
    return run(sim, 1);
  }

  test('the numbers give 3 rods of 2.5 m that swing 60 degrees in 2.5 s', () {
    expect(balance.rodCount, 3);
    expect(balance.rodRadius, 0.12);
    expect(balance.rodLength, 2.5);
    expect(balance.rodSwingDegrees, 60);
    expect(balance.beatSeconds(balance.rodSwingBeats), 2.5);
    expect(balance.rodHits, 2);
  });

  group('rods that hang still', () {
    test('are met where RodsState puts them, at every place', () {
      final random = SeededRandom(4);
      var hits = 0;
      for (var i = 0; i < 400; i++) {
        final sim = courseOf(floating, rods: [rodsAt(100, 0.7)]);
        final angle = random.nextDouble() * 2 * math.pi;
        final out = random.nextDouble() * 2.8;
        final x = out * math.cos(angle);
        final z = out * math.sin(angle);
        final beside = toRods(sim.state.rods.single, x, z);
        if ((beside - reach).abs() < 0.01) continue;
        ballAt(sim, x, 99.5, z);
        final events = run(sim, 3);
        expect(events.isNotEmpty, beside < reach, reason: '$x $z');
        if (events.isNotEmpty) hits++;
      }
      expect(hits, inInclusiveRange(50, 350));
    });

    test('let a ball through in the middle', () {
      final sim = courseOf(floating, rods: [rodsAt(100)]);
      final ball = ballAt(sim, 0, 99.5, 0);
      expect(run(sim, 3), isEmpty);
      expect(ball.velocityDepth, 30);
    });

    test('are in the way of the camera, in every direction', () {
      for (var i = 0; i < 12; i++) {
        final sim = courseOf(balance, rods: [rodsAt(6, i * math.pi / 6)]);
        expect(run(sim, 91).first, isA<Crashed>(), reason: '$i');
      }
    });
  });

  group('the first hit', () {
    test('knocks the rods aside, and the ball bounces off', () {
      final sim = courseOf(floating, rods: [rodsAt(100)]);
      inside(sim).streak = 3;
      final events = hitFirst(sim);
      final rods = sim.state.rods.single;
      final event = events.single as PaneCracked;
      expect(event.paneId, rods.id);
      expect(event.type, isNull);
      expect(event.obstacle, ObstacleType.rods);
      expect(event.hitsLeft, 1);
      expect(event.x, closeTo(1.75, 1e-9));
      expect(event.depth, 100);
      expect(event.z, closeTo(0, 1e-9));
      expect(rods.hitsLeft, 1);
      expect(rods.isBroken, isFalse);
      expect(liveBalls(sim).single.depth, lessThan(100 - reach + 1e-9));
      final ball = inside(sim).balls.firstWhere((ball) => ball.active);
      expect(ball.velocityDepth, closeTo(-12, 1e-9));
      // It pays nothing and is nothing for the streak.
      expect(sim.state.streak, 3);
      expect(sim.state.ballCount, balance.startBalls - 1);
    });

    test('beside the middle of a rod throws the ball to that side', () {
      final sim = courseOf(floating, rods: [rodsAt(100)]);
      ballAt(sim, 1.75, 99.6, 0.15);
      expect(run(sim, 1), hasLength(1));
      final ball = inside(sim).balls.firstWhere((ball) => ball.active);
      expect(ball.velocityZ, greaterThan(1));
      expect(ball.velocityX, closeTo(0, 1e-9));
      expect(
        math.sqrt(
          ball.velocityZ * ball.velocityZ +
              ball.velocityDepth * ball.velocityDepth,
        ),
        closeTo(12, 1e-9),
      );
    });

    test('swings all of them together, 60 degrees out and back in 150 steps, '
        'once', () {
      final sim = courseOf(floating, rods: [rodsAt(100, 1)]);
      hitFirst(sim);
      final rods = sim.state.rods.single;
      expect(rods.swing, 0);
      for (var i = 1; i <= 300; i++) {
        final before = rods.swing;
        sim.step();
        expect(rods.previousSwing, before);
        expect(
          rods.swing,
          closeTo(
            i < 150 ? math.pi / 3 * math.sin(math.pi * i / 150) : 0,
            1e-9,
          ),
        );
      }
      expect(rods.turn, 1);
      expect(rods.hitsLeft, 1);
    });

    test('clears the way for the camera until the rods have swung back', () {
      // The camera needs them more than 10.9 degrees aside.
      for (var before = 1; before <= 170; before++) {
        final sim = courseOf(balance, rods: [rodsAt(20, 2)]);
        run(sim, 298 - before);
        expect(hitFirst(sim), hasLength(1));
        expect(sim.state.step, 300 - before);
        final swing = before >= 150 ? 0 : 60 * math.sin(math.pi * before / 150);
        final crashed = run(sim, before + 1).whereType<Crashed>().isNotEmpty;
        expect(crashed, swing < 10.85, reason: '$before steps, $swing degrees');
        if (before >= 9 && before <= 141) expect(crashed, isFalse);
        if (before < 8 || before > 142) expect(crashed, isTrue);
      }
    });

    test('takes as long under Feather', () {
      final sim = courseOf(floating, rods: [rodsAt(100)]);
      hitFirst(sim);
      inside(sim).heldPowerUp = PowerUpKind.feather;
      sim.usePowerUp();
      run(sim, 75);
      expect(sim.state.rods.single.swing, closeTo(math.pi / 3, 1e-9));
    });

    test('moves them, so a ball meets them where they are now', () {
      final sim = courseOf(floating, rods: [rodsAt(100)]);
      hitFirst(sim);
      run(sim, 74);
      for (final ball in inside(sim).balls) {
        ball.active = false;
      }
      // Where the rod was.
      ballAt(sim, 1.2, 99.5, 0);
      expect(run(sim, 3), isEmpty);
      final rods = sim.state.rods.single;
      final ((ax, az), (bx, bz)) = lineOf(rods, 0);
      ballAt(sim, (ax + 3 * bx) / 4, 99.6, (az + 3 * bz) / 4);
      expect(run(sim, 1).single, isA<PaneBroken>());
    });
  });

  group('the second hit', () {
    test('breaks all rods, swinging or not, and the ball keeps 60%', () {
      for (final between in [2, 60, 200]) {
        final sim = courseOf(floating, rods: [rodsAt(100)]);
        hitFirst(sim);
        run(sim, between);
        for (final ball in inside(sim).balls) {
          ball.active = false;
        }
        final event = hitFirst(sim).single as PaneBroken;
        final rods = sim.state.rods.single;
        expect(event.paneId, rods.id);
        expect(event.obstacle, ObstacleType.rods);
        expect(event.type, isNull);
        expect(event.cause, BreakCause.ball);
        expect(event.releasedShards, isEmpty);
        expect(rods.isBroken, isTrue);
        final ball = inside(sim).balls.firstWhere((ball) => ball.active);
        expect(ball.velocityDepth, closeTo(18, 1e-9));
        // Nothing is left to hit.
        ballAt(sim, 1.75, 99.5, 0);
        expect(run(sim, 3), isEmpty);
      }
    });

    test('clears the way for good', () {
      final sim = courseOf(balance, rods: [rodsAt(20)]);
      hitFirst(sim);
      expect(hitFirst(sim).single, isA<PaneBroken>());
      expect(run(sim, 320), isEmpty);
      expect(sim.state.rods, isEmpty);
      expect(sim.state.ballCount, balance.startBalls - 2);
    });

    test('comes as late as the balance says, and a hit in between does not '
        'start the swing again', () {
      final json = balanceJson();
      (json['paneHits'] as Map<String, dynamic>)['rods'] = 3;
      final sim = courseOf(Balance.fromJson(json), rods: [rodsAt(100)]);
      hitFirst(sim);
      run(sim, 38);
      final event = hitFirst(sim).single as PaneCracked;
      expect(event.hitsLeft, 1);
      run(sim, 35);
      // 75 steps after the first hit.
      expect(sim.state.rods.single.swing, closeTo(math.pi / 3, 1e-9));
      run(sim, 75);
      expect(sim.state.rods.single.swing, 0);
      expect(hitFirst(sim).single, isA<PaneBroken>());
    });
  });

  group('a crash into rods', () {
    test('costs 8 balls and the streak, breaks them, and the fall goes on', () {
      final sim = courseOf(balance, rods: [rodsAt(20)]);
      inside(sim)
        ..streak = 9
        ..streakLevel = 1;
      final id = sim.state.rods.single.id;
      expect(run(sim, 299), isEmpty);
      expect(run(sim, 1), [
        Crashed.rods(paneId: id, ballsLost: 8, ballsLeft: 22),
        PaneBroken.rods(
          paneId: id,
          cause: BreakCause.crash,
          x: 0,
          depth: 20,
          z: 0,
        ),
        const StreakLevelChanged(level: 0, ballsPerThrow: 1),
      ]);
      expect(sim.state.streak, 0);
      expect(sim.state.rods.single.isBroken, isTrue);
      expect(run(sim, 120), isEmpty);
      expect(sim.state.rods, isEmpty);
    });

    test('costs nothing in the second after another crash', () {
      final sim = courseOf(
        balance,
        panes: const [PanePlacement(type: PaneType.flat, depth: 17)],
        rods: [rodsAt(20)],
      );
      final events = run(sim, 400);
      expect(events.whereType<Crashed>().single.type, PaneType.flat);
      expect((events.last as PaneBroken).obstacle, ObstacleType.rods);
      expect(sim.state.ballCount, 22);
    });

    test('ends the run if it takes the last balls', () {
      final sim = courseOf(balance, rods: [rodsAt(20)]);
      inside(sim).ballCount = 3;
      expect(run(sim, 301).last, isA<RunEnded>());
      expect(sim.state.endReason, RunEndReason.crash);
    });
  });

  test('rods outside their room or without a direction are refused', () {
    for (final bad in [
      rodsAt(0),
      rodsAt(120),
      rodsAt(5, double.nan),
      rodsAt(5, double.infinity),
    ]) {
      expect(() => courseOf(balance, rods: [bad]), throwsArgumentError);
    }
  });
}
