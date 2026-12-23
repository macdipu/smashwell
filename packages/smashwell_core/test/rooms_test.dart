import 'dart:math' as math;

import 'package:smashwell_core/smashwell_core.dart';
import 'package:test/test.dart';

import 'support/balance_file.dart';
import 'support/shard_geometry.dart';
import 'support/well.dart';

/// How far ahead the renderer draws, in metres. See docs/decisions.md.
const _drawn = 64.0;

void main() {
  final balance = Balance.parse(balanceText());
  final glass = [
    for (final pattern in flatPatterns)
      ShardLayout.parse(flatShardText(pattern)),
  ];

  /// The gate 2 build: one room of world 1 that repeats, each time at the next
  /// world's speed.
  RoomPlan repeating(int index) => RoomPlan(
    world: 1,
    depth: balance.roomDepth(1),
    speed: balance.worldSpeed(math.min(index + 1, worldCount)),
    panes: [
      for (var d = 15.0; d < 120; d += 14)
        PanePlacement(type: PaneType.flat, depth: d),
    ],
    gems: [
      for (var i = 0; i < 10; i++)
        GemPlacement(
          kind: GemKind.amber,
          x: 0.5 * math.cos(i * 2.0),
          depth: 18.0 + i * 10,
          z: 0.5 * math.sin(i * 2.0),
        ),
    ],
  );

  RoomPlan empty(int index, {int world = 1, double? depth, double? speed}) =>
      RoomPlan(
        world: world,
        depth: depth ?? balance.roomDepth(1),
        speed: speed ?? balance.worldSpeed(1),
      );

  WellGameSim runOf(RoomSource rooms, {Balance? rules, int seed = 1}) =>
      WellGameSim(rules ?? balance, seed: seed, glass: glass, rooms: rooms);

  /// The nearest whole number of steps in which a room is passed.
  int stepsOf(RoomPlan plan) => (plan.depth / plan.speed * 60).round();

  void refill(WellGameSim sim) => inside(sim).ballCount = 1000;

  group('camera depth', () {
    test('is exact from the step count, through 14 rooms at 12 speeds', () {
      final sim = runOf((index) => empty(index, speed: repeating(index).speed));
      var step = 0;
      for (var room = 0; room < 14; room++) {
        final steps = stepsOf(repeating(room));
        for (var k = 1; k <= steps; k++) {
          expect(sim.state.roomStartDepth, room * 120);
          expect(sim.state.roomEndDepth, (room + 1) * 120);
          expect(sim.state.room, room + 1);
          sim.step();
          expect(sim.state.step, ++step);
          expect(sim.state.cameraDepth, room * 120 + 120 * k / steps);
        }
        // Exactly at the next room.
        expect(sim.state.cameraDepth, (room + 1) * 120);
      }
    });

    test('never jumps where the speed changes', () {
      final sim = runOf((index) => empty(index, speed: repeating(index).speed));
      while (sim.state.room < 14) {
        final speed = sim.state.fallSpeed;
        sim.step();
        expect(
          (sim.state.cameraDepth - sim.state.previousCameraDepth) * 60,
          closeTo(speed, 1e-9),
        );
      }
    });

    test('a room lasts whole steps, so its speed is off by under 0.1%', () {
      final sim = runOf((index) => empty(index, speed: repeating(index).speed));
      for (var room = 0; room < 14; room++) {
        final wanted = repeating(room).speed;
        expect(sim.state.fallSpeed, closeTo(wanted, wanted * 0.001));
        while (sim.state.room == room + 1) {
          sim.step();
        }
      }
    });

    test('the score is exact in a later room', () {
      final rules = balanceWith(top: {'startBalls': 8});
      final sim = runOf(
        (index) => RoomPlan(
          world: 1,
          depth: 30,
          speed: 4.0 + index,
          panes: [
            if (index == 3) const PanePlacement(type: PaneType.flat, depth: 7),
          ],
        ),
        rules: rules,
      );
      // 30 m at 4, 5 and 6 m/s take 450, 360 and 300 steps, then 7 m at 7 m/s.
      final events = <GameEvent>[];
      while (sim.state.phase == RunPhase.playing && sim.state.step < 5000) {
        events.addAll(sim.step());
      }
      final end = events.last as RunEnded;
      final steps = (30 / 7 * 60).round();
      final k = (7 / 30 * steps).ceil();
      expect(end.steps, 450 + 360 + 300 + k);
      expect(end.depth, 90 + 30 * k / steps);
      expect((end.world, end.room), (1, 4));
    });
  });

  group('entering a room', () {
    test('is told in the exact step, and a world only when it changes', () {
      // Two rooms of world 1, two of world 2, then Endless.
      final sim = runOf(
        (index) => empty(
          index,
          world: index < 4 ? 1 + index ~/ 2 : 0,
          depth: 20,
          speed: 4,
        ),
      );
      final entered = <(int, GameEvent)>[];
      while (sim.state.step < 1801) {
        entered.addAll(sim.step().map((event) => (sim.state.step, event)));
      }
      expect(entered, const [
        (1, WorldEntered(world: 1)),
        (1, RoomEntered(world: 1, room: 1)),
        (300, RoomEntered(world: 1, room: 2)),
        (600, WorldEntered(world: 2)),
        (600, RoomEntered(world: 2, room: 1)),
        (900, RoomEntered(world: 2, room: 2)),
        (1200, WorldEntered(world: 0)),
        (1200, RoomEntered(world: 0, room: 1)),
        (1500, RoomEntered(world: 0, room: 2)),
        (1800, RoomEntered(world: 0, room: 3)),
      ]);
    });

    test('changes the state in the same step', () {
      final sim = runOf(
        (index) =>
            empty(index, world: index + 1, depth: 20.0 + index, speed: 4),
      );
      while (sim.state.step < 299) {
        sim.step();
      }
      expect((sim.state.world, sim.state.room), (1, 1));
      sim.step();
      final state = sim.state;
      expect((state.world, state.room), (2, 1));
      expect((state.roomStartDepth, state.roomEndDepth), (20, 41));
      expect(state.cameraDepth, 20);
    });

    test('the look and the speed do not depend on each other', () {
      final sim = runOf(repeating);
      while (sim.state.room < 14) {
        refill(sim);
        expect(sim.state.world, 1);
        final world = math.min(sim.state.room, worldCount);
        final speed = balance.worldSpeed(world);
        expect(sim.state.fallSpeed, closeTo(speed, speed * 0.001));
        sim.step();
      }
    });
  });

  group('ball at a speed change', () {
    final floating = balanceWith(physics: {'ballGravity': 0});
    RoomPlan plan(int index) =>
        empty(index, depth: 20, speed: index == 0 ? 4 : 10);

    WellGameSim atStep(int step) {
      final sim = runOf(plan, rules: floating);
      while (sim.state.step < step) {
        sim.step();
      }
      return sim;
    }

    test(
      'one thrown as the room is entered flies at 30 m/s from the camera',
      () {
        // The room starts in step 300.
        for (final before in [299, 300]) {
          final sim = atStep(before);
          throwNow(sim, straightDown);
          final ball = liveBalls(sim).single;
          for (var n = 1; n <= 30; n++) {
            sim.step();
            expect(ball.depth - sim.state.cameraDepth, closeTo(n / 2, 1e-9));
          }
        }
      },
    );

    test('one in the air keeps its own speed', () {
      final sim = atStep(289);
      throwNow(sim, straightDown);
      final ball = liveBalls(sim).single;
      for (var n = 1; n <= 40; n++) {
        sim.step();
        expect((ball.depth - ball.previousDepth) * 60, closeTo(34, 1e-9));
      }
    });
  });

  group('rooms ahead', () {
    test('are asked for once each, in order', () {
      final asked = <int>[];
      final sim = runOf((index) {
        asked.add(index);
        return repeating(index);
      });
      while (sim.state.room < 14) {
        refill(sim);
        sim.step();
      }
      expect(asked, [for (var i = 0; i < asked.length; i++) i]);
      expect(asked.length, inInclusiveRange(15, 17));
    });

    test('are there before they can be seen', () {
      for (final (depth, lifeSeconds) in [
        (120.0, 3.0),
        // Short rooms, so several are needed.
        (20.0, 3.0),
        // Balls that do not get far. The next room is still needed.
        (120.0, 0.5),
      ]) {
        final sim = runOf(
          (index) => RoomPlan(
            world: 1,
            depth: depth,
            speed: balance.worldSpeed(math.min(index + 1, worldCount)),
            panes: const [PanePlacement(type: PaneType.flat, depth: 1)],
          ),
          rules: balanceWith(physics: {'ballLifeSeconds': lifeSeconds}),
        );
        final known = {for (final pane in sim.state.panes) pane.id};
        // None is missing at the start either.
        expect(known.length, greaterThan(_drawn / depth));
        while (sim.state.cameraDepth < 14 * depth) {
          refill(sim);
          sim.step();
          for (final pane in sim.state.panes) {
            if (known.add(pane.id)) {
              expect(pane.depth - sim.state.cameraDepth, greaterThan(_drawn));
            }
          }
        }
        expect(known.length, greaterThan(14));
      }
    });

    test('are there for a ball that flies further than can be seen', () {
      // Hits a pane 100 m down, in the sixth room.
      final sim = runOf(
        (index) => RoomPlan(
          world: 1,
          depth: 20,
          speed: 4,
          panes: [
            if (index == 5) const PanePlacement(type: PaneType.flat, depth: 1),
          ],
        ),
      )..step();
      throwNow(sim, straightDown);
      final hits = [
        for (var n = 0; n < 180; n++) ...sim.step().whereType<PaneBroken>(),
      ];
      expect(hits.single.depth, 101);
    });

    test('things keep their order and never share an ID', () {
      final sim = runOf(repeating);
      final depths = <int, double>{};
      while (sim.state.room < 14) {
        refill(sim);
        sim.step();
        final state = sim.state;
        final panes = [for (final pane in state.panes) pane.depth];
        final gems = [for (final gem in state.gems) gem.depth];
        expect(panes, [...panes]..sort());
        expect(gems, [...gems]..sort());
        for (final pane in state.panes) {
          expect(depths.putIfAbsent(pane.id, () => pane.depth), pane.depth);
        }
        for (final gem in state.gems) {
          expect(depths.putIfAbsent(gem.id, () => gem.depth), gem.depth);
        }
      }
      // Depths in a plan count from the top of the room.
      expect(depths.values, containsAll([15, 113, 135, 233, 1575, 1578]));
    });
  });

  test('break patterns follow from the seed, whatever the player does', () {
    Map<int, (double, int, double)> looks(int seed, {required bool isPlaying}) {
      final sim = runOf(repeating, seed: seed);
      final random = SeededRandom(3);
      final seen = <int, (double, int, double)>{};
      while (sim.state.room < 14) {
        refill(sim);
        if (isPlaying && random.nextInt(12) == 0) {
          sim.throwBall(Aim(x: random.nextDouble() - 0.5, depth: 1, z: 0.1));
        }
        for (final pane in sim.state.panes) {
          seen[pane.id] = (pane.depth, pane.pattern, pane.angle);
        }
        sim.step();
      }
      return seen;
    }

    final played = looks(5, isPlaying: true);
    expect(played.length, greaterThan(14 * 8));
    expect(looks(5, isPlaying: false), played);
    expect(looks(6, isPlaying: true), isNot(played));
  });

  group('a long run', () {
    /// Aims at the next gem or pane, up to 1 m off. [onStep] sees every step.
    List<GameEvent> play(
      int seed, {
      required int rooms,
      required bool refills,
      void Function(WellGameSim sim)? onStep,
    }) {
      final sim = runOf(repeating, seed: seed);
      final random = SeededRandom(seed);
      double off() => (random.nextDouble() - 0.5) * 2;
      final events = <GameEvent>[];
      while (sim.state.phase == RunPhase.playing && sim.state.room <= rooms) {
        if (refills && sim.state.ballCount < 10) refill(sim);
        // Sleeps through one chance in three.
        if (sim.state.step % 50 == 0 && random.nextInt(3) > 0) {
          final camera = sim.state.cameraDepth;
          final gem = sim.state.gems.firstWhere(
            (gem) => !gem.isBroken && gem.depth > camera + 2,
          );
          final pane = sim.state.panes.firstWhere((p) => p.depth > camera + 2);
          final (x, depth, z) = gem.depth < pane.depth
              ? (gem.x, gem.depth, gem.z)
              : (0.0, pane.depth, 0.0);
          sim.throwBall(Aim(x: x + off(), depth: depth - camera, z: z + off()));
        }
        events.addAll(sim.step());
        onStep?.call(sim);
      }
      return events;
    }

    test('same seed and same inputs give the same events for 15 rooms', () {
      final events = play(9, rooms: 15, refills: true);
      expect(events.whereType<RoomEntered>().last.room, 16);
      expect(events.whereType<WorldEntered>(), hasLength(1));
      for (final type in [BallThrown, GemBroken, GemMissed, PaneBroken]) {
        expect(events.map((event) => event.runtimeType), contains(type));
      }
      expect(play(9, rooms: 15, refills: true), events);
      expect(play(10, rooms: 15, refills: true), isNot(events));
    });

    test('without help a run ends, and repeats exactly', () {
      for (var seed = 0; seed < 5; seed++) {
        final events = play(seed, rooms: 60, refills: false);
        expect(events.last, isA<RunEnded>());
        expect(play(seed, rooms: 60, refills: false), events);
      }
    });

    test('keeps only what lies ahead, after 100 rooms as after 3', () {
      var early = 0;
      var late = 0;
      play(
        9,
        rooms: 100,
        refills: true,
        onStep: (sim) {
          final state = sim.state;
          final things = state.panes.length + state.gems.length;
          if (state.room <= 3) {
            early = math.max(early, things);
          } else if (state.room > 90) {
            late = math.max(late, things);
          }
          // One step behind at most.
          final passed = state.previousCameraDepth;
          expect(state.panes.first.depth, greaterThan(passed));
          expect(state.gems.first.depth, greaterThan(passed));
        },
      );
      expect(late, lessThanOrEqualTo(early + 18));
    });

    test('takes no longer per step after 100 rooms', () {
      // The fastest of many short blocks, so other work on the computer does
      // not count.
      final watch = Stopwatch();
      final sim = runOf(repeating);
      double fastest(int untilRoom) {
        var least = double.infinity;
        while (sim.state.room < untilRoom) {
          watch
            ..reset()
            ..start();
          for (var n = 0; n < 200; n++) {
            refill(sim);
            sim.step();
          }
          watch.stop();
          least = math.min(least, watch.elapsedMicroseconds / 200);
        }
        return least;
      }

      // Speeds are the same from room 12 on. The first rooms warm the code up.
      fastest(14);
      final early = fastest(30);
      fastest(100);
      expect(fastest(116), lessThan(early * 3 + 1));
    });
  });

  group('a room is refused if', () {
    void refused(String name, RoomPlan plan) => test(name, () {
      expect(() => runOf((_) => plan), throwsArgumentError);
    });

    refused('its depth is 0', const RoomPlan(world: 1, depth: 0, speed: 4));
    refused('its speed is 0', const RoomPlan(world: 1, depth: 9, speed: 0));
    refused(
      'its speed is not a number',
      const RoomPlan(world: 1, depth: 9, speed: double.nan),
    );
    refused('its world is 13', const RoomPlan(world: 13, depth: 9, speed: 4));
    refused('its world is -1', const RoomPlan(world: -1, depth: 9, speed: 4));
    for (final depth in [0.0, 9.0, 10.0, -1.0]) {
      refused(
        'a pane is at $depth of 9 m',
        RoomPlan(
          world: 1,
          depth: 9,
          speed: 4,
          panes: [PanePlacement(type: PaneType.flat, depth: depth)],
        ),
      );
      refused(
        'a gem is at $depth of 9 m',
        RoomPlan(
          world: 1,
          depth: 9,
          speed: 4,
          gems: [GemPlacement(kind: GemKind.jade, x: 0, depth: depth, z: 0)],
        ),
      );
    }
  });
}
