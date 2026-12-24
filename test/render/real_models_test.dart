// The approved models, as flame_3d loads them. Needs no GPU.
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flame_3d/core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smashwell/render/flame3d/flame3d_scene_renderer.dart';
import 'package:smashwell/render/flame3d/scene_part.dart';

Future<List<ModelShape>> _load(String name) async {
  final model = await Flame3dSceneRenderer().loadModel(
    'assets/models/$name.glb',
  );
  return (model as LoadedModel).shapes;
}

List<Vector3> _points(ModelShape shape) {
  final p = shape.surface.positions;
  return [
    for (var i = 0; i < p.length; i += 3)
      shape.restTransform.transformed3(Vector3(p[i], p[i + 1], p[i + 2])),
  ];
}

double _across(Vector3 p) => math.sqrt(p.x * p.x + p.z * p.z);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the whole pane is one flat part, 3 m in radius and round', () async {
    final shape = (await _load('glass_flat_whole')).single;
    final points = _points(shape);
    expect(shape.name, 'glass_flat_whole');
    expect(shape.triangleCount, 214);
    expect(points.map(_across).reduce(math.max), closeTo(3, 1e-4));
    expect(points.map((p) => p.y).reduce(math.max), closeTo(0.025, 1e-5));
    // The side and bottom below the bevel are left out: nobody sees them.
    expect(points.map((p) => p.y).reduce(math.min), closeTo(0, 1e-5));
    final rim = points.where((p) => p.y < 0.01);
    expect(rim.map(_across), everyElement(closeTo(3, 1e-4)));
    expect({
      for (final p in rim) (math.atan2(p.z, p.x) * 36 / math.pi).round() % 72,
    }, hasLength(72));
  });

  test('every shard sits where its JSON says, z included', () async {
    final shapes = await _load('glass_flat_break_01');
    final json = jsonDecode(
      File('assets/models/glass_flat_break_01.json').readAsStringSync(),
    ) as Map<String, dynamic>;
    final shards = (json['shards'] as List).cast<Map<String, dynamic>>();
    expect(shapes, hasLength(22));
    expect(shards, hasLength(22));

    for (final (i, shard) in shards.indexed) {
      final shape = shapes[i];
      final name = 'shard_${i.toString().padLeft(2, '0')}';
      expect(shard['id'], i);
      expect(shape.name, name);

      final centre = (shard['centre'] as List).cast<num>();
      final origin = shape.restTransform.getTranslation();
      expect(origin.x, closeTo(centre[0], 1e-4), reason: name);
      expect(origin.y, 0, reason: name);
      expect(origin.z, closeTo(centre[1], 1e-4), reason: name);

      // Each JSON corner is a corner of the model. No point is outside, except
      // that the glass above the bottom bulges out to the round rim.
      final outline = [
        for (final corner in (shard['outline'] as List).cast<List<dynamic>>())
          Vector2((corner[0] as num).toDouble(), (corner[1] as num).toDouble()),
      ];
      final solid = _points(shape);
      final points = [for (final p in solid) Vector2(p.x, p.z)];
      for (final corner in outline) {
        final gap = points.map(corner.distanceTo).reduce(math.min);
        expect(gap, lessThan(1e-4), reason: '$name corner $corner');
      }
      // How far the middle of one of the 24 sides in the JSON is from the rim.
      final apothem = 3 * math.cos(math.pi / 24);
      for (final (n, p) in points.indexed) {
        expect(p.length, lessThan(3 + 1e-4), reason: '$name point $p');
        for (var a = 0; a < outline.length; a++) {
          final from = outline[a];
          final to = outline[(a + 1) % outline.length];
          final along = to - from;
          final onRim = ((from + to) / 2).length > apothem - 1e-4;
          final bulge = onRim && solid[n].y > -0.024 ? 3 - apothem : 0;
          expect(
            along.cross(p - from) / along.length,
            greaterThan(-bulge - 1e-4),
            reason: '$name point $p',
          );
        }
      }
    }
  });

  test('the flat top of the amber gem faces up, towards the camera', () async {
    final shape = (await _load('gem_amber_whole')).single;
    final points = _points(shape);
    expect(shape.triangleCount, 62);
    final top = points.map((p) => p.y).reduce(math.max);
    expect(top, closeTo(0.302, 1e-3));
    final table = points.where((p) => p.y > top - 1e-4).map(_across);
    expect(table, everyElement(closeTo(0.143, 1e-3)));
    final base = points.where((p) => p.y < 0).toList();
    expect(base.map((p) => p.x).reduce(math.max), closeTo(0.436, 1e-3));
    expect(base.map((p) => p.y).reduce(math.min), closeTo(-0.373, 1e-3));
  });

  test('the ball is round and 0.15 m in radius', () async {
    final shape = (await _load('item_ball_01')).single;
    expect(shape.triangleCount, 432);
    for (final p in _points(shape)) {
      expect(p.length, closeTo(0.15, 1e-3));
    }
  });

  test('a second renderer gets the models that are already loaded', () async {
    const path = 'assets/models/glass_flat_break_01.glb';
    final first = await Flame3dSceneRenderer().loadModel(path);
    final second = await Flame3dSceneRenderer().loadModel(path);
    expect(second, same(first));
  });
}
