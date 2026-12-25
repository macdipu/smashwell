import 'dart:convert';
import 'dart:io';
import 'dart:ui' show TimingsCallback;

import 'package:flutter_test/flutter_test.dart';
import 'package:smashwell/app/analytics/analytics_file.dart';
import 'package:smashwell/app/analytics/run_analytics.dart';
import 'package:smashwell_core/scripted.dart';
import 'package:smashwell_core/smashwell_core.dart';

import '../../render/well/fake_sim.dart';
import '../screens/harness.dart' show loadBalance;
import 'recording_sink.dart';

const _flatCrash = Crashed(
  paneId: 1,
  type: PaneType.flat,
  ballsLost: 8,
  ballsLeft: 0,
);

/// Knows who listens to frame times. Flutter itself does too.
class _Binding extends AutomatedTestWidgetsFlutterBinding {
  final listeners = <TimingsCallback>[];

  @override
  void addTimingsCallback(TimingsCallback callback) {
    listeners.add(callback);
    super.addTimingsCallback(callback);
  }

  @override
  void removeTimingsCallback(TimingsCallback callback) {
    listeners.remove(callback);
    super.removeTimingsCallback(callback);
  }
}

void main() {
  final binding = _Binding();

  late RecordingSink sink;
  late RunAnalytics analytics;
  late FakeState state;
  var runs = 0;

  setUp(() {
    sink = RecordingSink();
    runs = 0;
    analytics = RunAnalytics(sink: sink, countRun: () => ++runs);
    state = FakeState();
  });

  RunRecord start() {
    final record = analytics.start(state);
    addTearDown(() => record.left(state));
    return record;
  }

  test('a run starts with its world and number', () {
    start().left(state);
    state.world = 0;
    start();
    expect(sink.events.where((event) => event['event'] == 'run_start'), [
      {'event': 'run_start', 'world': 1, 'run': 1},
      {'event': 'run_start', 'world': 0, 'run': 2},
    ]);
  });

  test('everything in one step keeps its order, world and room', () {
    final record = start();
    sink.events.clear();
    // The state is that after the step, as the app sees it.
    state
      ..step = 90
      ..world = 0
      ..room = 1
      ..endReason = RunEndReason.crash;
    record.onEvents(const [
      PowerUpUsed(kind: PowerUpKind.feather),
      RoomEnded(world: 1, room: 1, ballsAtStart: 30, ballsAtEnd: 12),
      RoomEntered(world: 1, room: 2),
      Crashed.rods(paneId: 4, ballsLost: 4, ballsLeft: 8),
      RoomEnded(world: 1, room: 2, ballsAtStart: 12, ballsAtEnd: 8),
      WorldEntered(world: 0),
      RoomEntered(world: 0, room: 1),
      _flatCrash,
      RunEnded(depth: 240.5, world: 0, room: 1, steps: 90),
    ], state);
    expect(sink.events, [
      {'event': 'powerup_used', 'type': 'feather', 'world': 1},
      {
        'event': 'room_end',
        'world': 1,
        'room': 1,
        'ballsAtStart': 30,
        'ballsAtEnd': 12,
      },
      {'event': 'crash', 'world': 1, 'room': 2, 'obstacle': 'rods'},
      {
        'event': 'room_end',
        'world': 1,
        'room': 2,
        'ballsAtStart': 12,
        'ballsAtEnd': 8,
      },
      {'event': 'crash', 'world': 0, 'room': 1, 'obstacle': 'flatPane'},
      {
        'event': 'run_end',
        'world': 0,
        'room': 1,
        'depth': 240.5,
        'seconds': 1.5,
        'cause': 'crash',
      },
    ]);
  });

  test('a crash names every obstacle as the level files do', () {
    final record = start();
    sink.events.clear();
    record
      ..onEvents([
        for (final type in PaneType.values)
          Crashed(paneId: 1, type: type, ballsLost: 8, ballsLeft: 9),
      ], state)
      ..onEvents(const [
        Crashed.door(paneId: 2, ballsLost: 8, ballsLeft: 9),
        Crashed.rods(paneId: 3, ballsLost: 8, ballsLeft: 9),
      ], state);
    expect(
      [for (final event in sink.events) event['obstacle']],
      [for (final type in PaneType.values) type.obstacle.name, 'door', 'rods'],
    );
    expect(sink.events.first['obstacle'], 'flatPane');
  });

  test('a run that is over no longer listens to frame times', () {
    final before = binding.listeners.length;
    final record = start();
    expect(binding.listeners, hasLength(before + 1));
    record.left(state);
    expect(binding.listeners, hasLength(before));
  });

  group('the end of a run', () {
    Map<String, Object> theEnd() =>
        sink.events.singleWhere((event) => event['event'] == 'run_end');

    test('names what took the last balls', () {
      state.endReason = RunEndReason.outOfBalls;
      start().onEvents(const [
        RunEnded(depth: 7, world: 1, room: 1, steps: 60),
      ], state);
      expect(theEnd()['cause'], 'outOfBalls');
    });

    test('is sent once, whatever follows', () {
      const end = RunEnded(depth: 7, world: 1, room: 1, steps: 60);
      final record = start()..onEvents(const [end], state);
      final count = sink.events.length;
      record
        ..onEvents(const [_flatCrash, end], state)
        ..failed(state)
        ..left(state);
      expect(sink.events, hasLength(count));
    });

    for (final (cause, end) in [
      ('left', (RunRecord record, GameState state) => record.left(state)),
      ('failed', (RunRecord record, GameState state) => record.failed(state)),
    ]) {
      test('$cause has the room, depth and game time so far', () {
        final record = start()
          ..onEvents(const [
            WorldEntered(world: 2),
            RoomEntered(world: 2, room: 3),
          ], state);
        state
          ..step = 150
          ..cameraDepth = 44.5
          // As if the failing step had gone on to the next room already.
          ..room = 4;
        end(record, state);
        expect(theEnd(), {
          'event': 'run_end',
          'world': 2,
          'room': 3,
          'depth': 44.5,
          'seconds': 2.5,
          'cause': cause,
        });
      });
    }
  });

  test('a sink that fails disturbs nothing, and gets every event', () {
    final broken = BrokenSink();
    final record = RunAnalytics(sink: broken, countRun: () => 1).start(state)
      ..onEvents(const [
        _flatCrash,
        RoomEnded(world: 1, room: 1, ballsAtStart: 1, ballsAtEnd: 1),
      ], state)
      ..left(state);
    expect(broken.asked, 4);
    record.left(state);
    expect(broken.asked, 4);
  });

  test('a run that cannot be counted is played all the same', () {
    RunAnalytics(
      sink: sink,
      countRun: () => throw StateError('no save'),
    ).start(state).left(state);
    expect(sink.takeNames(), ['run_end']);
  });

  test('runs of the real rules fill the file', () async {
    final folder = Directory.systemTemp.createTempSync('smashwell_run');
    addTearDown(() => folder.deleteSync(recursive: true));
    final file = AnalyticsFile(folder);
    final balance = loadBalance();
    final glass = [
      ShardLayout.parse(
        File('assets/models/glass_flat_break_01.json').readAsStringSync(),
      ),
    ];
    final inFile = RunAnalytics(sink: file, countRun: () => ++runs);
    // Short rooms with one pane, and nobody throws.
    final well = WellGameSim(
      balance,
      seed: 1,
      glass: glass,
      rooms: (index) => const RoomPlan(
        world: 1,
        depth: 40,
        speed: 8,
        panes: [PanePlacement(type: PaneType.flat, depth: 20)],
      ),
    );
    // The script uses a power-up.
    for (final sim in [well, ScriptedGameSim(balance)]) {
      final record = inFile.start(sim.state);
      while (sim.state.phase != RunPhase.ended) {
        final events = sim.step();
        if (events.isNotEmpty) record.onEvents(events, sim.state);
      }
    }
    await file.settled;
    final lines = [
      for (final line in File(
        '${folder.path}/analytics.jsonl',
      ).readAsLinesSync())
        jsonDecode(line) as Map<String, Object?>,
    ];
    final second = lines.lastIndexWhere((e) => e['event'] == 'run_start');
    final crashes = (balance.startBalls / balance.crashCost).ceil();
    expect(
      [for (final line in lines.take(second)) line['event']],
      [
        'run_start',
        for (var i = 1; i < crashes; i++) ...['crash', 'room_end'],
        'crash',
        'run_end',
      ],
    );
    expect(lines[second - 1], containsPair('room', crashes));
    expect(lines[second - 1], containsPair('world', 1));
    expect([
      for (final line in lines.skip(second)) line['event'],
    ], containsAllInOrder(['run_start', 'powerup_used', 'run_end']));
  });
}
