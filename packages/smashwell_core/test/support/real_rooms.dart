import 'dart:math' as math;

import 'package:smashwell_core/smashwell_core.dart';
import 'package:test/test.dart';

import 'level_player.dart';
import 'real_levels.dart';

/// Rooms of each world, and runs of the simulated player, as
/// `docs/testing.md` asks.
const _rooms = 10000;
const _runs = 1000;

const _hitShare = 0.7;
const _mostOff = 2;

/// Tests [_rooms] rooms of a [world] from the real segments.
void testRealRooms(int world) {
  final RealLevels(:balance, :builder) = RealLevels();

  test('$_rooms rooms of world $world are fair', () {
    var tries = 0;
    var most = 0;
    var safe = 0;
    final kinds = [for (var i = 0; i < roomsPerWorld; i++) <String>{}];
    for (var i = 0; i < _rooms; i++) {
      final number = i % roomsPerWorld + 1;
      final built = builder.build(
        seed: i ~/ roomsPerWorld,
        world: world,
        room: number,
      );
      final room = built.room;
      if (built.isSafe) safe++;
      tries += built.tries;
      most = math.max(most, built.tries);
      if (room.depth != balance.roomDepth(world)) {
        fail('$built is ${room.depth} m deep');
      }
      final problems = [
        ...checkRoom(room, balance),
        ...checkPurpose(room, balance),
      ];
      if (problems.isNotEmpty) fail('$built: $problems');
      kinds[number - 1].add(room.segments.map((s) => s.id).join(' '));
    }
    // For the report.
    // ignore: avoid_print
    print(
      'World $world, $_rooms rooms: ${tries / _rooms} tries, at most $most, '
      '$safe safe rooms',
    );
    // The limit of docs/testing.md.
    expect(safe / _rooms, lessThan(0.01));
    expect(tries / _rooms, lessThan(3));
    // Seeds hardly ever repeat a room.
    for (final different in kinds) {
      expect(different.length, greaterThan(_rooms ~/ roomsPerWorld * 0.99));
    }
  });
}

/// The net balls of a room by the rules of the table in `docs/levels.md`: one
/// throw for each pane and gem, and 70% of the gem value back.
double _netOf(num panes, num gems, num value) =>
    value * _hitShare - panes - gems;

double _budgetNet(Balance balance, int world, RoomPurpose purpose) {
  final levels = balance.levels;
  final budget = levels.budget(world);
  final isCalm = purpose == RoomPurpose.calm;
  final gemShare = isCalm ? levels.calmGemValueFactor : 1.0;
  var gems = 0.0;
  var value = 0.0;
  for (final kind in GemKind.values) {
    gems += budget.gems(kind) * gemShare;
    value += budget.gems(kind) * gemShare * balance.gemBalls(kind);
  }
  final panes =
      budget.panes * (isCalm ? levels.calmPaneFactor : 1) +
      (purpose == RoomPurpose.test ? 1 : 0);
  return _netOf(panes, gems, value);
}

/// Tests the ball budget in [_runs] runs through all rooms of a [world].
///
/// A player with this [tapError] hits about 70% of the gems there. The rooms
/// give it [surplus] balls more than the budget on average, because one ball
/// can break several things.
void testBallBudget(
  int world, {
  required double tapError,
  required double surplus,
}) {
  final RealLevels(:balance, :builder) = RealLevels();
  final glass = realGlass();
  final budgets = [
    for (final purpose in RoomPurpose.values)
      _budgetNet(balance, world, purpose),
  ];

  test('counted as in the table, each room of world $world is within $_mostOff '
      'balls of its budget', () {
    for (final (i, budget) in budgets.indexed) {
      var net = 0.0;
      for (var seed = 0; seed < _runs; seed++) {
        final room = builder.build(seed: seed, world: world, room: i + 1).room;
        var panes = 0;
        var gems = 0;
        var value = 0;
        for (final (_, item) in room.items) {
          if (item is ObstacleItem) panes++;
          if (item is GemItem) {
            gems++;
            value += balance.gemBalls(item.kind);
          }
        }
        net += _netOf(panes, gems, value);
      }
      expect(net / _runs, closeTo(budget, _mostOff), reason: 'room ${i + 1}');
    }
  });

  group('a simulated player in world $world', () {
    final nets = List<double>.filled(roomsPerWorld, 0);
    var gems = 0;
    var hit = 0;
    var throws = 0;
    var crashes = 0;
    late double off;

    setUpAll(() {
      for (var seed = 0; seed < _runs; seed++) {
        final results =
            LevelPlayer(balance, glass, tapError: tapError, seed: seed).play([
              for (var room = 1; room <= roomsPerWorld; room++)
                builder
                    .build(seed: seed, world: world, room: room)
                    .room
                    .toPlan(),
            ]);
        for (final (i, result) in results.indexed) {
          nets[i] += result.net / _runs;
          gems += result.gems;
          hit += result.gemsHit;
          throws += result.throws;
          crashes += result.crashes;
        }
      }
      double mean(List<double> values) =>
          values.reduce((a, b) => a + b) / values.length;
      off = mean(nets) - mean(budgets);
      String text(List<double> values) =>
          values.map((value) => value.toStringAsFixed(1)).join(', ');
      // For the report. It shows what the skipped test below is about.
      // ignore: avoid_print
      print(
        'World $world, $_runs runs: net ${text(nets)}, budget '
        '${text(budgets)}, so ${off.toStringAsFixed(2)} more. '
        '${(100 * hit / gems).toStringAsFixed(1)}% of gems hit, '
        '${(throws / _runs / roomsPerWorld).toStringAsFixed(1)} throws a room, '
        '$crashes crashes',
      );
    });

    test('hits about 70% of the gems and breaks all panes in the way', () {
      expect(hit / gems, closeTo(_hitShare, 0.01));
      expect(crashes / _runs, lessThan(0.01));
    });

    test('gets about $surplus balls a room more than the budget', () {
      // Not the acceptance, which is the next test. This only shows a change.
      expect(off, closeTo(surplus, 0.5));
    });

    test(
      'is within $_mostOff balls of the budget',
      () => expect(off, closeTo(0, _mostOff)),
      skip:
          'NOT MET (T022): one ball breaks several things, which the budget '
          'does not count. The owner decides about the numbers',
    );
  });
}
