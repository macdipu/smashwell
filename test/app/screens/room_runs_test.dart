// The room of the gate 2 build against docs/levels.md.
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:smashwell/app/screens/room_runs.dart';
import 'package:smashwell/render/well/well_models.dart';
import 'package:smashwell/render/well/well_scene.dart';
import 'package:smashwell_core/smashwell_core.dart';

import 'harness.dart';

typedef _Json = Map<String, dynamic>;

/// Passes everything on, as something that times the steps would.
class _WrappedSim implements GameSim {
  _WrappedSim(this._sim);

  final GameSim _sim;

  @override
  GameState get state => _sim.state;
  @override
  List<GameEvent> step() => _sim.step();
  @override
  void throwBall(Aim aim) => _sim.throwBall(aim);
  @override
  void usePowerUp() => _sim.usePowerUp();
  @override
  void continueRun() => _sim.continueRun();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final balance = loadBalance();
  final glass = [
    for (final pattern in WellModels.flatPatterns)
      ShardLayout.parse(
        File('assets/models/glass_flat_break_0$pattern.json')
            .readAsStringSync(),
      ),
  ];
  final file = File(RoomRuns.roomPath).readAsStringSync();
  final runs = RoomRuns(balance, glass, file);

  /// The first [count] rooms of a run.
  List<RoomPlan> roomsOf(int seed, [int count = 14]) {
    final rooms = runs.rooms(seed);
    return [for (var i = 0; i < count; i++) rooms(i)];
  }

  final room = roomsOf(1, 1).single;
  final paneDepths = [for (final pane in room.panes) pane.depth]..sort();
  final gemDepths = [for (final gem in room.gems) gem.depth]..sort();
  final speeds = [
    for (var world = 1; world <= RoomRuns.lastSpeed; world++)
      balance.worldSpeed(world),
  ];

  group('fairness', () {
    test('R1: every pane can be seen for 2.5 s at every speed', () {
      // All glass is see-through, so only fog could hide it.
      expect(room.panes.map((pane) => pane.type).toSet(), {PaneType.flat});
      for (final speed in speeds) {
        expect(WellScene.fogStart / speed, greaterThanOrEqualTo(2.5));
      }
    });

    test('every gem can be seen and hit for 2.5 s at every speed', () {
      // The narrowest phones are 21:9.
      final sideways =
          math.tan(balance.physics.verticalFovDegrees * math.pi / 360) * 9 / 21;
      for (final gem in room.gems) {
        final leaves = math.sqrt(gem.x * gem.x + gem.z * gem.z) / sideways;
        for (final speed in speeds) {
          expect(
            (WellScene.fogStart - leaves) / speed,
            greaterThanOrEqualTo(2.5),
          );
        }
      }
    });

    test('R2: no pane in the first 3 s, at every speed', () {
      for (final speed in speeds) {
        expect(paneDepths.first, greaterThanOrEqualTo(3 * speed));
      }
      expect(gemDepths.first, greaterThanOrEqualTo(3 * speeds.first));
    });

    test('R3: the first pane is alone, with no gem within 1 s', () {
      for (final depth in gemDepths) {
        expect(
          (depth - paneDepths.first).abs(),
          greaterThanOrEqualTo(speeds.first),
        );
      }
    });

    test('R4: no segment twice in a row, also not where the room repeats', () {
      final segments = ((jsonDecode(file) as _Json)['segments'] as List)
          .cast<_Json>();
      final ids = [for (final segment in segments) segment['id']];
      for (var i = 0; i < ids.length; i++) {
        expect(ids[i], isNot(ids[(i + 1) % ids.length]));
      }
      for (final segment in segments) {
        expect(segment['depth'], inInclusiveRange(8, 16));
      }
    });

    test('R5 and R6: there are no doors', () {
      expect(file, isNot(contains('door')));
    });

    test('R7: panes and gem value match the budget of world 1', () {
      expect(room.panes, hasLength(8));
      expect(room.gems, hasLength(10));
      expect(room.gems.map((gem) => gem.kind).toSet(), {GemKind.amber});
    });
  });

  test('gems do not touch glass', () {
    for (final gem in gemDepths) {
      for (final pane in paneDepths) {
        expect((gem - pane).abs(), greaterThan(1.5));
      }
    }
  });

  test('a room lasts 30 s at first, then gets faster up to world 12', () {
    final rooms = roomsOf(5);
    expect(rooms.first.steps, 30 * stepsPerSecond);
    for (final (index, plan) in rooms.indexed) {
      expect(plan.world, 1, reason: 'the look stays');
      expect(plan.depth, 120);
      expect(plan.speed, speeds[math.min(index, RoomRuns.lastSpeed - 1)]);
    }
  });

  test('each repeat has one gem fewer, down to 4, and all its panes', () {
    final rooms = roomsOf(5);
    expect(rooms.map((plan) => plan.gems.length), [
      10,
      9,
      8,
      7,
      6,
      5,
      4,
      4,
      4,
      4,
      4,
      4,
      4,
      4,
    ]);
    for (final plan in rooms) {
      expect([for (final pane in plan.panes) pane.depth], paneDepths);
    }
  });

  test('the room file says how many gems go, and how many stay', () {
    RoomRuns tuned(int fewer, int least) {
      final json = jsonDecode(file) as _Json;
      json['repeat'] = {'fewerGems': fewer, 'leastGems': least};
      return RoomRuns(balance, glass, jsonEncode(json));
    }

    List<int> counts(RoomRuns runs) {
      final rooms = runs.rooms(1);
      return [for (var i = 0; i < 5; i++) rooms(i).gems.length];
    }

    expect(counts(tuned(3, 2)), [10, 7, 4, 2, 2]);
    expect(counts(tuned(0, 4)), [10, 10, 10, 10, 10]);
    expect(() => tuned(1, 0), throwsFormatException);
    expect(() => tuned(1, 11), throwsFormatException);
    expect(() => tuned(-1, 4), throwsFormatException);
  });

  test('fewer gems leave no long empty stretch, also between rooms', () {
    double longest(Iterable<double> depths) {
      final sorted = depths.toList()..sort();
      var most = 0.0;
      for (var i = 1; i < sorted.length; i++) {
        most = math.max(most, sorted[i] - sorted[i - 1]);
      }
      return most;
    }

    final rooms = roomsOf(5);
    final gems = [
      for (final (index, plan) in rooms.indexed)
        for (final gem in plan.gems) index * 120 + gem.depth,
    ];
    final panes = [
      for (final (index, plan) in rooms.indexed)
        for (final pane in plan.panes) index * 120 + pane.depth,
    ];
    // Even spacing of 4 gems would leave 30 m.
    expect(longest(gems), lessThan(40));
    // No worse than in the full room.
    expect(longest([...gems, ...panes]), lessThanOrEqualTo(19));
  });

  test('every room is one that the rules can play', () {
    final physics = balance.physics;
    for (final seed in [1, 2, 3]) {
      for (final plan in roomsOf(seed)) {
        plan.check();
        expect(plan.depth, greaterThan(100));
        for (final gem in plan.gems) {
          expect(
            math.sqrt(gem.x * gem.x + gem.z * gem.z) + physics.gemRadius,
            lessThan(physics.shaftRadius - physics.ballRadius),
          );
        }
      }
    }
  });

  test('every repeat is turned, and gems stay in their places in it', () {
    final rooms = roomsOf(5);
    double bearing(RoomPlan plan) {
      final gem = plan.gems.last;
      return math.atan2(gem.z, gem.x);
    }

    final bearings = rooms.map((plan) => bearing(plan).toStringAsFixed(3));
    expect(bearings.toSet(), hasLength(rooms.length));
    for (final plan in rooms) {
      for (final a in plan.gems) {
        final b = room.gems.singleWhere((gem) => gem.depth == a.depth);
        expect(
          math.sqrt(a.x * a.x + a.z * a.z),
          closeTo(math.sqrt(b.x * b.x + b.z * b.z), 1e-9),
        );
      }
    }
    // Some are mirrored: the way round from one gem to the next swaps.
    double way(RoomPlan plan) {
      GemPlacement at(double depth) =>
          plan.gems.singleWhere((gem) => gem.depth == depth);
      final (a, b) = (at(37), at(73));
      return (a.x * b.z - a.z * b.x).sign;
    }

    expect(rooms.map(way).toSet(), {-1.0, 1.0});
  });

  test('a run of a few rooms shows all four break patterns', () {
    for (final seed in [1, 2, 3]) {
      final sim = runs.start(seed);
      expect(
        sim.state.panes.map((pane) => pane.pattern).toSet(),
        WellModels.flatPatterns.toSet(),
      );
    }
  });

  test('the same seed gives the same run, another seed another', () {
    String play(int seed) {
      final sim = runs.start(seed);
      final events = StringBuffer();
      while (sim.state.phase == RunPhase.playing && sim.state.step < 2400) {
        if (sim.state.step % 40 == 0) {
          sim.throwBall(Aim(x: 0.05, depth: 1, z: 0.02));
        }
        sim.step().forEach(events.writeln);
      }
      return '$events';
    }

    expect(play(7), play(7));
    expect(play(7), isNot(play(8)));
  });

  test('knows the seed of its runs', () {
    final first = runs.start(41);
    final second = runs.start(4294967295);
    expect(runs.seedOf(first), 41);
    expect(runs.seedOf(second), 4294967295);
    expect(runs.seedOf(_WrappedSim(first)), 41);
  });

  /// Whether glass is left in the camera's way, as a player can see.
  bool blocks(PaneState pane) {
    final layout = glass.singleWhere((g) => g.pattern == pane.pattern);
    var released = 0;
    for (var id = 0; id < layout.count; id++) {
      if (pane.isReleased(id)) released |= 1 << id;
    }
    return layout.touching(
          released,
          x: 0,
          z: 0,
          radius: balance.physics.cameraRadius,
        ) !=
        0;
  }

  /// Aims at the next thing ahead, as a player who leads a little would.
  /// Throws at most every [pause] steps.
  GameSim playWell(int seed, {required int until, int pause = 24}) {
    final sim = runs.start(seed);
    // When each thing was aimed at. A miss is tried again.
    final tried = <int, int>{};
    var next = 0;
    while (sim.state.phase == RunPhase.playing && sim.state.step < until) {
      final state = sim.state;
      bool isOpen(int id) => state.step - (tried[id] ?? -45) >= 45;
      if (state.step >= next) {
        final targets = [
          for (final gem in state.gems)
            if (!gem.isBroken && isOpen(gem.id))
              (gem.id, gem.x, gem.depth, gem.z),
          for (final pane in state.panes)
            if (blocks(pane) && isOpen(pane.id))
              (pane.id, 0.0, pane.depth, 0.0),
        ]..sort((a, b) => a.$3.compareTo(b.$3));
        final (id, x, depth, z) = targets.first;
        final ahead = depth - state.cameraDepth;
        if (ahead < 20 && ahead > 1) {
          // What it will be from the camera when the ball gets there.
          final then = ahead * 30 / (30 + state.fallSpeed);
          sim.throwBall(Aim(x: x, depth: then, z: z));
          tried[id] = state.step;
          next = state.step + pause;
        }
      }
      sim.step();
    }
    return sim;
  }

  test('one room can be played to its end, and pays back its throws', () {
    for (var seed = 1; seed <= 20; seed++) {
      final sim = playWell(seed, until: 1800);
      expect(sim.state.phase, RunPhase.playing);
      expect(sim.state.cameraDepth, closeTo(120, 1e-9));
      expect(sim.state.ballCount, greaterThanOrEqualTo(balance.startBalls));
    }
  });

  test('a player who never throws crashes four times and is out', () {
    final sim = runs.start(1);
    final events = <GameEvent>[];
    while (sim.state.phase == RunPhase.playing) {
      events.addAll(sim.step());
    }
    expect(events.whereType<Crashed>(), hasLength(4));
    expect((events.last as RunEnded).depth, closeTo(paneDepths[3], 0.1));
  });

  group('refuses a room file with', () {
    void refuses(String name, void Function(_Json room) damage) =>
        test(name, () {
          final json = jsonDecode(file) as _Json;
          damage(json);
          expect(
            () => RoomRuns(balance, glass, jsonEncode(json)),
            throwsA(anything),
          );
        });

    List<_Json> items(_Json room, int segment) =>
        (((room['segments'] as List)[segment] as _Json)['items'] as List)
            .cast();

    refuses(
      'an unknown type',
      (room) => items(room, 2).first['type'] = 'gapPane',
    );
    refuses('a missing field', (room) => items(room, 1).first.remove('z'));
    refuses('a gem in the wall', (room) => items(room, 1).first['x'] = 0.9);
    refuses(
      'a pane below its segment',
      (room) => items(room, 2).first['y'] = 11,
    );
    refuses(
      'the wrong depth',
      (room) => (room['segments'] as List).removeLast(),
    );
  });
}
