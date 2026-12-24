import 'dart:math' as math;

import 'package:smashwell_core/smashwell_core.dart';
import 'package:smashwell_core/src/sim/game_state.dart';
import 'package:smashwell_core/src/sim/sweep.dart';
import 'package:test/test.dart';

import 'support/balance_file.dart';
import 'support/glass.dart';
import 'support/shard_geometry.dart';
import 'support/well.dart';

const _tiny = 1e-9;

const _flat6 = PanePlacement(type: PaneType.flat, depth: 6);
const _thick6 = PanePlacement(type: PaneType.thick, depth: 6);

double _speed(MutableBall ball) => math.sqrt(
  ball.velocityX * ball.velocityX +
      ball.velocityDepth * ball.velocityDepth +
      ball.velocityZ * ball.velocityZ,
);

void main() {
  final balance = Balance.parse(balanceText());
  final physics = balance.physics;
  final radius = physics.ballRadius;
  final floating = balanceWith(physics: {'ballGravity': 0});
  final real = [
    for (final pattern in flatPatterns)
      ShardLayout.parse(flatShardText(pattern)),
  ];

  WellGameSim wellOf(
    Iterable<ShardLayout> glass,
    Iterable<PanePlacement> panes, {
    Balance? rules,
    int seed = 1,
  }) => WellGameSim(
    rules ?? floating,
    seed: seed,
    glass: glass,
    rooms: oneRoom(rules ?? floating, panes: panes),
  );

  /// Steps on until something happens to a pane.
  List<GameEvent> untilHit(GameSim sim) {
    for (var n = 0; n < 60; n++) {
      final events = [
        for (final event in sim.step())
          if (event is PaneBroken || event is PaneCracked) event,
      ];
      if (events.isNotEmpty) return events;
    }
    fail('no pane was hit');
  }

  /// The place in the shaft of a point of a pane, as PaneState.angle says.
  (double, double) inShaft(PaneState pane, double x, double z) => (
    x * math.cos(pane.angle) - z * math.sin(pane.angle),
    x * math.sin(pane.angle) + z * math.cos(pane.angle),
  );

  /// Puts the only ball above or below a point of a pane, moving level or not.
  MutableBall ballAt(
    WellGameSim sim,
    PaneState pane,
    double x,
    double z, {
    double above = 0.5,
    double vx = 0,
    double vz = 0,
    double vDepth = 0,
  }) {
    throwNow(sim, straightDown);
    final (sx, sz) = inShaft(pane, x, z);
    final (svx, svz) = inShaft(pane, vx, vz);
    return inside(sim).balls.firstWhere((ball) => ball.active)
      ..x = sx
      ..z = sz
      ..depth = pane.depth - above
      ..velocityX = svx
      ..velocityZ = svz
      ..velocityDepth = vDepth;
  }

  group('flat glass', () {
    test('breaks at the first hit and names what fell', () {
      final sim = wellOf([cross()], [_flat6])..step();
      throwNow(sim, straightDown);
      final event = untilHit(sim).single as PaneBroken;
      final pane = sim.state.panes.single;
      expect(
        event,
        PaneBroken(
          paneId: pane.id,
          type: PaneType.flat,
          cause: BreakCause.ball,
          releasedShards: const [0],
          x: 0,
          depth: 6,
          z: 0,
        ),
      );
      expect(event.releasedShards.clear, throwsUnsupportedError);
      expect(pane.hitsLeft, 0);
      expect(pane.isWhole, isFalse);
      expect(
        [for (var id = 0; id < 5; id++) pane.isReleased(id)],
        [true, false, false, false, false],
      );
    });

    test('the release radius comes from the balance', () {
      final wide = balanceWith(
        physics: {'ballGravity': 0, 'breakRadius': 1.01},
      );
      final sim = wellOf([cross()], [_flat6], rules: wide)..step();
      throwNow(sim, straightDown);
      final event = untilHit(sim).single as PaneBroken;
      expect(event.releasedShards, [0, 1, 2, 3, 4]);
    });

    test('shards with no path to the rim fall in the same event', () {
      final sim = wellOf([row()], [_flat6])..step();
      final pane = sim.state.panes.single;
      ballAt(sim, pane, 0.05, 0, vDepth: 30);
      final event = untilHit(sim).single as PaneBroken;
      expect(event.releasedShards, [1, 2, 3]);
    });

    test('stays listed until the camera has reached it', () {
      final sim = wellOf([cross()], [_flat6])..step();
      throwNow(sim, straightDown);
      final id = (untilHit(sim).single as PaneBroken).paneId;
      while (sim.state.phase == RunPhase.playing &&
          sim.state.previousCameraDepth < 6) {
        expect(sim.state.panes.single.id, id);
        sim.step();
      }
      expect(sim.state.panes, isEmpty);
    });
  });

  group('ball that breaks glass', () {
    test('keeps 60% of its speed and its direction', () {
      final sim = wellOf([cross()], [_flat6])..step();
      throwNow(sim, Aim(x: 0.1, depth: 1, z: 0.05));
      final ball = inside(sim).balls.first;
      final (vx, vDepth, vz) = (
        ball.velocityX,
        ball.velocityDepth,
        ball.velocityZ,
      );
      untilHit(sim);
      final kept = physics.ballSpeedKept;
      expect(kept, 0.6);
      expect(ball.velocityX, closeTo(vx * kept, _tiny));
      expect(ball.velocityDepth, closeTo(vDepth * kept, _tiny));
      expect(ball.velocityZ, closeTo(vz * kept, _tiny));
      while (sim.state.phase == RunPhase.playing && ball.depth < 7) {
        final before = ball.depth;
        expect(sim.step(), isEmpty);
        expect(ball.depth, greaterThan(before));
      }
    });

    test('can break another pane in the same step', () {
      // 0.1 m apart, and shifted so that some pairs fall within one step.
      var together = 0;
      for (var i = 0; i < 20; i++) {
        final depth = 6 + i * 0.03;
        final sim = wellOf(
          [cross()],
          [
            PanePlacement(type: PaneType.flat, depth: depth),
            PanePlacement(type: PaneType.flat, depth: depth + 0.1),
          ],
        )..step();
        throwNow(sim, straightDown);
        final ball = inside(sim).balls.first;
        final before = _speed(ball);
        final events = untilHit(sim);
        if (events.length == 2) together++;
        if (events.length == 1) events.addAll(untilHit(sim));
        expect(
          [for (final event in events) (event as PaneBroken).depth],
          [depth, depth + 0.1],
        );
        expect(_speed(ball), closeTo(before * 0.6 * 0.6, 1e-6));
      }
      expect(together, greaterThan(5));
    });

    test('from below also breaks it', () {
      final sim = wellOf([cross()], [_flat6])..step();
      final pane = sim.state.panes.single;
      final ball = ballAt(sim, pane, 0, 0, above: -0.5, vDepth: -20);
      expect(untilHit(sim).single, isA<PaneBroken>());
      expect(ball.velocityDepth, closeTo(-12, _tiny));
    });
  });

  group('thick glass', () {
    test('the first hit cracks it, the second breaks it', () {
      final sim = wellOf([cross(type: 'thick')], [_thick6])..step();
      final pane = sim.state.panes.single;
      expect(pane.hitsLeft, 2);
      throwNow(sim, straightDown);
      final ball = inside(sim).balls.first;
      final before = _speed(ball);
      expect(
        untilHit(sim).single,
        PaneCracked(
          paneId: pane.id,
          type: PaneType.thick,
          hitsLeft: 1,
          x: 0,
          depth: 6,
          z: 0,
        ),
      );
      expect(pane.isWhole, isTrue);
      expect(pane.hitsLeft, 1);
      // The ball bounces.
      expect(ball.velocityDepth, closeTo(-before * 0.4, _tiny));

      throwNow(sim, straightDown);
      final event = untilHit(sim).single as PaneBroken;
      expect(event.type, PaneType.thick);
      expect(event.releasedShards, [0]);
      expect(pane.hitsLeft, 0);
    });

    test('a crack is reported where the ball hit', () {
      final sim = wellOf([cross(type: 'thick')], [_thick6])..step();
      final pane = sim.state.panes.single;
      final ball = ballAt(sim, pane, 0.7, -0.4, vDepth: 30);
      final event = untilHit(sim).single as PaneCracked;
      final (x, z) = inShaft(pane, 0.7, -0.4);
      expect(event.x, closeTo(x, _tiny));
      expect(event.z, closeTo(z, _tiny));
      expect((event.x, event.z), (ball.x, ball.z));
    });

    test('takes as many hits as the balance says', () {
      final rules = balanceWith(
        top: {
          'paneHits': {'thick': 3, 'rods': 2, 'heart': 4},
        },
        physics: {'ballGravity': 0},
      );
      final sim = wellOf([cross(type: 'thick')], [_thick6], rules: rules)
        ..step();
      final left = <int>[];
      for (var i = 0; i < 2; i++) {
        throwNow(sim, straightDown);
        left.add((untilHit(sim).single as PaneCracked).hitsLeft);
      }
      expect(left, [2, 1]);
      throwNow(sim, straightDown);
      expect(untilHit(sim).single, isA<PaneBroken>());
    });

    test('once broken, what remains breaks at the first hit', () {
      final sim = wellOf([cross(type: 'thick')], [_thick6])..step();
      final pane = inside(sim).livePanes.single
        ..hitsLeft = 0
        ..release(0);
      ballAt(sim, pane, 1.8, 0, vDepth: 30);
      expect((untilHit(sim).single as PaneBroken).releasedShards, [2]);
    });

    test('two balls of one throw count as two hits', () {
      final sim = wellOf([cross(type: 'thick')], [_thick6])..step();
      inside(sim).streakLevel = 1;
      throwNow(sim, straightDown);
      final events = untilHit(sim);
      expect(events.first, isA<PaneCracked>());
      expect(events.last, isA<PaneBroken>());
      expect(events, hasLength(2));
    });
  });

  group('hole in a broken pane', () {
    test('lets a ball through without a hit or a loss of speed', () {
      final sim = wellOf([cross()], [_flat6])..step();
      inside(sim).livePanes.single.release(0);
      throwNow(sim, straightDown);
      final ball = inside(sim).balls.first;
      final before = _speed(ball);
      while (sim.state.phase == RunPhase.playing && ball.depth < 8) {
        expect(sim.step(), isEmpty);
      }
      expect(_speed(ball), before);
    });

    test('the other balls of a throw follow through the first hole', () {
      final sim = wellOf([cross()], [_flat6])..step();
      inside(sim).streakLevel = 3;
      throwNow(sim, straightDown);
      expect(untilHit(sim), hasLength(1));
      for (var n = 0; n < 20; n++) {
        expect(sim.step(), isEmpty);
      }
      expect(liveBalls(sim).every((ball) => ball.depth > 6.5), isTrue);
    });

    test('a ball that clips its edge breaks that shard, at the edge', () {
      final sim = wellOf([cross()], [_flat6])..step();
      final pane = inside(sim).livePanes.single..release(0);
      // The +x piece starts at x = 1, and the ball reaches 0.15 m.
      ballAt(sim, pane, 0.9, 0.2, vDepth: 30);
      final event = untilHit(sim).single as PaneBroken;
      expect(event.releasedShards, contains(2));
      final (x, z) = inShaft(pane, 1, 0.2);
      expect(event.x, closeTo(x, _tiny));
      expect(event.z, closeTo(z, _tiny));
    });

    test('a ball that just misses its edge passes', () {
      final sim = wellOf([cross()], [_flat6])..step();
      final pane = inside(sim).livePanes.single..release(0);
      final ball = ballAt(sim, pane, 0.849, 0.2, vDepth: 30);
      while (sim.state.phase == RunPhase.playing && ball.depth < 8) {
        expect(sim.step(), isEmpty);
      }
    });

    test('a ball inside it hits the side of the glass', () {
      final sim = wellOf([cross()], [_flat6])..step();
      final pane = inside(sim).livePanes.single..release(0);
      final ball = ballAt(sim, pane, 0, 0, above: 0, vx: 20);
      final event = untilHit(sim).single as PaneBroken;
      expect(event.releasedShards, contains(2));
      expect(_speed(ball), closeTo(12, _tiny));
    });

    test('the nearer of two shards in one step is hit first', () {
      final glass = layout([
        shardJson(0, box(-1, -1, 0.5, 1), neighbours: [1]),
        shardJson(1, box(0.5, -1, 0.6, 1), neighbours: [0, 2]),
        shardJson(2, box(0.6, -1, 2, 1), neighbours: [1], touchesRim: true),
      ]);
      final sim = wellOf([glass], [_flat6])..step();
      final pane = inside(sim).livePanes.single..release(0);
      ballAt(sim, pane, 0, 0, above: 0, vx: 60);
      final event = untilHit(sim).single as PaneBroken;
      final (x, z) = inShaft(pane, 0.5, 0);
      expect(event.x, closeTo(x, _tiny));
      expect(event.z, closeTo(z, _tiny));
    });
  });

  group('sweep against a shard', () {
    for (final pattern in flatPatterns) {
      test('pattern $pattern agrees with small steps', () {
        final glass = ShardLayout.parse(flatShardText(pattern));
        final check = ShardGeometry.load(pattern);
        final random = SeededRandom(41);
        double between(double low, double high) =>
            low + random.nextDouble() * (high - low);
        final half = glass.thickness / 2;
        const seconds = 1 / 60;
        var hits = 0;
        for (var i = 0; i < 6000; i++) {
          final id = random.nextInt(glass.count);
          final (x, z) = (between(-2, 2), between(-2, 2));
          final depth = between(-0.4, 0.4);
          final (vx, vz) = (between(-30, 30), between(-30, 30));
          final vDepth = between(-30, 40);
          double distance(double t) {
            final across = check.distance(id, x + vx * t, z + vz * t, 0);
            final down = math.max(0, (depth + vDepth * t).abs() - half);
            return math.sqrt(across * across + down * down);
          }

          if (distance(0) <= radius) continue;
          final time = timeToShard(
            outline: glass.outlineOf(id),
            x: x,
            depth: depth,
            z: z,
            vx: vx,
            vDepth: vDepth,
            vz: vz,
            halfThickness: half,
            reach: radius,
            seconds: seconds,
          );
          var nearest = double.infinity;
          for (var k = 0; k <= 200; k++) {
            final t = seconds * k / 200;
            if (t < time) nearest = math.min(nearest, distance(t));
          }
          expect(nearest, greaterThan(radius - _tiny), reason: 'path $i');
          if (time != noContact) {
            hits++;
            expect(distance(time), closeTo(radius, _tiny));
          }
        }
        expect(hits, greaterThan(50));
      });
    }

    test('a ball already touching is met only when it moves in', () {
      final outline = cross().outlineOf(0);
      double time({
        double x = 0,
        double depth = 0,
        double vx = 0,
        double v = 0,
      }) => timeToShard(
        outline: outline,
        x: x,
        depth: depth,
        z: 0,
        vx: vx,
        vDepth: v,
        vz: 0,
        halfThickness: 0.025,
        reach: 0.15,
        seconds: 1,
      );
      expect(time(depth: -0.17, v: 1), 0);
      expect(time(depth: -0.17, v: -1), noContact);
      expect(time(x: 1.1, vx: -1), 0);
      expect(time(x: 1.1, vx: 1), noContact);
      // The middle of the ball is in the glass.
      expect(time(depth: -0.01, v: 1), 0);
      expect(time(depth: -0.01, v: -1), noContact);
      expect(time(depth: 0.01, v: -1), 0);
      expect(time(depth: 0.01, v: 1), noContact);
    });
  });

  test('random throws at real glass never leave a ball in a shard', () {
    var broken = 0;
    for (final pattern in flatPatterns) {
      final check = ShardGeometry.load(pattern);
      final random = SeededRandom(51);
      double across() => random.nextDouble() * 3 - 1.5;
      for (var run = 0; run < 25; run++) {
        final sim = wellOf(
          [ShardLayout.parse(flatShardText(pattern))],
          [
            for (final depth in [6.0, 6.3, 9.0])
              PanePlacement(type: PaneType.flat, depth: depth),
          ],
          rules: balance,
          seed: run,
        );
        final fallen = {for (final pane in sim.state.panes) pane.id: <int>{}};
        for (var n = 0; n < 80; n++) {
          inside(sim).streakLevel = run % 4;
          if (n % 9 == 0) {
            sim.throwBall(Aim(x: across(), depth: 4, z: across()));
          }
          for (final event in sim.step().whereType<PaneBroken>()) {
            broken++;
            final pane = sim.state.panes.firstWhere(
              (pane) => pane.id == event.paneId,
            );
            final before = fallen[pane.id]!;
            expect(
              event.releasedShards,
              check.released(
                event.x,
                event.z,
                pane.angle,
                physics.breakRadius,
                already: before,
              ),
            );
            before.addAll(event.releasedShards);
          }
          for (final ball in liveBalls(sim)) {
            for (final pane in sim.state.panes) {
              final down = math.max(0, (ball.depth - pane.depth).abs() - 0.025);
              if (down >= radius) continue;
              for (var id = 0; id < check.count; id++) {
                if (pane.isReleased(id)) continue;
                final aside = check.distance(id, ball.x, ball.z, pane.angle);
                expect(
                  math.sqrt(aside * aside + down * down),
                  greaterThan(radius - 1e-6),
                );
              }
            }
          }
        }
      }
    }
    expect(broken, greaterThan(100));
  });

  group('break pattern', () {
    final four = [for (var p = 1; p <= 4; p++) cross(pattern: p)];
    final panes = [
      for (var i = 0; i < 400; i++)
        PanePlacement(type: PaneType.flat, depth: 1 + i * 0.25),
    ];

    test('is one of the four, evenly, with any turn', () {
      final state = wellOf(four, panes).state;
      for (var pattern = 1; pattern <= 4; pattern++) {
        expect(
          state.panes.where((pane) => pane.pattern == pattern).length,
          inInclusiveRange(70, 130),
        );
      }
      for (var part = 0; part < 4; part++) {
        expect(
          state.panes.where((pane) => pane.angle ~/ (math.pi / 2) == part),
          hasLength(inInclusiveRange(70, 130)),
        );
      }
    });

    test('follows from the seed, not from the order of the lists', () {
      List<(double, int, double)> looks(
        int seed,
        Iterable<ShardLayout> glass,
        Iterable<PanePlacement> panes,
      ) => [
        for (final pane in wellOf(glass, panes, seed: seed).state.panes)
          (pane.depth, pane.pattern, pane.angle),
      ];
      final first = looks(7, four, panes);
      expect(looks(7, four, panes), first);
      expect(looks(7, four.reversed, panes.reversed), first);
      expect(looks(8, four, panes), isNot(first));
    });

    test('is used for the hit', () {
      // Pattern 2 is a row, which breaks differently.
      final sims = [
        for (var seed = 0; seed < 20; seed++)
          wellOf([cross(), row(pattern: 2)], [_flat6], seed: seed)..step(),
      ];
      final seen = <int>{};
      for (final sim in sims) {
        final pane = sim.state.panes.single;
        ballAt(sim, pane, 0.05, 0, vDepth: 30);
        seen.add(pane.pattern);
        expect(
          (untilHit(sim).single as PaneBroken).releasedShards,
          pane.pattern == 1 ? [0] : [1, 2, 3],
        );
      }
      expect(seen, {1, 2});
    });

    test('turns as PaneState.angle says', () {
      for (var seed = 0; seed < 20; seed++) {
        final sim = wellOf([cross()], [_flat6], seed: seed)..step();
        final pane = sim.state.panes.single;
        // Well inside the +x piece, away from every other one.
        ballAt(sim, pane, 1.95, 0, vDepth: 30);
        final event = untilHit(sim).single as PaneBroken;
        expect(event.releasedShards, [2]);
        final (x, z) = inShaft(pane, 1.95, 0);
        expect(event.x, closeTo(x, _tiny));
        expect(event.z, closeTo(z, _tiny));
      }
    });

    test('glass of a type without a shard file is refused', () {
      expect(() => wellOf([cross()], [_thick6]), throwsArgumentError);
    });

    test('two shard files for the same type and pattern are refused', () {
      expect(() => wellOf([cross(), row()], []), throwsArgumentError);
      wellOf([cross(), cross(type: 'thick'), row(pattern: 2)], []);
    });

    test('glass made for another shaft is refused', () {
      final wide = balanceWith(physics: {'shaftRadius': 3.1});
      expect(() => wellOf([cross()], [], rules: wide), throwsArgumentError);
    });
  });

  group("camera's gap", () {
    MutablePane paneOf(ShardLayout glass, {int seed = 1}) =>
        inside(wellOf([glass], [_flat6], seed: seed)).livePanes.single;

    test('a whole pane blocks the camera', () {
      expect(paneOf(cross()).blocks(0, 0, physics.cameraRadius), isTrue);
    });

    test('is clear only if no shard touches the 0.6 m circle', () {
      expect(physics.cameraRadius, 0.6);
      for (final (edge, blocked) in [
        (0.59, true),
        (0.6, true),
        (0.6001, false),
      ]) {
        final glass = layout([
          shardJson(0, box(-1, -1, edge, 1), neighbours: [1]),
          shardJson(1, box(edge, -1, 2, 1), neighbours: [0], touchesRim: true),
        ]);
        for (var seed = 0; seed < 50; seed++) {
          final pane = paneOf(glass, seed: seed)..release(0);
          expect(pane.blocks(0, 0, 0.6), blocked, reason: '$edge, seed $seed');
        }
      }
    });

    test('a corner inside the circle blocks it, one outside does not', () {
      for (final (corner, blocked) in [(0.42, true), (0.43, false)]) {
        // The corner is 0.594 or 0.608 m away. Its lines are nearer.
        final glass = layout([
          shardJson(0, box(corner, corner, 2, 2), touchesRim: true),
        ]);
        expect(paneOf(glass).blocks(0, 0, 0.6), blocked);
      }
    });

    test('rounding in the turn does not decide an exact touch', () {
      // The +x piece ends at x = 2, exactly 0.75 m from x = 2.75. The turn
      // moves that by some 1e-16 m, either way.
      for (var seed = 0; seed < 100; seed++) {
        final pane = paneOf(cross(), seed: seed);
        [0, 1, 3, 4].forEach(pane.release);
        final (x, z) = inShaft(pane, 2.75, 0);
        expect(pane.blocks(x, z, 0.75), isTrue, reason: 'seed $seed');
        expect(pane.blocks(x, z, 0.75 - 1e-6), isFalse, reason: 'seed $seed');
      }
    });

    test('can be asked for any point, turned with the pane', () {
      for (var seed = 0; seed < 20; seed++) {
        final pane = paneOf(row(), seed: seed);
        final (x, z) = inShaft(pane, 1.9, 0);
        pane.release(3);
        expect(pane.blocks(x, z, 0.89), isFalse);
        expect(pane.blocks(x, z, 0.91), isTrue);
      }
    });

    test('real glass is clear after a centre hit', () {
      for (final glass in real) {
        final sim = wellOf([glass], [_flat6])..step();
        throwNow(sim, straightDown);
        untilHit(sim);
        expect(inside(sim).livePanes.single.blocks(0, 0, 0.6), isFalse);
      }
    });

    test('a hit 0.5 m off centre can leave glass in the way', () {
      // As the rules say. Open for gate 2 in docs/decisions.md.
      var blocked = 0;
      for (var turn = 0; turn < 36; turn++) {
        final angle = turn * math.pi / 18;
        final sim = wellOf([real.first], [_flat6])..step();
        final pane = inside(sim).livePanes.single;
        ballAt(
          sim,
          pane,
          0.5 * math.cos(angle),
          0.5 * math.sin(angle),
          vDepth: 30,
        );
        untilHit(sim);
        if (pane.blocks(0, 0, 0.6)) blocked++;
      }
      expect(blocked, inExclusiveRange(0, 36));
    });
  });
}
