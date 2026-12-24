import 'dart:math' as math;

import 'package:smashwell_core/smashwell_core.dart';
import 'package:smashwell_core/src/sim/game_state.dart';
import 'package:test/test.dart';

import 'support/balance_file.dart';
import 'support/shard_geometry.dart';
import 'support/well.dart';

const _turns = 24;

/// Metres by which the opening in the shard files, which has straight sides,
/// may differ from its circle, as in docs/assets.md.
const _sideSlack = 0.04;

double _turn(int i) => i * 2 * math.pi / _turns;

void main() {
  final balance = Balance.parse(balanceText());
  final physics = balance.physics;
  final ballRadius = physics.ballRadius;
  final distance = balance.gapDistance * physics.shaftRadius;
  final openingRadius = balance.gapSize * physics.shaftRadius;
  final floating = balanceWith(physics: {'ballGravity': 0});
  final flat = [
    for (final pattern in flatPatterns)
      ShardLayout.parse(flatShardText(pattern)),
  ];
  final gaps = [
    for (final pattern in gapPatterns) ShardLayout.parse(gapShardText(pattern)),
  ];

  /// A pane at [depth] with its opening in the direction of [angle].
  PanePlacement gapAt(double depth, double angle) => PanePlacement.gap(
    depth: depth,
    gapX: distance * math.cos(angle),
    gapZ: distance * math.sin(angle),
  );

  WellGameSim wellOf(
    Iterable<PanePlacement> panes, {
    Iterable<GemPlacement> gems = const [],
    Iterable<ShardLayout>? glass,
    Balance? rules,
    int seed = 1,
  }) => WellGameSim(
    rules ?? floating,
    seed: seed,
    glass: glass ?? [...flat, ...gaps],
    rooms: oneRoom(rules ?? floating, panes: panes, gems: gems),
  );

  /// Puts the only ball 0.5 m above the first pane, falling straight down.
  MutableBall dropAt(WellGameSim sim, double x, double z) {
    sim.step();
    throwNow(sim, straightDown);
    return inside(sim).balls.firstWhere((ball) => ball.active)
      ..x = x
      ..z = z
      ..depth = sim.state.panes.first.depth - 0.5
      ..velocityX = 0
      ..velocityZ = 0
      ..velocityDepth = 30;
  }

  List<GameEvent> steps(GameSim sim, int count) => [
    for (var i = 0; i < count; i++) ...sim.step(),
  ];

  test('the real gap files load as gap glass', () {
    for (final pattern in gapPatterns) {
      final glass = gaps[pattern - 1];
      expect(glass.type, PaneType.gap);
      expect(glass.pattern, pattern);
      expect(glass.radius, physics.shaftRadius);
      expect(glass.count, ShardGeometry.loadGap(pattern).count);
    }
  });

  test('the opening in the files is the one in the balance', () {
    for (final pattern in gapPatterns) {
      final glass = ShardGeometry.loadGap(pattern);
      expect(
        glass.toGlass(distance, 0, 0),
        inInclusiveRange(openingRadius - _sideSlack, openingRadius),
      );
      // Just outside it there is glass in every direction.
      for (var i = 0; i < _turns; i++) {
        final reach = openingRadius + _sideSlack;
        expect(
          glass.toGlass(
            distance + reach * math.cos(_turn(i)),
            reach * math.sin(_turn(i)),
            0,
          ),
          0,
          reason: 'pattern $pattern, turn $i',
        );
      }
    }
  });

  group('the opening of a gap pane is at gapX, gapZ', () {
    test('in all four quadrants and on the axes', () {
      for (final (x, z, angle) in [
        (1.0, 0.0, 0.0),
        (0.6, 0.8, math.atan(4 / 3)),
        (0.0, 1.0, math.pi / 2),
        (-0.6, 0.8, math.pi - math.atan(4 / 3)),
        (-1.0, 0.0, math.pi),
        (-0.6, -0.8, math.pi + math.atan(4 / 3)),
        (0.0, -1.0, 3 * math.pi / 2),
        (0.6, -0.8, 2 * math.pi - math.atan(4 / 3)),
      ]) {
        final gapX = x * distance;
        final gapZ = z * distance;
        final sim = wellOf([
          PanePlacement.gap(depth: 6, gapX: gapX, gapZ: gapZ),
        ]);
        final pane = inside(sim).livePanes.single;
        expect(pane.angle, closeTo(angle, 1e-9), reason: '$x $z');
        // Where PaneState.angle puts the opening, at +x in the file.
        expect(distance * math.cos(pane.angle), closeTo(gapX, 1e-9));
        expect(distance * math.sin(pane.angle), closeTo(gapZ, 1e-9));
        expect(
          pane.blocks(gapX, gapZ, openingRadius - _sideSlack - 1e-3),
          isFalse,
        );
        expect(pane.blocks(gapX, gapZ, openingRadius + 1e-3), isTrue);
        expect(pane.blocks(-gapX, -gapZ, 1e-3), isTrue);
      }
    });

    test('whatever the seed, which chooses only the pattern', () {
      final patterns = <int>{};
      for (var seed = 0; seed < 60; seed++) {
        final pane = wellOf([gapAt(6, 2)], seed: seed).state.panes.single;
        expect(pane.angle, closeTo(2, 1e-9));
        patterns.add(pane.pattern);
      }
      expect(patterns, {1, 2, 3, 4});
    });
  });

  group('a gap pane in a room is refused', () {
    void refused(PanePlacement pane) =>
        expect(() => wellOf([pane]), throwsArgumentError);

    test('if its opening is not 0.55 from the axis, within 0.01', () {
      PanePlacement at(double share) => PanePlacement.gap(
        depth: 6,
        gapX: 0,
        gapZ: -share * physics.shaftRadius,
      );
      for (final share in [0.0, 0.3, 0.539, 0.561, 1.0, double.nan]) {
        refused(at(share));
      }
      for (final share in [0.54, 0.55, 0.56]) {
        wellOf([at(share)]);
      }
    });

    test('if it does not say where its opening is', () {
      refused(const PanePlacement(type: PaneType.gap, depth: 6));
    });

    test('if there is no shard file for it', () {
      expect(() => wellOf([gapAt(6, 0)], glass: flat), throwsArgumentError);
    });
  });

  group('a ball flies through the opening', () {
    test('in every direction and pattern, without slowing', () {
      for (final glass in gaps) {
        for (var i = 0; i < _turns; i++) {
          final pane = gapAt(10, _turn(i));
          final sim = wellOf([pane], glass: [glass])..step();
          final ahead = pane.depth - sim.state.cameraDepth;
          throwNow(
            sim,
            Aim(x: pane.gapX / ahead, depth: 1, z: pane.gapZ / ahead),
          );
          final ball = inside(sim).balls.firstWhere((ball) => ball.active);
          final speed = ball.velocityDepth;
          final events = <GameEvent>[];
          while (ball.active && ball.depth < pane.depth + 1) {
            events.addAll(sim.step());
          }
          expect(ball.active, isTrue);
          expect(events, isEmpty, reason: 'turn $i');
          expect(ball.velocityDepth, speed);
          expect(sim.state.panes.single.isWhole, isTrue);
          expect(sim.state.panes.single.hitsLeft, 1);
        }
      }
    });

    test('from below as well', () {
      final sim = wellOf([gapAt(6, 1)]);
      final ball = dropAt(sim, distance * math.cos(1), distance * math.sin(1))
        ..depth = 6.5
        ..velocityDepth = -30;
      expect(steps(sim, 2), isEmpty);
      expect(ball.depth, lessThan(6));
    });

    test('only if the whole ball fits, else its edge breaks the pane', () {
      var passed = 0;
      var hit = 0;
      for (final pattern in gapPatterns) {
        final shape = ShardGeometry.loadGap(pattern);
        for (var i = 0; i < _turns; i++) {
          for (final fromMiddle in [0.0, 0.5, 0.71, 0.73, 0.75, 0.77, 0.85]) {
            const angle = 2.5;
            final x =
                distance * math.cos(angle) + fromMiddle * math.cos(_turn(i));
            final z =
                distance * math.sin(angle) + fromMiddle * math.sin(_turn(i));
            final sim = wellOf([gapAt(6, angle)], glass: [gaps[pattern - 1]]);
            dropAt(sim, x, z);
            final events = steps(sim, 3);
            final fits = shape.toGlass(x, z, angle) > ballRadius;
            final reason = 'pattern $pattern, turn $i, $fromMiddle m';
            expect(events.isEmpty, fits, reason: reason);
            if (fromMiddle <= 0.71) expect(fits, isTrue, reason: reason);
            if (fromMiddle >= 0.77) expect(fits, isFalse, reason: reason);
            if (fits) {
              passed++;
              continue;
            }
            hit++;
            final event = events.single as PaneBroken;
            expect(event.cause, BreakCause.ball);
            // The glass is hit where the ball touches it, not at its middle.
            expect(shape.toGlass(event.x, event.z, angle), closeTo(0, 1e-9));
            final dx = event.x - x;
            final dz = event.z - z;
            expect(
              math.sqrt(dx * dx + dz * dz),
              closeTo(shape.toGlass(x, z, angle), 1e-9),
            );
          }
        }
      }
      expect(passed, greaterThan(200));
      expect(hit, greaterThan(200));
    });

    test('and can hit a gem below it', () {
      final pane = gapAt(10, 4);
      final sim = wellOf(
        [pane],
        gems: [
          GemPlacement(
            kind: GemKind.jade,
            x: pane.gapX,
            depth: 11,
            z: pane.gapZ,
          ),
        ],
      )..step();
      throwNow(sim, Aim(x: pane.gapX / 10, depth: 1, z: pane.gapZ / 10));
      final events = steps(sim, 40);
      expect((events.single as GemBroken).kind, GemKind.jade);
      expect(sim.state.streak, 1);
      expect(sim.state.panes.single.isWhole, isTrue);
    });

    test('and can break a pane below it', () {
      final first = gapAt(10, 4);
      for (final below in [
        const PanePlacement(type: PaneType.flat, depth: 11),
        // Its opening is on the other side.
        gapAt(11, 4 + math.pi),
      ]) {
        final sim = wellOf([first, below])..step();
        throwNow(sim, Aim(x: first.gapX / 10, depth: 1, z: first.gapZ / 10));
        final event = steps(sim, 40).single as PaneBroken;
        expect(event.type, below.type);
        expect(event.depth, 11);
        expect(sim.state.panes.first.isWhole, isTrue);
      }
    });
  });

  group('elsewhere a gap pane breaks like a flat one:', () {
    test('at the first hit, 0.9 m around it, and the ball is slowed', () {
      var hits = 0;
      for (final pattern in gapPatterns) {
        final shape = ShardGeometry.loadGap(pattern);
        const angle = 0.7;
        for (var i = 0; i < _turns; i++) {
          for (final out in [0.0, 1.0, 2.0, 2.8]) {
            final x = out * math.cos(_turn(i));
            final z = out * math.sin(_turn(i));
            // The edge has its own test.
            if (shape.toGlass(x, z, angle) > 0) continue;
            hits++;
            final sim = wellOf([gapAt(6, angle)], glass: [gaps[pattern - 1]]);
            final ball = dropAt(sim, x, z);
            final event = steps(sim, 1).single as PaneBroken;
            final pane = sim.state.panes.single;
            expect(event.type, PaneType.gap);
            expect(event.paneId, pane.id);
            expect(event.x, closeTo(x, 1e-9));
            expect(event.z, closeTo(z, 1e-9));
            expect(
              event.releasedShards.toSet(),
              shape.released(x, z, angle, physics.breakRadius),
              reason: 'pattern $pattern, turn $i, $out m',
            );
            expect(pane.hitsLeft, 0);
            expect(ball.velocityDepth, closeTo(30 * 0.6, 1e-9));
          }
        }
      }
      expect(hits, greaterThan(200));
    });

    test('a centre hit clears the way of the camera in every pattern', () {
      for (final glass in gaps) {
        for (var i = 0; i < _turns; i++) {
          final sim = wellOf(
            [gapAt(6, _turn(i))],
            glass: [glass],
            rules: balance,
          )..step();
          throwNow(sim, straightDown);
          final events = steps(sim, 200);
          expect((events.single as PaneBroken).cause, BreakCause.ball);
          expect(sim.state.cameraDepth, greaterThan(6));
          expect(sim.state.ballCount, 29);
        }
      }
    });

    test('what is left can be hit again, and the opening stays open', () {
      final sim = wellOf([gapAt(6, 0)], glass: [gaps.first]);
      dropAt(sim, -2.8, 0);
      expect(steps(sim, 1), hasLength(1));
      dropAt(sim, distance, 0);
      expect(steps(sim, 2), isEmpty);
      expect(sim.state.panes.single.isWhole, isFalse);
      dropAt(sim, 0, 0);
      expect(steps(sim, 1).single, isA<PaneBroken>());
    });
  });

  group('the camera does not fit through the opening:', () {
    test('an unbroken gap pane is a crash in every direction', () {
      for (final glass in gaps) {
        for (var i = 0; i < _turns; i++) {
          final sim = wellOf([gapAt(6, _turn(i))], glass: [glass]);
          final events = steps(sim, 100);
          final crash = events.whereType<Crashed>().single;
          expect(crash.type, PaneType.gap);
          expect(crash.ballsLost, balance.crashCost);
          final broken = events.whereType<PaneBroken>().single;
          expect(broken.cause, BreakCause.crash);
          expect(broken.releasedShards, hasLength(glass.count));
        }
      }
    });

    test('a ball through the opening does not prevent the crash', () {
      final pane = gapAt(6, 5);
      final sim = wellOf([pane])..step();
      throwNow(sim, Aim(x: pane.gapX / 6, depth: 1, z: pane.gapZ / 6));
      expect(steps(sim, 100).whereType<Crashed>(), hasLength(1));
    });
  });

  group('the same seed gives the same run', () {
    test('with gap panes', () {
      (List<GameEvent>, List<(int, double)>) play(int seed) {
        final sim = wellOf(
          [for (var i = 0; i < 10; i++) gapAt(6.0 + i * 8, i * 1.3)],
          rules: balance,
          seed: seed,
        );
        final looks = [
          for (final pane in sim.state.panes) (pane.pattern, pane.angle),
        ];
        final random = SeededRandom(9);
        final events = <GameEvent>[];
        for (var i = 0; i < 1500; i++) {
          if (i % 20 == 0) {
            sim.throwBall(
              Aim(
                x: random.nextDouble() * 0.4 - 0.2,
                depth: 1,
                z: random.nextDouble() * 0.4 - 0.2,
              ),
            );
          }
          events.addAll(sim.step());
        }
        return (events, looks);
      }

      final (events, looks) = play(3);
      expect(events.whereType<PaneBroken>(), isNotEmpty);
      final (again, looksAgain) = play(3);
      expect(again, events);
      expect(looksAgain, looks);
      expect(play(4).$2, isNot(looks));
    });

    test('and flat panes look as they did before gap panes existed', () {
      List<(int, double)> looks({int? gap}) => [
        for (final pane in WellGameSim(
          balance,
          seed: 21,
          glass: [...gaps, ...flat],
          rooms: (_) => RoomPlan(
            world: 1,
            depth: 20,
            speed: 4,
            panes: [
              for (var i = 0; i < 3; i++)
                if (i == gap)
                  gapAt(5.0 + i * 5, 1)
                else
                  PanePlacement(type: PaneType.flat, depth: 5.0 + i * 5),
            ],
          ),
        ).state.panes.take(6))
          (pane.pattern, pane.angle),
      ];
      // Written down before gap panes were added.
      const before = [
        (2, 2.4159818103799258),
        (3, 1.0687090232662306),
        (4, 6.091418161182506),
        (1, 4.32301012292949),
        (4, 3.377854395913979),
        (1, 3.2585597083199747),
      ];
      expect(looks(), before);
      // A gap pane does not change the look of the panes around it.
      final mixed = looks(gap: 1);
      for (final i in [0, 2, 3, 5]) {
        expect(mixed[i], before[i], reason: 'pane $i');
      }
    });
  });
}
