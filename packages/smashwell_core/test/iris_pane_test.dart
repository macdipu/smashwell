import 'dart:math' as math;

import 'package:smashwell_core/smashwell_core.dart';
import 'package:test/test.dart';

import 'support/balance_file.dart';
import 'support/glass.dart';
import 'support/obstacles.dart';
import 'support/well.dart';

/// Where the blades of `docs/gameplay.md` are, worked out apart from the rules:
/// each is the part between two half lines from a corner of the opening.
class _Blades {
  _Blades(this.opening);

  final double opening;
  static const double _part = math.pi / 4;

  /// Metres from ([x], [z]) to the opening, below 0 inside it.
  double toOpening(double x, double z) => [
    for (var i = 0; i < 8; i++)
      // The side of blade i runs in direction i, and lies towards +z of it.
      -x * math.sin(i * _part) + z * math.cos(i * _part) - opening,
  ].reduce(math.max);
}

void main() {
  final balance = Balance.parse(balanceText());
  final floating = balanceWith(physics: {'ballGravity': 0});

  PanePlacement irisAt(double depth) =>
      PanePlacement(type: PaneType.iris, depth: depth);

  /// The opening after [steps], as the rules say it: it changes by 0.9 m in
  /// half a beat (18.75 steps) and is 0.6 m wide at each whole pair of beats.
  double rightOpening(int steps) {
    final inTurn = steps % 150;
    final fromMiddle = (inTurn < 37.5 ? inTurn + 150 : inTurn) - 112.5;
    return (0.6 + (37.5 - fromMiddle.abs()) * 0.9 / 18.75).clamp(0.0, 0.9);
  }

  test('the numbers give 8 blades and an opening of 0.9 m', () {
    expect(balance.irisSize * 3, closeTo(0.9, 1e-12));
    expect(balance.irisBlades.count, 8);
    expect(balance.beatSeconds(balance.irisOpenBeats), 1.25);
    expect(balance.beatSeconds(balance.irisClosedBeats), 1.25);
    expect(balance.beatSeconds(balance.irisMoveBeats), 0.3125);
  });

  group('the blades', () {
    test('of a closed pane meet in the middle, each an eighth from +x '
        'towards +z', () {
      final blades = balance.irisBlades;
      for (var i = 0; i < 80; i++) {
        final angle = (i + 0.5) * math.pi / 40;
        expect(blades.bladeAt(math.cos(angle), math.sin(angle)), i ~/ 10);
      }
      expect(blades.shiftX(3, 0), 0);
      expect(blades.shiftZ(3, 0), 0);
    });

    test('slide at a right angle to their middle line, towards +z of it', () {
      final blades = balance.irisBlades;
      for (var blade = 0; blade < 8; blade++) {
        final middle = (blade + 0.5) * math.pi / 4;
        final (x, z) = (blades.shiftX(blade, 0.9), blades.shiftZ(blade, 0.9));
        // Along the middle line, and across it.
        expect(x * math.cos(middle) + z * math.sin(middle), closeTo(0, 1e-9));
        expect(
          z * math.cos(middle) - x * math.sin(middle),
          closeTo(0.9 / math.cos(math.pi / 8), 1e-9),
        );
      }
    });

    test('slide so that they never overlap and leave no gap but the '
        'opening', () {
      final blades = balance.irisBlades;
      for (final opening in [0.0, 0.1, 0.45, 0.9]) {
        final shape = _Blades(opening);
        for (var i = 0; i < 4000; i++) {
          // Points spread over 2.5 m, where the rim does not matter.
          final radius = 2.5 * math.sqrt((i + 0.5) / 4000);
          final x = radius * math.cos(i * 2.4);
          final z = radius * math.sin(i * 2.4);
          final on = [
            for (var blade = 0; blade < 8; blade++)
              if (blades.bladeAt(
                    x - blades.shiftX(blade, opening),
                    z - blades.shiftZ(blade, opening),
                  ) ==
                  blade)
                blade,
          ];
          final outside = shape.toOpening(x, z);
          if (outside.abs() < 1e-6) continue;
          expect(on, hasLength(outside > 0 ? 1 : 0), reason: '$opening $x $z');
        }
      }
    });
  });

  group('an iris pane opens and closes', () {
    test('in 4 beats (150 steps) from the start of the run, wide enough for '
        'the camera in the last two', () {
      final sim = courseOf(balance, panes: [irisAt(100)]);
      final pane = sim.state.panes.single;
      expect(pane.isWhole, isTrue);
      expect(pane.previousOpening, pane.opening);
      for (var step = 0; step <= 450; step++) {
        expect(pane.opening, closeTo(rightOpening(step), 1e-9));
        final inTurn = step % 150;
        if (inTurn > 75) expect(pane.opening, greaterThan(0.6));
        if (inTurn > 0 && inTurn < 75) expect(pane.opening, lessThan(0.6));
        if (inTurn >= 13 && inTurn <= 62) expect(pane.opening, 0);
        if (inTurn >= 82 && inTurn <= 143) {
          expect(pane.opening, closeTo(0.9, 1e-9));
        }
        final before = pane.opening;
        sim.step();
        expect(pane.previousOpening, before);
      }
    });

    test('at the same time in every room, and at the same tempo during '
        'Feather', () {
      final sim = WellGameSim(
        balance,
        seed: 1,
        glass: allGlass,
        // Rooms of 100 steps, so not whole turns.
        rooms: (_) =>
            RoomPlan(world: 8, depth: 20, speed: 12, panes: [irisAt(19)]),
      );
      inside(sim).heldPowerUp = PowerUpKind.feather;
      sim.usePowerUp();
      for (var i = 0; i < 400; i++) {
        for (final pane in sim.state.panes) {
          expect(pane.opening, closeTo(rightOpening(sim.state.step), 1e-9));
        }
        sim.step();
      }
    });

    test('without turning, in a direction from the seed', () {
      double angle(int seed) => courseOf(
        balance,
        panes: [irisAt(50)],
        seed: seed,
      ).state.panes.single.angle;
      expect({for (var seed = 0; seed < 20; seed++) angle(seed)}.length, 20);
      final sim = courseOf(balance, panes: [irisAt(100)]);
      final before = sim.state.panes.single.angle;
      run(sim, 100);
      expect(sim.state.panes.single.angle, before);
    });
  });

  test('the camera falls through a whole iris pane inside the open two beats, '
      'and crashes at their very start and end', () {
    for (var step = 60; step < 210; step++) {
      final sim = courseOf(balance, panes: [irisAt(step / 15)]);
      final depth = sim.state.panes.single.depth;
      final events = <GameEvent>[];
      while (sim.state.cameraDepth < depth) {
        events.addAll(run(sim, 1));
      }
      final inTurn = sim.state.step % 150;
      // At steps 75 and 0 the opening is 0.6 m, so its sides touch the camera.
      if (inTurn > 75) {
        expect(events, isEmpty, reason: '$step');
        continue;
      }
      expect(
        events.first,
        isA<Crashed>().having((e) => e.type, 'type', PaneType.iris),
        reason: '$step',
      );
      expect((events[1] as PaneBroken).releasedShards, hasLength(16));
    }
  });

  test('at the speed of every world from 8 on and Endless, the camera can fall '
      'through or break its way', () {
    final speeds = [
      for (var world = 8; world <= balance.worldCount; world++)
        balance.worldSpeed(world),
      balance.endlessMaxSpeed,
    ];
    for (final speed in speeds) {
      // Reached in the middle of the open beats, and of the closed ones.
      for (final (seconds, isHit) in [(6.875, false), (5.625, true)]) {
        final sim = WellGameSim(
          balance,
          seed: 2,
          glass: allGlass,
          rooms: (_) => RoomPlan(
            world: 8,
            depth: speed * 30,
            speed: speed,
            panes: [irisAt(speed * seconds)],
          ),
        );
        run(sim, 315);
        if (isHit) sim.throwBall(straightDown);
        final events = run(sim, 200);
        expect(events.whereType<Crashed>(), isEmpty, reason: '$speed');
        expect(events.whereType<PaneBroken>(), hasLength(isHit ? 1 : 0));
      }
    }
  });

  group('a ball', () {
    test('flies through the middle while all of it fits, at full speed, and '
        'else breaks the pane', () {
      for (var step = 1; step < 150; step++) {
        final sim = courseOf(floating, panes: [irisAt(100)]);
        run(sim, step - 1);
        final ball = ballAt(sim, 0, 99.8, 0);
        final open = rightOpening(step + 1);
        final events = run(sim, 1);
        if (open < 0.149) {
          expect(events.single, isA<PaneBroken>(), reason: '$step');
          expect(ball.velocityDepth, closeTo(18, 1e-9));
        } else if (open > 0.151) {
          expect(events, isEmpty, reason: '$step');
          expect(ball.velocityDepth, 30);
        }
      }
    });

    test('meets the blades where they are', () {
      final random = SeededRandom(5);
      var hits = 0;
      var misses = 0;
      for (var i = 0; i < 400; i++) {
        final sim = courseOf(floating, panes: [irisAt(100)], seed: i);
        run(sim, 60 + i % 100);
        final radius = 1.3 * random.nextDouble();
        final angle = 2 * math.pi * random.nextDouble();
        final x = radius * math.cos(angle);
        final z = radius * math.sin(angle);
        ballAt(sim, x, 99.8, z);
        final events = run(sim, 1);
        final pane = sim.state.panes.single;
        final inPane = angle - pane.angle;
        final away = _Blades(pane.opening)
            .toOpening(radius * math.cos(inPane), radius * math.sin(inPane));
        if ((away + 0.15).abs() < 0.03) continue;
        expect(events.isNotEmpty, away > -0.15, reason: '$i');
        away > -0.15 ? hits++ : misses++;
      }
      expect(hits, greaterThan(50));
      expect(misses, greaterThan(50));
    });

    test('that touches an edge breaks the pane there', () {
      final sim = courseOf(floating, panes: [irisAt(100)]);
      run(sim, 100);
      final pane = sim.state.panes.single;
      // Beside the middle of the side of blade 0.
      final across = pane.angle + math.pi / 2;
      ballAt(sim, 0.8 * math.cos(across), 99.8, 0.8 * math.sin(across));
      final event = run(sim, 1).single as PaneBroken;
      expect(event.type, PaneType.iris);
      expect(event.x, closeTo(0.9 * math.cos(across), 1e-6));
      expect(event.z, closeTo(0.9 * math.sin(across), 1e-6));
    });
  });

  group('a broken iris pane', () {
    test('stops moving at once, and for good', () {
      final sim = courseOf(floating, panes: [irisAt(100)]);
      run(sim, 70);
      ballAt(sim, 0.9, 99.8, 0);
      expect(run(sim, 1).single, isA<PaneBroken>());
      final pane = sim.state.panes.single;
      final opening = pane.opening;
      expect(opening, closeTo(rightOpening(72), 1e-9));
      expect(opening, inExclusiveRange(0.1, 0.8));
      run(sim, 40);
      expect(pane.opening, opening);
      expect(pane.previousOpening, opening);
    });

    test('is clear after any hit on the axis', () {
      for (var before = 1; before <= 150; before++) {
        // The camera always arrives at step 330, while the others are closed.
        final sim = courseOf(balance, panes: [irisAt(22)]);
        run(sim, 330 - before - 1);
        ballAt(sim, 0, 21.8, 0);
        final isHit = run(sim, 1).isNotEmpty;
        final crashed = run(sim, before + 5).whereType<Crashed>().isNotEmpty;
        expect(crashed, !isHit, reason: '$before');
      }
    });

    test('loses the shards near the hit, where the blades are then', () {
      final sim = courseOf(floating, panes: [irisAt(100)]);
      run(sim, 100);
      final pane = sim.state.panes.single;
      ballAt(
        sim,
        2 * math.cos(pane.angle + 0.4),
        99.8,
        2 * math.sin(pane.angle + 0.4),
      );
      final gone = (run(sim, 1).single as PaneBroken).releasedShards;
      final x = 2 * math.cos(0.4);
      final z = 2 * math.sin(0.4);
      final glass = irisWedges();
      final blades = balance.irisBlades;
      expect(gone, [
        for (var id = 0; id < 16; id++)
          if (glass
                  .outlineOf(id)
                  .distance(
                    x - blades.shiftX(id ~/ 2, 0.9),
                    z - blades.shiftZ(id ~/ 2, 0.9),
                  ) <=
              0.9)
            id,
      ]);
    });
  });

  test('an explosion of Burst clears an open iris pane where its blades '
      'are', () {
    final sim = courseOf(
      balance,
      panes: [
        const PanePlacement(type: PaneType.flat, depth: 40),
        irisAt(41),
      ],
    );
    inside(sim).heldPowerUp = PowerUpKind.burst;
    run(sim, 97);
    sim.usePowerUp();
    ballAt(sim, 0, 39.7, 0);
    final events = run(sim, 1);
    expect(events.first, isA<BallExploded>());
    final iris = events.whereType<PaneBroken>().last;
    expect(iris.type, PaneType.iris);
    // 1 m below, the sphere is 1.118 m wide, and the opening 0.9 m.
    expect(iris.releasedShards, isNotEmpty);
    expect(run(sim, 700).whereType<Crashed>(), isEmpty);
  });

  test('iris glass with a shard across two blades is refused', () {
    void make(ShardLayout glass) => WellGameSim(
      balance,
      seed: 1,
      glass: [glass],
      rooms: oneRoom(balance, panes: [irisAt(9)]),
    );
    make(irisWedges());
    expect(() => make(irisWedges(blades: 6)), throwsArgumentError);
    // All blades reach past one edge only: the far one, and then the near one.
    expect(() => make(irisWedges(turn: 0.1)), throwsArgumentError);
    expect(() => make(irisWedges(turn: -0.1)), throwsArgumentError);
    expect(() => make(cross(type: 'iris')), throwsArgumentError);
  });
}
