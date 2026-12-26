import 'dart:math' as math;

import 'package:smashwell_core/smashwell_core.dart';
import 'package:test/test.dart';

import 'support/balance_file.dart';
import 'support/glass.dart';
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
    speed: balance.worldSpeed(math.min(index + 1, balance.worldCount)),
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
        (300, RoomEnded(world: 1, room: 1, ballsAtStart: 30, ballsAtEnd: 30)),
        (300, RoomEntered(world: 1, room: 2)),
        (600, RoomEnded(world: 1, room: 2, ballsAtStart: 30, ballsAtEnd: 30)),
        (600, WorldEntered(world: 2)),
        (600, RoomEntered(world: 2, room: 1)),
        (900, RoomEnded(world: 2, room: 1, ballsAtStart: 30, ballsAtEnd: 30)),
        (900, RoomEntered(world: 2, room: 2)),
        (1200, RoomEnded(world: 2, room: 2, ballsAtStart: 30, ballsAtEnd: 30)),
        (1200, WorldEntered(world: 0)),
        (1200, RoomEntered(world: 0, room: 1)),
        (1500, RoomEnded(world: 0, room: 1, ballsAtStart: 30, ballsAtEnd: 30)),
        (1500, RoomEntered(world: 0, room: 2)),
        (1800, RoomEnded(world: 0, room: 2, ballsAtStart: 30, ballsAtEnd: 30)),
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
        final world = math.min(sim.state.room, balance.worldCount);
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
        expect(ball.active, isTrue);
        expect((ball.depth - ball.previousDepth) * 60, closeTo(34, 1e-9));
      }
    });
  });

  group('across a room boundary', () {
    // Every room takes 300 steps, so the second one starts in step 300.
    WellGameSim twoRooms({
      List<PanePlacement> firstPanes = const [],
      List<PanePlacement> nextPanes = const [],
      List<GemPlacement> nextGems = const [],
      int startBalls = 30,
    }) => runOf(
      (index) => RoomPlan(
        world: index == 0 ? 1 : 2,
        depth: 20,
        speed: 4,
        panes: switch (index) {
          0 => firstPanes,
          1 => nextPanes,
          _ => const [],
        },
        gems: index == 1 ? nextGems : const [],
      ),
      rules: balanceWith(top: {'startBalls': startBalls}),
    );

    /// The events up to and with this step, each with its step.
    List<(int, GameEvent)> eventsTo(WellGameSim sim, int step) {
      final events = <(int, GameEvent)>[];
      while (sim.state.step < step && sim.state.phase == RunPhase.playing) {
        events.addAll(sim.step().map((event) => (sim.state.step, event)));
      }
      return events;
    }

    const gemBelow = GemPlacement(kind: GemKind.amber, x: 0, depth: 10, z: 0);

    test('a ball in the air flies on and hits what is in the next room', () {
      final sim = twoRooms(nextGems: [gemBelow]);
      eventsTo(sim, 289);
      throwNow(sim, straightDown);
      final ball = liveBalls(sim).single;
      eventsTo(sim, 300);
      expect(sim.state.world, 2);
      expect(liveBalls(sim).single, same(ball));
      final (step, _) = eventsTo(
        sim,
        330,
      ).singleWhere((entry) => entry.$2 is GemBroken);
      expect(step, greaterThan(300));
      expect((sim.state.ballCount, sim.state.streak), (32, 1));
    });

    test('the last ball keeps the run going, and a gem saves it', () {
      final sim = twoRooms(nextGems: [gemBelow], startBalls: 1);
      eventsTo(sim, 289);
      throwNow(sim, straightDown);
      eventsTo(sim, 300);
      expect((sim.state.world, sim.state.ballCount), (2, 0));
      expect(sim.state.phase, RunPhase.playing);
      eventsTo(sim, 600);
      expect(sim.state.phase, RunPhase.playing);
      expect(sim.state.ballCount, 3);
    });

    test('the last ball ends the run in the next room when its life ends', () {
      final sim = twoRooms(startBalls: 1);
      eventsTo(sim, 289);
      throwNow(sim, straightDown);
      final (step, end) = eventsTo(sim, 1000).last;
      // Thrown in step 290, and lives 3 s.
      expect(step, 470);
      expect(
        end,
        isA<RunEnded>()
            .having((end) => end.world, 'world', 2)
            .having((end) => end.room, 'room', 1),
      );
    });

    test('the second without a crash goes on, and is no longer', () {
      // The camera falls 4 m in 60 steps.
      final sim = twoRooms(
        firstPanes: const [PanePlacement(type: PaneType.flat, depth: 17.99)],
        nextPanes: const [
          PanePlacement(type: PaneType.flat, depth: 1.92),
          PanePlacement(type: PaneType.flat, depth: 1.99),
        ],
      );
      final events = eventsTo(sim, 340);
      expect(
        [
          for (final (step, event) in events)
            if (event is Crashed) step,
        ],
        [270, 330],
      );
      expect(
        [
          for (final (step, event) in events)
            if (event is PaneBroken) step,
        ],
        [270, 329, 330],
      );
      expect(sim.state.ballCount, 14);
    });

    test('at most 8 throws in any second still holds', () {
      final sim = twoRooms();
      eventsTo(sim, 289);
      final thrown = <int>[];
      while (sim.state.step < 360) {
        for (var tap = 0; tap < 8; tap++) {
          sim.throwBall(straightDown);
        }
        for (final event in sim.step()) {
          if (event is BallThrown) thrown.add(sim.state.step);
        }
      }
      expect(thrown, [
        for (final step in [290, 350])
          for (var n = 0; n < 8; n++) step,
      ]);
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
            speed: balance.worldSpeed(math.min(index + 1, balance.worldCount)),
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

  group('the look of a pane follows only from the seed, room and place', () {
    final four = [for (var p = 1; p <= 4; p++) cross(pattern: p)];
    const flat = PaneType.flat;

    /// Pattern and turn of the panes in one room, nearest first.
    List<(int, double)> looks(
      List<List<PanePlacement>> rooms,
      int room, {
      int seed = 5,
      List<ShardLayout> thick = const [],
    }) {
      final sim = WellGameSim(
        balance,
        seed: seed,
        glass: [...four, ...thick],
        rooms: (index) => RoomPlan(
          world: 1,
          depth: 20,
          speed: 4,
          panes: index < rooms.length ? rooms[index] : const [],
        ),
      );
      return [
        for (final pane in sim.state.panes)
          if (pane.depth ~/ 20 == room) (pane.pattern, pane.angle),
      ];
    }

    List<PanePlacement> panes(int count, {PaneType type = flat}) => [
      for (var i = 0; i < count; i++)
        PanePlacement(type: type, depth: 1.0 + i * 2),
    ];

    test('not from how many panes the rooms before it had', () {
      final wanted = looks([[], [], panes(8)], 2);
      expect(wanted, hasLength(8));
      expect(looks([panes(1), [], panes(8)], 2), wanted);
      expect(looks([panes(8), panes(5), panes(8)], 2), wanted);
    });

    test('not from the other panes of its room', () {
      final wanted = looks([panes(8)], 0);
      expect(looks([panes(3)], 0), wanted.take(3));
      // Thick glass with another number of patterns.
      final mixed = [
        for (final (i, pane) in panes(8).indexed)
          PanePlacement(type: i < 4 ? PaneType.thick : flat, depth: pane.depth),
      ];
      for (var count = 1; count <= 3; count++) {
        final thick = [
          for (var p = 1; p <= count; p++) cross(type: 'thick', pattern: p),
        ];
        expect(looks([mixed], 0, thick: thick).skip(4), wanted.skip(4));
      }
    });

    test('but it differs between rooms, places and seeds', () {
      final all = [
        for (var seed = 0; seed < 20; seed++)
          for (var room = 0; room < 4; room++)
            ...looks([for (var i = 0; i < 4; i++) panes(8)], room, seed: seed),
      ];
      expect(all, hasLength(20 * 4 * 8));
      expect({for (final (_, angle) in all) angle}, hasLength(all.length));
    });

    test('and neighbouring rooms are as mixed as one room', () {
      // The same place in rooms next to each other, for many seeds.
      final pairs = List.filled(16, 0);
      final turns = List.filled(16, 0);
      for (var seed = 0; seed < 400; seed++) {
        final rooms = [for (var i = 0; i < 5; i++) panes(1)];
        final seen = [
          for (var room = 0; room < 5; room++)
            looks(rooms, room, seed: seed).single,
        ];
        for (var room = 0; room < 4; room++) {
          final (pattern, angle) = seen[room];
          final (nextPattern, nextAngle) = seen[room + 1];
          pairs[(pattern - 1) * 4 + nextPattern - 1]++;
          final part = angle ~/ (math.pi / 2);
          turns[part * 4 + nextAngle ~/ (math.pi / 2)]++;
        }
      }
      // 100 each on average.
      expect(pairs, everyElement(inInclusiveRange(60, 140)));
      expect(turns, everyElement(inInclusiveRange(60, 140)));
    });
  });

  group('when the next room cannot be had', () {
    /// Everything a caller can see, to compare two moments.
    List<Object?> seen(WellGameSim sim) {
      final state = sim.state;
      return [
        (state.step, state.phase, state.ballCount, state.streak),
        (state.cameraDepth, state.previousCameraDepth, state.fallSpeed),
        (state.world, state.room, state.roomStartDepth, state.roomEndDepth),
        for (final ball in state.balls)
          (ball.active, ball.id, ball.depth, ball.previousDepth),
        for (final pane in state.panes) (pane.id, pane.depth, pane.angle),
        for (final gem in state.gems) (gem.id, gem.depth, gem.isBroken),
      ];
    }

    RoomPlan short(int index) => RoomPlan(
      world: 1 + index % 3,
      depth: 20,
      speed: 4.0 + index % 4,
      panes: const [PanePlacement(type: PaneType.flat, depth: 7)],
      gems: const [GemPlacement(kind: GemKind.star, x: 0, depth: 5, z: 0)],
    );

    test('the step changes nothing, and the same room is asked for again', () {
      final asked = <int>[];
      var failures = 0;
      final sim = runOf((index) {
        asked.add(index);
        // Three times each for two rooms.
        if ((index == 9 || index == 11) && failures < 3) {
          failures++;
          throw FormatException('no room $index');
        }
        failures = 0;
        return short(index);
      });
      final calm = runOf(short);
      var failed = 0;
      while (calm.state.phase == RunPhase.playing && calm.state.step < 4000) {
        if (calm.state.step % 40 == 0) {
          sim.throwBall(straightDown);
          calm.throwBall(straightDown);
        }
        final expected = calm.step();
        List<GameEvent>? events;
        while (events == null) {
          final before = seen(sim);
          try {
            events = sim.step();
          } on FormatException {
            failed++;
            expect(seen(sim), before);
          }
        }
        expect(events, expected);
        expect(seen(sim), seen(calm));
      }
      expect(failed, 6);
      expect(asked.where((index) => index == 9), hasLength(4));
      expect(asked.where((index) => index == 11), hasLength(4));
      expect(asked.toSet().toList(), [for (var i = 0; i <= asked.last; i++) i]);
    });

    test('a pane without a shard file is named, and nothing is half added', () {
      final asked = <int>[];
      final sim = runOf((index) {
        asked.add(index);
        final room = short(index);
        return index < 9
            ? room
            : RoomPlan(
                world: 1,
                depth: 20,
                speed: 4,
                panes: [
                  ...room.panes,
                  const PanePlacement(type: PaneType.thick, depth: 9),
                ],
                gems: room.gems,
              );
      });
      final refused = throwsA(
        isA<ArgumentError>().having(
          (error) => error.message,
          'message',
          allOf(contains('room 9'), contains('thick'), contains('shard file')),
        ),
      );
      // The step in which a run without the bad room asks for room 9.
      var last = 0;
      final calm = runOf((index) {
        last = index;
        return short(index);
      });
      while (last < 9) {
        refill(calm);
        calm.step();
      }
      while (sim.state.step < calm.state.step - 1) {
        refill(sim);
        sim.step();
      }
      expect(asked.last, 8);
      final before = seen(sim);
      final count = asked.length;
      for (var n = 1; n <= 500; n++) {
        expect(sim.step, refused);
        expect(asked.length, count + n);
        expect(asked.last, 9);
      }
      expect(seen(sim), before);
    });
  });

  test('rooms of the shortest time and depth can be played', () {
    // 1 m takes 60 steps.
    final sim = runOf((index) => empty(index, depth: 1, speed: 1));
    final entered = <int>[];
    while (sim.state.step < 300) {
      if (sim.step().whereType<RoomEntered>().isNotEmpty) {
        entered.add(sim.state.step);
      }
    }
    expect(entered, [1, 60, 120, 180, 240, 300]);
    expect(sim.state.cameraDepth, 5);
  });

  group('a room is refused if', () {
    /// [words] must be in the message.
    void refused(String name, RoomPlan plan, List<String> words) {
      test(name, () {
        var asked = 0;
        expect(
          () => runOf((_) {
            // Otherwise a room that is far too small would hang the test.
            if (++asked > 10000) throw StateError('asked for too many rooms');
            return plan;
          }),
          throwsA(
            isA<ArgumentError>().having(
              (error) => error.message,
              'message',
              allOf([for (final word in words) contains(word)]),
            ),
          ),
        );
      });
    }

    RoomPlan sized(double depth, double speed) =>
        RoomPlan(world: 1, depth: depth, speed: speed);

    for (final depth in [
      0.0,
      -9.0,
      1e-6,
      0.99,
      10001.0,
      1e300,
      double.infinity,
      double.nan,
    ]) {
      refused('its depth is $depth', sized(depth, 4), ['depth', '$depth']);
    }
    for (final speed in [0.0, -4.0, double.infinity, double.nan]) {
      refused('its speed is $speed', sized(9, speed), ['speed', '$speed']);
    }
    // Would give a depth above 0 divided by a speed above 0.
    refused('both are below 0', sized(-9, -4), ['depth', '-9']);
    // 59 steps.
    refused('it lasts under 1 s', sized(59, 60), ['second', '59']);
    refused('it lasts no time', sized(9, 1e300), ['second']);
    refused('it lasts over an hour', sized(9, 0.002), ['second']);
    refused('it lasts for ever', sized(9000, 1e-320), ['second']);
    for (final world in [-1, 25]) {
      refused(
        'its world is $world',
        RoomPlan(world: world, depth: 9, speed: 4),
        ['world', '$world'],
      );
    }

    // The bad one is second, so its number is 1.
    RoomPlan withGem({double x = 0, double depth = 5, double z = 0}) =>
        RoomPlan(
          world: 1,
          depth: 9,
          speed: 4,
          gems: [
            const GemPlacement(kind: GemKind.amber, x: 0, depth: 1, z: 0),
            GemPlacement(kind: GemKind.jade, x: x, depth: depth, z: z),
          ],
        );
    for (final depth in [0.0, 9.0, 10.0, -1.0, double.nan, double.infinity]) {
      refused(
        'a pane is at $depth of 9 m',
        RoomPlan(
          world: 1,
          depth: 9,
          speed: 4,
          panes: [
            const PanePlacement(type: PaneType.flat, depth: 1),
            PanePlacement(type: PaneType.flat, depth: depth),
          ],
        ),
        ['pane 1', 'depth', '$depth'],
      );
      refused('a gem is at $depth of 9 m', withGem(depth: depth), [
        'gem 1',
        'depth',
        '$depth',
      ]);
    }
    for (final bad in [double.nan, double.infinity, double.negativeInfinity]) {
      refused('the x of a gem is $bad', withGem(x: bad), ['gem 1: x', '$bad']);
      refused('the z of a gem is $bad', withGem(z: bad), ['gem 1: z', '$bad']);
    }
    // A gem is 0.45 m in radius and the shaft 3 m.
    for (final (x, z) in [
      (50.0, 0.0),
      (2.56, 0.0),
      (0.0, -2.56),
      (1.9, 1.9),
      (1e200, 0.0),
    ]) {
      refused('a gem at x $x, z $z is not inside', withGem(x: x, z: z), [
        'gem 1',
        'x',
        '$x',
        'z',
        '$z',
        'shaft',
      ]);
    }

    test('a gem crosses the wall, but not if it only touches it', () {
      for (var i = 0; i < 360; i++) {
        final angle = i * math.pi / 180;
        runOf(
          (_) => withGem(x: 2.55 * math.cos(angle), z: 2.55 * math.sin(angle)),
        );
      }
    });

    test('a gem does not fit by the sizes in the balance', () {
      final plan = withGem(x: 2.55);
      final big = balanceWith(physics: {'gemRadius': 0.46});
      expect(() => runOf((_) => plan, rules: big), throwsArgumentError);
      final small = balanceWith(physics: {'gemRadius': 0.2});
      runOf((_) => withGem(x: 2.8), rules: small);
    });
  });
}
