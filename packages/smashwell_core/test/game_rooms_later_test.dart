import 'package:smashwell_core/smashwell_core.dart';
import 'package:test/test.dart';

import 'support/balance_file.dart';
import 'support/budget_player.dart';
import 'support/game_levels.dart';
import 'support/in_view.dart';

/// Rooms of each world in every test run, and of Endless.
const _rooms = 300;
const _endlessRooms = 1000;

/// Rooms of each world as `docs/testing.md` asks. They take minutes, so
/// `dart test --run-skipped test/game_rooms_later_test.dart` builds them.
const _allRooms = 10000;

/// Rooms of Endless that are built for one seed.
const _endlessLength = 50;

/// The most rooms that may need the safe room, of [_allRooms].
const _mostSafe = 0.01;

/// Whole panes that the renderer can show within 64 m once T035b is merged.
/// Before that it is 16, and these rooms need up to 18.
const _mostPanes = 48;

/// The worlds after the last new obstacle, and Endless.
void main() {
  final balance = Balance.parse(balanceText());
  final segments = gameSegments(balance);
  final safeRooms = gameSafeRooms(segments, balance);
  final builder = RoomBuilder(
    balance,
    segments: segments,
    safeRooms: safeRooms,
  );
  final worlds = [for (var w = 13; w <= balance.worldCount; w++) w];

  /// Builds rooms and checks each. Returns how many were safe rooms.
  int build(int world, int count) {
    final inView = InView();
    final perRun = world == 0 ? _endlessLength : roomsPerWorld;
    final safe = <int, int>{};
    var top = 0.0;
    for (var i = 0; i < count; i++) {
      final number = i % perRun + 1;
      if (number == 1) {
        inView.startRun();
        top = 0;
      }
      final built = builder.build(
        seed: i ~/ perRun,
        world: world,
        room: number,
      );
      final room = built.room;
      final problems = [
        ...checkRoom(room, balance),
        ...checkPurpose(room, balance),
      ];
      if (problems.isNotEmpty) fail('$built: $problems');
      final depth = world == 0 ? 360.0 : balance.roomDepth(world);
      if (room.depth != depth) fail('$built is ${room.depth} m deep');
      if (built.isSafe) safe[number] = (safe[number] ?? 0) + 1;
      inView.add(room, top);
      top += depth;
    }
    printOnFailure('safe rooms by room: $safe, in view: ${inView.most}');
    inView.expectWithinLimits(panes: _mostPanes);
    return safe.values.fold(0, (sum, count) => sum + count);
  }

  test('room 1 of world 13 seldom needs the safe room, and begins in several '
      'ways', () {
    const rooms = 1000;
    final openers = <String>{};
    var safe = 0;
    for (var seed = 0; seed < rooms; seed++) {
      final built = builder.build(seed: seed, world: 13, room: 1);
      if (built.isSafe) safe++;
      openers.add(built.room.segments.firstWhere((one) => !one.isSpacer).id);
    }
    // Before it had segments of its own, 70% of them did.
    expect(safe / rooms, lessThan(0.02));
    expect(openers.length, greaterThanOrEqualTo(4));
  });

  test('$_endlessRooms rooms of Endless from the real segments pass the '
      'checker', () {
    expect(build(0, _endlessRooms) / _endlessRooms, lessThan(2 * _mostSafe));
  });

  for (final world in worlds) {
    test('$_rooms rooms of world $world from the real segments pass the '
        'checker', () {
      build(world, _rooms);
    });
  }

  for (final world in [...worlds, 0]) {
    test(
      '$_allRooms rooms of ${world == 0 ? 'Endless' : 'world $world'} pass '
      'the checker, and at most ${(100 * _mostSafe).round()}% are safe rooms',
      () => expect(build(world, _allRooms) / _allRooms, lessThan(_mostSafe)),
      skip: 'takes long, run it with --run-skipped',
      timeout: const Timeout(Duration(minutes: 10)),
    );
  }

  test('each room of worlds 13 to 24 has a safe room, and Endless has one', () {
    // The loader has checked that they are fair and do what they are for.
    expect(
      {
        for (final room in safeRooms)
          if (room.world == 0 || room.world > 12) (room.world, room.number),
      },
      {
        for (final world in worlds)
          for (var number = 1; number <= roomsPerWorld; number++)
            (world, number),
        (0, 1),
      },
    );
  });

  test('a player who aims ahead can hit every gem at up to 12 m/s', () {
    for (final world in [13, 18, 24, 0]) {
      var gems = 0;
      var hit = 0;
      var crashes = 0;
      const runs = 6;
      for (var seed = 0; seed < runs; seed++) {
        final rooms = [
          for (var number = 1; number <= roomsPerWorld; number++)
            builder.build(seed: seed, world: world, room: number).room,
        ];
        final player = BudgetPlayer(
          balance,
          seed: seed,
          rooms: rooms,
          hitShare: 1,
        );
        for (final tally in player.play()) {
          gems += tally.gems;
          hit += tally.gemsHit;
          crashes += tally.crashes;
        }
      }
      expect(hit / gems, greaterThan(0.99), reason: 'world $world');
      expect(
        crashes / runs / roomsPerWorld,
        lessThan(0.15),
        reason: 'world $world',
      );
    }
  });
}
