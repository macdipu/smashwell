import 'dart:convert';
import 'dart:math' as math;

import 'package:smashwell_core/smashwell_core.dart';
import 'package:smashwell_core/src/sim/shard_layout.dart';
import 'package:test/test.dart';

import 'support/glass.dart';
import 'support/shard_geometry.dart';

Matcher _refuses(String field, [String problem = '']) => throwsA(
  isA<ShardDataException>()
      .having((e) => e.field, 'field', field)
      .having((e) => e.problem, 'problem', contains(problem)),
);

/// The centre of a shard, moved.
List<double> _moved(Json shard, double dx, double dz) {
  final [x, z] = (shard['centre'] as List).cast<double>();
  return [x + dx, z + dz];
}

void main() {
  group('shard file', () {
    test('the real files load', () {
      expect(flatPatterns, contains(1));
      for (final pattern in flatPatterns) {
        final glass = ShardLayout.parse(flatShardText(pattern));
        expect(glass.type, PaneType.flat);
        expect(glass.pattern, pattern);
        expect(glass.radius, 3);
        expect(glass.thickness, 0.05);
        expect(glass.count, ShardGeometry.load(pattern).count);
        expect(glass.count, inInclusiveRange(12, 24));
      }
    });

    /// Damages one field of a good file.
    void refuses(
      String name,
      String field,
      void Function(Json file, List<Json> shards) damage,
    ) {
      test('$name is refused, naming $field', () {
        final file = layoutJson(crossShards());
        damage(file, (file['shards'] as List).cast<Json>());
        expect(() => ShardLayout.parse(jsonEncode(file)), _refuses(field));
      });
    }

    for (final field in [
      'version',
      'name',
      'type',
      'pattern',
      'seed',
      'radius',
      'thickness',
      'shards',
    ]) {
      refuses('a missing field', field, (file, _) => file.remove(field));
      refuses('null', field, (file, _) => file[field] = null);
    }
    for (final field in [
      'id',
      'centre',
      'outline',
      'neighbours',
      'touchesRim',
    ]) {
      refuses(
        'a missing field',
        'shards[2].$field',
        (_, shards) => shards[2].remove(field),
      );
      refuses(
        'text',
        'shards[2].$field',
        (_, shards) => shards[2][field] = 'x',
      );
    }
    refuses('an unknown field', 'extra', (file, _) => file['extra'] = 1);
    refuses(
      'an unknown shard field',
      'shards[1].extra',
      (_, shards) => shards[1]['extra'] = 1,
    );
    refuses('another version', 'version', (file, _) => file['version'] = 2);
    refuses('an unknown type', 'type', (file, _) => file['type'] = 'metal');
    refuses('pattern 5', 'pattern', (file, _) => file['pattern'] = 5);
    refuses('pattern 1.0', 'pattern', (file, _) => file['pattern'] = 1.0);
    refuses('a whole radius', 'radius', (file, _) => file['radius'] = 3);
    refuses('no radius', 'radius', (file, _) => file['radius'] = 0.0);
    refuses(
      'negative thickness',
      'thickness',
      (file, _) => file['thickness'] = -0.05,
    );
    refuses('no shards', 'shards', (file, _) => file['shards'] = <Json>[]);
    refuses(
      'more than 24 shards',
      'shards',
      (file, shards) => file['shards'] = [
        for (var id = 0; id < 25; id++)
          shardJson(id, box(0, 0, 1, 1), touchesRim: true),
      ],
    );
    refuses(
      'a shard that is not an object',
      'shards[1]',
      (file, _) => (file['shards'] as List)[1] = 7,
    );
    refuses('a wrong id', 'shards[2].id', (_, shards) => shards[2]['id'] = 3);
    refuses(
      'a whole number in a point',
      'shards[0].centre[1]',
      (_, shards) => shards[0]['centre'] = [0.0, 0],
    );
    refuses(
      'a point of three numbers',
      'shards[0].outline[1]',
      (_, shards) => (shards[0]['outline'] as List)[1] = [1.0, -1.0, 0.0],
    );
    refuses(
      'an outline of two points',
      'shards[0].outline',
      (_, shards) => (shards[0]['outline'] as List).length = 2,
    );
    refuses(
      'an outline that runs the wrong way',
      'shards[0].outline',
      (_, shards) => shards[0]['outline'] = (shards[0]['outline'] as List)
          .reversed
          .toList(),
    );
    refuses(
      'an outline with a dent',
      'shards[0].outline',
      (_, shards) => (shards[0]['outline'] as List).insert(1, [0.0, 0.5]),
    );
    refuses(
      'a repeated corner',
      'shards[0].outline',
      (_, shards) => (shards[0]['outline'] as List).insert(1, [-1.0, -1.0]),
    );
    refuses(
      'a corner outside the pane',
      'shards[2].outline[1]',
      (_, shards) => (shards[2]['outline'] as List)[1] = [2.9, -2.0],
    );
    for (final name in [
      'glass_flat_break_02',
      'glass_thick_break_01',
      'glass_flat_break_1',
      'glass_flat_whole',
      '',
    ]) {
      refuses('the name "$name"', 'name', (file, _) => file['name'] = name);
    }
    refuses(
      'a name for another pattern',
      'name',
      (file, _) => file['pattern'] = 2,
    );
    refuses(
      'a centre 1 mm off',
      'shards[2].centre',
      (_, shards) => shards[2]['centre'] = _moved(shards[2], 0.001, 0),
    );
    refuses(
      'a centre 1 mm off in z',
      'shards[2].centre',
      (_, shards) => shards[2]['centre'] = _moved(shards[2], 0, -0.001),
    );
    refuses(
      'a corner 1 mm outside the pane',
      'shards[2].outline[1]',
      (_, shards) => (shards[2]['outline'] as List)[1] = [3.001, 0.0],
    );
    refuses(
      'a dent of 1 mm',
      'shards[0].outline',
      (_, shards) => (shards[0]['outline'] as List).insert(1, [0.0, -0.999]),
    );
    for (final (name, neighbours) in [
      ('itself as neighbour', [0, 1]),
      ('a neighbour that does not exist', [1, 5]),
      ('a negative neighbour', [-1, 1]),
      ('neighbours out of order', [2, 1]),
      ('a repeated neighbour', [1, 1]),
      ('a neighbour of 1.0', [1.0, 2]),
    ]) {
      refuses(
        name,
        'shards[0].neighbours',
        (_, shards) => shards[0]['neighbours'] = neighbours,
      );
    }
    refuses(
      'a neighbour that does not agree',
      'shards[0].neighbours',
      (_, shards) => shards[1]['neighbours'] = [2, 4],
    );
    refuses('a shard with no path to the rim', 'shards[1]', (_, shards) {
      for (final shard in shards) {
        shard['touchesRim'] = shard['id'] == 2;
        shard['neighbours'] = switch (shard['id']) {
          0 => [2],
          2 => [0],
          _ => <int>[],
        };
      }
    });

    test('a repeated field is refused by name', () {
      final text = jsonEncode(layoutJson(crossShards()));
      expect(
        () => ShardLayout.parse(text.replaceFirst('"id":1', '"id":1,"id":1')),
        _refuses('shards[1].id', 'repeated'),
      );
    });

    test('text that is not a JSON object is refused', () {
      expect(() => ShardLayout.parse('{'), _refuses('', 'not valid JSON'));
      expect(() => ShardLayout.parse('[]'), _refuses('', 'object'));
    });
  });

  group('release radius', () {
    test('releases every shard that touches the circle, and no other', () {
      final glass = cross();
      expect(ids(glass.releasedBy(0, x: 0, z: 0, radius: 0.9)), [0]);
      expect(ids(glass.releasedBy(0, x: 0.5, z: 0, radius: 0.9)), [0, 2]);
      expect(ids(glass.releasedBy(0, x: 1.95, z: 0, radius: 0.9)), [2]);
      expect(ids(glass.releasedBy(0, x: 1.5, z: 0, radius: 0.9)), [0, 2]);
      expect(ids(glass.releasedBy(0, x: 0.5, z: 0.5, radius: 0.9)), [0, 1, 2]);
    });

    test('includes the edge of the circle', () {
      final glass = cross();
      // The +x piece starts at x = 1.
      expect(ids(glass.releasedBy(0, x: 0.1, z: 0, radius: 0.9)), [0, 2]);
      expect(ids(glass.releasedBy(0, x: 0.0999, z: 0, radius: 0.9)), [0]);
    });

    test('a hit inside a shard counts, however far its edges are', () {
      expect(ids(cross().releasedBy(0, x: 0, z: 0, radius: 0.01)), [0]);
    });

    test('measures to the corner of a shard, not to a line beyond it', () {
      final glass = layout([
        shardJson(0, box(0, 0, 1, 1), touchesRim: true),
        shardJson(1, box(-2, -2, -1, -1), touchesRim: true),
      ]);
      // 0.8 m away in x and in z, so 1.13 m from the corner.
      expect(ids(glass.releasedBy(0, x: -0.2, z: -0.2, radius: 0.9)), [0]);
      expect(ids(glass.releasedBy(0, x: -0.2, z: -0.2, radius: 1.14)), [0, 1]);
    });

    test('lists only the shards that fall now', () {
      final glass = cross();
      expect(ids(glass.releasedBy(1 << 0, x: 0.5, z: 0, radius: 0.9)), [2]);
      expect(glass.releasedBy(1 << 0 | 1 << 2, x: 0.5, z: 0, radius: 0.9), 0);
    });
  });

  group('unsupported shards', () {
    test('fall when their only path to the rim is broken', () {
      final glass = row();
      // Hits only the second. The third and fourth hung from it.
      expect(ids(glass.releasedBy(0, x: -0.5, z: 0, radius: 0.3)), [1, 2, 3]);
      expect(ids(glass.releasedBy(0, x: 0.5, z: 0, radius: 0.3)), [2, 3]);
      expect(ids(glass.releasedBy(0, x: -1.5, z: 0, radius: 0.3)), [
        for (var id = 0; id < 4; id++) id,
      ]);
    });

    test('fall when an earlier hit already took the other path', () {
      final glass = cross();
      const three = 1 << 1 | 1 << 2 | 1 << 3;
      expect(ids(glass.releasedBy(three, x: -1.9, z: 0, radius: 0.5)), [0, 4]);
    });

    test('stay while any path to the rim is left', () {
      final glass = cross();
      expect(ids(glass.releasedBy(1 << 1, x: 1.9, z: 0, radius: 0.5)), [2]);
    });

    test('a corner alone does not hold a shard', () {
      final glass = layout([
        shardJson(0, box(0, 0, 1, 1), neighbours: [1]),
        shardJson(1, box(1, 0, 2, 1), neighbours: [0], touchesRim: true),
        // Meets shard 0 only at the corner (0, 0).
        shardJson(2, box(-1, -1, 0, 0), touchesRim: true),
      ]);
      expect(ids(glass.releasedBy(0, x: 1.8, z: 0.5, radius: 0.2)), [0, 1]);
    });
  });

  for (final pattern in flatPatterns) {
    test('pattern $pattern: 2,000 pairs of hits agree with other code', () {
      final glass = ShardLayout.parse(flatShardText(pattern));
      final check = ShardGeometry.load(pattern);
      final random = SeededRandom(31);
      for (var i = 0; i < 2000; i++) {
        var released = 0;
        for (var hit = 0; hit < 2; hit++) {
          final away = 2.85 * math.sqrt(random.nextDouble());
          final turn = random.nextDouble() * 2 * math.pi;
          final (x, z) = (away * math.cos(turn), away * math.sin(turn));
          final now = glass.releasedBy(released, x: x, z: z, radius: 0.9);
          expect(
            ids(now),
            check.released(x, z, 0, 0.9, already: ids(released).toSet()),
          );
          released |= now;
        }
      }
    });
  }
}
