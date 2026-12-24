import 'dart:math' as math;

import 'package:smashwell_core/smashwell_core.dart';
import 'package:test/test.dart';

import 'support/balance_file.dart';
import 'support/glass.dart';
import 'support/obstacles.dart';
import 'support/well.dart';

void main() {
  final balance = Balance.parse(balanceText());
  final floating = balanceWith(physics: {'ballGravity': 0});
  final camera = balance.physics.cameraRadius;

  /// Its opening starts in the direction of [angle].
  PanePlacement paneAt(double depth, [double angle = 0]) =>
      PanePlacement.rotating(
        depth: depth,
        gapX: 0.9 * math.cos(angle),
        gapZ: 0.9 * math.sin(angle),
      );

  /// Metres from the axis to the middle of the opening, by PaneState alone.
  double offAxis(PaneState pane) {
    final x = pane.x + 0.45 * math.cos(pane.angle);
    final z = pane.z + 0.45 * math.sin(pane.angle);
    return math.sqrt(x * x + z * z);
  }

  test('the numbers give a turn of 2.5 s and an opening that starts 0.9 m '
      'from the axis', () {
    expect(balance.beatsPerMinute, 96);
    expect(balance.beatSeconds(balance.rotatingTurnBeats), 2.5);
    expect(2 * balance.rotatingDistance * 3, closeTo(0.9, 1e-12));
    expect(balance.rotatingSize * 3, closeTo(0.9, 1e-12));
  });

  group('a rotating pane turns', () {
    test('once every 4 beats (150 steps) around its own middle, from +x '
        'towards +z', () {
      for (final start in [0.0, 1.0, 3.0, 5.5]) {
        final sim = courseOf(balance, panes: [paneAt(100, start)]);
        final pane = sim.state.panes.single;
        for (var step = 0; step <= 450; step++) {
          final turned = start + step * 2 * math.pi / 150;
          expect(math.cos(pane.angle), closeTo(math.cos(turned), 1e-9));
          expect(math.sin(pane.angle), closeTo(math.sin(turned), 1e-9));
          expect(pane.angle, inInclusiveRange(0, 2 * math.pi));
          // The middle is halfway to where the opening starts, and stays.
          expect(pane.x, closeTo(0.45 * math.cos(start), 1e-9));
          expect(pane.z, closeTo(0.45 * math.sin(start), 1e-9));
          sim.step();
        }
      }
    });

    test('so that the opening is 0.9 m off the axis at the start of a turn '
        'and on it half a turn later', () {
      final sim = courseOf(balance, panes: [paneAt(100, 2)]);
      final pane = sim.state.panes.single;
      expect(offAxis(pane), closeTo(0.9, 1e-9));
      run(sim, 75);
      expect(offAxis(pane), closeTo(0, 1e-9));
      run(sim, 75);
      expect(offAxis(pane), closeTo(0.9, 1e-9));
    });

    test('and says where it was a step before, never the long way round', () {
      final sim = courseOf(balance, panes: [paneAt(100, 6)]);
      final pane = sim.state.panes.single;
      expect(pane.previousAngle, pane.angle);
      for (var i = 0; i < 300; i++) {
        final before = pane.angle;
        sim.step();
        expect(
          pane.angle - pane.previousAngle,
          closeTo(2 * math.pi / 150, 1e-9),
        );
        expect(math.cos(pane.previousAngle), closeTo(math.cos(before), 1e-9));
        expect(math.sin(pane.previousAngle), closeTo(math.sin(before), 1e-9));
      }
    });

    test('with the time of the run, also in later rooms', () {
      final sim = WellGameSim(
        balance,
        seed: 1,
        glass: allGlass,
        // Rooms of 100 steps, so not whole turns.
        rooms: (_) =>
            RoomPlan(world: 1, depth: 20, speed: 12, panes: [paneAt(19)]),
      );
      for (var i = 0; i < 400; i++) {
        final angles = sim.state.panes.map((pane) => pane.angle).toSet();
        expect(angles, hasLength(1));
        expect(
          math.cos(angles.single),
          closeTo(math.cos(sim.state.step * 2 * math.pi / 150), 1e-9),
        );
        sim.step();
      }
    });

    test('at the same tempo while Feather halves the fall', () {
      final sim = courseOf(balance, panes: [paneAt(100)]);
      inside(sim).heldPowerUp = PowerUpKind.feather;
      sim.usePowerUp();
      run(sim, 75);
      expect(sim.state.activePowerUp, PowerUpKind.feather);
      expect(offAxis(sim.state.panes.single), closeTo(0, 1e-9));
    });

    test('in the time of the balance', () {
      final json = balanceJson()..['beatsPerMinute'] = 48;
      final sim = courseOf(Balance.fromJson(json), panes: [paneAt(100)]);
      run(sim, 150);
      expect(offAxis(sim.state.panes.single), closeTo(0, 1e-9));
    });
  });

  group('the camera', () {
    test('falls through a whole pane while the opening is on the axis', () {
      // It gets there after 75 steps, the middle of a turn.
      final sim = courseOf(balance, panes: [paneAt(5, 1)]);
      expect(run(sim, 90), isEmpty);
      expect(sim.state.ballCount, balance.startBalls);
      expect(sim.state.panes, isEmpty);
    });

    test('crashes into a whole pane at the start of a turn', () {
      final sim = courseOf(balance, panes: [paneAt(10, 1)]);
      inside(sim).streak = 5;
      final events = run(sim, 151);
      expect(
        events.first,
        const Crashed(
          paneId: 1,
          type: PaneType.rotating,
          ballsLost: 8,
          ballsLeft: 22,
        ),
      );
      final broken = events[1] as PaneBroken;
      expect(events, hasLength(2));
      expect(broken.cause, BreakCause.crash);
      expect(broken.obstacle, ObstacleType.rotatingPane);
      expect(broken.releasedShards, hasLength(12));
      // Where the camera is, not the middle of the pane.
      expect(broken.x, closeTo(0, 1e-9));
      expect(broken.z, closeTo(0, 1e-9));
      expect(sim.state.streak, 0);
      expect(run(sim, 60), isEmpty);
    });

    test(
      'passes exactly when the opening leaves room for its 0.6 m circle: '
      'always within 0.23 s of the middle of a turn, never beyond 0.27 s',
      () {
        var passed = 0;
        for (var step = 60; step < 210; step++) {
          final sim = courseOf(balance, panes: [paneAt(step / 15, 4)]);
          final pane = sim.state.panes.single;
          final events = <GameEvent>[];
          while (sim.state.cameraDepth < pane.depth) {
            events.addAll(run(sim, 1));
          }
          final clear = 0.9 - offAxis(pane);
          final isClear = events.isEmpty;
          // The sides of the opening in the file are straight.
          if (clear >= camera + 0.04) expect(isClear, isTrue, reason: '$step');
          if (clear < camera) expect(isClear, isFalse, reason: '$step');
          final fromMiddle = ((sim.state.step % 150) - 75).abs() / 60;
          if (fromMiddle <= 0.23) expect(isClear, isTrue, reason: '$step');
          if (fromMiddle >= 0.27) expect(isClear, isFalse, reason: '$step');
          if (isClear) passed++;
        }
        // Out of the 150 steps of a turn.
        expect(passed, inInclusiveRange(27, 33));
      },
    );
  });

  group('a ball', () {
    test('flies through the opening wherever that is, at full speed', () {
      for (var step = 1; step < 150; step += 7) {
        final sim = courseOf(floating, panes: [paneAt(100, 1)]);
        run(sim, step - 1);
        final pane = sim.state.panes.single;
        final ball = ballAt(
          sim,
          pane.x + 0.45 * math.cos(pane.angle),
          99.5,
          pane.z + 0.45 * math.sin(pane.angle),
        );
        expect(run(sim, 3), isEmpty, reason: '$step');
        expect(ball.depth, greaterThan(100.9));
        expect(ball.velocityDepth, 30);
      }
    });

    test('breaks the glass at the first hit and keeps 60% of its speed', () {
      final sim = courseOf(floating, panes: [paneAt(100)]);
      final ball = ballAt(sim, -1.5, 99.7, 0.4);
      final event = run(sim, 1).single as PaneBroken;
      final pane = sim.state.panes.single;
      expect(event.type, PaneType.rotating);
      expect(event.cause, BreakCause.ball);
      expect(event.x, closeTo(-1.5, 1e-9));
      expect(event.z, closeTo(0.4, 1e-9));
      expect(event.releasedShards, isNotEmpty);
      expect(event.releasedShards.length, lessThan(12));
      expect(pane.isWhole, isFalse);
      expect(pane.hitsLeft, 0);
      expect(ball.velocityDepth, closeTo(18, 1e-9));
      // Gems alone count for the streak, and glass pays nothing.
      expect(sim.state.streak, 0);
      expect(sim.state.ballCount, balance.startBalls - 1);
    });

    test('passes beside the pane, on the side away from its middle', () {
      // The pane reaches from -2.55 to 3.45 m.
      final sim = courseOf(floating, panes: [paneAt(100)]);
      final ball = ballAt(sim, -2.75, 99.7, 0);
      expect(run(sim, 3), isEmpty);
      expect(ball.depth, greaterThan(101));
      ballAt(sim, -2.5, 99.7, 0);
      expect(run(sim, 1).single, isA<PaneBroken>());
    });
  });

  group('a broken pane stops turning', () {
    test('at once, and for good', () {
      final sim = courseOf(floating, panes: [paneAt(100)]);
      run(sim, 30);
      ballAt(sim, -1.5, 99.7, 0);
      run(sim, 1);
      final pane = sim.state.panes.single;
      final angle = pane.angle;
      expect(math.cos(angle), closeTo(math.cos(32 * 2 * math.pi / 150), 1e-9));
      run(sim, 40);
      expect(pane.angle, angle);
      expect(pane.previousAngle, angle);
    });

    test('so a hit in the middle clears the way at any time of a turn', () {
      // Always at the start of a turn when the camera gets there.
      for (var before = 1; before <= 120; before++) {
        final sim = courseOf(balance, panes: [paneAt(20, 3)]);
        run(sim, 300 - before - 1);
        final pane = sim.state.panes.single;
        final events = <GameEvent>[];
        ballAt(sim, 0, 19.75, 0);
        events.addAll(run(sim, 2));
        final isHit = events.isNotEmpty;
        // Through the opening only while the whole ball fits.
        if (offAxis(pane) < 0.7) expect(isHit, isFalse, reason: '$before');
        if (offAxis(pane) > 0.8) expect(isHit, isTrue, reason: '$before');
        final crashed = run(sim, before + 5).whereType<Crashed>().isNotEmpty;
        expect(crashed, !isHit, reason: '$before');
      }
    });
  });

  test('a rotating pane is refused if its opening does not start 0.3 from the '
      'axis, within 0.01', () {
    PanePlacement at(double share) =>
        PanePlacement.rotating(depth: 6, gapX: 0, gapZ: share * 3);
    for (final share in [0.0, 0.28, 0.32, 0.55, double.nan]) {
      expect(() => courseOf(balance, panes: [at(share)]), throwsArgumentError);
    }
    for (final share in [0.29, 0.3, 0.31]) {
      courseOf(balance, panes: [at(share)]);
    }
  });

  test('a rotating pane does not change the look of the panes around it', () {
    List<(int, double)> looks(PanePlacement middle) => [
      for (final (i, pane) in courseOf(
        balance,
        seed: 21,
        panes: [
          const PanePlacement(type: PaneType.flat, depth: 5),
          middle,
          const PanePlacement(type: PaneType.flat, depth: 15),
        ],
      ).state.panes.indexed)
        if (i != 1) (pane.pattern, pane.angle),
    ];
    expect(
      looks(paneAt(10)),
      looks(const PanePlacement(type: PaneType.flat, depth: 10)),
    );
  });

  test('the pattern of a rotating pane comes from the seed', () {
    final patterns = {
      for (var seed = 0; seed < 60; seed++)
        WellGameSim(
          balance,
          seed: seed,
          glass: [for (var p = 1; p <= 4; p++) rotatingRing(pattern: p)],
          rooms: oneRoom(balance, panes: [paneAt(9)]),
        ).state.panes.single.pattern,
    };
    expect(patterns, {1, 2, 3, 4});
  });
}
