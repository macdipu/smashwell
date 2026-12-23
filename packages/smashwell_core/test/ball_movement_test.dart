import 'dart:math' as math;

import 'package:smashwell_core/smashwell_core.dart';
import 'package:test/test.dart';

import 'support/balance_file.dart';
import 'support/well.dart';

const double _dt = 1 / stepsPerSecond;

/// Allowed rounding, in metres.
const _tiny = 1e-9;

double _across(BallState ball) => math.sqrt(ball.x * ball.x + ball.z * ball.z);

/// Metres per second over the last step.
double _speed(BallState ball) {
  final dx = ball.x - ball.previousX;
  final dDepth = ball.depth - ball.previousDepth;
  final dz = ball.z - ball.previousZ;
  return math.sqrt(dx * dx + dDepth * dDepth + dz * dz) / _dt;
}

void main() {
  final balance = Balance.parse(balanceText());
  final physics = balance.physics;
  final radius = physics.ballRadius;
  final reach = physics.shaftRadius - radius;
  final floating = balanceWith(physics: {'ballGravity': 0});

  GemPlacement gemAt(double depth, {double x = 0, double z = 0}) =>
      GemPlacement(kind: GemKind.amber, x: x, depth: depth, z: z);

  group('flight', () {
    test('a ball flies along the aim at 30 m/s as seen from the camera', () {
      final sim = newWell(floating)..step();
      final aim = Aim(x: 0.15, depth: 1, z: -0.1);
      throwNow(sim, aim);
      for (var n = 1; n <= 20; n++) {
        sim.step();
        final ball = liveBalls(sim).single;
        final flown = physics.ballSpeedRelativeToCamera * n * _dt;
        expect(ball.x, closeTo(aim.x * flown, _tiny));
        expect(ball.z, closeTo(aim.z * flown, _tiny));
        expect(
          ball.depth - sim.state.cameraDepth,
          closeTo(aim.depth * flown, _tiny),
        );
      }
    });

    test('gravity adds half g t squared', () {
      final sim = newWell(balance)..step();
      throwNow(sim, straightDown);
      for (var n = 1; n <= 60; n++) {
        sim.step();
        final t = n * _dt;
        expect(
          liveBalls(sim).single.depth - sim.state.cameraDepth,
          closeTo(
            physics.ballSpeedRelativeToCamera * t +
                physics.ballGravity * t * t / 2,
            _tiny,
          ),
        );
      }
    });

    test('previous positions are those of the step before', () {
      final sim = newWell(balance)..step();
      throwNow(sim, Aim(x: 0.4, depth: 1, z: 0.2));
      for (var n = 0; n < 60; n++) {
        final ball = liveBalls(sim).single;
        final before = (ball.x, ball.depth, ball.z);
        sim.step();
        expect((ball.previousX, ball.previousDepth, ball.previousZ), before);
      }
    });

    test('a ball lives for 3 seconds', () {
      final sim = newWell(balance)..step();
      throwNow(sim, straightDown);
      final life = stepsIn(physics.ballLifeSeconds);
      for (var n = 1; n < life; n++) {
        sim.step();
        expect(liveBalls(sim), hasLength(1), reason: 'step $n');
      }
      sim.step();
      expect(liveBalls(sim), isEmpty);
    });

    test('a ball is gone once it is wholly above the camera', () {
      final sim = newWell(balance, panes: [paneAt(6)])..step();
      throwNow(sim, straightDown);
      final ball = liveBalls(sim).single;
      var steps = 0;
      while (sim.state.phase == RunPhase.playing && ball.active) {
        sim.step();
        steps++;
        expect(ball.depth + radius < sim.state.cameraDepth, !ball.active);
      }
      expect(steps, lessThan(stepsIn(physics.ballLifeSeconds)));
    });
  });

  group('thin pane', () {
    test('stops a 30 m/s ball wherever it is within a step', () {
      expect(physics.ballSpeedRelativeToCamera, 30);
      // 0.5 m per step, so these depths cover every place in a step.
      for (var i = 0; i < 200; i++) {
        final depth = 5 + i * 0.005;
        final sim = newWell(balance, panes: [paneAt(depth)])..step();
        throwNow(sim, straightDown);
        final ball = liveBalls(sim).single;
        var deepest = 0.0;
        while (sim.state.phase == RunPhase.playing && ball.active) {
          sim.step();
          deepest = math.max(deepest, ball.depth);
          expect(ball.depth, lessThanOrEqualTo(depth - radius + _tiny));
        }
        expect(deepest, greaterThan(depth - radius - 0.6));
      }
    });

    test('stops balls at every aim and any legal speed', () {
      final random = SeededRandom(21);
      for (final speed in [0.5, 30.0, 300.0, 30000.0]) {
        for (final bounce in [0.0, 0.4, 1.0]) {
          final rules = balanceWith(
            physics: {'ballSpeedRelativeToCamera': speed, 'ballBounce': bounce},
          );
          for (var i = 0; i < 25; i++) {
            final depth = 4 + random.nextDouble();
            final sim = newWell(rules, panes: [paneAt(depth)])..step();
            throwNow(
              sim,
              Aim(
                x: random.nextDouble() * 2 - 1,
                depth: 0.1 + random.nextDouble(),
                z: random.nextDouble() * 2 - 1,
              ),
            );
            final ball = liveBalls(sim).single;
            // Until the camera gets there, when the pane is taken away.
            while (sim.state.phase == RunPhase.playing &&
                ball.active &&
                sim.state.cameraDepth < depth) {
              sim.step();
              expect(ball.depth, lessThanOrEqualTo(depth - radius + _tiny));
              expect(_across(ball), lessThanOrEqualTo(reach + _tiny));
            }
          }
        }
      }
    });

    test('stops a ball at its upper face, half its thickness higher', () {
      final sim = newWell(
        balanceWith(physics: {'ballBounce': 0}),
        panes: [paneAt(6)],
        thickness: 0.05,
      )..step();
      throwNow(sim, straightDown);
      for (var i = 0; i < 20; i++) {
        sim.step();
      }
      expect(liveBalls(sim).single.depth, closeTo(6 - 0.025 - radius, _tiny));
    });

    test('stops a rising ball at its lower face, half its thickness lower', () {
      final rules = balanceWith(physics: {'ballGravity': 0, 'ballBounce': 0});
      final sim = newWell(rules, panes: [paneAt(6)], thickness: 0.05)..step();
      throwNow(sim, straightDown);
      final ball = inside(sim).balls.first
        ..depth = 7
        ..velocityDepth = -30;
      for (var n = 0; n < 5; n++) {
        sim.step();
      }
      expect(ball.depth, closeTo(6 + 0.025 + radius, _tiny));
    });

    test('stops a ball that comes back up', () {
      // Bounces off the lower pane at full speed and meets the upper one.
      final rules = balanceWith(physics: {'ballGravity': 0, 'ballBounce': 1});
      final sim = newWell(rules, panes: [paneAt(6), paneAt(8)])..step();
      throwNow(sim, straightDown);
      final ball = liveBalls(sim).single;
      inside(sim).balls.first.depth = 7;
      for (var i = 0; i < 60; i++) {
        sim.step();
        expect(
          ball.depth,
          inInclusiveRange(6 + radius - _tiny, 8 - radius + _tiny),
        );
      }
    });
  });

  test('a bounce keeps 40% of the speed', () {
    for (final aim in [straightDown, Aim(x: 0.3, depth: 1, z: 0.1)]) {
      final sim = newWell(floating, panes: [paneAt(5)])..step();
      throwNow(sim, aim);
      final ball = liveBalls(sim).single;
      sim.step();
      final before = _speed(ball);
      for (var n = 0; n < 60 && ball.depth > ball.previousDepth; n++) {
        sim.step();
      }
      sim.step();
      expect(_speed(ball), closeTo(before * physics.ballBounce, 1e-6));
      expect(ball.depth, lessThan(ball.previousDepth));
    }
  });

  group('shaft wall', () {
    test('a ball bounces off and never leaves the shaft', () {
      final random = SeededRandom(22);
      for (var i = 0; i < 100; i++) {
        final angle = random.nextDouble() * 2 * math.pi;
        final sim = newWell(balance)..step();
        inside(sim).streakLevel = 3;
        throwNow(sim, Aim(x: math.cos(angle), depth: 1, z: math.sin(angle)));
        var turned = 0;
        for (var n = 0; n < 60; n++) {
          sim.step();
          for (final ball in liveBalls(sim)) {
            expect(_across(ball), lessThanOrEqualTo(reach + _tiny));
            if (ball.x * math.cos(angle) + ball.z * math.sin(angle) <
                ball.previousX * math.cos(angle) +
                    ball.previousZ * math.sin(angle)) {
              turned++;
            }
          }
        }
        expect(turned, greaterThan(0));
      }
    });

    test('a bounce keeps 40% of the whole speed, the downward part too', () {
      final sim = newWell(floating)..step();
      throwNow(sim, Aim(x: 0.6, depth: 1, z: 0.3));
      final ball = inside(sim).balls.first;
      final (vx, vDepth, vz) = (
        ball.velocityX,
        ball.velocityDepth,
        ball.velocityZ,
      );
      for (var n = 0; n < 30 && ball.velocityX > 0; n++) {
        sim.step();
      }
      final kept = physics.ballBounce;
      expect(ball.velocityX, closeTo(-vx * kept, _tiny));
      expect(ball.velocityDepth, closeTo(vDepth * kept, _tiny));
      expect(ball.velocityZ, closeTo(-vz * kept, _tiny));
    });

    test('a ball moving along the wall stays inside', () {
      // Rounding can leave a ball a hair inside or outside the wall.
      for (final hair in [-1e-12, 0.0, 1e-12]) {
        final sim = newWell(balance)..step();
        throwNow(sim, straightDown);
        final ball = inside(sim).balls.first
          ..x = reach + hair
          ..velocityZ = 20;
        for (var n = 0; n < 60; n++) {
          sim.step();
          expect(_across(ball), lessThanOrEqualTo(reach + _tiny));
        }
      }
    });

    test('extra balls wider than the shaft start inside it', () {
      final rules = balanceWith(physics: {'extraBallSpread': 2.95});
      final sim = newWell(rules)..step();
      inside(sim).streakLevel = 3;
      throwNow(sim, straightDown);
      for (final ball in liveBalls(sim)) {
        expect(_across(ball), closeTo(reach, _tiny));
      }
    });
  });

  group('several contacts in one step', () {
    test('wall and pane together turn the ball both ways', () {
      // Without gravity, a ball aimed at the corner meets both in one step.
      final fall = floating.worldSpeed(1);
      final aim = Aim(x: 1, depth: 1, z: 0);
      final speed = physics.ballSpeedRelativeToCamera;
      final flight = reach / (aim.x * speed);
      final corner = (aim.depth * speed + fall) * flight;
      for (final shift in [-0.05, 0.0, 0.05]) {
        final start = fall * 2 * _dt;
        final depth = start + corner + radius + shift;
        final sim = newWell(floating, panes: [paneAt(depth)])..step();
        throwNow(sim, aim);
        final ball = liveBalls(sim).single;
        for (var n = 0; n < (flight / _dt).ceil() + 1; n++) {
          sim.step();
          expect(_across(ball), lessThanOrEqualTo(reach + _tiny));
          expect(ball.depth, lessThanOrEqualTo(depth - radius + _tiny));
        }
        expect(ball.x, lessThan(ball.previousX));
        expect(ball.depth, lessThan(ball.previousDepth));
        // Two bounces, so 40% of 40%.
        final sideways = (ball.x - ball.previousX).abs() / _dt;
        expect(
          sideways,
          closeTo(aim.x * speed * math.pow(physics.ballBounce, 2), 1e-6),
        );
      }
    });

    test('a ball in a gap bounces many times without getting out', () {
      final rules = balanceWith(
        physics: {'ballSpeedRelativeToCamera': 3000, 'ballBounce': 1},
      );
      // 0.1 m to move in, at 50 m per step.
      final (top, bottom) = (6.0, 6.0 + 2 * radius + 0.1);
      final sim = newWell(rules, panes: [paneAt(top), paneAt(bottom)])..step();
      throwNow(sim, Aim(x: 0.2, depth: 1, z: 0));
      final ball = inside(sim).balls.first..depth = top + radius + 0.05;
      for (var n = 0; n < 60; n++) {
        sim.step();
        expect(ball.active, isTrue);
        expect(
          ball.depth,
          inInclusiveRange(top + radius - _tiny, bottom - radius + _tiny),
        );
        expect(_across(ball), lessThanOrEqualTo(reach + _tiny));
      }
    });

    test('the nearer of two panes in one step is hit first', () {
      final still = balanceWith(physics: {'ballBounce': 0});
      for (final depths in [
        [5.6, 5.7],
        [5.7, 5.6],
      ]) {
        final sim = newWell(still, panes: depths.map(paneAt))..step();
        throwNow(sim, straightDown);
        final ball = liveBalls(sim).single;
        for (var n = 0; n < 60; n++) {
          sim.step();
          expect(ball.depth, lessThanOrEqualTo(5.6 - radius + _tiny));
        }
      }
    });

    test('a pane just in front of a gem is hit first', () {
      final still = balanceWith(physics: {'ballBounce': 0});
      // Every place in a step, so both are often reached in the same one.
      for (var i = 0; i < 50; i++) {
        final depth = 5 + i * 0.01;
        final sim = newWell(
          still,
          panes: [paneAt(depth)],
          gems: [gemAt(depth + 0.45 + 0.05)],
        )..step();
        throwNow(sim, straightDown);
        final ball = liveBalls(sim).single;
        for (var n = 0; n < 20; n++) {
          sim.step();
        }
        expect(ball.depth, closeTo(depth - radius, _tiny));
      }
    });

    test('a wedged ball without gravity stays put and finite', () {
      for (final spare in [0.0, 1e-12]) {
        final (top, bottom) = (6.0, 6.0 + 2 * radius + spare);
        final sim = newWell(floating, panes: [paneAt(top), paneAt(bottom)])
          ..step();
        throwNow(sim, Aim(x: 0.2, depth: 1, z: 0.1));
        final ball = inside(sim).balls.first..depth = top + radius;
        final life = stepsIn(physics.ballLifeSeconds);
        for (var n = 0; n < life; n++) {
          if (!ball.active) break;
          sim.step();
          expect(ball.depth, closeTo(top + radius, _tiny), reason: 'step $n');
          expect(_across(ball), lessThanOrEqualTo(reach + _tiny));
          expect(ball.velocityX.isFinite, isTrue);
          expect(ball.velocityDepth.isFinite, isTrue);
          expect(ball.velocityZ.isFinite, isTrue);
        }
      }
    });

    test('things are hit from the nearest on, whatever the order', () {
      final sim = newWell(
        floating,
        panes: [paneAt(5.9), paneAt(5.6)],
        gems: [gemAt(4.9)],
      )..step();
      throwNow(sim, straightDown);
      final hits = [
        for (var n = 0; n < 20; n++)
          for (final event in sim.step())
            if (event is GemBroken)
              event.depth
            else
              (event as PaneCracked).depth,
      ];
      expect(hits, [4.9, 5.6]);
    });
  });

  group('gem', () {
    /// The events of the next 20 steps after a throw straight down.
    List<GameEvent> after(WellGameSim sim) {
      throwNow(sim..step(), straightDown);
      return [for (var n = 0; n < 20; n++) ...sim.step()];
    }

    test('is hit wherever it is within a step', () {
      for (var i = 0; i < 200; i++) {
        final sim = newWell(balance, gems: [gemAt(5 + i * 0.005)]);
        expect(after(sim).single, isA<GemBroken>());
      }
    });

    test('is hit by a ball that only clips its side', () {
      final sim = newWell(floating, gems: [gemAt(6, x: 0.59)]);
      expect(after(sim).single, isA<GemBroken>());
    });

    test('has the size in the balance', () {
      final small = balanceWith(physics: {'gemRadius': 0.4});
      final sim = newWell(small, gems: [gemAt(6, x: 0.59)]);
      expect(after(sim), isEmpty);
    });

    test('no longer stops a ball once it is broken', () {
      final sim = newWell(floating, gems: [gemAt(6)])..step();
      inside(sim).liveGems.single.isBroken = true;
      throwNow(sim, straightDown);
      for (var n = 0; n < 20; n++) {
        sim.step();
      }
      expect(liveBalls(sim).single.depth, greaterThan(7));
    });

    test('is missed by a ball that passes beside it', () {
      final sim = newWell(floating, gems: [gemAt(6, x: 0.61)])..step();
      throwNow(sim, straightDown);
      for (var n = 0; n < 20; n++) {
        sim.step();
      }
      expect(liveBalls(sim).single.x, 0);
      expect(
        liveBalls(sim).single.depth - sim.state.cameraDepth,
        closeTo(physics.ballSpeedRelativeToCamera * 20 * _dt, _tiny),
      );
    });
  });

  group('starting in contact', () {
    // Thrown in step 2, from this depth.
    final start = balance.worldSpeed(1) * 2 * _dt;

    test('a ball thrown while touching a pane does not pass it', () {
      for (final gap in [0.001, 0.05, 0.149, 0.15, 0.151]) {
        final depth = start + gap;
        final sim = newWell(balance, panes: [paneAt(depth)])..step();
        throwNow(sim, Aim(x: 0.3, depth: 1, z: 0));
        final ball = liveBalls(sim).single;
        while (sim.state.phase == RunPhase.playing && ball.active) {
          sim.step();
          expect(ball.depth, lessThan(depth));
        }
      }
    });

    test('a ball thrown while touching a gem hits it at once', () {
      for (final gap in [0.3, 0.5, 0.6]) {
        final sim = newWell(balance, gems: [gemAt(start + gap)])..step();
        throwNow(sim, straightDown);
        expect(sim.step().single, isA<GemBroken>());
      }
    });
  });

  test('panes and gems leave the list only after the camera has passed', () {
    final sim = newWell(
      balance,
      panes: [paneAt(3), paneAt(1)],
      gems: [gemAt(2, x: 1), gemAt(1.5, x: 1)],
    );
    expect(sim.state.panes.map((pane) => pane.depth), [1, 3]);
    expect(sim.state.gems.map((gem) => gem.depth), [1.5, 2]);
    final ids = {
      ...sim.state.panes.map((pane) => pane.id),
      ...sim.state.gems.map((gem) => gem.id),
    };
    expect(ids, hasLength(4));
    for (var n = 0; n < 60; n++) {
      sim.step();
      final passed = sim.state.previousCameraDepth;
      expect(
        sim.state.panes.map((pane) => pane.depth),
        [1.0, 3.0].where((depth) => depth > passed),
      );
      expect(
        sim.state.gems.map((gem) => gem.depth),
        [1.5, 2.0].where((depth) => depth > passed),
      );
    }
  });
}
