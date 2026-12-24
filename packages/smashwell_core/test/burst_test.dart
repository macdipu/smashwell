import 'dart:math' as math;

import 'package:smashwell_core/smashwell_core.dart';
import 'package:test/test.dart';

import 'support/balance_file.dart';
import 'support/glass.dart';
import 'support/obstacles.dart';
import 'support/shard_geometry.dart';
import 'support/well.dart';

const _used = PowerUpUsed(kind: PowerUpKind.burst);
const _ended = PowerUpEnded(kind: PowerUpKind.burst);

PanePlacement _flat(double depth) =>
    PanePlacement(type: PaneType.flat, depth: depth);

void main() {
  final balance = Balance.parse(balanceText());
  final floating = balanceWith(physics: {'ballGravity': 0});

  /// Falls at 4 m/s. Flat and thick glass is a square of 2 m (shard 0) with a
  /// frame of 1 m around it (shards 1 to 4), unless [flat] is given. It is not
  /// turned, so that a test can say what is where.
  WellGameSim wellOf({
    Balance? rules,
    ShardLayout? flat,
    List<PanePlacement> panes = const [],
    List<GemPlacement> gems = const [],
    List<PowerUpPlacement> powerUps = const [],
    List<DoorPlacement> doors = const [],
    List<RodsPlacement> rods = const [],
  }) {
    final sim = WellGameSim(
      rules ?? balance,
      seed: 1,
      glass: [
        flat ?? cross(),
        cross(type: 'thick', thickness: 0.12),
        ShardLayout.parse(gapShardText(1)),
        rotatingRing(),
      ],
      rooms: (index) => index > 0
          ? const RoomPlan(world: 1, depth: 120, speed: 4)
          : RoomPlan(
              world: 1,
              depth: 120,
              speed: 4,
              panes: panes,
              gems: gems,
              powerUps: powerUps,
              doors: doors,
              rods: rods,
            ),
    );
    for (final pane in inside(sim).livePanes) {
      if (pane.type == PaneType.flat || pane.type == PaneType.thick) {
        pane.turnTo(0, 0);
      }
    }
    return sim;
  }

  /// Uses a Burst in the next step.
  WellGameSim burst(WellGameSim sim) {
    inside(sim).heldPowerUp = PowerUpKind.burst;
    expect((sim..usePowerUp()).step(), contains(_used));
    return sim;
  }

  /// What each pane lost, by its ID.
  Map<int, List<int>> lost(List<GameEvent> events) => {
    for (final event in events.whereType<PaneBroken>())
      event.paneId: event.releasedShards,
  };

  /// The events of a Burst ball that hits a pane at 20 m, at ([x], [z]).
  List<GameEvent> hitAt20(WellGameSim sim, {double x = 0, double z = 0}) {
    ballAt(sim, x, 19.6, z);
    return run(sim, 1);
  }

  group('a ball explodes at the first glass it hits', () {
    test('it clears the glass within 1.5 m, pays nothing and is gone', () {
      final sim = burst(wellOf(rules: floating, panes: [_flat(20)]));
      inside(sim).streak = 4;
      expect(hitAt20(sim, x: 0.2, z: -0.1), [
        const BallExploded(x: 0.2, depth: 20, z: -0.1),
        const PaneBroken(
          paneId: 1,
          type: PaneType.flat,
          cause: BreakCause.ball,
          releasedShards: [0, 1, 2, 3, 4],
          x: 0.2,
          depth: 20,
          z: -0.1,
        ),
      ]);
      expect(liveBalls(sim), isEmpty);
      expect(sim.state.ballCount, balance.startBalls - 1);
      expect(sim.state.streak, 4);
    });

    test('without Burst the same ball clears less and flies on', () {
      final sim = wellOf(rules: floating, panes: [_flat(20)]);
      final events = hitAt20(sim);
      expect(lost(events), {
        1: [0],
      });
      expect(events, hasLength(1));
      expect(liveBalls(sim), hasLength(1));
    });

    test('the radius comes from the balance', () {
      final powerUps = balanceJson()['powerUps'] as Map<String, dynamic>;
      for (final (radius, shards) in [
        (0.9, [0]),
        (1.1, [0, 1, 2, 3, 4]),
      ]) {
        final rules = balanceWith(
          top: {
            'powerUps': {
              ...powerUps,
              'burst': {'seconds': 6, 'radius': radius},
            },
          },
        );
        final sim = burst(wellOf(rules: rules, panes: [_flat(20)]));
        expect(lost(hitAt20(sim)), {1: shards});
      }
    });

    test('shards left without a path to the rim fall as well', () {
      // It reaches the first two of four in a row.
      final sim = burst(wellOf(flat: row(), panes: [_flat(20)]));
      expect(lost(hitAt20(sim, x: -1.6)), {
        1: [0, 1, 2, 3],
      });
    });

    test('what is left of a broken pane sets it off too', () {
      final sim = wellOf(panes: [_flat(20)]);
      hitAt20(sim);
      burst(sim);
      final events = hitAt20(sim, x: 1.5);
      expect(events.first, isA<BallExploded>());
      // The piece at -x is 2.5 m away.
      expect(lost(events), {
        1: [1, 2, 3],
      });
    });

    test('a hit within 0.9 m of the axis always clears the way', () {
      for (final pattern in flatPatterns) {
        for (var n = 0; n < 24; n++) {
          final sim = burst(
            wellOf(
              flat: ShardLayout.parse(flatShardText(pattern)),
              panes: [_flat(20)],
            ),
          );
          final angle = n * math.pi / 12;
          hitAt20(sim, x: 0.89 * math.cos(angle), z: 0.89 * math.sin(angle));
          expect(run(sim, 320).whereType<Crashed>(), isEmpty);
        }
      }
    });
  });

  group('kinds of glass', () {
    const thick = PanePlacement(type: PaneType.thick, depth: 20);

    test('thick glass breaks at once, whole or cracked', () {
      for (final isCracked in [false, true]) {
        final sim = wellOf(panes: const [thick]);
        if (isCracked) {
          expect(hitAt20(sim).single, isA<PaneCracked>());
          inside(sim).balls.first.active = false;
        }
        burst(sim);
        final events = hitAt20(sim);
        expect(events.first, isA<BallExploded>());
        expect(lost(events), {
          1: [0, 1, 2, 3, 4],
        });
        expect(events, hasLength(2));
        expect(sim.state.panes.single.hitsLeft, 0);
      }
    });

    test('thick glass near an explosion breaks at once too', () {
      final sim = burst(
        wellOf(
          panes: [
            _flat(20),
            const PanePlacement(type: PaneType.thick, depth: 21),
          ],
        ),
      );
      final events = hitAt20(sim);
      expect(events.whereType<PaneCracked>(), isEmpty);
      expect(lost(events).keys, [1, 2]);
    });

    test('a ball flies through the opening of a gap pane, and explodes at its '
        'glass', () {
      final sim = burst(
        wellOf(
          rules: floating,
          panes: const [PanePlacement.gap(depth: 20, gapX: 1.65, gapZ: 0)],
        ),
      );
      expect(hitAt20(sim, x: 1.65), isEmpty);
      expect(run(sim, 1), isEmpty);
      final events = hitAt20(sim);
      expect(events.first, isA<BallExploded>());
      expect((events[1] as PaneBroken).type, PaneType.gap);
    });

    test('the edge of an opening is hit where the glass is', () {
      final sim = burst(
        wellOf(
          rules: floating,
          panes: const [PanePlacement.gap(depth: 20, gapX: 1.65, gapZ: 0)],
        ),
      );
      final events = hitAt20(sim, x: 0.85);
      final (blast, hit) = (events[0] as BallExploded, events[1] as PaneBroken);
      expect(blast.x, lessThan(0.85));
      expect(blast.x, closeTo(hit.x, 1e-9));
      expect(blast.z, closeTo(hit.z, 1e-9));
    });

    test('a rotating pane breaks where it is now, and stops', () {
      const turning = PanePlacement.rotating(depth: 21, gapX: 0.9, gapZ: 0);
      final sim = burst(wellOf(panes: [_flat(20), turning]));
      run(sim, 40);
      final events = hitAt20(sim, x: 1.2, z: 0.4);
      final pane = sim.state.panes.last;
      // Worked out apart from the rules: the same circle on the turned glass.
      final reach = math.sqrt(1.5 * 1.5 - 1);
      final (dx, dz) = (1.2 - pane.x, 0.4 - pane.z);
      final (cos, sin) = (math.cos(pane.angle), math.sin(pane.angle));
      final glass = rotatingRing();
      expect(lost(events)[pane.id], [
        for (var id = 0; id < glass.count; id++)
          if (glass
                  .outlineOf(id)
                  .distance(dx * cos + dz * sin, dz * cos - dx * sin) <=
              reach)
            id,
      ]);
      expect(lost(events)[pane.id], isNotEmpty);
      final angle = pane.angle;
      run(sim, 5);
      expect(pane.angle, angle);
    });
  });

  group('other panes', () {
    test('lose the glass within 1.5 m of the hit point, straight through what '
        'is between', () {
      // The frame begins 1 m beside the axis, which is in reach up to a depth
      // of 1.118 m. The square is in reach up to 1.5 m.
      for (final (away, shards) in <(double, List<int>?)>[
        (0.3, [0, 1, 2, 3, 4]),
        (1.1, [0, 1, 2, 3, 4]),
        (1.13, [0]),
        (1.5, [0]),
        (1.51, null),
      ]) {
        final sim = burst(wellOf(panes: [_flat(20), _flat(20 + away)]));
        final events = hitAt20(sim);
        expect(lost(events)[2], shards, reason: '$away m below');
        expect(events, hasLength(shards == null ? 2 : 3));
        expect(liveBalls(sim), isEmpty);
      }
    });

    test('come after the one that was hit, from the top down', () {
      // In the wrong order here on purpose.
      final sim = wellOf(panes: [_flat(21), _flat(20), _flat(19), _flat(20.5)]);
      // A way through the first pane, and nothing else.
      ballAt(sim, 0, 18.6, 0);
      run(sim, 1);
      for (final ball in inside(sim).balls) {
        ball.active = false;
      }
      burst(sim);
      final events = hitAt20(sim);
      expect(events.first, isA<BallExploded>());
      final broken = events.skip(1).cast<PaneBroken>().toList();
      expect([for (final event in broken) event.depth], [20, 19, 20.5, 21]);
      // Of the pane above only the frame was left.
      expect(broken[1].releasedShards, [1, 2, 3, 4]);
      for (final event in broken) {
        expect((event.x, event.z, event.cause), (0, 0, BreakCause.ball));
      }
    });

    test('that have no glass left there are not mentioned', () {
      final sim = burst(wellOf(panes: [_flat(20), _flat(20.5)]));
      inside(sim).livePanes.last.releaseAll(31);
      expect(lost(hitAt20(sim)).keys, [1]);
    });
  });

  group('the button of a door', () {
    const door = DoorPlacement(
      depth: 30,
      buttonX: 0,
      buttonDepth: 21,
      buttonZ: 0,
    );

    test('is glass: a ball that hits it explodes there and opens the door', () {
      final sim = burst(
        wellOf(rules: floating, panes: [_flat(21.5)], doors: const [door]),
      );
      ballAt(sim, 0, 20, 0);
      final events = run(sim, 1);
      expect(events, hasLength(3));
      // On the button, 0.6 m from its middle.
      final blast = events[0] as BallExploded;
      expect((blast.x, blast.z), (0, 0));
      expect(blast.depth, closeTo(20.4, 1e-9));
      final button = events[1] as PaneBroken;
      expect((button.obstacle, button.depth), (ObstacleType.door, 21));
      expect((events[2] as PaneBroken).type, PaneType.flat);
      expect(sim.state.doors.single.isButtonBroken, isTrue);
      expect(liveBalls(sim), isEmpty);
      run(sim, 1);
      expect(sim.state.doors.single.slide, greaterThan(0));
    });

    test('breaks if any of it is within 1.5 m, after all panes', () {
      for (final (down, isHit) in [(2.09, true), (2.11, false)]) {
        final sim = burst(
          wellOf(
            panes: [_flat(20), _flat(20.5)],
            doors: [
              DoorPlacement(
                depth: 30,
                buttonX: 0,
                buttonDepth: 20 + down,
                buttonZ: 0,
              ),
            ],
          ),
        );
        final events = hitAt20(sim);
        expect(
          [for (final e in events.whereType<PaneBroken>()) e.obstacle],
          [
            ObstacleType.flatPane,
            ObstacleType.flatPane,
            if (isHit) ObstacleType.door,
          ],
        );
        expect(sim.state.doors.single.isButtonBroken, isHit);
      }
    });

    test('is in reach to the side as well as below', () {
      for (final (away, isHit) in [(2.09, true), (2.11, false)]) {
        for (final (x, z) in [(away, 0.0), (0.0, -away)]) {
          final sim = burst(
            wellOf(
              panes: [_flat(20)],
              doors: [
                DoorPlacement(
                  depth: 30,
                  buttonX: x,
                  buttonDepth: 20,
                  buttonZ: z,
                ),
              ],
            ),
          );
          hitAt20(sim);
          expect(
            sim.state.doors.single.isButtonBroken,
            isHit,
            reason: 'button at x $x, z $z',
          );
        }
      }
    });

    test('two in reach break in the order of their doors', () {
      // The button of the lower door is the higher one.
      final sim = burst(
        wellOf(
          panes: [_flat(20)],
          doors: const [
            DoorPlacement(
              depth: 35,
              buttonX: -1,
              buttonDepth: 20.3,
              buttonZ: 0,
            ),
            DoorPlacement(depth: 30, buttonX: 1, buttonDepth: 21, buttonZ: 0),
          ],
        ),
      );
      final doors = sim.state.doors;
      expect([for (final door in doors) door.depth], [30, 35]);
      expect(
        [for (final e in hitAt20(sim).whereType<PaneBroken>()) e.paneId],
        [1, doors.first.id, doors.last.id],
      );
    });

    test('is out of reach once the camera has gone by, and breaks once', () {
      const late = DoorPlacement(
        depth: 22,
        buttonX: 0,
        buttonDepth: 19,
        buttonZ: 0,
      );
      final sim = wellOf(panes: [_flat(20)], doors: const [late]);
      // At 19.2 m.
      run(sim, 287);
      burst(sim);
      expect(lost(hitAt20(sim)).keys, [1]);

      final other = burst(wellOf(panes: [_flat(20)], doors: const [door]));
      inside(other).liveDoors.single.isButtonBroken = true;
      expect(lost(hitAt20(other)).keys, [1]);
    });
  });

  group('what is not glass', () {
    test('gems, power-ups and rods near an explosion are untouched', () {
      final sim = burst(
        wellOf(
          panes: [_flat(20)],
          gems: const [
            GemPlacement(kind: GemKind.star, x: 1, depth: 20.6, z: 0),
          ],
          powerUps: const [
            PowerUpPlacement(kind: PowerUpKind.rain, x: -1, depth: 20.6, z: 0),
          ],
          rods: const [RodsPlacement(depth: 20.4, turn: 0)],
        ),
      );
      expect(hitAt20(sim), hasLength(2));
      expect(sim.state.gems.single.isBroken, isFalse);
      expect(sim.state.powerUps.single.isCollected, isFalse);
      expect(sim.state.rods.single.hitsLeft, balance.rodHits);
      expect((sim.state.streak, sim.state.heldPowerUp), (0, null));
    });

    test('a gem and a power-up are hit as ever, and the ball flies on to '
        'explode at glass', () {
      final sim = burst(
        wellOf(
          rules: floating,
          panes: [_flat(23)],
          gems: const [
            GemPlacement(kind: GemKind.amber, x: 0, depth: 20, z: 0),
          ],
          powerUps: const [
            PowerUpPlacement(kind: PowerUpKind.rain, x: 0, depth: 21.5, z: 0),
          ],
        ),
      );
      final ball = ballAt(sim, 0, 19, 0);
      final events = run(sim, 1);
      expect((events.single as GemBroken).ballsGained, 3);
      expect(ball.velocityDepth, closeTo(18, 1e-9));
      expect(run(sim, 30).map((event) => event.runtimeType), [
        PowerUpCollected,
        BallExploded,
        PaneBroken,
      ]);
      expect(sim.state.streak, 1);
    });

    test('a ball bounces off rods, a door and the wall without exploding', () {
      final sim = burst(
        wellOf(
          rules: floating,
          panes: [_flat(20.6), _flat(40.6)],
          rods: const [RodsPlacement(depth: 20, turn: 0)],
          doors: const [
            DoorPlacement(depth: 40, buttonX: 0, buttonDepth: 25, buttonZ: 0),
          ],
        ),
      );
      final onRod = ballAt(sim, 1.5, 19.5, 0);
      expect(run(sim, 1).single, isA<PaneCracked>());
      expect(onRod.velocityDepth, lessThan(0));
      final onDoor = ballAt(sim, 1.5, 39.5, 0);
      expect(run(sim, 1), isEmpty);
      expect(onDoor.velocityDepth, lessThan(0));
      final onWall = ballAt(sim, 2.7, 10, 0, down: 1, vx: 30);
      expect(run(sim, 1), isEmpty);
      expect(onWall.velocityX, lessThan(0));
      expect([onRod, onDoor, onWall].every((ball) => ball.active), isTrue);
    });

    test('the last hit on rods breaks them, and the ball flies on', () {
      final sim = wellOf(
        rules: floating,
        rods: const [RodsPlacement(depth: 20, turn: 0)],
      );
      inside(sim).liveRods.single.hitsLeft = 1;
      burst(sim);
      final ball = ballAt(sim, 1.5, 19.5, 0);
      expect((run(sim, 1).single as PaneBroken).obstacle, ObstacleType.rods);
      expect(ball.active, isTrue);
    });
  });

  group('time', () {
    test('is 6 s, and the fall keeps its speed', () {
      final sim = burst(wellOf());
      final state = sim.state;
      expect(state.step, 1);
      expect((state.activePowerUp, state.fallSpeed), (PowerUpKind.burst, 4));
      expect(state.activePowerUpStepsLeft, 360);
      expect(run(sim, 359), isEmpty);
      expect(run(sim, 1), [_ended]);
      expect(state.activePowerUp, isNull);
    });

    test('a ball explodes if Burst is active when it hits, whenever it was '
        'thrown', () {
      // Thrown before, and hits in the first step of Burst.
      final early = wellOf(panes: [_flat(40)]);
      ballAt(early, 0, 39.6, 0);
      inside(early).heldPowerUp = PowerUpKind.burst;
      final first = (early..usePowerUp()).step();
      expect(first.take(2), [_used, isA<BallExploded>()]);

      // Thrown during it. In its last step the ball explodes, one step later
      // it breaks the glass like any other.
      for (final (steps, isLate) in [(357, false), (358, true)]) {
        final sim = burst(wellOf(panes: [_flat(40)]));
        run(sim, steps);
        ballAt(sim, 0, 39.6, 0);
        final events = run(sim, 1);
        expect(events.contains(_ended), isLate);
        expect(events.whereType<BallExploded>(), hasLength(isLate ? 0 : 1));
        expect(events.whereType<PaneBroken>(), hasLength(1));
        expect(liveBalls(sim), hasLength(isLate ? 1 : 0));
      }
    });

    test('another power-up ends it at once', () {
      final sim = burst(wellOf(panes: [_flat(20)]));
      ballAt(sim, 0, 19.6, 0);
      inside(sim).heldPowerUp = PowerUpKind.feather;
      final events = (sim..usePowerUp()).step();
      expect(events.first, _ended);
      expect(events.whereType<BallExploded>(), isEmpty);
      expect(events.whereType<PaneBroken>(), hasLength(1));
    });

    test('it carries into the next room', () {
      final sim = WellGameSim(
        balance,
        seed: 1,
        glass: [cross()],
        rooms: (index) =>
            RoomPlan(world: 1, depth: 20, speed: 4, panes: [_flat(10)]),
      );
      inside(sim).livePanes.first.releaseAll(31);
      run(sim, 298);
      burst(sim);
      run(sim, 5);
      expect(sim.state.room, 2);
      ballAt(sim, 0, 29.6, 0);
      expect(run(sim, 1).first, isA<BallExploded>());
    });
  });

  test('the balls of one throw meet the glass one after the other', () {
    // The first clears the way for the others, which go on to the next pane.
    // There the same happens again.
    final sim = burst(wellOf(rules: floating, panes: [_flat(6), _flat(12)]));
    inside(sim).streakLevel = 3;
    throwNow(sim, straightDown);
    final blasts = <(int, double, double)>[];
    while (blasts.length < 2 && sim.state.step < 60) {
      for (final event in run(sim, 1).whereType<BallExploded>()) {
        blasts.add((
          liveBalls(sim).length,
          (event.x * 1e6).roundToDouble() / 1e6,
          event.depth,
        ));
      }
    }
    // The first ball of the throw is towards +x, and the second beside it.
    expect(blasts, [(3, 0.25, 6.0), (2, 0.0, 12.0)]);
  });

  test('a ball that explodes hits nothing more in that step', () {
    final sim = burst(
      wellOf(
        panes: [_flat(20)],
        gems: const [GemPlacement(kind: GemKind.star, x: 0, depth: 20.7, z: 0)],
      ),
    );
    ballAt(sim, 0, 19.8, 0);
    expect(run(sim, 1).map((event) => event.runtimeType), [
      BallExploded,
      PaneBroken,
    ]);
    expect(sim.state.gems.single.isBroken, isFalse);
  });

  test('a last ball that explodes ends the run in that step', () {
    final sim = burst(
      wellOf(
        rules: balanceWith(top: {'startBalls': 1}),
        panes: [_flat(20)],
      ),
    );
    final events = hitAt20(sim);
    expect(events.last, isA<RunEnded>());
    expect(sim.state.endReason, RunEndReason.outOfBalls);
  });

  test('the same seed and inputs give the same run, with all power-ups', () {
    List<Object> play(int seed) {
      final random = SeededRandom(seed);
      final sim = WellGameSim(
        balance,
        seed: seed,
        glass: allGlass,
        rooms: (index) => RoomPlan(
          world: 6,
          depth: 60,
          speed: 5,
          panes: [
            _flat(12),
            _flat(12.8),
            const PanePlacement(type: PaneType.thick, depth: 20),
            const PanePlacement.gap(depth: 21, gapX: -1.65, gapZ: 0),
            const PanePlacement.rotating(depth: 34, gapX: 0.9, gapZ: 0),
          ],
          gems: const [
            GemPlacement(kind: GemKind.star, x: 0.4, depth: 8, z: 0),
            GemPlacement(kind: GemKind.star, x: -0.4, depth: 50, z: 0),
          ],
          powerUps: [
            for (final (i, depth) in [5.0, 28.0, 45.0].indexed)
              PowerUpPlacement(
                kind: PowerUpKind.values[(index + i) % 3],
                x: 0,
                depth: depth,
                z: 0.3,
              ),
          ],
          doors: const [
            DoorPlacement(depth: 42, buttonX: 0, buttonDepth: 35, buttonZ: 0),
          ],
          rods: const [RodsPlacement(depth: 55, turn: 1)],
        ),
      );
      final seen = <Object>[];
      while (sim.state.phase == RunPhase.playing && sim.state.step < 5000) {
        if (random.nextInt(12) == 0) {
          sim.throwBall(
            Aim(
              x: random.nextDouble() * 0.2 - 0.1,
              depth: 1,
              z: random.nextDouble() * 0.2 - 0.1,
            ),
          );
        }
        if (random.nextInt(60) == 0) sim.usePowerUp();
        seen.addAll(sim.step());
        for (final BallState(:x, :depth, :z) in liveBalls(sim)) {
          seen.add((x, depth, z));
        }
      }
      return seen;
    }

    var blasts = 0;
    var free = 0;
    for (var seed = 0; seed < 6; seed++) {
      final seen = play(seed);
      expect(play(seed), seen);
      blasts += seen.whereType<BallExploded>().length;
      free += seen.whereType<BallThrown>().where((e) => e.cost == 0).length;
    }
    // Enough happens to make the comparison worth something.
    expect(blasts, greaterThan(10));
    expect(free, greaterThan(10));
  });
}
