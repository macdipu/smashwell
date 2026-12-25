import 'package:smashwell_core/smashwell_core.dart';
import 'package:test/test.dart';

import 'support/balance_file.dart';
import 'support/game_levels.dart';
import 'support/glass_files.dart';
import 'support/segments.dart';
import 'support/well.dart';

/// The rooms of a whole run, from the real segments: world after world, and
/// then Endless.
void main() {
  final balance = Balance.parse(balanceText());
  final segments = gameSegments(balance);
  final builder = RoomBuilder(
    balance,
    segments: segments,
    safeRooms: gameSafeRooms(segments, balance),
  );

  /// The first world that has segments. Those of worlds 1 and 2 come with T022.
  const firstWorld = 3;

  /// Every plan as text, to compare two of them.
  String textOf(RoomPlan plan) => [
    '${plan.world} ${plan.depth} ${plan.speed}',
    for (final pane in plan.panes)
      '${pane.type.name} ${pane.depth} ${pane.gapX} ${pane.gapZ} ${pane.group}',
    for (final gem in plan.gems)
      '${gem.kind.name} ${gem.x} ${gem.depth} ${gem.z} ${gem.isCircling}',
    for (final item in plan.powerUps)
      '${item.kind.name} ${item.x} ${item.depth} ${item.z}',
    for (final door in plan.doors)
      'door ${door.depth} ${door.buttonX} ${door.buttonDepth} ${door.buttonZ}',
    for (final rods in plan.rods) 'rods ${rods.depth} ${rods.turn}',
    for (final wind in plan.winds)
      'wind ${wind.depth} ${wind.height} ${wind.turn}',
  ].join('\n');

  WellGameSim runOf(RunRooms rooms, {Balance? rules}) => WellGameSim(
    rules ?? balance,
    seed: rooms.seed,
    glass: gameGlass,
    rooms: rooms.planOf,
  );

  /// Falls without a throw until [until], with new balls after every crash.
  List<GameEvent> fall(WellGameSim sim, bool Function(GameState) until) {
    final events = <GameEvent>[];
    while (!until(sim.state)) {
      inside(sim).ballCount = 1000;
      events.addAll(sim.step());
    }
    return events;
  }

  group('a run with the real segments', () {
    test('goes through every world and on into Endless, 6 rooms each', () {
      final sim = runOf(RunRooms(builder, seed: 5, firstWorld: firstWorld));
      var worst = 0.0;
      final events = <GameEvent>[];
      while (!(sim.state.world == 0 && sim.state.room == 8)) {
        inside(sim).ballCount = 1000;
        final before = sim.state.cameraDepth;
        events.addAll(sim.step());
        final speed = (sim.state.cameraDepth - before) * stepsPerSecond;
        if (speed > worst) worst = speed;
      }
      final worlds = [
        for (var w = firstWorld; w <= balance.worldCount; w++) w,
        0,
      ];
      expect([
        for (final event in events.whereType<WorldEntered>()) event.world,
      ], worlds);
      expect(
        [
          for (final event in events.whereType<RoomEntered>())
            (event.world, event.room),
        ],
        [
          for (final world in worlds)
            for (var room = 1; room <= (world == 0 ? 8 : roomsPerWorld); room++)
              (world, room),
        ],
      );
      expect(
        events.whereType<RoomEnded>(),
        hasLength(events.whereType<RoomEntered>().length - 1),
      );
      expect(events.whereType<Crashed>(), isNotEmpty);
      expect(events.whereType<RunEnded>(), isEmpty);
      // The depths of all worlds add up, then 7 rooms of Endless.
      var depth = 0.0;
      for (final world in worlds.where((world) => world != 0)) {
        depth += balance.roomDepth(world) * roomsPerWorld;
      }
      expect(sim.state.roomStartDepth, closeTo(depth + 7 * 360, 1e-6));
      // Nothing ever falls faster than Endless.
      expect(worst, closeTo(balance.endlessMaxSpeed, 1e-6));
    });

    test('can begin in any world', () {
      for (final world in [3, 12, 13, 24, 0]) {
        final sim = runOf(RunRooms(builder, seed: 1, firstWorld: world));
        final events = fall(sim, (state) => state.step == 1);
        expect(events, [
          WorldEntered(world: world),
          RoomEntered(world: world, room: 1),
        ]);
        expect(
          sim.state.roomEndDepth,
          closeTo(world == 0 ? 360 : balance.roomDepth(world), 1e-9),
        );
      }
      for (final world in [-1, 25]) {
        expect(
          () => RunRooms(builder, seed: 1, firstWorld: world),
          throwsRangeError,
        );
      }
    });

    test('begins in world 1 unless told otherwise', () {
      final made = RoomBuilder(balance, segments: testSegments(balance));
      final rooms = RunRooms(made, seed: 4);
      expect(rooms.planOf(0).world, 1);
      expect(rooms.planOf(6).world, 2);
      expect(rooms.planOf(144).world, 0);
    });

    test('has the same rooms for the same seed, and others for another', () {
      RunRooms rooms(int seed) => RunRooms(builder, seed: seed, firstWorld: 24);
      List<String> plans(RunRooms rooms) => [
        for (var index = 0; index < 16; index++) textOf(rooms.planOf(index)),
      ];
      final first = plans(rooms(9));
      expect(plans(rooms(9)), first);
      final other = plans(rooms(10));
      for (final (i, plan) in first.indexed) {
        expect(plan, isNot(other[i]), reason: 'room $i');
      }
      // Each room of Endless is a new one.
      expect(first.toSet(), hasLength(first.length));
    });
  });

  group('Endless', () {
    test('falls at 12 m/s from its first room', () {
      final sim = runOf(RunRooms(builder, seed: 2, firstWorld: 0));
      for (var room = 1; room <= 4; room++) {
        expect(sim.state.room, room);
        expect(sim.state.fallSpeed, 12);
        expect(sim.state.roomEndDepth - sim.state.roomStartDepth, 360);
        fall(sim, (state) => state.room > room);
      }
    });

    test('with a slower start gets faster by the step in each room, up to the '
        'most', () {
      final slower = Balance.fromJson(
        balanceJson()..['endlessStartSpeed'] = 11.5,
      );
      final made = RoomBuilder(slower, segments: gameSegments(slower));
      final sim = runOf(RunRooms(made, seed: 2, firstWorld: 0), rules: slower);
      final events = <GameEvent>[];
      for (final (i, speed) in [11.5, 11.7, 11.9, 12, 12, 12].indexed) {
        expect(sim.state.room, i + 1);
        expect(sim.state.fallSpeed, closeTo(speed, 1e-9));
        expect(
          sim.state.roomEndDepth - sim.state.roomStartDepth,
          closeTo(speed * 30, 1e-9),
        );
        events.addAll(fall(sim, (state) => state.room > i + 1));
      }
      // It stays one world for the rules, whatever each room looks like.
      expect(events.whereType<WorldEntered>(), hasLength(1));
    });
  });

  group('getting rooms ready', () {
    test('changes no room', () {
      final plain = RunRooms(builder, seed: 3, firstWorld: 17);
      final ready = RunRooms(builder, seed: 3, firstWorld: 17);
      for (var index = 0; index < 12; index++) {
        // Sometimes not at all, sometimes in part.
        for (var i = 0; i < index % 4 * 3; i++) {
          ready.prepare();
        }
        expect(textOf(ready.planOf(index)), textOf(plain.planOf(index)));
      }
    });

    test('makes one try at a time, and the two rooms that a run begins '
        'with', () {
      // Two rooms that need more than one try.
      final seed = Iterable<int>.generate(1000).firstWhere(
        (seed) => [1, 2].every(
          (room) => builder.build(seed: seed, world: 18, room: room).tries > 2,
        ),
      );
      final tries = [
        for (final room in [1, 2])
          builder.build(seed: seed, world: 18, room: room).tries,
      ];
      final rooms = RunRooms(builder, seed: seed, firstWorld: 18);
      var calls = 0;
      while (!rooms.prepare()) {
        calls++;
      }
      expect(calls, tries[0] + tries[1]);
      // The rooms are there now, and are given without another try.
      final first = rooms.planOf(0);
      expect(rooms.planOf(0), same(first));
      expect(rooms.prepare(), isTrue);
      // Now the one after them is next.
      rooms.planOf(1);
      expect(rooms.prepare(), isFalse);
    });

    test('forgets the rooms before the one asked for', () {
      final rooms = RunRooms(builder, seed: 3, firstWorld: 14);
      final first = rooms.planOf(0);
      rooms.planOf(1);
      final again = rooms.planOf(0);
      expect(again, isNot(same(first)));
      expect(textOf(again), textOf(first));
    });

    test('a room that is asked for while another is half done is the right '
        'one', () {
      final seed = Iterable<int>.generate(1000).firstWhere(
        (seed) => builder.build(seed: seed, world: 18, room: 1).tries > 1,
      );
      final rooms = RunRooms(builder, seed: seed, firstWorld: 18);
      expect(rooms.prepare(), isFalse);
      final plain = RunRooms(builder, seed: seed, firstWorld: 18);
      expect(textOf(rooms.planOf(1)), textOf(plain.planOf(1)));
    });

    test('tells of a safe room once', () {
      final told = <BuiltRoom>[];
      // Nothing to build with, so all rooms are safe ones.
      final none = RoomBuilder(
        balance,
        segments: const [],
        safeRooms: gameSafeRooms(segments, balance),
      );
      final rooms = RunRooms(
        none,
        seed: 1,
        firstWorld: 24,
        onSafeRoom: told.add,
      );
      while (!rooms.prepare()) {}
      rooms
        ..planOf(0)
        ..planOf(0)
        ..planOf(1);
      expect([for (final room in told) room.number], [1, 2]);
      expect(told.every((room) => room.isSafe), isTrue);
      // Built ones are not told.
      RunRooms(
        builder,
        seed: 1,
        firstWorld: 14,
        onSafeRoom: (room) => fail('$room'),
      ).planOf(0);
    });

    test('without a safe room the error names the room, each time', () {
      final rooms = RunRooms(RoomBuilder(balance, segments: segments), seed: 1);
      final throws = throwsA(
        isA<RoomBuildException>().having(
          (error) => '$error',
          'text',
          contains('world 1, room 1, seed 1'),
        ),
      );
      expect(() => rooms.planOf(0), throws);
      expect(() => rooms.planOf(0), throws);
      expect(() {
        while (!rooms.prepare()) {}
      }, throws);
    });
  });
}
