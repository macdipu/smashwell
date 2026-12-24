import 'package:smashwell_core/smashwell_core.dart';
import 'package:test/test.dart';

import 'support/balance_file.dart';
import 'support/segments.dart';

/// The balance file with only its first 12 worlds.
Balance twelveWorlds() {
  final json = balanceJson();
  final levels = json['levels'] as Map<String, dynamic>;
  (json['worldRoomDepths'] as List).length = 12;
  (levels['budgets'] as List).length = 12;
  levels['featuredMixes'] = <Object>[];
  return Balance.fromJson(json);
}

void main() {
  final balance = Balance.parse(balanceText());
  final builder = RoomBuilder(balance, segments: testSegments(balance));

  LevelRoom built(int seed, int world, int room) =>
      builder.build(seed: seed, world: world, room: room).room;

  Set<ObstacleType> mix(int world) {
    expect(balance.levels.hasMix(world), isTrue);
    return balance.levels.shownIn(world);
  }

  /// From top to bottom.
  List<(double, SegmentItem)> items(LevelRoom room) =>
      room.items.toList()..sort((a, b) => a.$1.compareTo(b.$1));

  test('the number of worlds comes from the balance', () {
    final twelve = twelveWorlds();
    expect(twelve.worldCount, 12);
    expect(RoomBuilder(twelve, segments: const []).roomOfRun(72), (0, 1));
    expect(balance.worldCount, 24);
    expect(
      [
        for (final i in [71, 72, 143, 144]) builder.roomOfRun(i),
      ],
      [(12, 6), (13, 1), (24, 6), (0, 1)],
    );
    expect(() => built(1, 25, 1), throwsRangeError);
    expect(balance.levels.budget(0), same(balance.levels.budget(24)));
  });

  test('more worlds do not change the rooms of worlds 1 to 12', () {
    final before = twelveWorlds();
    final old = RoomBuilder(before, segments: testSegments(before));
    Iterable<String> ids(LevelRoom room) => room.segments.map((s) => s.id);
    for (var seed = 0; seed < 20; seed++) {
      for (var world = 1; world <= 12; world++) {
        for (var room = 1; room <= roomsPerWorld; room++) {
          expect(
            ids(built(seed, world, room)),
            ids(old.build(seed: seed, world: world, room: room).room),
          );
        }
      }
    }
  });

  test('room 1 shows the mix one by one, each first alone, then 3 or more '
      'again', () {
    for (var world = 13; world <= 24; world++) {
      final types = mix(world);
      for (var seed = 0; seed < 60; seed++) {
        final room = built(seed, world, 1);
        final all = items(room);
        final obstacles = [
          for (final (depth, item) in all)
            if (item is ObstacleItem) (depth, item),
        ];
        final first = obstacles.take(types.length).toList();
        expect({for (final (_, o) in first) o.type}, types);
        for (final (depth, item) in first) {
          for (final (other, thing) in all) {
            if (identical(thing, item)) continue;
            expect(
              (other - depth).abs(),
              greaterThanOrEqualTo(room.speed - 1e-9),
            );
          }
        }
        expect(
          obstacles.where((o) => types.contains(o.$2.type)).length,
          greaterThanOrEqualTo(types.length + 3),
        );
      }
    }
  });

  test('room 2 has all of the mix, and else only flat and thick panes', () {
    for (var world = 13; world <= 24; world++) {
      for (var seed = 0; seed < 60; seed++) {
        final types = {
          for (final (_, item) in items(built(seed, world, 2)))
            if (item is ObstacleItem) item.type,
        };
        expect(types, containsAll(mix(world)));
        expect(
          types.difference(mix(world)),
          everyElement(isIn([ObstacleType.flatPane, ObstacleType.thickPane])),
        );
      }
    }
  });

  test('room 4 has all of the mix, and other earlier obstacles too', () {
    for (var world = 13; world <= 24; world++) {
      final all = <ObstacleType>{};
      for (var seed = 0; seed < 60; seed++) {
        final types = {
          for (final (_, item) in items(built(seed, world, 4)))
            if (item is ObstacleItem) item.type,
        };
        expect(types, containsAll(mix(world)));
        all.addAll(types);
      }
      expect(all, hasLength(ObstacleType.values.length - 1));
    }
  });

  test('the Heart pane is only at the end of room 6 of world 12', () {
    for (var world = 0; world <= 24; world++) {
      for (var seed = 0; seed < 20; seed++) {
        final hearts = items(built(seed, world, 6))
            .map((entry) => entry.$2)
            .whereType<ObstacleItem>()
            .where((o) => o.type == ObstacleType.heartPane);
        expect(hearts, hasLength(world == 12 ? 1 : 0));
      }
    }
  });

  group('R3 in room 1 of a mix:', () {
    LevelRoom room(double seconds, {bool mixFirst = true}) => LevelRoom(
      world: 16,
      purpose: RoomPurpose.meet,
      speed: 5,
      segments: [
        const Segment.spacer(15),
        Segment(
          id: 'a',
          depth: 100,
          minWorld: 12,
          weight: 1,
          maxPerRoom: 1,
          items: [
            if (!mixFirst)
              const ObstacleItem(type: ObstacleType.flatPane, y: 5),
            const ObstacleItem(type: ObstacleType.irisPane, y: 20),
            const DoorItem(y: 50, buttonX: 0, buttonY: 40, buttonZ: 0),
            GemItem(kind: GemKind.amber, x: 0, y: 50 + seconds * 5, z: 0),
          ],
        ),
      ],
    );
    Iterable<FairnessRule> broken(LevelRoom room) =>
        checkRoom(room, balance).map((problem) => problem.rule);

    test('the second type must be alone too', () {
      expect(broken(room(1)), isNot(contains(FairnessRule.r3)));
      expect(broken(room(0.9)), contains(FairnessRule.r3));
    });

    test('nothing else may come before the mix', () {
      const problem = 'does not begin with';
      expect(
        checkPurpose(room(1), balance),
        isNot(contains(contains(problem))),
      );
      expect(
        checkPurpose(room(1, mixFirst: false), balance),
        contains(contains(problem)),
      );
    });
  });

  group('a bad mix is refused by its field:', () {
    void refused(
      String field,
      String problem,
      void Function(List<dynamic> mixes) damage,
    ) {
      final json = balanceJson();
      damage((json['levels'] as Map)['featuredMixes'] as List);
      expect(
        () => Balance.fromJson(json),
        throwsA(
          isA<BalanceException>()
              .having((e) => e.field, 'field', field)
              .having((e) => e.problem, 'problem', contains(problem)),
        ),
      );
    }

    Map<dynamic, dynamic> at(List<dynamic> mixes, int i) => mixes[i] as Map;
    const list = 'levels.featuredMixes';

    test('a world without one, twice, out of range or with a new type', () {
      refused(list, 'world 24', (m) => m.removeLast());
      refused('$list[1].world', '13', (m) => at(m, 1)['world'] = 13);
      refused('$list[1].world', '24', (m) => at(m, 1)['world'] = 25);
      refused('$list[0].world', 'door', (m) => at(m, 0)['world'] = 4);
    });

    test('too few, too many, unknown, repeated, later or Heart types', () {
      void types(List<Object> types, String field, String problem) =>
          refused('$list[0].$field', problem, (m) => at(m, 0)['types'] = types);
      types(['door'], 'types', '2 or 3');
      types(['door', 'rods', 'gapPane', 'irisPane'], 'types', '2 or 3');
      types(['door', 'lava'], 'types[1]', 'lava');
      types(['door', 'door'], 'types[1]', 'door');
      types(['door', 'heartPane'], 'types[1]', 'heartPane');
      refused('$list[0].types[1]', 'windZone', (m) {
        // World 9 comes before the wind.
        m.insert(0, {
          'world': 9,
          'types': ['door', 'windZone'],
        });
      });
    });

    test('world 9 may have one', () {
      final json = balanceJson();
      ((json['levels'] as Map)['featuredMixes'] as List).add({
        'world': 9,
        'types': ['door', 'irisPane'],
      });
      expect(Balance.fromJson(json).levels.shownIn(9), {
        ObstacleType.door,
        ObstacleType.irisPane,
      });
    });
  });

  test('budgets and depths must have the same number of worlds', () {
    final json = balanceJson();
    (json['worldRoomDepths'] as List).removeLast();
    expect(
      () => Balance.fromJson(json),
      throwsA(
        isA<BalanceException>().having(
          (e) => e.field,
          'field',
          'levels.budgets',
        ),
      ),
    );
  });
}
