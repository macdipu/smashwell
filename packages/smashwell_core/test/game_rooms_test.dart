import 'package:smashwell_core/smashwell_core.dart';
import 'package:test/test.dart';

import 'support/balance_file.dart';
import 'support/game_levels.dart';

/// Rooms of each world, as `docs/testing.md` asks.
const _rooms = 10000;

/// The worlds that have segments of their own.
const _worlds = [3, 4, 5, 6];

void main() {
  final balance = Balance.parse(balanceText());
  final segments = gameSegments(balance);
  final safeRooms = gameSafeRooms(segments, balance);
  final builder = RoomBuilder(balance, segments: segments);

  for (final world in _worlds) {
    test('$_rooms rooms of world $world from the real segments are fair, and '
        'under 1% need a safe room', () {
      final failed = <int, int>{};
      final used = <String>{};
      for (var i = 0; i < _rooms; i++) {
        final number = i % roomsPerWorld + 1;
        final BuiltRoom built;
        try {
          built = builder.build(
            seed: i ~/ roomsPerWorld,
            world: world,
            room: number,
          );
        } on RoomBuildException {
          failed[number] = (failed[number] ?? 0) + 1;
          continue;
        }
        final room = built.room;
        if (room.depth != balance.roomDepth(world)) {
          fail('$built is ${room.depth} m deep');
        }
        final problems = [
          ...checkRoom(room, balance),
          ...checkPurpose(room, balance),
        ];
        if (problems.isNotEmpty) fail('$built: $problems');
        used.addAll([for (final segment in room.segments) segment.id]);
      }
      printOnFailure('safe rooms needed, by room: $failed');
      final all = failed.values.fold(0, (sum, count) => sum + count);
      expect(all / _rooms, lessThan(0.01));
      expect(
        [
          for (final segment in segments)
            if (segment.minWorld <= world && !used.contains(segment.id))
              segment.id,
        ],
        isEmpty,
        reason: 'no room uses these',
      );
    }, timeout: const Timeout(Duration(minutes: 5)));

    test('each room of world $world has a safe room', () {
      final numbers = {
        for (final room in safeRooms)
          if (room.world == world) room.number,
      };
      expect(numbers, {for (var n = 1; n <= roomsPerWorld; n++) n});
    });
  }

  test('no power-up comes before its first world', () {
    // From the table of worlds in docs/levels.md. Nothing else checks it.
    const firstWorlds = {
      PowerUpKind.feather: 2,
      PowerUpKind.burst: 3,
      PowerUpKind.rain: 5,
    };
    for (final segment in segments) {
      for (final item in segment.items.whereType<PowerUpItem>()) {
        expect(
          segment.minWorld,
          greaterThanOrEqualTo(firstWorlds[item.kind]!),
          reason: segment.id,
        );
      }
    }
  });
}
