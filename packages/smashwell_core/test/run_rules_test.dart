import 'dart:math' as math;

import 'package:smashwell_core/smashwell_core.dart';
import 'package:test/test.dart';

import 'support/balance_file.dart';
import 'support/glass.dart';
import 'support/shard_geometry.dart';
import 'support/well.dart';

/// Where the camera is after a number of steps, in rooms of world 1. Each is
/// 120 m deep and lasts 1,800 steps.
double _depthAt(int step) => step ~/ 1800 * 120 + step % 1800 * 120 / 1800;

GemPlacement _gem(
  double depth, {
  GemKind kind = GemKind.amber,
  double x = 0,
  double z = 0,
}) => GemPlacement(kind: kind, x: x, depth: depth, z: z);

PanePlacement _pane(double depth) =>
    PanePlacement(type: PaneType.flat, depth: depth);

const _all = [0, 1, 2, 3, 4];

void main() {
  final balance = Balance.parse(balanceText());
  final floating = balanceWith(physics: {'ballGravity': 0});

  WellGameSim runWith({
    Balance? rules,
    Iterable<PanePlacement> panes = const [],
    Iterable<GemPlacement> gems = const [],
    ShardLayout? glass,
  }) => WellGameSim(
    rules ?? balance,
    seed: 1,
    glass: [glass ?? cross()],
    rooms: oneRoom(rules ?? balance, panes: panes, gems: gems),
  );

  Balance startingWith(int balls) => balanceWith(top: {'startBalls': balls});

  /// Steps until the state has taken [step] steps and returns the last events.
  List<GameEvent> stepTo(GameSim sim, int step) {
    var events = const <GameEvent>[];
    while (sim.state.phase == RunPhase.playing && sim.state.step < step) {
      events = sim.step();
    }
    return events;
  }

  /// The events of the next step that has any.
  List<GameEvent> nextEvents(GameSim sim) {
    for (var n = 0; n < 60; n++) {
      final events = sim.step();
      if (events.isNotEmpty) return events;
    }
    fail('nothing happened for a second');
  }

  /// All events until the run ends.
  List<GameEvent> playOut(GameSim sim) {
    final events = <GameEvent>[];
    for (var n = 0; n < 5000; n++) {
      events.addAll(sim.step());
      if (sim.state.phase == RunPhase.ended) return events;
    }
    fail('the run did not end');
  }

  group('event table: gem', () {
    for (final (kind, balls) in [
      (GemKind.amber, 3),
      (GemKind.jade, 6),
      (GemKind.star, 12),
    ]) {
      test('${kind.name} gives $balls balls', () {
        final sim = runWith(gems: [_gem(6, kind: kind, x: 0.2, z: -0.1)])
          ..step();
        throwNow(sim, straightDown);
        final id = sim.state.gems.single.id;
        expect(nextEvents(sim), [
          GemBroken(
            gemId: id,
            kind: kind,
            ballsGained: balls,
            ballsLeft: 29 + balls,
            streak: 1,
            x: 0.2,
            depth: 6,
            z: -0.1,
          ),
        ]);
        expect(sim.state.ballCount, 29 + balls);
        expect(sim.state.streak, 1);
      });
    }

    test('the gain comes from the balance', () {
      final rules = balanceWith(
        top: {
          'gems': {'amber': 5, 'jade': 6, 'star': 12},
        },
      );
      final sim = runWith(rules: rules, gems: [_gem(6)])..step();
      throwNow(sim, straightDown);
      stepTo(sim, 20);
      expect(sim.state.ballCount, 34);
    });

    test('a broken gem stays listed for its event, then leaves', () {
      final sim = runWith(gems: [_gem(6), _gem(5, x: 2)])..step();
      throwNow(sim, straightDown);
      GemBroken? broken;
      for (var n = 0; n < 40 && broken == null; n++) {
        broken = sim.step().whereType<GemBroken>().firstOrNull;
      }
      final gem = sim.state.gems.firstWhere((g) => g.id == broken!.gemId);
      expect(gem.isBroken, isTrue);
      sim.step();
      expect(sim.state.gems.map((gem) => gem.depth), [5]);
    });

    test('a ball that breaks a gem keeps 60% of its speed and flies on', () {
      final sim = runWith(rules: floating, panes: [_pane(8)], gems: [_gem(6)])
        ..step();
      throwNow(sim, straightDown);
      final ball = inside(sim).balls.first;
      final before = ball.velocityDepth;
      expect(nextEvents(sim).single, isA<GemBroken>());
      expect(ball.velocityDepth, closeTo(before * 0.6, 1e-9));
      expect((ball.velocityX, ball.velocityZ), (0, 0));
      final later = [for (var n = 0; n < 20; n++) ...sim.step()];
      expect(later.single, isA<PaneBroken>());
    });
  });

  group('event table: crash', () {
    test('costs 8 balls and resets the streak to 0', () {
      final sim = runWith(panes: [_pane(6)]);
      inside(sim)
        ..streak = 9
        ..streakLevel = 1;
      expect(stepTo(sim, 89), isEmpty);
      final id = sim.state.panes.single.id;
      expect(sim.step(), [
        Crashed(paneId: id, type: PaneType.flat, ballsLost: 8, ballsLeft: 22),
        PaneBroken(
          paneId: id,
          type: PaneType.flat,
          cause: BreakCause.crash,
          releasedShards: _all,
          x: 0,
          depth: 6,
          z: 0,
        ),
        const StreakLevelChanged(level: 0, ballsPerThrow: 1),
      ]);
      expect(sim.state.ballCount, 22);
      expect(sim.state.streak, 0);
      expect(sim.state.ballsPerThrow, 1);
    });

    test('costs what the balance says', () {
      final sim = runWith(
        rules: balanceWith(top: {'crashCost': 5}),
        panes: [_pane(6)],
      );
      expect((stepTo(sim, 90).first as Crashed).ballsLost, 5);
      expect(sim.state.ballCount, 25);
    });

    test('does not happen through a clear gap', () {
      final sim = runWith(panes: [_pane(6)])..step();
      throwNow(sim, straightDown);
      final events = [for (var n = 0; n < 200; n++) ...sim.step()];
      expect((events.single as PaneBroken).cause, BreakCause.ball);
      expect(sim.state.ballCount, 29);
      expect(sim.state.cameraDepth, greaterThan(6));
    });

    for (final (cameraRadius, edge, crashes) in [
      (0.6, 0.599, true),
      (0.6, 0.601, false),
      // The size comes from the balance.
      (0.4, 0.399, true),
      (0.4, 0.401, false),
      (0.8, 0.799, true),
      (0.8, 0.801, false),
    ]) {
      test('glass left from $edge m on ${crashes ? 'is' : 'is not'} a crash '
          'for a camera of $cameraRadius m', () {
        final sim = runWith(
          rules: balanceWith(physics: {'cameraRadius': cameraRadius}),
          panes: [_pane(6)],
          glass: layout([
            shardJson(0, box(-1, -1, edge, 1), neighbours: [1]),
            shardJson(
              1,
              box(edge, -1, 2, 1),
              neighbours: [0],
              touchesRim: true,
            ),
          ]),
        );
        inside(sim).livePanes.single.release(0);
        expect(stepTo(sim, 90).whereType<Crashed>().length, crashes ? 1 : 0);
        expect(sim.state.ballCount, crashes ? 22 : 30);
      });
    }

    test('drops only the glass that is left', () {
      final sim = runWith(panes: [_pane(6)]);
      // The middle piece stays.
      inside(sim).livePanes.single
        ..release(1)
        ..release(3);
      final events = stepTo(sim, 90);
      expect(events, hasLength(2));
      expect(events.first, isA<Crashed>());
      expect((events.last as PaneBroken).releasedShards, [0, 2, 4]);
    });
  });

  group('event table: gem missed', () {
    test('resets the streak to 0 when the camera reaches it', () {
      final sim = runWith(gems: [_gem(6, x: 1.5)]);
      inside(sim)
        ..streak = 17
        ..streakLevel = 2;
      expect(stepTo(sim, 89), isEmpty);
      final id = sim.state.gems.single.id;
      expect(sim.step(), [
        GemMissed(gemId: id, kind: GemKind.amber),
        const StreakLevelChanged(level: 0, ballsPerThrow: 1),
      ]);
      expect(sim.state.streak, 0);
      expect(sim.state.ballCount, 30);
    });

    test('below the first level, only the miss is sent', () {
      final sim = runWith(gems: [_gem(6, x: 1.5)]);
      inside(sim).streak = 5;
      expect(stepTo(sim, 90).single, isA<GemMissed>());
      expect(sim.state.streak, 0);
    });
  });

  test('event table: a streak of 8, 16 and 24 gives 2, 3 and 4 balls', () {
    final sim = runWith(gems: [for (var i = 0; i < 26; i++) _gem(6 + i * 4)]);
    var streak = 0;
    final levels = <(int, int, int)>[];
    final throws = <(int, int)>[];
    for (var n = 0; n < 1800 && streak < 26; n++) {
      if (liveBalls(sim).isEmpty) sim.throwBall(straightDown);
      final events = sim.step();
      for (final (i, event) in events.indexed) {
        switch (event) {
          case GemBroken():
            expect(event.streak, ++streak);
          case StreakLevelChanged():
            expect(events[i - 1], isA<GemBroken>());
            levels.add((streak, event.level, event.ballsPerThrow));
          case BallThrown():
            throws.add((streak, event.ballsInThrow));
            expect(event.cost, 1);
          default:
        }
      }
    }
    expect(levels, [(8, 1, 2), (16, 2, 3), (24, 3, 4)]);
    for (final (streak, balls) in throws) {
      expect(balls, 1 + streak ~/ 8, reason: 'streak $streak');
    }
    expect(throws.map((entry) => entry.$2).toSet(), containsAll([1, 2, 3]));
  });

  group('edge case: crash with fewer than 8 balls', () {
    test('the count stops at 0', () {
      for (final balls in [1, 7]) {
        final sim = runWith(rules: startingWith(balls), panes: [_pane(6)]);
        final crash = stepTo(sim, 90).first as Crashed;
        expect((crash.ballsLost, crash.ballsLeft), (balls, 0));
        expect(sim.state.ballCount, 0);
      }
    });
  });

  group('edge case: last ball is still flying', () {
    test('the run ends in the step in which its life ends', () {
      final sim = runWith(rules: startingWith(1))..step();
      throwNow(sim, straightDown);
      expect(sim.state.ballCount, 0);
      expect(stepTo(sim, 2 + 179), isEmpty);
      expect(sim.state.phase, RunPhase.playing);
      expect(sim.step(), [
        RunEnded(depth: _depthAt(182), world: 1, room: 1, steps: 182),
      ]);
      expect(sim.state.phase, RunPhase.ended);
      expect(liveBalls(sim), isEmpty);
    });

    test('the run ends when it leaves the view', () {
      final sim = newWell(startingWith(1), panes: [paneAt(3)])..step();
      throwNow(sim, straightDown);
      final ball = sim.state.balls.first;
      final events = playOut(sim);
      expect(events.first, isA<PaneCracked>());
      expect(events.last, isA<RunEnded>());
      expect(ball.active, isFalse);
      expect(sim.state.step, lessThan(182));
    });

    test('a gem hit refills the count and saves the run', () {
      final sim = runWith(rules: startingWith(1), gems: [_gem(20)])..step();
      throwNow(sim, straightDown);
      expect(sim.state.ballCount, 0);
      final events = <GameEvent>[for (var n = 0; n < 250; n++) ...sim.step()];
      expect(events.single, isA<GemBroken>());
      expect(sim.state.ballCount, 3);
      expect(sim.state.phase, RunPhase.playing);
      expect(throwNow(sim, straightDown), hasLength(1));
    });

    test('a crash to 0 waits for balls that still fly', () {
      final sim = runWith(rules: startingWith(5), panes: [_pane(6)]);
      stepTo(sim, 60);
      throwNow(sim, straightDown);
      // Already below the pane.
      inside(sim).balls.first.depth = 8;
      final events = stepTo(sim, 90);
      expect((events.first as Crashed).ballsLeft, 0);
      expect(sim.state.phase, RunPhase.playing);
      expect(playOut(sim).last, isA<RunEnded>());
    });
  });

  group('edge case: crash', () {
    test('the pane shatters and the fall continues', () {
      final sim = runWith(panes: [_pane(6)]);
      stepTo(sim, 90);
      final pane = sim.state.panes.single;
      expect(_all.every(pane.isReleased), isTrue);
      expect(pane.hitsLeft, 0);
      sim.step();
      expect(sim.state.cameraDepth, _depthAt(91));
      expect(sim.state.panes, isEmpty);
    });

    test('no second crash counts for 1 s, but its glass still shatters', () {
      final sim = runWith(panes: [_pane(6), _pane(_depthAt(149))]);
      expect(stepTo(sim, 90).first, isA<Crashed>());
      inside(sim)
        ..streak = 8
        ..streakLevel = 1;
      final event = stepTo(sim, 149).single as PaneBroken;
      expect(event.cause, BreakCause.crash);
      expect(event.releasedShards, _all);
      expect(sim.state.ballCount, 22);
      expect(sim.state.streak, 8);
    });

    test('a crash 1 s later counts again', () {
      final sim = runWith(panes: [_pane(6), _pane(_depthAt(150))]);
      stepTo(sim, 90);
      expect(stepTo(sim, 150).first, isA<Crashed>());
      expect(sim.state.ballCount, 14);
    });

    test('glass met in the grace time does not make it longer', () {
      final sim = runWith(
        panes: [_pane(6), _pane(_depthAt(120)), _pane(_depthAt(150))],
      );
      stepTo(sim, 90);
      expect(stepTo(sim, 120).single, isA<PaneBroken>());
      expect(stepTo(sim, 150).first, isA<Crashed>());
    });

    test('the grace time comes from the balance, and may be 0', () {
      final sim = runWith(
        rules: balanceWith(top: {'crashGraceSeconds': 0}),
        panes: [_pane(6), _pane(_depthAt(91))],
      );
      stepTo(sim, 90);
      expect(stepTo(sim, 91).first, isA<Crashed>());
      expect(sim.state.ballCount, 14);
    });
  });

  test('edge case: a missed gem leaves the view unbroken', () {
    final sim = runWith(gems: [_gem(6, x: 1.5)]);
    final missed = stepTo(sim, 90).single as GemMissed;
    final gem = sim.state.gems.single;
    expect(gem.id, missed.gemId);
    expect(gem.isBroken, isFalse);
    expect(gem.depth, lessThanOrEqualTo(sim.state.cameraDepth));
    expect(sim.step(), isEmpty);
    expect(sim.state.gems, isEmpty);
  });

  test('edge case: several balls that hit one gem are paid once', () {
    final sim = runWith(gems: [_gem(6)])..step();
    inside(sim).streakLevel = 3;
    throwNow(sim, straightDown);
    final hits = [
      for (var n = 0; n < 40; n++) ...sim.step().whereType<GemBroken>(),
    ];
    expect(hits, hasLength(1));
    expect(hits.single.streak, 1);
    expect(sim.state.streak, 1);
    expect(sim.state.ballCount, 29 + 3);
  });

  test('edge case: pause stops the run and every timer', () async {
    Future<List<(int, GameEvent)>> play({required bool pausing}) async {
      final sim = runWith(
        rules: startingWith(20),
        panes: [_pane(6), _pane(9), _pane(11)],
        gems: [_gem(14)],
      );
      final events = <(int, GameEvent)>[];
      while (sim.state.phase == RunPhase.playing && sim.state.step < 5000) {
        // In the grace second, with balls in the air.
        if (sim.state.step == 100 && pausing) {
          final before = (sim.state.cameraDepth, liveBalls(sim).first.depth);
          await Future<void>.delayed(const Duration(milliseconds: 1200));
          expect(sim.state.step, 100);
          expect((sim.state.cameraDepth, liveBalls(sim).first.depth), before);
        }
        if (sim.state.step >= 95 && sim.state.step % 20 == 15) {
          sim.throwBall(Aim(x: 1, depth: 2, z: 0));
        }
        events.addAll(sim.step().map((event) => (sim.state.step, event)));
      }
      return events;
    }

    final played = await play(pausing: false);
    expect(played.map((entry) => entry.$2).whereType<Crashed>(), isNotEmpty);
    expect(await play(pausing: true), played);
  });

  group('order within a step', () {
    test('a throw comes before the crash of that step', () {
      final sim = runWith(rules: startingWith(8), panes: [_pane(6)]);
      stepTo(sim, 89);
      final events = throwNow(sim, straightDown);
      expect(
        events.first,
        const BallThrown(ballsInThrow: 1, cost: 1, ballsLeft: 7),
      );
      expect((events[1] as Crashed).ballsLost, 7);
      expect(sim.state.phase, RunPhase.playing);
    });

    test('a missed gem comes before a crash at the same depth', () {
      final sim = runWith(panes: [_pane(6)], gems: [_gem(6, x: 1.5)]);
      inside(sim)
        ..streak = 9
        ..streakLevel = 1;
      final events = stepTo(sim, 90);
      expect(events, hasLength(4));
      expect(events[0], isA<GemMissed>());
      expect(events[1], const StreakLevelChanged(level: 0, ballsPerThrow: 1));
      expect(events[2], isA<Crashed>());
      expect(events[3], isA<PaneBroken>());
    });

    test('a gem hit as the camera reaches it is not missed', () {
      final sim = runWith(gems: [_gem(6)]);
      stepTo(sim, 88);
      throwNow(sim, straightDown);
      expect(sim.step().single, isA<GemBroken>());
      expect(sim.step(), isEmpty);
    });
  });

  group('run end', () {
    test('a crash that takes the last balls ends the run in its step', () {
      final sim = runWith(rules: startingWith(8), panes: [_pane(6)]);
      final events = stepTo(sim, 90);
      expect(events, hasLength(3));
      expect(events[0], isA<Crashed>());
      expect(events[1], isA<PaneBroken>());
      expect(events[2], const RunEnded(depth: 6, world: 1, room: 1, steps: 90));
      // Still there to look up.
      expect(sim.state.panes.single.id, (events[0] as Crashed).paneId);
    });

    test('afterwards nothing moves, taps do nothing and no event comes', () {
      final sim = runWith(
        rules: startingWith(8),
        panes: [_pane(6), _pane(7)],
        gems: [_gem(6.05)],
      );
      stepTo(sim, 90);
      for (var n = 0; n < 100; n++) {
        expect(throwNow(sim, straightDown), isEmpty);
        expect(sim.state.step, 90);
        expect(sim.state.cameraDepth, 6);
        // So a view that mixes the two stands still.
        expect(sim.state.previousCameraDepth, 6);
        expect(sim.state.ballCount, 0);
        expect(sim.state.phase, RunPhase.ended);
        expect(liveBalls(sim), isEmpty);
      }
    });
  });

  group('whole runs on real glass', () {
    final glass = [
      for (final pattern in flatPatterns)
        ShardLayout.parse(flatShardText(pattern)),
    ];

    /// Plays badly but quickly, to the end. [check] sees every step.
    List<GameEvent> play(
      int seed, {
      int glassSeed = 1,
      void Function(GameSim sim, List<GameEvent> events)? check,
    }) {
      final random = SeededRandom(seed);
      double across(double most) => (random.nextDouble() * 2 - 1) * most;
      final sim = WellGameSim(
        balance,
        seed: glassSeed,
        glass: glass,
        rooms: oneRoom(
          balance,
          panes: [for (var d = 12.0; d < 120; d += 9) _pane(d)],
          gems: [
            for (var d = 14.0; d < 120; d += 5)
              _gem(
                d,
                kind: GemKind.values[random.nextInt(3)],
                x: across(1.2),
                z: across(1.2),
              ),
          ],
        ),
      );
      final all = <GameEvent>[];
      while (sim.state.phase == RunPhase.playing) {
        if (random.nextInt(25) == 0) {
          sim.throwBall(Aim(x: across(0.4), depth: 1, z: across(0.4)));
        }
        final events = sim.step();
        check?.call(sim, events);
        all.addAll(events);
        expect(sim.state.step, lessThan(20000));
      }
      return all;
    }

    test('same seed and same inputs give the same events to the end', () {
      for (var seed = 0; seed < 10; seed++) {
        final events = play(seed);
        expect(events.last, isA<RunEnded>());
        expect(play(seed), events);
        expect(play(seed + 100), isNot(events));
      }
      expect(play(0, glassSeed: 2), isNot(play(0)));
    });

    test('the count always adds up and everything named can be found', () {
      final seen = <Type>{};
      for (var seed = 0; seed < 40; seed++) {
        var balls = balance.startBalls;
        var streak = 0;
        final gone = <int>{};
        play(
          seed,
          check: (sim, events) {
            final state = sim.state;
            for (final event in events) {
              seen.add(event.runtimeType);
              switch (event) {
                case BallThrown():
                  balls -= event.cost;
                  expect(event.ballsLeft, balls);
                case GemBroken():
                  balls += event.ballsGained;
                  streak++;
                  expect((event.ballsLeft, event.streak), (balls, streak));
                  // Paid or missed once.
                  expect(gone.add(event.gemId), isTrue);
                  expect(
                    state.gems.firstWhere((g) => g.id == event.gemId).isBroken,
                    isTrue,
                  );
                case GemMissed():
                  streak = 0;
                  expect(gone.add(event.gemId), isTrue);
                  expect(
                    state.gems.firstWhere((g) => g.id == event.gemId).isBroken,
                    isFalse,
                  );
                case Crashed():
                  expect(event.ballsLost, math.min(8, balls));
                  balls -= event.ballsLost;
                  streak = 0;
                  expect(event.ballsLeft, balls);
                  expect(state.panes.map((p) => p.id), contains(event.paneId));
                case PaneBroken():
                  final pane = state.panes.firstWhere(
                    (pane) => pane.id == event.paneId,
                  );
                  expect(event.releasedShards.every(pane.isReleased), isTrue);
                  expect(event.releasedShards, isNotEmpty);
                case RunEnded():
                  expect(event, same(events.last));
                  expect(event.depth, _depthAt(event.steps));
                  expect(event.depth, state.cameraDepth);
                  expect((balls, liveBalls(sim).length), (0, 0));
                default:
              }
            }
            expect(state.ballCount, balls);
            expect(state.ballCount, greaterThanOrEqualTo(0));
            expect(state.streak, streak);
            expect(state.streakLevel, balance.streakLevel(streak));
            expect(
              state.phase == RunPhase.ended,
              balls == 0 && liveBalls(sim).isEmpty,
            );
          },
        );
      }
      expect(
        seen,
        containsAll([BallThrown, GemBroken, GemMissed, Crashed, PaneBroken]),
      );
    });
  });
}
