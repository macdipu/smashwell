// The segment and safe room files of the game, against docs/levels.md.
import 'dart:math' as math;

import 'package:smashwell_core/smashwell_core.dart';
import 'package:test/test.dart';

import 'support/level_player.dart';
import 'support/real_levels.dart';
import 'support/shard_geometry.dart';

/// Segments with a gem that is meant to be shot through an opening above it.
const _shotsThroughOpenings = {
  'moss_glimpse',
  'moss_through_the_ring',
  'moss_jade_window',
  'moss_side_window',
  'moss_telescope',
  'moss_deep_ring',
  'ember_star_in_the_ring',
};

void main() {
  final RealLevels(:balance, :segments, :safeRooms) = RealLevels();
  final physics = balance.physics;

  test('every file is named after its segment', () {
    expect(realSegmentFiles().keys.toSet(), {
      for (final segment in segments) '${segment.id}.json',
    });
  });

  test('there are enough, and at least 6 show the opening of world 2', () {
    int count(bool Function(Segment segment) test) =>
        segments.where(test).length;
    expect(count((segment) => segment.minWorld == 1), greaterThanOrEqualTo(20));
    expect(count((segment) => segment.minWorld == 2), greaterThanOrEqualTo(20));
    // The opening comes first, with nothing else within 1 s.
    final reach = balance.worldSpeed(2) * balance.levels.aloneSeconds;
    expect(
      count((segment) {
        final first = segment.items.whereType<ObstacleItem>().firstOrNull;
        return first is GapPaneItem &&
            segment.minWorld == 2 &&
            segment.items.every(
              (item) => item == first || (item.y - first.y).abs() >= reach,
            );
      }),
      greaterThanOrEqualTo(6),
    );
  });

  test('no gem or power-up is there before its world', () {
    for (final segment in segments) {
      for (final item in segment.items) {
        final first = switch (item) {
          GemItem(kind: GemKind.jade) => 2,
          GemItem(kind: GemKind.star) => 5,
          PowerUpItem() => 2,
          _ => 1,
        };
        expect(
          segment.minWorld,
          greaterThanOrEqualTo(first),
          reason: segment.id,
        );
      }
    }
  });

  test('nothing touches glass, also not in the next segment', () {
    for (final segment in segments) {
      for (final item in segment.items) {
        expect(
          item.y,
          inInclusiveRange(1, segment.depth - 1),
          reason: segment.id,
        );
        if (item is! ObstacleItem) continue;
        for (final other in segment.items) {
          if (identical(item, other)) continue;
          expect(
            (item.y - other.y).abs(),
            greaterThanOrEqualTo(2.5),
            reason: segment.id,
          );
        }
      }
    }
  });

  test('no segment is a copy of another with small changes', () {
    // The same things in the same order must differ in rhythm.
    Object kind(SegmentItem item) => switch (item) {
      ObstacleItem(:final type) => type,
      GemItem(:final kind) => kind,
      PowerUpItem(:final kind) => kind,
    };
    for (final a in segments) {
      for (final b in segments) {
        if (a.id.compareTo(b.id) >= 0 || a.items.length != b.items.length) {
          continue;
        }
        var isCopy = true;
        for (final (i, item) in a.items.indexed) {
          if (kind(item) != kind(b.items[i]) ||
              (item.y - b.items[i].y).abs() > 0.5) {
            isCopy = false;
          }
        }
        expect(isCopy, isFalse, reason: '${a.id} and ${b.id}');
      }
    }
  });

  group('a gem below an opening', () {
    final flat = [
      for (final pattern in flatPatterns)
        ShardLayout.parse(flatShardText(pattern)),
    ];
    final viewZ = math.tan(physics.verticalFovDegrees * math.pi / 360);
    final viewX = viewZ * balance.levels.narrowestScreen;

    /// The longest time, in seconds, in which every throw at the last gem of
    /// [segment] goes through its openings and hits it, while the gem is on the
    /// narrowest screen. Flat glass is left out, as if broken already.
    double window(Segment segment, int pattern) {
      const top = 45.0;
      const pace = 0.25;
      final speed = balance.worldSpeed(segment.minWorld);
      final gem = segment.items.whereType<GemItem>().last;
      final depth = top + gem.y;
      // From the camera to the gem when it reaches the first opening.
      final below = gem.y - segment.items.whereType<GapPaneItem>().first.y;
      var longest = 0;
      var now = 0;
      for (var ahead = 24.0; ahead > below; ahead -= pace) {
        final sim = WellGameSim(
          balance,
          seed: 1,
          glass: [...flat, ShardLayout.parse(gapShardText(pattern))],
          rooms: (_) => RoomPlan(
            world: segment.minWorld,
            depth: 120,
            speed: speed,
            panes: [
              for (final item in segment.items.whereType<GapPaneItem>())
                PanePlacement.gap(
                  depth: top + item.y,
                  gapX: item.gapX,
                  gapZ: item.gapZ,
                ),
            ],
            gems: [
              GemPlacement(kind: gem.kind, x: gem.x, depth: depth, z: gem.z),
            ],
          ),
        );
        while (depth - sim.state.cameraDepth > ahead) {
          sim.step();
        }
        final left = depth - sim.state.cameraDepth;
        sim.throwBall(
          Aim(
            x: gem.x,
            depth: seenDepth(balance, speed, gem.x, left, gem.z),
            z: gem.z,
          ),
        );
        var isHit = false;
        for (var i = 0; i < 90 && !isHit; i++) {
          final events = sim.step();
          if (events.any((event) => event is PaneBroken)) break;
          isHit = events.any((event) => event is GemBroken);
        }
        final isSeen =
            gem.x.abs() <= left * viewX && gem.z.abs() <= left * viewZ;
        now = isHit && isSeen ? now + 1 : 0;
        longest = math.max(longest, now);
      }
      return longest * pace / speed;
    }

    for (final segment in segments) {
      final gap = segment.items.whereType<GapPaneItem>().firstOrNull;
      final gem = segment.items.whereType<GemItem>().lastOrNull;
      if (gap == null || gem == null || gem.y < gap.y) continue;
      final isMeant = _shotsThroughOpenings.contains(segment.id);
      test('${isMeant ? 'can be shot through it for 1 s' : 'needs a break'}: '
          '${segment.id}', () {
        for (final pattern in gapPatterns) {
          expect(
            window(segment, pattern),
            isMeant ? greaterThanOrEqualTo(1) : lessThan(0.3),
            reason: 'pattern $pattern',
          );
        }
      });
    }

    test('is in every segment of the list', () {
      final ids = {for (final segment in segments) segment.id};
      expect(ids.containsAll(_shotsThroughOpenings), isTrue);
    });
  });

  group('safe rooms', () {
    test('are there for each room of both worlds and for Endless', () {
      expect(
        {for (final room in safeRooms) (room.world, room.number)},
        {
          (0, 1),
          for (var world = 1; world <= 2; world++)
            for (var room = 1; room <= roomsPerWorld; room++) (world, room),
        },
      );
    });

    /// A run through [plans] by a player who aims perfectly.
    List<RoomResult> perfect(List<RoomPlan> plans, {bool withThick = false}) =>
        LevelPlayer(
          balance,
          realGlass(withThick: withThick),
          tapError: 0,
          seed: 1,
        ).play(plans);

    LevelRoom roomOf(SafeRoom room, int number) {
      // Without segments all tries fail, so this is the safe room.
      final built = RoomBuilder(
        balance,
        segments: const [],
        safeRooms: [room],
      ).build(seed: 1, world: room.world, room: number);
      expect(built.isSafe, isTrue);
      return built.room;
    }

    test('are fair, and can be played without a crash', () {
      for (var world = 1; world <= 2; world++) {
        final rooms = [
          for (var number = 1; number <= roomsPerWorld; number++)
            roomOf(
              safeRooms.singleWhere(
                (room) => room.world == world && room.number == number,
              ),
              number,
            ),
        ];
        for (final room in rooms) {
          expect(checkRoom(room, balance), isEmpty);
          expect(checkPurpose(room, balance), isEmpty);
        }
        for (final result in perfect([
          for (final room in rooms) room.toPlan(),
        ])) {
          expect(result.crashes, 0);
          expect(result.net, greaterThan(0));
        }
      }
    });

    test('that of Endless too, at its slowest and its fastest', () {
      final endless = safeRooms.singleWhere((room) => room.world == 0);
      for (final (number, speed) in [(1, 9.6), (13, 12.0)]) {
        final room = roomOf(endless, number);
        expect(room.speed, closeTo(speed, 1e-9));
        expect(checkRoom(room, balance), isEmpty);
        final result = perfect([room.toPlan()], withThick: true).single;
        expect(result.crashes, 0);
        expect(result.net, greaterThan(0));
      }
    });
  });
}
