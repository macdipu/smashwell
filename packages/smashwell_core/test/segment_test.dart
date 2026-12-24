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
      'minWorld': worldCount,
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

  test('a segment is refused in worlds before its obstacles', () {
    expect(
      () => parseJson(json()..['minWorld'] = 1),
      _refuses('minWorld', 'gapPane'),
    );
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
