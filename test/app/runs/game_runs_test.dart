import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:smashwell/app/analytics/run_analytics.dart';
import 'package:smashwell/app/runs/game_runs.dart';
import 'package:smashwell_core/smashwell_core.dart';

import '../analytics/recording_sink.dart';
import 'game_levels.dart';

/// Counts the tries of the builder around it.
class _CountingBuilder implements RoomBuilder {
  _CountingBuilder(this._builder);

  final RoomBuilder _builder;
  int tries = 0;

  @override
  RoomWork begin({required int seed, required int world, required int room}) =>
      _CountingWork(this, _builder.begin(seed: seed, world: world, room: room));
  @override
  BuiltRoom build({required int seed, required int world, required int room}) =>
      throw UnimplementedError();
  @override
  int firstRoomOf(int world) => _builder.firstRoomOf(world);
  @override
  (int, int) roomOfRun(int index) => _builder.roomOfRun(index);
}

class _CountingWork implements RoomWork {
  _CountingWork(this._counter, this._work);

  final _CountingBuilder _counter;
  final RoomWork _work;

  @override
  BuiltRoom? tryOnce() {
    _counter.tries++;
    return _work.tryOnce();
  }
}

void main() {
  final balance = gameBalance();
  // It never runs out of balls, so it falls on without a throw.
  final endless = gameBalance(startBalls: 1000000);
  final builder = gameBuilder(balance);

  GameSim start(GameRuns runs) => runs.start() as GameSim;

  /// Until no more frame is asked for. Returns how many there were.
  Future<int> pumpAll(WidgetTester tester) async {
    var frames = 0;
    while (tester.binding.hasScheduledFrame) {
      await tester.pump(const Duration(milliseconds: 16));
      expect(++frames, lessThan(500));
    }
    return frames;
  }

  testWidgets('a run goes through the 6 rooms of world 1 into world 2 and 3', (
    tester,
  ) async {
    final sink = RecordingSink();
    final runs = gameRuns(endless, builder: builder);
    final sim = start(runs);
    final record = RunAnalytics(sink: sink, countRun: () => 1).start(sim.state);
    final entered = <GameEvent>[];
    while (sim.state.world < 3) {
      final events = sim.step();
      if (events.isEmpty) continue;
      record.onEvents(events, sim.state);
      entered.addAll(
        events.where((event) => event is WorldEntered || event is RoomEntered),
      );
    }
    record.left(sim.state);
    expect(entered, [
      const WorldEntered(world: 1),
      for (var room = 1; room <= 6; room++) RoomEntered(world: 1, room: room),
      const WorldEntered(world: 2),
      for (var room = 1; room <= 6; room++) RoomEntered(world: 2, room: room),
      const WorldEntered(world: 3),
      const RoomEntered(world: 3, room: 1),
    ]);
    // Where docs/levels.md says that it begins.
    expect(sim.state.roomStartDepth, closeTo(1548, 1e-6));
    final ends = sink.events.where((event) => event['event'] == 'room_end');
    expect(
      [for (final end in ends) (end['world'], end['room'])],
      [
        for (final world in [1, 2])
          for (var room = 1; room <= 6; room++) (world, room),
      ],
    );
    expect(sink.events.first, containsPair('world', 1));
    expect(sink.events.last, containsPair('event', 'run_end'));
    expect(sink.events.last, containsPair('world', 3));
    expect(sink.events.last, containsPair('room', 1));
    // Every crash belongs to the room between two ends.
    var place = (1, 1);
    for (final event in sink.events) {
      if (event['event'] == 'crash') {
        expect((event['world'], event['room']), place);
      } else if (event['event'] == 'room_end') {
        place = place.$2 == 6 ? (place.$1 + 1, 1) : (place.$1, place.$2 + 1);
      }
    }
    await pumpAll(tester);
  });

  testWidgets('no frame makes more than one try, and no step has to', (
    tester,
  ) async {
    final counter = _CountingBuilder(builder);
    // World 13 needs the most tries.
    final runs = gameRuns(endless, builder: counter, firstWorld: 13);
    Future<void> frame() async {
      final before = counter.tries;
      await tester.pump(const Duration(milliseconds: 16));
      expect(counter.tries - before, lessThanOrEqualTo(1));
    }

    while (tester.binding.hasScheduledFrame) {
      await frame();
    }
    expect(counter.tries, greaterThan(1), reason: 'made before Play');
    for (var run = 0; run < 3; run++) {
      final before = counter.tries;
      final sim = start(runs);
      expect(counter.tries, before, reason: 'Play builds nothing');
      while (sim.state.room < 4) {
        final before = counter.tries;
        sim.step();
        expect(counter.tries, before);
        await frame();
      }
    }
    await pumpAll(tester);
  });

  testWidgets('a run that starts before its rooms are ready has the same', (
    tester,
  ) async {
    final early = start(gameRuns(balance, builder: builder, firstSeed: 9));
    final runs = gameRuns(balance, builder: builder, firstSeed: 9);
    await pumpAll(tester);
    expect(thingsOf(start(runs).state), thingsOf(early.state));
    await pumpAll(tester);
  });

  testWidgets('every run has its own seed, which gives the same run again', (
    tester,
  ) async {
    final lines = <String>[];
    final runs = gameRuns(
      endless,
      builder: builder,
      firstSeed: 41,
      log: lines.add,
    );
    String play(GameSim sim) {
      final events = StringBuffer();
      while (sim.state.room < 3) {
        if (sim.state.step % 40 == 0) {
          sim.throwBall(Aim(x: 0.05, depth: 1, z: 0.02));
        }
        sim.step().forEach(events.writeln);
      }
      return '$events${thingsOf(sim.state)}';
    }

    final first = start(runs);
    final second = start(runs);
    expect(runs.seedOf(first), 41);
    expect(runs.seedOf(second), 42);
    expect(lines, [
      'SMASHWELL RUN seed 41: starts in world 1',
      'SMASHWELL RUN seed 42: starts in world 1',
    ]);
    final played = play(first);
    expect(play(second), isNot(played));
    final again = gameRuns(endless, builder: builder, firstSeed: 41);
    expect(play(start(again)), played);
    await pumpAll(tester);
  });

  testWidgets('runs can begin in a later world, or in Endless', (tester) async {
    for (final world in [2, 24, 0]) {
      final sim = start(gameRuns(balance, builder: builder, firstWorld: world));
      expect(sim.state.world, world);
      expect(sim.state.room, 1);
      expect(sim.state.cameraDepth, 0);
    }
    await pumpAll(tester);
  });

  testWidgets('a run that is asked for too early starts after loading', (
    tester,
  ) async {
    final lines = <String>[];
    final runs = GameRuns(
      balance,
      glass: gameGlass,
      newSeed: () => 5,
      log: lines.add,
    );
    final sim = runs.start();
    expect(sim, isA<Future<GameSim>>());
    await tester.runAsync(() => runs.load(rootBundle));
    expect(runs.seedOf(await sim), 5);
    expect(runs.start(), isA<GameSim>());
    expect(lines.first, startsWith('SMASHWELL LEVELS ready after '));
    expect(
      lines.first,
      endsWith(
        '${segmentTexts.length} segments, ${safeTexts.length} safe rooms',
      ),
    );
    await pumpAll(tester);
  });

  testWidgets('without any level file, runs have plain rooms', (tester) async {
    final lines = <String>[];
    final runs = gameRuns(
      endless,
      builder: RoomBuilder(balance, segments: const []),
      log: lines.add,
    );
    await pumpAll(tester);
    expect(lines, isEmpty);
    final sim = start(runs);
    final entered = <GameEvent>[];
    while (sim.state.world < 2 || sim.state.room < 2) {
      entered.addAll(sim.step().whereType<RoomEntered>());
    }
    expect(entered, [
      for (var room = 1; room <= 6; room++) RoomEntered(world: 1, room: room),
      for (var room = 1; room <= 2; room++) RoomEntered(world: 2, room: room),
    ]);
    expect(sim.state.roomStartDepth, closeTo(720 + 138, 1e-6));
    expect(sim.state.panes.where((pane) => pane.isWhole), isNotEmpty);
    final plain = lines.where((line) => line.contains('uses a plain room'));
    expect(plain, hasLength(8));
    expect(plain.last, contains('world 2, room 2, seed 1'));
    await pumpAll(tester);
  });

  testWidgets('one room that cannot be built is plain, the others are not', (
    tester,
  ) async {
    // World 1 has only a safe room 1.
    final levels = readSafe(balance, 'w01_r1_meet.json');
    final lines = <String>[];
    final runs = gameRuns(endless, builder: levels, log: lines.add);
    await pumpAll(tester);
    final sim = start(runs);
    expect(lines.where((line) => line.contains('safe room after')), [
      contains('world 1, room 1'),
    ]);
    expect(lines.where((line) => line.contains('uses a plain room')), [
      contains('world 1, room 2'),
    ]);
    expect(sim.state.panes, isNotEmpty);
    await pumpAll(tester);
  });
}
