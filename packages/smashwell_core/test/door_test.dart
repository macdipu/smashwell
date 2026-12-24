import 'dart:math' as math;

import 'package:smashwell_core/smashwell_core.dart';
import 'package:test/test.dart';

import 'support/balance_file.dart';
import 'support/obstacles.dart';
import 'support/well.dart';

/// The camera is at the button after 270 steps and at the door after 300.
const _door = DoorPlacement(
  depth: 20,
  buttonX: 1.5,
  buttonDepth: 18,
  buttonZ: -0.5,
);

/// Its button is broken long before the camera comes near.
const _farDoor = DoorPlacement(
  depth: 100,
  buttonX: 0,
  buttonDepth: 10,
  buttonZ: 0,
);

void main() {
  final balance = Balance.parse(balanceText());
  final floating = balanceWith(physics: {'ballGravity': 0});

  /// Breaks the button in step number [step].
  WellGameSim openedAt(
    int step, {
    Balance? rules,
    List<GemPlacement> gems = const [],
  }) {
    final sim = courseOf(rules ?? balance, doors: const [_door], gems: gems);
    run(sim, step - 2);
    // 0.75 m from the middle of the button is a touch.
    ballAt(sim, 1.5, 17.1, -0.5);
    final event = run(sim, 1).whereType<PaneBroken>().single;
    expect(event.cause, BreakCause.ball);
    expect(sim.state.step, step);
    return sim;
  }

  /// A door that has been open for this many steps.
  WellGameSim farDoor(int steps) {
    final sim = courseOf(floating, doors: const [_farDoor]);
    ballAt(sim, 0, 9.1, 0);
    run(sim, 1 + steps);
    for (final ball in inside(sim).balls) {
      ball.active = false;
    }
    return sim;
  }

  group('the button of a door', () {
    test('breaks at the first hit, and the ball flies on with 60%', () {
      final sim = courseOf(floating, doors: const [_door]);
      final ball = ballAt(sim, 1.5, 17.1, -0.5);
      final events = run(sim, 1);
      expect(events, [
        PaneBroken.door(
          paneId: sim.state.doors.single.id,
          cause: BreakCause.ball,
          x: 1.5,
          depth: 18,
          z: -0.5,
        ),
      ]);
      expect((events.single as PaneBroken).obstacle, ObstacleType.door);
      expect((events.single as PaneBroken).type, isNull);
      expect(sim.state.doors.single.isButtonBroken, isTrue);
      expect(ball.velocityDepth, closeTo(18, 1e-9));
      // Another ball flies through where it was.
      final next = ballAt(sim, 1.5, 17.1, -0.5);
      expect(run(sim, 3), isEmpty);
      expect(next.velocityDepth, 30);
    });

    test('is hit up to 0.6 m from its middle, plus the ball', () {
      for (final (beside, isHit) in [(0.74, true), (0.76, false)]) {
        final sim = courseOf(floating, doors: const [_door]);
        ballAt(sim, 1.5 - beside, 17.5, -0.5);
        expect(run(sim, 3).isNotEmpty, isHit, reason: '$beside');
      }
    });

    test('pays nothing, and does not count for the streak', () {
      final sim = courseOf(floating, doors: const [_door]);
      inside(sim).streak = 3;
      ballAt(sim, 1.5, 17.1, -0.5);
      run(sim, 1);
      expect(sim.state.streak, 3);
      expect(sim.state.ballCount, balance.startBalls - 1);
    });

    test('never blocks the camera, and leaves the view without an event', () {
      final sim = courseOf(balance, doors: const [_farDoor]);
      inside(sim).streak = 3;
      expect(run(sim, 199), isEmpty);
      expect(sim.state.streak, 3);
      expect(sim.state.doors.single.isButtonBroken, isFalse);
    });

    test('cannot be hit once the camera is past its middle, though a new ball '
        'still touches its lower part', () {
      // The camera is at the middle of the button after 150 steps. A new ball
      // starts one step after the throw and moves from the step after that.
      for (final (steps, isHit) in [(148, true), (149, false)]) {
        final sim = courseOf(
          balance,
          doors: const [
            DoorPlacement(
              depth: 100,
              buttonX: 0.6,
              buttonDepth: 10,
              buttonZ: 0,
            ),
          ],
        );
        run(sim, steps);
        expect(sim.state.cameraDepth, closeTo(steps / 15, 1e-9));
        throwNow(sim, Aim(x: 0.5, depth: 1, z: 0));
        final ball = liveBalls(sim).single;
        // It would hit: it is in reach and flies further in.
        final dx = 0.6 - ball.x;
        final dDepth = 10 - ball.depth;
        expect(dx * dx + dDepth * dDepth, lessThan(0.75 * 0.75));
        expect(dx * 0.5 + dDepth, greaterThan(0));
        run(sim, 10);
        expect(
          sim.state.doors.single.isButtonBroken,
          isHit,
          reason: '$steps steps',
        );
      }
    });
  });

  group('a door opens', () {
    test('in 1 s to 1.2 m, just wide enough for the camera, and goes on until '
        'it is out of the shaft', () {
      final sim = courseOf(floating, doors: const [_farDoor]);
      ballAt(sim, 0, 9.1, 0);
      run(sim, 1);
      final door = sim.state.doors.single;
      expect(door.slide, 0);
      for (var i = 1; i <= 400; i++) {
        final before = door.slide;
        sim.step();
        expect(door.previousSlide, before);
        expect(door.slide, closeTo(i < 300 ? 0.6 * i / 60 : 3, 1e-9));
      }
    });

    test('in time for the camera, if the button is hit 1 s before', () {
      final sim = openedAt(240);
      expect(run(sim, 70), isEmpty);
      expect(sim.state.doors, isEmpty);
    });

    test('too late, if the button is hit a step after that', () {
      final events = run(openedAt(241), 70);
      expect(events.first, isA<Crashed>());
    });

    test('at the same speed while Feather halves the fall', () {
      final sim = farDoor(0);
      inside(sim).heldPowerUp = PowerUpKind.feather;
      sim.usePowerUp();
      run(sim, 60);
      expect(sim.state.activePowerUp, PowerUpKind.feather);
      expect(sim.state.doors.single.slide, closeTo(0.6, 1e-9));
    });

    test('in the time of the balance', () {
      final json = balanceJson();
      (json['levels'] as Map<String, dynamic>)['doorOpenSeconds'] = 0.5;
      final sim = openedAt(100, rules: Balance.fromJson(json));
      run(sim, 30);
      expect(sim.state.doors.single.slide, closeTo(0.6, 1e-9));
    });
  });

  group('a ball', () {
    test('bounces off a closed door, from above and below, and the door does '
        'not care', () {
      for (final (from, down) in [(99.7, 30.0), (100.3, -30.0)]) {
        // Also on the line where the halves meet.
        for (final x in [-2.0, 0.0, 0.05, 2.8]) {
          final sim = courseOf(floating, doors: const [_farDoor]);
          final ball = ballAt(sim, x, from, 0.3, down: down);
          expect(run(sim, 1), isEmpty);
          expect(ball.velocityDepth, closeTo(-0.4 * down, 1e-9));
          expect(ball.velocityX, 0);
          expect((ball.depth - 100).abs(), greaterThanOrEqualTo(0.25 - 1e-9));
          expect(sim.state.doors.single.slide, 0);
        }
      }
    });

    test('flies through the gap if all of it fits, else bounces off', () {
      // The gap goes from -0.6 to 0.6 m.
      for (final (x, fits) in [
        (0.0, true),
        (0.44, true),
        (-0.44, true),
        (0.5, false),
        (-0.5, false),
        (0.61, false),
        (-2.0, false),
      ]) {
        final sim = farDoor(59);
        final ball = ballAt(sim, x, 99.5, 1);
        expect(sim.state.doors.single.slide, closeTo(0.6, 1e-9));
        expect(run(sim, 3), isEmpty);
        expect(ball.depth > 100, fits, reason: '$x');
        expect(ball.velocityDepth == 30, fits, reason: '$x');
      }
    });

    test('bounces off the edge of a half to the side', () {
      final sim = farDoor(119);
      final ball = ballAt(sim, 0.9, 100, 0, down: 0, vx: 30);
      run(sim, 1);
      expect(ball.velocityX, closeTo(-12, 1e-9));
      final other = ballAt(sim, -0.9, 100, 0, down: 0, vx: -30);
      run(sim, 1);
      expect(other.velocityX, closeTo(12, 1e-9));
    });

    test('bounces off the corner of a half towards the gap, on both sides', () {
      for (final side in [1.0, -1.0]) {
        final sim = farDoor(119);
        final ball = ballAt(sim, side * 1.1, 99.7, 0);
        expect(run(sim, 1), isEmpty);
        // The half has moved to 1.21 m, so its edge is 0.11 m beside the middle
        // of the ball, which is 0.15 m in radius.
        expect(sim.state.doors.single.slide, closeTo(1.21, 1e-9));
        const across = 0.11 / 0.15;
        expect(
          ball.velocityX,
          closeTo(-side * 24 * across * math.sqrt(1 - across * across), 1e-9),
        );
        expect(
          ball.velocityDepth,
          closeTo(12 * (2 * across * across - 1), 1e-9),
        );
      }
    });

    test('can hit a gem below an open door', () {
      final sim = courseOf(
        floating,
        doors: const [_farDoor],
        gems: const [GemPlacement(kind: GemKind.jade, x: 0, depth: 101, z: 0)],
      );
      ballAt(sim, 0, 9.1, 0);
      run(sim, 90);
      ballAt(sim, 0, 99.5, 0);
      expect(run(sim, 4).single, isA<GemBroken>());
    });

    test('does not hit a gem below a closed one', () {
      final sim = courseOf(
        floating,
        doors: const [_farDoor],
        gems: const [GemPlacement(kind: GemKind.jade, x: 0, depth: 101, z: 0)],
      );
      ballAt(sim, 0, 99.5, 0);
      expect(run(sim, 10), isEmpty);
    });
  });

  group('a crash into a closed door', () {
    test('costs 8 balls and the streak, and the camera bursts through', () {
      final sim = courseOf(balance, doors: const [_door]);
      inside(sim)
        ..streak = 9
        ..streakLevel = 1;
      final id = sim.state.doors.single.id;
      expect(run(sim, 299), isEmpty);
      expect(run(sim, 1), [
        Crashed.door(paneId: id, ballsLost: 8, ballsLeft: 22),
        PaneBroken.door(
          paneId: id,
          cause: BreakCause.crash,
          x: 0,
          depth: 20,
          z: 0,
        ),
        const StreakLevelChanged(level: 0, ballsPerThrow: 1),
      ]);
      expect(sim.state.streak, 0);
      // Listed until the caller has seen the events.
      expect(sim.state.doors.single.slide, 3);
      expect(run(sim, 120), isEmpty);
      expect(sim.state.doors, isEmpty);
      expect(sim.state.cameraDepth, closeTo(28, 1e-9));
    });

    test('names the door as the obstacle', () {
      const crash = Crashed.door(paneId: 1, ballsLost: 8, ballsLeft: 0);
      expect(crash.obstacle, ObstacleType.door);
      expect(crash.type, isNull);
      expect(
        crash,
        isNot(const Crashed.rods(paneId: 1, ballsLost: 8, ballsLeft: 0)),
      );
    });

    test('costs nothing in the second after another crash', () {
      final sim = courseOf(
        balance,
        panes: const [PanePlacement(type: PaneType.flat, depth: 17)],
        doors: const [_door],
      );
      final events = run(sim, 400);
      expect(events.whereType<Crashed>().single.type, PaneType.flat);
      expect((events.last as PaneBroken).obstacle, ObstacleType.door);
      expect(sim.state.ballCount, 22);
      expect(sim.state.cameraDepth, greaterThan(26));
    });

    test('ends the run if it takes the last balls', () {
      final sim = courseOf(balance, doors: const [_door]);
      inside(sim).ballCount = 8;
      final events = run(sim, 301);
      expect(events.last, isA<RunEnded>());
      expect(sim.state.endReason, RunEndReason.crash);
    });
  });

  test(
    'a door whose button is outside the shaft or not above it is refused',
    () {
      DoorPlacement door({double x = 0, double z = 0, double button = 10}) =>
          DoorPlacement(depth: 20, buttonX: x, buttonDepth: button, buttonZ: z);
      for (final bad in [
        door(x: 2.41),
        door(z: -2.41),
        door(x: double.nan),
        door(button: 0),
        door(button: 20),
        door(button: double.nan),
        const DoorPlacement(depth: 120, buttonX: 0, buttonDepth: 9, buttonZ: 0),
      ]) {
        expect(() => courseOf(balance, doors: [bad]), throwsArgumentError);
      }
      courseOf(balance, doors: [door(x: 2.4)]);
    },
  );

  test('a throw that rule R6 calls just in time opens the door', () {
    // As in the checker: a straight throw at the middle of the button that
    // lands 1 s before the camera arrives.
    const speed = 5.8;
    for (final (x, z) in [(0.0, 0.0), (0.9, 1.2), (-0.6, -1.8)]) {
      const button = 34 - speed * 0.5;
      final sim = WellGameSim(
        balance,
        seed: 1,
        glass: const [],
        rooms: (index) => RoomPlan(
          world: 4,
          depth: 174,
          speed: speed,
          doors: [
            if (index == 0)
              DoorPlacement(
                depth: 34,
                buttonX: x,
                buttonDepth: button,
                buttonZ: z,
              ),
          ],
        ),
      );
      // Throws as late as still lands in time.
      final events = <GameEvent>[];
      var isThrown = false;
      while (sim.state.cameraDepth < 34) {
        final down = button - sim.state.cameraDepth;
        final lands =
            sim.state.cameraDepth / speed +
            Aim(x: x, depth: down <= 0 ? 1 : down, z: z).flightTo(x, down, z);
        if (!isThrown && lands + 1 / 60 >= 34 / speed - 1) {
          sim.throwBall(Aim(x: x, depth: down, z: z));
          isThrown = true;
        }
        events.addAll(run(sim, 1));
      }
      expect(isThrown, isTrue);
      expect(events.whereType<PaneBroken>().single.cause, BreakCause.ball);
      expect(events.whereType<Crashed>(), isEmpty);
    }
  });
}

extension on Aim {
  /// Seconds to a place this far away, at 30 m/s as seen from the camera.
  double flightTo(double x, double down, double z) =>
      down <= 0 ? double.infinity : down / depth / 30;
}
