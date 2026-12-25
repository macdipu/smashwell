import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:smashwell_core/smashwell_core.dart';
import 'package:test/test.dart';

import 'support/balance_file.dart';

const _levels = '../../assets/levels';

Matcher _refuses(String field, [String problem = '']) => throwsA(
  isA<LevelException>()
      .having((e) => e.file, 'file', 'moss.json')
      .having((e) => e.field, 'field', field)
      .having((e) => e.problem, 'problem', contains(problem))
      .having((e) => '$e', 'text', startsWith('moss.json: $field')),
);

void main() {
  final balance = Balance.parse(balanceText());

  /// The example in docs/levels.md.
  final example = RegExp(r'```json\n([\s\S]*?)```')
      .firstMatch(File('../../docs/levels.md').readAsStringSync())!
      .group(1)!;

  Map<String, dynamic> json() => jsonDecode(example) as Map<String, dynamic>;

  Segment parse(String text) =>
      Segment.parse(text, file: 'moss.json', balance: balance);

  Segment parseJson(Map<String, Object?> json) => parse(jsonEncode(json));

  /// The example with other items, open to every world.
  Segment withItem(Map<String, Object?> item) => parseJson(
    json()..addAll({
      'minWorld': balance.worldCount,
      'items': [item],
    }),
  );

  const door = {
    'type': 'door',
    'y': 11,
    'buttonX': 0.5,
    'buttonY': 2,
    'buttonZ': -0.5,
  };

  test('the example in the spec loads, with places across in metres', () {
    final segment = parse(example);
    expect(segment.id, 'moss_gap_01');
    expect(segment.depth, 12);
    expect(segment.minWorld, 2);
    expect(segment.weight, 3);
    expect(segment.maxPerRoom, 2);
    expect(segment.isSpacer, isFalse);
    expect(segment.items, hasLength(2));
    final pane = segment.items[0] as GapPaneItem;
    expect(pane.type, ObstacleType.gapPane);
    expect(pane.y, 6);
    expect(pane.gapX, closeTo(0.55 * balance.physics.shaftRadius, 1e-9));
    expect(pane.gapZ, 0);
    expect(pane.gapSize, 0.3);
    final gem = segment.items[1] as GemItem;
    expect(gem.kind, GemKind.jade);
    expect(gem.x, closeTo(-0.6 * balance.physics.shaftRadius, 1e-9));
    expect(gem.y, 9);
    expect(gem.z, closeTo(0.3 * balance.physics.shaftRadius, 1e-9));
    expect(segment.items.clear, throwsUnsupportedError);
  });

  test('every type in the obstacle table loads, and no other exists', () {
    final table = RegExp(r'^\| `(\w+)` \| (\d+) \|', multiLine: true)
        .allMatches(File('../../docs/levels.md').readAsStringSync())
        .map((row) => (row.group(1)!, int.parse(row.group(2)!)))
        .toList();
    expect(table.map((row) => row.$1), ObstacleType.values.map((t) => t.name));
    for (final (name, world) in table) {
      final type = ObstacleType.values.byName(name);
      expect(balance.levels.firstWorld(type), world, reason: name);
      final item = switch (type) {
        ObstacleType.door => door,
        ObstacleType.gapPane => {
          'type': name,
          'y': 6,
          'gapX': 0.33,
          'gapZ': -0.44,
          'gapSize': 0.3,
        },
        ObstacleType.rotatingPane => {
          'type': name,
          'y': 6,
          'gapX': -0.18,
          'gapZ': 0.24,
          'gapSize': 0.3,
        },
        ObstacleType.rods => {'type': name, 'y': 6, 'turn': 90},
        ObstacleType.windZone => {
          'type': name,
          'y': 6,
          'height': 4,
          'turn': 90,
        },
        ObstacleType.linkedPanes => {
          'type': name,
          'y': 6,
          'count': 3,
          'gap': 2,
        },
        _ => {'type': name, 'y': 6},
      };
      final loaded = withItem(item).items.single as ObstacleItem;
      expect(loaded.type, type);
    }
  });

  test('a door has a button, and a power-up has a place', () {
    final loaded = withItem(door).items.single as DoorItem;
    expect(loaded.y, 11);
    expect(loaded.buttonX, 1.5);
    expect(loaded.buttonY, 2);
    expect(loaded.buttonZ, -1.5);
    final feather =
        withItem({
              'type': 'powerUp',
              'kind': 'feather',
              'x': 0,
              'y': 1,
              'z': 0.5,
            }).items.single
            as PowerUpItem;
    expect(feather.kind, PowerUpKind.feather);
    expect(feather.z, 1.5);
  });

  test('a missing field is refused by name', () {
    for (final field in json().keys) {
      expect(
        () => parseJson(json()..remove(field)),
        _refuses(field, 'missing'),
      );
    }
    for (final (i, item) in (json()['items'] as List).indexed) {
      for (final field in (item as Map<String, dynamic>).keys) {
        final broken = json();
        ((broken['items'] as List)[i] as Map).remove(field);
        expect(
          () => parseJson(broken),
          _refuses('items[$i].$field', 'missing'),
        );
      }
    }
    for (final field in door.keys) {
      expect(
        () => withItem({...door}..remove(field)),
        _refuses('items[0].$field', 'missing'),
      );
    }
  });

  test('an unknown type, kind or field is refused by name', () {
    expect(
      () => withItem({'type': 'lava', 'y': 3}),
      _refuses('items[0].type', 'lava'),
    );
    expect(
      () => withItem({'type': 'gem', 'kind': 'ruby', 'x': 0, 'y': 3, 'z': 0}),
      _refuses('items[0].kind', 'ruby'),
    );
    expect(
      () => parseJson(json()..['colour'] = 1),
      _refuses('colour', 'unknown field'),
    );
    expect(
      () => withItem({'type': 'flatPane', 'y': 3, 'x': 0}),
      _refuses('items[0].x', 'unknown field'),
    );
  });

  test('a value of the wrong type or out of range is refused by name', () {
    const wrong = <String, List<Object?>>{
      'id': ['', 3, null],
      'depth': [7.9, 16.1, '12', null],
      'minWorld': [0, 25, 1.5],
      'weight': [0, 1.5],
      'maxPerRoom': [0, '1'],
      'items': [null, <String, Object?>{}],
    };
    for (final MapEntry(key: field, value: values) in wrong.entries) {
      for (final value in values) {
        expect(
          () => parseJson(json()..[field] = value),
          _refuses(field, 'must'),
          reason: '$field $value',
        );
      }
    }
    expect(
      () => parseJson(json()..['items'] = [3]),
      _refuses('items[0]', 'must be an object'),
    );
    for (final depth in [8, 16]) {
      parseJson(json()..addAll({'depth': depth, 'items': <Object>[]}));
    }
  });

  test('a position outside the segment or the shaft is refused by name', () {
    void refused(Map<String, Object?> item, String field) => expect(
      () => withItem(item),
      _refuses('items[0].$field'),
      reason: '$item',
    );
    for (final y in [-1, 0, 12, 13]) {
      refused({'type': 'flatPane', 'y': y}, 'y');
    }
    Map<String, Object?> gem(double x, double z) => {
      'type': 'gem',
      'kind': 'amber',
      'x': x,
      'y': 3,
      'z': z,
    };
    refused(gem(1.1, 0), 'x');
    refused(gem(0, -1.1), 'z');
    // Inside the square, but outside the round shaft.
    refused(gem(0.8, 0.8), 'x');
    // The middle is inside, but not the whole gem.
    refused(gem(0.86, 0), 'x');
    withItem(gem(0.85, 0));
    // The same for a power-up.
    Map<String, Object> powerUp(double x) => {
      'type': 'powerUp',
      'kind': 'rain',
      'x': x,
      'y': 3,
      'z': 0,
    };
    refused(powerUp(0.86), 'x');
    withItem(powerUp(0.85));
    refused({
      'type': 'gapPane',
      'y': 3,
      'gapX': 0.8,
      'gapZ': 0.8,
      'gapSize': 0.5,
    }, 'gapX');
    for (final size in [0, 1]) {
      refused({
        'type': 'rotatingPane',
        'y': 3,
        'gapX': 0.3,
        'gapZ': 0,
        'gapSize': size,
      }, 'gapSize');
    }
    refused({...door, 'buttonX': 0.9}, 'buttonX');
    // The middle is inside, but not the whole button.
    refused({...door, 'buttonX': 0.81, 'buttonZ': 0}, 'buttonX');
    withItem({...door, 'buttonX': 0.8, 'buttonZ': 0});
    // The button is above its door.
    refused({...door, 'buttonY': 11}, 'buttonY');
    refused({...door, 'buttonY': 0}, 'buttonY');
  });

  group('the opening of a gap pane', () {
    Map<String, Object> gap(double x, double z, [Object size = 0.3]) => {
      'type': 'gapPane',
      'y': 3,
      'gapX': x,
      'gapZ': z,
      'gapSize': size,
    };

    test('may be in any direction, 0.55 from the axis within 0.01', () {
      for (var turn = 0; turn < 360; turn += 15) {
        final angle = turn * math.pi / 180;
        for (final distance in [0.54, 0.55, 0.56]) {
          final x = distance * math.cos(angle);
          final z = distance * math.sin(angle);
          final pane = withItem(gap(x, z)).items.single as GapPaneItem;
          expect(pane.gapX, closeTo(3 * x, 1e-9));
          expect(pane.gapZ, closeTo(3 * z, 1e-9));
        }
      }
    });

    test('is refused at another distance, naming gapX', () {
      for (final (x, z) in [
        (0.0, 0.0),
        (0.539, 0.0),
        (0.0, 0.561),
        (-0.3, 0.3),
        (0.55, 0.55),
        (0.0, -0.8),
      ]) {
        expect(
          () => withItem(gap(x, z)),
          _refuses('items[0].gapX', '0.55 from the axis'),
          reason: '$x $z',
        );
      }
    });

    test('is refused in another size, naming gapSize', () {
      for (final (size, problem) in [
        (-0.3, 'must be'),
        (0, 'must be'),
        (0.29, 'must be 0.3'),
        (0.301, 'must be 0.3'),
        (0.5, 'must be 0.3'),
        (1, 'must be'),
      ]) {
        expect(
          () => withItem(gap(0.55, 0, size)),
          _refuses('items[0].gapSize', problem),
          reason: '$size',
        );
      }
    });

    test('takes its distance and size from the balance', () {
      final other = Balance.fromJson(
        balanceJson()..['gapPane'] = {'distance': 0.6, 'size': 0.25},
      );
      Segment load(Map<String, Object> item) => Segment.parse(
        jsonEncode(
          json()..addAll({
            'items': [item],
          }),
        ),
        file: 'moss.json',
        balance: other,
      );
      load(gap(0, 0.6, 0.25));
      expect(() => load(gap(0, 0.55, 0.25)), _refuses('items[0].gapX', '0.6'));
      expect(() => load(gap(0, 0.6)), _refuses('items[0].gapSize', '0.25'));
    });
  });

  group('the opening of a rotating pane', () {
    Map<String, Object> pane(double x, double z, [Object size = 0.3]) => {
      'type': 'rotatingPane',
      'y': 3,
      'gapX': x,
      'gapZ': z,
      'gapSize': size,
    };

    test('starts in any direction, 0.3 from the axis within 0.01', () {
      for (var turn = 0; turn < 360; turn += 15) {
        final angle = turn * math.pi / 180;
        for (final distance in [0.29, 0.3, 0.31]) {
          final x = distance * math.cos(angle);
          final z = distance * math.sin(angle);
          final item = withItem(pane(x, z)).items.single as GapPaneItem;
          expect(item.type, ObstacleType.rotatingPane);
          expect(item.gapX, closeTo(3 * x, 1e-9));
          expect(item.gapZ, closeTo(3 * z, 1e-9));
        }
      }
    });

    test('is refused at another distance or size, naming the field', () {
      for (final (x, z) in [(0.0, 0.0), (0.289, 0.0), (0.0, 0.311)]) {
        expect(
          () => withItem(pane(x, z)),
          _refuses('items[0].gapX', '0.3 from the axis'),
        );
      }
      expect(
        () => withItem(pane(0.3, 0, 0.4)),
        _refuses('items[0].gapSize', 'must be 0.3'),
      );
    });
  });

  test('rods have the direction of the first one, in degrees', () {
    Map<String, Object> rods(Object turn) => {
      'type': 'rods',
      'y': 3,
      'turn': turn,
    };
    expect((withItem(rods(0)).items.single as RodsItem).turn, 0);
    expect(
      (withItem(rods(359.5)).items.single as RodsItem).turn,
      closeTo(359.5 * math.pi / 180, 1e-12),
    );
    for (final turn in <Object>[-1, 360, 'left']) {
      expect(() => withItem(rods(turn)), _refuses('items[0].turn', 'must be'));
    }
    expect(
      () => withItem({'type': 'rods', 'y': 3}),
      _refuses('items[0].turn', 'missing'),
    );
  });

  group('a wind zone', () {
    Map<String, Object> wind(Object height, [Object turn = 90]) => {
      'type': 'windZone',
      'y': 3,
      'height': height,
      'turn': turn,
    };

    test('has a height in metres and a direction in degrees', () {
      final item = withItem(wind(9)).items.single as WindZoneItem;
      expect((item.y, item.height, item.endY), (3, 9, 12));
      expect(item.turn, closeTo(math.pi / 2, 1e-12));
    });

    test('must have a height and end inside the segment', () {
      for (final height in [0, 9.1]) {
        expect(() => withItem(wind(height)), _refuses('items[0].height'));
      }
      for (final turn in [-1, 360]) {
        expect(() => withItem(wind(2, turn)), _refuses('items[0].turn'));
      }
      for (final field in ['height', 'turn']) {
        expect(
          () => withItem(wind(2)..remove(field)),
          _refuses('items[0].$field', 'missing'),
        );
      }
    });

    test('may touch another, but not overlap it', () {
      Segment two(double y) => parseJson(
        json()..addAll({
          'minWorld': 12,
          'items': [
            wind(4),
            {...wind(2), 'y': y},
          ],
        }),
      );
      two(7);
      two(1);
      for (final y in [6.9, 4.0, 3.0, 1.1]) {
        expect(() => two(y), _refuses('items[1].y', 'wind zone'));
      }
    });
  });

  group('linked panes', () {
    Map<String, Object> linked(Object count, Object gap) => {
      'type': 'linkedPanes',
      'y': 3,
      'count': count,
      'gap': gap,
    };
    Segment withLinked(Map<String, Object> other) => parseJson(
      json()..addAll({
        'minWorld': 12,
        'items': [other, linked(3, 2)],
      }),
    );

    test('are 2 to 4, with the same gap between them', () {
      final item = withItem(linked(4, 2.5)).items.single as LinkedPanesItem;
      expect((item.y, item.count, item.gap, item.endY), (3, 4, 2.5, 10.5));
      withItem(linked(2, 0.91));
      for (final count in [0, 1, 5, 2.5]) {
        expect(() => withItem(linked(count, 1)), _refuses('items[0].count'));
      }
    });

    test('have space for a gem between them, and end inside the segment', () {
      for (final gap in [0, 0.9, 3.0]) {
        expect(() => withItem(linked(4, gap)), _refuses('items[0].gap'));
      }
    });

    test('have no other obstacle between them, but gems and wind may be', () {
      for (final y in [2.9, 7.1]) {
        withLinked({'type': 'flatPane', 'y': y});
      }
      for (final y in [3, 4, 5, 6.5, 7]) {
        for (final type in ['flatPane', 'frostedPane']) {
          expect(
            () => withLinked({'type': type, 'y': y}),
            _refuses('items[0].y', type),
          );
        }
      }
      expect(
        () => withLinked({...door, 'y': 5, 'buttonY': 1}),
        _refuses('items[0].y', 'door'),
      );
      withLinked({'type': 'gem', 'kind': 'star', 'x': 0, 'y': 4, 'z': 0});
      withLinked({'type': 'windZone', 'y': 1, 'height': 9, 'turn': 0});
    });
  });

  test('two linked groups in one segment do not overlap', () {
    Segment two(double y) => parseJson(
      json()..addAll({
        'minWorld': 12,
        'items': [
          {'type': 'linkedPanes', 'y': 5, 'count': 2, 'gap': 2},
          {'type': 'linkedPanes', 'y': y, 'count': 2, 'gap': 3},
        ],
      }),
    );
    two(1.9);
    two(7.1);
    // One end inside the other, all around it, and at the same depth.
    for (final y in [2.1, 4.5, 5.0, 6.0, 7.0]) {
      expect(() => two(y), _refuses('items[1].y', 'linkedPanes'), reason: '$y');
    }
  });

  group('a circling gem', () {
    Map<String, Object> circling(double y, [double x = 0.5]) => {
      'type': 'circlingGem',
      'kind': 'jade',
      'x': x,
      'y': y,
      'z': 0,
    };
    Segment beside(Map<String, Object> other, {double y = 6}) => parseJson(
      json()..addAll({
        'minWorld': 12,
        'items': [other, circling(y)],
      }),
    );

    test('has the fields of a gem, and its whole way is in the shaft', () {
      final item = withItem(circling(6, 0.85)).items.single as GemItem;
      expect(item.isCircling, isTrue);
      expect((item.kind, item.y, item.z), (GemKind.jade, 6, 0));
      expect(item.x, closeTo(2.55, 1e-9));
      expect(() => withItem(circling(6, 0.86)), _refuses('items[0].x'));
      expect((parse(example).items[1] as GemItem).isCircling, isFalse);
    });

    test('is refused before world 9', () {
      Segment from(int world) => parseJson(
        json()..addAll({
          'minWorld': world,
          'items': [circling(6)],
        }),
      );
      from(9);
      expect(() => from(8), _refuses('minWorld', 'circlingGem'));
    });

    test('is 1.05 m or more in depth from the ends of its segment', () {
      withItem(circling(1.05));
      withItem(circling(10.95));
      for (final y in [1.04, 10.96]) {
        expect(() => withItem(circling(y)), _refuses('items[0].y', '1.05'));
      }
    });

    test('is 1.05 m or more in depth from all that it could meet', () {
      const gem = {'type': 'gem', 'kind': 'amber', 'x': 0, 'z': 0};
      const linked = {'type': 'linkedPanes', 'count': 2, 'gap': 3};
      for (final (other, y) in <(Map<String, Object>, double)>[
        ({'type': 'flatPane', 'y': 6}, 6),
        ({'type': 'rods', 'y': 6, 'turn': 0}, 6),
        ({...gem, 'y': 6}, 6),
        ({'type': 'powerUp', 'kind': 'rain', 'x': 0, 'y': 6, 'z': 0}, 6),
        ({...linked, 'y': 3}, 6),
        ({...linked, 'y': 6}, 6),
        // Both the door and its button.
        ({...door, 'y': 10, 'buttonY': 6}, 6),
        ({...door, 'y': 6, 'buttonY': 2}, 6),
      ]) {
        for (final away in [-1.05, 1.05]) {
          beside(other, y: y + away);
        }
        for (final away in [-1.04, 0.0, 1.04]) {
          expect(
            () => beside(other, y: y + away),
            _refuses('items[1].y', '1.05'),
            reason: '$other $away',
          );
        }
      }
    });

    test('may be in the wind, and at the same depth as another', () {
      beside({'type': 'windZone', 'y': 2, 'height': 8, 'turn': 0});
      beside({...circling(6), 'x': -0.5});
    });
  });

  test('a segment is refused in worlds before its obstacles', () {
    expect(
      () => parseJson(json()..['minWorld'] = 1),
      _refuses('minWorld', 'gapPane'),
    );
  });

  group('the last world of a segment', () {
    test('is read, and is none without the field', () {
      expect(parse(example).maxWorld, isNull);
      // The first world may also be the last.
      for (final world in [2, 6, balance.worldCount]) {
        expect(parseJson(json()..['maxWorld'] = world).maxWorld, world);
      }
    });

    test('is refused before its first world', () {
      expect(
        () => parseJson(json()..['maxWorld'] = 1),
        _refuses('maxWorld', 'must be 2 or more, not 1'),
      );
    });

    test('is refused after the last world, and if it is no whole number', () {
      for (final value in [balance.worldCount + 1, 2.5, '6', null, true]) {
        expect(
          () => parseJson(json()..['maxWorld'] = value),
          _refuses('maxWorld', 'must be'),
          reason: '$value',
        );
      }
    });
  });

  test('a repeated field and text that is not an object are refused', () {
    expect(
      () => parse(example.replaceFirst('"y": 6', '"y": 6, "y": 7')),
      _refuses('items[0].y', 'repeated'),
    );
    for (final text in ['', '{', '[]']) {
      expect(() => parse(text), _refuses(''));
    }
  });

  test('very long text is read like any other', () {
    for (final id in ['a' * 5000000, r'\"' * 2000000]) {
      final long = example.replaceFirst('moss_gap_01', id);
      expect(parse(long).id, jsonDecode('"$id"'));
      expect(
        () => parse(long.replaceFirst('"y": 6', '"y": 6, "y": 7')),
        _refuses('items[0].y', 'repeated'),
      );
    }
  });

  group('all files together', () {
    test('come out in the order of their ids, however they are given', () {
      String file(String id) => jsonEncode(json()..['id'] = id);
      final files = {'2.json': file('a'), '1.json': file('b')};
      expect(loadSegments(files, balance).map((s) => s.id), ['a', 'b']);
      final turned = Map.fromEntries(files.entries.toList().reversed);
      expect(loadSegments(turned, balance).map((s) => s.id), ['a', 'b']);
    });

    test('may not share an id', () {
      expect(
        () => loadSegments({'a.json': example, 'moss.json': example}, balance),
        _refuses('id', 'a.json'),
      );
    });
  });

  test('the gate 2 room is not read as a segment', () {
    final text = File('$_levels/w01_room.json').readAsStringSync();
    expect(() => parse(text), throwsA(isA<LevelException>()));
  });

  test('every segment file of the game loads', () {
    final files = {
      for (final file in Directory(_levels).listSync().whereType<File>())
        if (file.uri.pathSegments.last case final name
            when name.endsWith('.json') && name != 'w01_room.json')
          name: file.readAsStringSync(),
    };
    expect(loadSegments(files, balance), hasLength(files.length));
  });
}
