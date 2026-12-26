import 'dart:convert';

import 'package:smashwell_core/smashwell_core.dart';
import 'package:test/test.dart';

import 'support/balance_file.dart';
import 'support/segments.dart';
import 'support/shard_geometry.dart';

/// Our own outputs by seed, world and room, kept so that a rewrite cannot
/// change existing rooms. New test segments or balance numbers do change them.
const _stored = {
  (1, 1, 1):
      '12.0 flatPane_1 pair_1 gems_2 empty_2 pair_2 empty_1 gems_1 gems_2 '
      'flatPane_2 pair_1 gems_2 0.799999999999983',
  (1, 1, 2):
      '12.0 gems_2 pair_1 flatPane_6 gems_1 flatPane_3 pair_2 gems_1 '
      'flatPane_5 gems_1 gems_2 3.200000000000003',
  (7, 4, 1):
      '17.4 door_1 rotatingPane_5 pair_1 gems_4 door_3 gems_2 '
      'rotatingPane_5 flatPane_1 door_5 flatPane_1 rotatingPane_4 '
      'flatPane_1 rotatingPane_3 door_3 1.3000000000000114',
  (42, 6, 3):
      '21.0 gapPane_2 rotatingPane_1 flatPane_4 gems_1 door_1 gems_5 '
      'rotatingPane_2 flatPane_6 gems_3 gapPane_4 empty_2 thickPane_2 '
      'gems_1 thickPane_2 gems_5 empty_1 7.0',
  (4294967295, 8, 2):
      '23.4 rods_6 flatPane_2 thickPane_5 flatPane_4 pair_2 irisPane_5 '
      'irisPane_3 thickPane_4 frostedPane_2 irisPane_1 rods_4 thickPane_4 '
      'irisPane_6 irisPane_1 rods_3 star_2 empty_2 4.900000000000006',
  (8, 9, 5):
      '24.599999999999998 irisPane_6 rotatingPane_2 gems_3 frostedPane_1 '
      'gems_1 rotatingPane_2 thickPane_4 flatPane_2 gems_3 flatPane_4 '
      'frostedPane_2 pair_3 rotatingPane_1 rods_4 flatPane_5 thickPane_1 '
      'irisPane_6 rotatingPane_1 thickPane_1 star_1 1.0999999999999943',
  (5, 12, 6):
      '28.200000000000003 rotatingPane_6 gems_1 thickPane_5 thickPane_6 '
      'pair_2 pair_4 rods_4 rotatingPane_3 door_1 gems_5 pair_3 rods_6 '
      'thickPane_3 thickPane_4 rods_5 flatPane_5 frostedPane_6 star_1 '
      'pair_1 heart_1 0.7999999999999545',
  (3, 0, 13):
      '36.0 thickPane_2 linkedPanes_4 linkedPanes_6 irisPane_3 flatPane_5 '
      'thickPane_5 star_1 door_4 empty_1 thickPane_4 pair_4 rods_5 '
      'thickPane_3 rotatingPane_5 windZone_6 rotatingPane_4 flatPane_5 '
      'empty_1 door_4 empty_1 thickPane_3 irisPane_1 linkedPanes_5 '
      'thickPane_5 frostedPane_4 gems_5 thickPane_5 flatPane_4 '
      '7.599999999999966',
  (9, 24, 1):
      '35.400000000000006 irisPane_5 empty_1 gems_3 linkedPanes_5 empty_2 '
      'rotatingPane_1 rods_5 rotatingPane_1 thickPane_6 star_2 '
      'rotatingPane_6 rods_5 flatPane_4 thickPane_2 rods_5 thickPane_2 '
      'rods_1 gems_4 linkedPanes_4 thickPane_6 frostedPane_2 empty_1 '
      'star_2 frostedPane_4 empty_1 thickPane_4 empty_1 rotatingPane_5 '
      'pair_3 2.7999999999999545',
};

Iterable<String> _ids(LevelRoom room) => [
  for (final segment in room.segments)
    if (!segment.isSpacer) segment.id,
];

String _text(LevelRoom room) => [
  for (final segment in room.segments)
    if (segment.isSpacer) '${segment.depth}' else segment.id,
].join(' ');

void main() {
  final balance = Balance.parse(balanceText());
  final segments = testSegments(balance);
  final builder = RoomBuilder(balance, segments: segments);

  Balance tuned(String field, Object value) {
    final json = balanceJson();
    (json['levels'] as Map)[field] = value;
    return Balance.fromJson(json);
  }

  /// Endless with 4 speeds: 11.5, 11.7, 11.9 and 12 m/s.
  Balance slowerEndless() =>
      Balance.fromJson(balanceJson()..['endlessStartSpeed'] = 11.5);

  LevelRoom built(int seed, int world, int room, [RoomBuilder? other]) =>
      (other ?? builder).build(seed: seed, world: world, room: room).room;

  /// The rooms of [world] with this number, for some seeds.
  Iterable<LevelRoom> some(int world, int room, {int count = 60}) => [
    for (var seed = 0; seed < count; seed++) built(seed, world, room),
  ];

  Iterable<ObstacleItem> obstacles(LevelRoom room) =>
      room.items.map((entry) => entry.$2).whereType();

  int panes(LevelRoom room) => obstacles(room)
      .where(
        (o) =>
            o.type != ObstacleType.windZone && o.type != ObstacleType.heartPane,
      )
      .length;

  /// The type that a world introduces, apart from the Heart pane.
  ObstacleType? introducedBy(int world) => ObstacleType.values
      .where((t) => t != ObstacleType.heartPane)
      .where((t) => balance.levels.firstWorld(t) == world)
      .firstOrNull;

  group('the same seed gives the same room', () {
    test('as stored', () {
      for (final MapEntry(key: (seed, world, room), :value)
          in _stored.entries) {
        expect(
          _text(built(seed, world, room)),
          value,
          reason: '$seed $world $room',
        );
      }
    });

    test('in any order of building, and from another builder', () {
      final keys = [
        for (var seed = 0; seed < 40; seed++)
          for (var world = 0; world <= balance.worldCount; world++)
            for (var room = 1; room <= roomsPerWorld; room++)
              (seed, world, room),
      ];
      String text((int, int, int) key) => _text(built(key.$1, key.$2, key.$3));
      final first = [for (final key in keys) text(key)];
      final backwards = [for (final key in keys.reversed) text(key)];
      expect(backwards.reversed, first);
      final other = RoomBuilder(balance, segments: segments.reversed);
      expect([
        for (final (seed, world, room) in keys)
          _text(built(seed, world, room, other)),
      ], first);
    });

    test('and other seeds, worlds and rooms give others', () {
      final rooms = {
        for (var seed = 0; seed < 100; seed++) _text(built(seed, 6, 1)),
      };
      expect(rooms.length, greaterThan(95));
      expect(_text(built(1, 0, 1)), isNot(_text(built(1, 0, 2))));
      expect(_text(built(1, 6, 2)), isNot(_text(built(1, 6, 6))));
    });

    test('the largest seed and room work', () {
      built(0xffffffff, 12, 6);
      final last = built(0xffffffff, 0, 0xffffff);
      expect(last.speed, balance.endlessMaxSpeed);
    });
  });

  group('the shape of a room:', () {
    test('it begins with 3 s of nothing and ends exactly at its depth', () {
      for (var world = 0; world <= balance.worldCount; world++) {
        for (final room in some(world, 2)) {
          expect(room.segments.first.isSpacer, isTrue);
          expect(room.segments.first.depth, closeTo(3 * room.speed, 1e-9));
          // Endless is as deep as its speed asks for, to the last digit.
          expect(
            room.depth,
            world == 0 ? room.speed * 30 : balance.roomDepth(world),
          );
          for (final segment in room.segments.skip(1)) {
            if (segment.isSpacer) {
              expect(segment, same(room.segments.last));
              expect(segment.depth, inExclusiveRange(0, 8));
            }
          }
        }
      }
    });

    test('purpose and speed follow from the world and the room number', () {
      for (final purpose in RoomPurpose.values) {
        final room = built(1, 7, purpose.index + 1);
        expect(room.purpose, purpose);
        expect(room.speed, balance.worldSpeed(7));
      }
      expect(built(1, 0, 3).purpose, isNull);
    });

    test('every Endless room falls at 12 m/s and is 360 m deep', () {
      for (final number in [1, 2, 13, 99]) {
        expect(built(1, 0, number).speed, 12);
        expect(built(1, 0, number).depth, 360);
      }
      expect(() => balance.endlessSpeed(0), throwsRangeError);
    });

    test('if Endless starts slower than its most, it speeds up by the step '
        'per room', () {
      final slower = slowerEndless();
      final other = RoomBuilder(slower, segments: testSegments(slower));
      expect(built(1, 0, 1, other).speed, closeTo(11.5, 1e-9));
      expect(built(1, 0, 1, other).depth, closeTo(345, 1e-9));
      expect(built(1, 0, 3, other).speed, closeTo(11.9, 1e-9));
      expect(built(1, 0, 4, other).speed, 12);
      expect(built(1, 0, 99, other).speed, 12);
    });

    test('segments respect minWorld, maxPerRoom and R4', () {
      for (var world = 1; world <= balance.worldCount; world++) {
        for (var number = 1; number <= roomsPerWorld; number++) {
          for (final room in some(world, number, count: 20)) {
            final ids = _ids(room).toList();
            for (final segment in room.segments) {
              expect(segment.minWorld, lessThanOrEqualTo(world));
              if (segment.isSpacer) continue;
              expect(
                ids.where((id) => id == segment.id).length,
                lessThanOrEqualTo(segment.maxPerRoom),
              );
            }
            for (var i = 1; i < ids.length; i++) {
              expect(ids[i], isNot(ids[i - 1]));
            }
          }
        }
      }
    });

    group('the last world of a segment', () {
      /// The test segments, with a last world for some.
      List<Segment> ending(int? Function(Segment segment) maxWorld) => [
        for (final one in segments)
          Segment(
            id: one.id,
            depth: one.depth,
            minWorld: one.minWorld,
            maxWorld: maxWorld(one),
            weight: one.weight,
            maxPerRoom: one.maxPerRoom,
            items: one.items,
          ),
      ];

      String texts(RoomBuilder builder, int world) => [
        for (var number = 1; number <= roomsPerWorld; number++)
          for (var seed = 0; seed < 10; seed++)
            _text(built(seed, world, number, builder)),
      ].join();

      /// The worlds, with Endless, that have the segment gems_1 in a room.
      Set<int> worldsWithGem(int? maxWorld) {
        final other = RoomBuilder(
          balance,
          segments: ending((one) => one.id == 'gems_1' ? maxWorld : null),
        );
        return {
          for (var world = 0; world <= balance.worldCount; world++)
            if (texts(other, world).contains('gems_1')) world,
        };
      }

      final all = {for (var w = 0; w <= balance.worldCount; w++) w};

      test('is the last that has it, and Endless does not', () {
        expect(worldsWithGem(null), all);
        expect(worldsWithGem(3), {1, 2, 3});
      });

      test('may be the last of all, and Endless counts as that one', () {
        expect(worldsWithGem(balance.worldCount), all);
      });

      test('changes no room up to that world', () {
        final other = RoomBuilder(
          balance,
          segments: ending((one) => one.id == 'gems_1' ? 4 : null),
        );
        for (var world = 1; world <= 4; world++) {
          expect(texts(other, world), texts(builder, world));
        }
        expect(texts(other, 5), isNot(texts(builder, 5)));
      });

      test('must not be before its first world', () {
        expect(
          () => RoomBuilder(
            balance,
            segments: ending((one) => one.id == 'gems_3' ? 1 : null),
          ),
          throwsA(
            isA<ArgumentError>().having(
              (e) => '$e',
              'text',
              contains('segment gems_3: maxWorld'),
            ),
          ),
        );
      });

      test('is a problem of a room after it, so also of a safe room', () {
        final room = built(7, 4, 2);
        final id = _ids(room).first;
        List<String> problems(int last, {int world = 4}) {
          final byId = {
            for (final one in ending((one) => one.id == id ? last : null))
              one.id: one,
          };
          return checkPurpose(
            LevelRoom(
              world: world,
              purpose: world == 0 ? null : room.purpose,
              speed: room.speed,
              segments: [
                for (final one in room.segments)
                  if (one.isSpacer) one else byId[one.id]!,
              ],
            ),
            balance,
          );
        }

        const problem = 'is only for worlds up to';
        expect(problems(4), isEmpty);
        expect(problems(3), ['$id $problem 3']);
        expect(problems(23, world: 0), contains('$id $problem 23'));
        expect(
          problems(balance.worldCount, world: 0),
          isNot(contains(contains(problem))),
        );
      });
    });

    test('a segment with more weight comes more often', () {
      final heavy = [
        for (final segment in segments)
          if (segment.id == 'gems_1')
            Segment(
              id: segment.id,
              depth: segment.depth,
              minWorld: segment.minWorld,
              weight: 40,
              maxPerRoom: segment.maxPerRoom,
              items: segment.items,
            )
          else
            segment,
      ];
      int count(RoomBuilder builder) => [
        for (var seed = 0; seed < 100; seed++)
          ..._ids(built(seed, 1, 2, builder)).where((id) => id == 'gems_1'),
      ].length;
      final before = count(builder);
      expect(
        count(RoomBuilder(balance, segments: heavy)),
        greaterThan(before * 2),
      );
    });
  });

  group('room 1:', () {
    test('the new element comes first, alone, then 3 or 4 more times', () {
      final counts = <int>{};
      for (var world = 2; world <= balance.worldCount; world++) {
        final type = introducedBy(world);
        if (type == null) continue;
        for (final room in some(world, 1)) {
          expect(obstacles(room).first.type, type);
          final of = obstacles(room).where((o) => o.type == type).length;
          expect(of, inInclusiveRange(4, 5));
          counts.add(of);
          final items = room.items.toList()
            ..sort((a, b) => a.$1.compareTo(b.$1));
          final at = items.indexWhere((entry) => entry.$2 is ObstacleItem);
          for (final (i, (depth, _)) in items.indexed) {
            if (i == at) continue;
            expect(
              (depth - items[at].$1).abs(),
              greaterThanOrEqualTo(room.speed - 1e-9),
            );
          }
        }
      }
      expect(counts, {4, 5});
    });

    test('in world 1 all panes are new, so only the budget counts them', () {
      for (final room in some(1, 1)) {
        expect(panes(room), inInclusiveRange(7, 8));
      }
    });

    test('worlds 9 and 12 have no new obstacle here', () {
      expect(introducedBy(9), isNull);
      expect(introducedBy(12), isNull);
      for (final world in [9, 12]) {
        for (final room in some(world, 1, count: 20)) {
          expect(checkPurpose(room, balance), isEmpty);
        }
      }
    });
  });

  test('room 2 mixes the new element with those of the last two worlds', () {
    // World 12 has everything, and later worlds a featured mix.
    for (var world = 1; world < 12; world++) {
      final wanted = {
        for (var w = world - 2; w <= world; w++) ?introducedBy(w),
      };
      for (final room in some(world, 2)) {
        final types = {for (final o in obstacles(room)) o.type};
        expect(types, containsAll(wanted));
        // The budget asks for thick panes in every world from 5 on.
        expect(
          types.difference({
            ...wanted,
            ObstacleType.flatPane,
            ObstacleType.thickPane,
          }),
          isEmpty,
          reason: 'world $world',
        );
      }
    }
  });

  test('room 3 has half the panes and 25% more gem value', () {
    for (var world = 1; world <= balance.worldCount; world++) {
      final budget = balance.levels.budget(world);
      final value = [
        for (final kind in GemKind.values)
          budget.gems(kind) * balance.gemBalls(kind),
      ].reduce((a, b) => a + b);
      for (final room in some(world, 3)) {
        expect(panes(room), closeTo(budget.panes / 2, 1));
        final gems = room.items.map((entry) => entry.$2).whereType<GemItem>();
        expect(
          gems.fold(0, (sum, gem) => sum + balance.gemBalls(gem.kind)),
          closeTo(value * 1.25, 3),
        );
      }
    }
  });

  test('room 4 has the new element and any earlier ones', () {
    for (var world = 1; world <= balance.worldCount; world++) {
      final budget = balance.levels.budget(world).panes;
      final all = <ObstacleType>{};
      for (final room in some(world, 4, count: 200)) {
        final types = {for (final o in obstacles(room)) o.type};
        expect(types, containsAll({?introducedBy(world)}));
        expect(panes(room), inInclusiveRange(budget - 1, budget));
        all.addAll(types);
      }
      expect(all, {
        for (final type in ObstacleType.values)
          if (type != ObstacleType.heartPane &&
              balance.levels.firstWorld(type) <= world)
            type,
      });
    }
  });

  test('room 5 has at least 60% of its panes in the lower half', () {
    var late = 0;
    var total = 0;
    for (var world = 1; world <= balance.worldCount; world++) {
      final budget = balance.levels.budget(world).panes;
      for (final room in some(world, 5)) {
        final half = (3 * room.speed + room.depth) / 2;
        final lower = [
          for (final (depth, item) in room.items)
            if (item is ObstacleItem &&
                item.type != ObstacleType.windZone &&
                depth > half)
              item,
        ].length;
        expect(lower, greaterThanOrEqualTo(panes(room) * 0.6 - 1e-9));
        expect(panes(room), inInclusiveRange(budget - 1, budget));
        late += lower;
        total += panes(room);
      }
    }
    expect(late / total, closeTo(0.67, 0.05));
  });

  group('room 6:', () {
    test('it has more panes than any other room of its world', () {
      for (var world = 1; world <= balance.worldCount; world++) {
        final least = some(world, 6).map(panes).reduce((a, b) => a < b ? a : b);
        for (var number = 1; number < 6; number++) {
          for (final room in some(world, number)) {
            expect(panes(room), lessThan(least));
          }
        }
      }
    });

    test('from world 5 on it has a star gem in the last 4 s', () {
      for (var world = 1; world <= balance.worldCount; world++) {
        for (final room in some(world, 6)) {
          final stars = [
            for (final (depth, item) in room.items)
              if (item case GemItem(kind: GemKind.star)) depth,
          ];
          if (world < 5) {
            expect(stars, isEmpty);
          } else {
            expect(room.depth - stars.last, lessThan(4 * room.speed));
          }
        }
      }
    });

    test('in world 12 it ends with the Heart pane, after a star gem', () {
      for (final room in some(12, 6)) {
        final items = [for (final (_, item) in room.items) item];
        expect((items.last as ObstacleItem).type, ObstacleType.heartPane);
        expect((items[items.length - 2] as GemItem).kind, GemKind.star);
      }
    });

    test('the Heart pane is nowhere else', () {
      for (final (world, room) in [
        for (var room = 1; room < 6; room++) (12, room),
        (0, 6),
      ]) {
        for (final built in some(world, room)) {
          expect(
            obstacles(built).map((o) => o.type),
            isNot(contains(ObstacleType.heartPane)),
          );
        }
      }
    });
  });

  test('gems of a kind that a world does not have yet never appear', () {
    // Without a first world of their own, the segments may say too little.
    final early = [
      for (final segment in segments)
        Segment(
          id: segment.id,
          depth: segment.depth,
          minWorld: segment.items.any((item) => item is ObstacleItem)
              ? segment.minWorld
              : 1,
          weight: segment.weight,
          maxPerRoom: segment.maxPerRoom,
          items: segment.items,
        ),
    ];
    final builder = RoomBuilder(balance, segments: early);
    for (var seed = 0; seed < 60; seed++) {
      final items = built(seed, 1, 2, builder).items.map((entry) => entry.$2);
      expect(items.whereType<GemItem>().map((gem) => gem.kind).toSet(), {
        GemKind.amber,
      });
    }
  });

  group('doors across the border of two rooms', () {
    test('are 4 s apart, because none is in the first 4 s of a room', () {
      var closest = double.infinity;
      for (var seed = 0; seed < 150; seed++) {
        double? sinceLast;
        for (var index = 18; index < 90; index++) {
          final (world, number) = builder.roomOfRun(index);
          final room = built(seed, world, number);
          final doors = [
            for (final (depth, item) in room.items)
              if (item is DoorItem) depth / room.speed,
          ];
          if (doors.isEmpty) {
            sinceLast = null;
            continue;
          }
          expect(doors.first, greaterThanOrEqualTo(4 - 1e-9));
          if (sinceLast != null && sinceLast + doors.first < closest) {
            closest = sinceLast + doors.first;
          }
          sinceLast = room.depth / room.speed - doors.last;
        }
      }
      expect(closest, inInclusiveRange(4, 8));
    });

    test('a door in the first 4 s is a problem of the room', () {
      LevelRoom room(double seconds) => LevelRoom(
        world: 4,
        purpose: RoomPurpose.practise,
        speed: 5,
        segments: [
          const Segment.spacer(15),
          Segment(
            id: 'door',
            depth: 10,
            minWorld: 4,
            weight: 1,
            maxPerRoom: 1,
            items: [
              DoorItem(
                y: (seconds - 3) * 5,
                buttonX: 0,
                buttonY: 0.1,
                buttonZ: 0,
              ),
            ],
          ),
        ],
      );
      expect(checkPurpose(room(3.9), balance), contains(contains('door at')));
      expect(
        checkPurpose(room(4), balance),
        isNot(contains(contains('door at'))),
      );
    });
  });

  group('checkPurpose finds a room that does not do what it is for:', () {
    /// [room] with its segments in another order or in another world.
    void finds(
      String problem,
      LevelRoom room,
      List<Segment> Function(List<Segment> segments) change, {
      int? world,
    }) {
      expect(checkPurpose(room, balance), isEmpty);
      final changed = LevelRoom(
        world: world ?? room.world,
        purpose: room.purpose,
        speed: room.speed,
        segments: change(room.segments.toList()),
      );
      expect(
        checkPurpose(changed, balance),
        contains(contains(problem)),
        reason: _text(changed),
      );
    }

    // With the last segment that is not a spacer first.
    List<Segment> endFirst(List<Segment> segments) {
      final end = segments.lastWhere((segment) => !segment.isSpacer);
      final i = segments.lastIndexOf(end);
      return [segments.first, end, ...segments.sublist(1, i)];
    }

    test('the new obstacle is not the first one', () {
      finds(
        'does not begin with thickPane',
        built(1, 5, 1),
        (old) => [
          old.first,
          segments.firstWhere((s) => s.id == 'flatPane_1'),
          ...old.skip(1),
        ],
      );
    });

    test('no star gem is near the end', () {
      // In world 5 there may be only two, so the end can be the only one.
      final room = [for (var seed = 0; seed < 50; seed++) built(seed, 5, 6)]
          .firstWhere(
            (room) =>
                room.items
                    .where((e) => e.$2 is GemItem)
                    .where((e) => (e.$2 as GemItem).kind == GemKind.star)
                    .length ==
                1,
          );
      finds('no star gem in the last 4.0 s', room, endFirst);
    });

    test('the Heart pane is not at the end', () {
      finds('then the Heart pane', built(1, 12, 6), endFirst);
    });

    test('panes that do not come closer together', () {
      finds('lower half', built(1, 6, 5), (segments) {
        final last = segments.last;
        return [
          segments.first,
          ...segments.sublist(1).reversed.where((s) => !s.isSpacer),
          if (last.isSpacer) last,
        ];
      });
    });

    test('a segment is not for this world, or comes too often', () {
      finds('only for world 4 on', built(7, 4, 2), (s) => s, world: 3);
      finds(
        'flatPane_1 comes more than 5x',
        built(1, 1, 1),
        (_) => List.filled(
          6,
          segments.firstWhere((segment) => segment.id == 'flatPane_1'),
        ),
      );
    });
  });

  test('a run goes through 6 rooms of each world, then Endless', () {
    expect(
      [
        for (final index in [0, 5, 6, 71, 72, 143, 144, 156])
          builder.roomOfRun(index),
      ],
      [(1, 1), (1, 6), (2, 1), (12, 6), (13, 1), (24, 6), (0, 1), (0, 13)],
    );
    expect(() => builder.roomOfRun(-1), throwsRangeError);
  });

  group('tries and the safe room:', () {
    // The good room, as segments that cannot make any other than bad ones.
    final good = built(3, 4, 1);
    String file([LevelRoom? room, int number = 1]) =>
        safeFile(room ?? good, number);
    List<SafeRoom> safe([String? text]) =>
        loadSafeRooms({'a.json': text ?? file()}, segments, balance);

    /// Without rooms that can be built: no segment introduces the door.
    final few = [
      for (final segment in segments)
        if (!segment.id.startsWith('door')) segment,
    ];

    test('a room that fails is tried again, and the tries are counted', () {
      final tries = {
        for (var seed = 0; seed < 300; seed++)
          builder.build(seed: seed, world: 7, room: 1).tries,
      };
      expect(tries, containsAll([1, 2]));
      expect(tries.every((count) => count <= 50), isTrue);
    });

    test('when all tries fail, the safe room is used and says so', () {
      final builder = RoomBuilder(balance, segments: few, safeRooms: safe());
      final result = builder.build(seed: 9, world: 4, room: 1);
      expect(result.isSafe, isTrue);
      expect(result.tries, 50);
      expect(_text(result.room), _text(good));
      expect(result.room.depth, balance.roomDepth(4));
      expect(
        '$result',
        allOf(contains('world 4, room 1, seed 9'), contains('safe room')),
      );
      final normal = builder.build(seed: 9, world: 1, room: 1);
      expect(normal.isSafe, isFalse);
      expect('$normal', isNot(contains('safe room')));
    });

    test('the number of tries is in the balance', () {
      final builder = RoomBuilder(
        tuned('roomTries', 3),
        segments: few,
        safeRooms: safe(),
      );
      expect(builder.build(seed: 9, world: 4, room: 1).tries, 3);
    });

    test('every try is made, also the last one', () {
      final work = RoomBuilder(
        balance,
        segments: few,
        safeRooms: safe(),
      ).begin(seed: 9, world: 4, room: 1);
      var calls = 1;
      while (work.tryOnce() == null) {
        calls++;
      }
      expect(calls, balance.levels.roomTries);

      // A room that the third try gives is built with 3 tries, not with 2.
      final seed = Iterable<int>.generate(1000).firstWhere(
        (seed) => builder.build(seed: seed, world: 4, room: 1).tries == 3,
      );
      BuiltRoom withTries(int tries) => RoomBuilder(
        tuned('roomTries', tries),
        segments: segments,
        safeRooms: safe(),
      ).build(seed: seed, world: 4, room: 1);
      expect(withTries(3).isSafe, isFalse);
      expect(_text(withTries(3).room), _text(built(seed, 4, 1)));
      expect(withTries(2).isSafe, isTrue);
    });

    test('without a safe room, the error names the room', () {
      final builder = RoomBuilder(balance, segments: few);
      expect(
        () => builder.build(seed: 9, world: 4, room: 1),
        throwsA(
          isA<RoomBuildException>().having(
            (e) => '$e',
            'text',
            allOf(contains('world 4, room 1, seed 9'), contains('50')),
          ),
        ),
      );
    });

    for (final (name, balance) in [
      ('at 12 m/s', balance),
      ('also at several speeds', slowerEndless()),
    ]) {
      test('one safe room serves all of Endless, $name', () {
        final segments = testSegments(balance);
        final normal = RoomBuilder(balance, segments: segments);
        // Not every room is still fair at another speed.
        List<SafeRoom>? load(int seed) {
          final text = file(built(seed, 0, 1, normal));
          try {
            return loadSafeRooms({'a.json': text}, segments, balance);
          } on LevelException {
            return null;
          }
        }

        final builder = RoomBuilder(
          balance,
          segments: const [],
          safeRooms: Iterable.generate(2000, load).nonNulls.first,
        );
        for (final number in [1, 2, 13, 500]) {
          final result = builder.build(seed: 1, world: 0, room: number);
          expect(result.isSafe, isTrue);
          expect(result.room.speed, balance.endlessSpeed(number));
          expect(
            result.room.depth,
            balance.endlessSpeed(number) * balance.roomSeconds,
          );
          expect(checkRoom(result.room, balance), isEmpty);
          expect(checkPurpose(result.room, balance), isEmpty);
        }
      });
    }

    test('a bad safe room is refused by its file and field', () {
      void refused(String text, String field, String problem) => expect(
        () => safe(text),
        throwsA(
          isA<LevelException>()
              .having((e) => e.file, 'file', 'a.json')
              .having((e) => e.field, 'field', field)
              .having((e) => e.problem, 'problem', contains(problem)),
        ),
      );
      String changed(void Function(Map<String, dynamic> json) change) {
        final json = jsonDecode(file()) as Map<String, dynamic>;
        change(json);
        return jsonEncode(json);
      }

      List<dynamic> ids(Map<String, dynamic> json) => json['segments'] as List;
      refused('{', '', 'JSON');
      refused(changed((j) => j.remove('world')), 'world', 'missing');
      refused(changed((j) => j['world'] = 25), 'world', '24');
      refused(changed((j) => j['room'] = 7), 'room', '6');
      refused(changed((j) => j['extra'] = 5), 'extra', 'unknown');
      refused(changed((j) => ids(j)[2] = 'nothing'), 'segments[2]', 'nothing');
      refused(changed((j) => ids(j)[2] = 7), 'segments[2]', 'text');
      // Too deep, too shallow, and the wrong purpose.
      refused(changed((j) => ids(j).add('empty_1')), 'segments', 'm');
      refused(changed((j) => ids(j).removeLast()), 'segments', 'm');
      refused(changed((j) => j['room'] = 3), 'segments', 'R7');
      refused(changed((j) => j['room'] = 6), 'segments', 'panes');
      // One Endless room is for all of them, so it has only one number.
      refused(
        changed(
          (j) => j
            ..['world'] = 0
            ..['room'] = 2,
        ),
        'room',
        '1',
      );
    });

    test('two safe rooms for one room are refused', () {
      expect(
        () => loadSafeRooms(
          {'a.json': file(), 'b.json': file()},
          segments,
          balance,
        ),
        throwsA(
          isA<LevelException>()
              .having((e) => e.file, 'file', 'b.json')
              .having((e) => e.problem, 'problem', contains('a.json')),
        ),
      );
    });
  });

  group('bad input:', () {
    test('a seed, world or room out of range is refused', () {
      for (final (seed, world, room) in [
        (-1, 1, 1),
        (0x100000000, 1, 1),
        (1, -1, 1),
        (1, 25, 1),
        (1, 1, 0),
        (1, 1, 7),
        (1, 0, 0),
        (1, 0, 0x1000000),
      ]) {
        expect(
          () => builder.build(seed: seed, world: world, room: room),
          throwsRangeError,
          reason: '$seed $world $room',
        );
      }
    });

    test('segments that cannot be picked are refused', () {
      Segment segment({
        String id = 'a',
        double depth = 8,
        int weight = 1,
        int most = 1,
      }) => Segment(
        id: id,
        depth: depth,
        minWorld: 1,
        weight: weight,
        maxPerRoom: most,
        items: const [],
      );
      void refused(List<Segment> segments, String problem) => expect(
        () => RoomBuilder(balance, segments: segments),
        throwsA(
          isA<ArgumentError>().having((e) => '$e', 'text', contains(problem)),
        ),
      );
      refused([segment(), segment()], 'a');
      refused([const Segment.spacer(8)], 'spacer');
      refused([segment(weight: 0)], 'weight');
      refused([segment(most: 0)], 'maxPerRoom');
      refused([segment(depth: 7)], 'depth');
      refused([segment(depth: 17)], 'depth');
    });

    test('no segments and no safe room is an error, not an endless loop', () {
      expect(
        () => RoomBuilder(
          balance,
          segments: const [],
        ).build(seed: 1, world: 1, room: 1),
        throwsA(isA<RoomBuildException>()),
      );
    });
  });

  group('a room becomes a plan for the simulation:', () {
    test('flat and thick panes and gems keep their places', () {
      for (final room in some(1, 2)) {
        final plan = room.toPlan()..check();
        expect(plan.world, 1);
        expect(plan.depth, 120);
        expect(plan.speed, 4);
        expect(plan.steps, 1800);
        expect(plan.panes, hasLength(panes(room)));
        expect(
          [for (final gem in plan.gems) (gem.depth, gem.kind, gem.x, gem.z)],
          [
            for (final (depth, item) in room.items)
              if (item is GemItem) (depth, item.kind, item.x, item.z),
          ],
        );
      }
      final plan = LevelRoom(
        world: 5,
        purpose: RoomPurpose.practise,
        speed: 6,
        segments: [
          const Segment.spacer(18),
          segments.firstWhere((segment) => segment.id == 'pair_3'),
        ],
      ).toPlan();
      expect(
        [for (final pane in plan.panes) (pane.type, pane.depth)],
        [(PaneType.thick, 22), (PaneType.flat, 29)],
      );
    });

    test('the simulation plays the plan', () {
      final sim = WellGameSim(
        balance,
        seed: 5,
        glass: [ShardLayout.parse(flatShardText(1))],
        rooms: (index) {
          final (world, room) = builder.roomOfRun(index);
          return built(5, world, room).toPlan();
        },
      );
      final first = built(5, 1, 1).toPlan();
      expect(
        sim.state.panes.take(first.panes.length).map((pane) => pane.depth),
        first.panes.map((pane) => pane.depth),
      );
      expect(sim.step(), contains(const RoomEntered(world: 1, room: 1)));
    });

    test('a gap pane keeps its depth and its opening', () {
      final plan = LevelRoom(
        world: 2,
        purpose: RoomPurpose.practise,
        speed: 4.6,
        segments: [
          const Segment.spacer(20),
          const Segment(
            id: 'a',
            depth: 10,
            minWorld: 2,
            weight: 1,
            maxPerRoom: 1,
            items: [
              GapPaneItem(
                type: ObstacleType.gapPane,
                y: 4,
                gapX: 0.99,
                gapZ: -1.32,
                gapSize: 0.3,
              ),
            ],
          ),
        ],
      ).toPlan()..check();
      final pane = plan.panes.single;
      expect(pane.type, PaneType.gap);
      expect(pane.depth, 24);
      // Off both axes, so that neither direction can get lost.
      expect((pane.gapX, pane.gapZ), (0.99, -1.32));
    });

    test('rotating panes, doors and rods keep their places', () {
      final plan = LevelRoom(
        world: 6,
        purpose: RoomPurpose.practise,
        speed: 7,
        segments: [
          const Segment.spacer(20),
          const Segment(
            id: 'a',
            depth: 16,
            minWorld: 6,
            weight: 1,
            maxPerRoom: 1,
            items: [
              RodsItem(y: 15, turn: 1.25),
              DoorItem(y: 12, buttonX: 0.5, buttonY: 3, buttonZ: -1.5),
              GapPaneItem(
                type: ObstacleType.rotatingPane,
                y: 1,
                gapX: 0.54,
                gapZ: -0.72,
                gapSize: 0.3,
              ),
            ],
          ),
        ],
      ).toPlan()..check();
      final pane = plan.panes.single;
      expect(pane.type, PaneType.rotating);
      expect((pane.gapX, pane.depth, pane.gapZ), (0.54, 21, -0.72));
      final door = plan.doors.single;
      expect(door.depth, 32);
      expect((door.buttonX, door.buttonDepth, door.buttonZ), (0.5, 23, -1.5));
      final rods = plan.rods.single;
      expect((rods.depth, rods.turn), (35, 1.25));
    });

    test('the obstacles of worlds 7 to 12 keep all they have', () {
      final plan = LevelRoom(
        world: 12,
        purpose: RoomPurpose.practise,
        speed: 9,
        segments: const [
          Segment.spacer(27),
          Segment(
            id: 'a',
            depth: 16,
            minWorld: 12,
            weight: 1,
            maxPerRoom: 1,
            items: [
              ObstacleItem(type: ObstacleType.frostedPane, y: 1),
              LinkedPanesItem(y: 2, count: 3, gap: 1.5),
              LinkedPanesItem(y: 6, count: 2, gap: 1),
              ObstacleItem(type: ObstacleType.irisPane, y: 9),
              WindZoneItem(y: 3, height: 4, turn: 1.5),
              GemItem(kind: GemKind.star, x: 1, y: 12, z: -1, isCircling: true),
              GemItem(kind: GemKind.star, x: 1, y: 13, z: 0),
              ObstacleItem(type: ObstacleType.heartPane, y: 15),
            ],
          ),
        ],
      ).toPlan()..check();
      expect(
        [for (final pane in plan.panes) (pane.type, pane.depth)],
        [
          (PaneType.frosted, 28),
          (PaneType.linked, 29),
          (PaneType.linked, 30.5),
          (PaneType.linked, 32),
          (PaneType.linked, 33),
          (PaneType.linked, 34),
          (PaneType.iris, 36),
          (PaneType.heart, 42),
        ],
      );
      final groups = [for (final pane in plan.panes) pane.group];
      expect(groups, [null, 0, 0, 0, 1, 1, null, null]);
      final wind = plan.winds.single;
      expect((wind.depth, wind.height, wind.turn), (30, 4, 1.5));
      expect(
        [for (final g in plan.gems) (g.x, g.depth, g.z, g.isCircling)],
        [(1, 39, -1, true), (1, 40, 0, false)],
      );
    });

    LevelRoom roomWith(PowerUpKind kind) => LevelRoom(
      world: 2,
      purpose: RoomPurpose.practise,
      speed: 5,
      segments: [
        Segment(
          id: 'a',
          depth: 10,
          minWorld: 2,
          weight: 1,
          maxPerRoom: 1,
          items: [PowerUpItem(kind: kind, x: 1.2, y: 6, z: -0.5)],
        ),
        Segment(
          id: 'b',
          depth: 12,
          minWorld: 2,
          weight: 1,
          maxPerRoom: 1,
          items: [PowerUpItem(kind: kind, x: -1, y: 5, z: 0)],
        ),
      ],
    );

    for (final kind in PowerUpKind.values) {
      test('a ${kind.name} keeps its kind and place', () {
        final plan = roomWith(kind).toPlan();
        expect(
          [for (final p in plan.powerUps) (p.kind, p.x, p.depth, p.z)],
          [(kind, 1.2, 6, -0.5), (kind, -1, 15, 0)],
        );
        expect([...plan.panes, ...plan.gems], isEmpty);
      });
    }
  });
}
