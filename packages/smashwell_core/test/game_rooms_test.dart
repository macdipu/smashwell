import 'dart:math' as math;

import 'package:smashwell_core/smashwell_core.dart';
import 'package:smashwell_core/src/levels/safe_room.dart' show fillRoom;
import 'package:test/test.dart';

import 'support/balance_file.dart';
import 'support/game_levels.dart';
import 'support/in_view.dart';

/// Rooms of each world, as `docs/testing.md` asks.
const _rooms = 10000;

/// The worlds that have segments of their own.
const _worlds = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12];

/// Segments that no room can have from world 7 on. Their door hides what is
/// 11 m below it, and above 7.3 m/s that is then in sight for under 2.5 s.
const _tooClose = {'w05_thick_after_door', 'w06_rods_after_door'};

/// Room 1 can begin with at least this many segments, from world 7 on.
const _leastOpeners = 6;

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
      final openers = <String>{};
      final inView = InView();
      var firstRooms = 0;
      var withCircling = 0;
      var withFourCircling = 0;
      for (var i = 0; i < _rooms; i++) {
        final number = i % roomsPerWorld + 1;
        if (number == 1) inView.startRun();
        final top = (number - 1) * balance.roomDepth(world);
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
        inView.add(room, top);
        if (number == 1) {
          openers.add(room.segments.firstWhere((one) => !one.isSpacer).id);
          final circling = room.items
              .where((entry) => _isCircling(entry.$2))
              .length;
          firstRooms++;
          if (circling >= 1) withCircling++;
          if (circling >= 4) withFourCircling++;
        }
      }
      printOnFailure('safe rooms needed, by room: $failed');
      final all = failed.values.fold(0, (sum, count) => sum + count);
      expect(all / _rooms, lessThan(0.01));
      expect(
        {
          for (final segment in segments)
            if (segment.isIn(world) && !used.contains(segment.id)) segment.id,
        },
        world < 7 ? isEmpty : _tooClose,
        reason: 'no room uses these',
      );
      inView.expectWithinLimits();
      if (world >= 7) {
        expect(openers.length, greaterThanOrEqualTo(_leastOpeners));
      }
      if (world == balance.levels.circlingGemWorld) {
        // The builder does not ask for them, so the segments must bring them.
        expect(withCircling / firstRooms, greaterThan(0.99));
        expect(withFourCircling / firstRooms, greaterThan(0.9));
      }
    }, timeout: const Timeout(Duration(minutes: 5)));

    test('each room of world $world has a safe room', () {
      final numbers = {
        for (final room in safeRooms)
          if (room.world == world) room.number,
      };
      expect(numbers, {for (var n = 1; n <= roomsPerWorld; n++) n});
    });
  }

  test('a segment does not enter a world before the one in its name', () {
    // So the segments of a later world change no room of an earlier one.
    for (final segment in segments) {
      final world = int.parse(segment.id.substring(1, 3));
      expect(segment.minWorld, greaterThanOrEqualTo(world), reason: segment.id);
    }
  });

  test('the easy segments of worlds 1 and 2 are used last in world 12', () {
    // They do not suit the speed and the thick glass of the worlds after it.
    for (final segment in segments) {
      final isEasy =
          segment.id.startsWith('w01') || segment.id.startsWith('w02');
      expect(segment.maxWorld, isEasy ? 12 : isNull, reason: segment.id);
    }
  });

  test('the camera never meets the edge of the open time of an iris pane in a '
      'safe room', () {
    // docs/levels.md asks for 0.1 s. In built rooms the seed decides it.
    const margin = 0.1;
    final closed = balance.beatSeconds(balance.irisClosedBeats);
    final all = closed + balance.beatSeconds(balance.irisOpenBeats);
    for (final safe in safeRooms) {
      final room = fillRoom(safe.world, safe.number, safe.segments, balance);
      for (final (depth, item) in room.items) {
        if (item is! ObstacleItem || item.type != ObstacleType.irisPane) {
          continue;
        }
        final time = depth / room.speed % all;
        final away = [time, (time - closed).abs(), all - time].reduce(math.min);
        expect(
          away,
          greaterThanOrEqualTo(margin),
          reason: 'world ${safe.world}, room ${safe.number}, at $depth m',
        );
      }
    }
  });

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

bool _isCircling(SegmentItem item) => item is GemItem && item.isCircling;
