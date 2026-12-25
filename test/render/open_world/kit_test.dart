import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:smashwell/render/flame3d/land_reader.dart';
import 'package:smashwell/render/open_world/kit.dart';

import 'kits.dart';

void main() {
  const good =
      '{"landmarks": 3, "props": 4, "goesOn": [1], "halos": '
      '{"mark_02": [{"x": 1, "y": 2.5, "z": -3, "radius": 2}]}}';

  test('a kit file says which models there are and where light is', () {
    final plan = KitPlan.parse(good);
    expect(plan.models, [
      'ground_01',
      'frame_01',
      'mark_01',
      'mark_02',
      'mark_03',
      'thing_01',
      'thing_02',
      'thing_03',
      'thing_04',
    ]);
    expect(plan.goesOn, [1]);
    expect(plan.halos.keys, ['mark_02']);
    expect(plan.halos['mark_02'], [(x: 1.0, y: 2.5, z: -3.0, radius: 2.0)]);
    expect(KitPlan.fileName(2, 'mark_01.glb'), 'w02_mark_01.glb');
    expect(KitPlan.fileName(24, 'kit.json'), 'w24_kit.json');
  });

  test('a kit file with a mistake is refused', () {
    for (final (from, to) in [
      ('"landmarks": 3', '"landmarks": 0'),
      ('"landmarks": 3', '"landmarks": "3"'),
      ('"props": 4, ', ''),
      ('[1]', '[4]'),
      ('mark_02', 'mark_04'),
      ('mark_02', 'frame_01'),
      ('"radius": 2', '"radius": 0'),
      ('"radius": 2', '"radius": 8.1'),
      // Too large a number becomes infinite.
      ('"radius": 2', '"radius": 1e999'),
      ('"x": 1', '"x": 1e999'),
      ('"y": 2.5, ', ''),
    ]) {
      expect(good, contains(from));
      expect(
        () => KitPlan.parse(good.replaceFirst(from, to)),
        throwsA(anything),
        reason: to,
      );
    }
  });

  test('the kit of world 2 can be read, with its paint', () async {
    final plan = KitPlan.parse(
      File('$kitFolder/w02_kit.json').readAsStringSync(),
    );
    final models = await LandReader.read([
      for (final name in plan.models)
        File('$kitFolder/${KitPlan.fileName(2, '$name.glb')}')
            .readAsBytesSync(),
    ]);
    for (final (i, model) in models.indexed) {
      final name = plan.models[i];
      final most = switch (name.split('_').first) {
        'ground' => 1900,
        'mark' => 1500,
        'thing' => 280,
        _ => 300,
      };
      expect(model.triangleCount, inInclusiveRange(100, most), reason: name);
      final surface = model.shapes.single.surface;
      expect(surface.indexCount, 3 * model.triangleCount);
      expect(surface.positions, hasLength(3 * surface.vertexCount));
      expect(surface.indices.every((i) => i < surface.vertexCount), isTrue);
    }
    // One frame serves all panes: outside the play zone, and with an open side.
    final frame = models[1].shapes.single.surface.positions;
    final sides = <int>{};
    for (var i = 0; i < frame.length; i += 3) {
      final (x, z) = (frame[i], frame[i + 2]);
      expect(math.sqrt(x * x + z * z), greaterThan(3.0));
      if (math.sqrt(x * x + z * z) < 3.5) {
        sides.add((math.atan2(z, x) * 180 / math.pi % 360) ~/ 10);
      }
    }
    expect(sides.length, lessThan(27));
  });

  test('a file that is not a model of an open world is refused', () {
    final ball = File('assets/models/item_ball_01.glb').readAsBytesSync();
    expect(LandReader.read([ball]), throwsFormatException);
    expect(
      LandReader.read([utf8.encode('{"a": 1, "b": 2}')]),
      throwsA(anything),
    );
  });

  test('a piece stands so far away that all of it is outside', () async {
    final [mark] = await LandReader.read([
      File('$kitFolder/w02_mark_02.glb').readAsBytesSync(),
    ]);
    final at = mark.shapes.single.surface.positions;
    for (final turn in [0.0, 1.0, 2.5, 4.0]) {
      final away = KitPiece(mark, const []).standOff(turn);
      // As the scene turns it, and then along +x by that much.
      var least = double.infinity;
      for (var i = 0; i < at.length; i += 3) {
        final x = at[i] * math.cos(turn) + at[i + 2] * math.sin(turn) + away;
        final z = at[i + 2] * math.cos(turn) - at[i] * math.sin(turn);
        least = math.min(least, math.sqrt(x * x + z * z));
      }
      expect(least, closeTo(KitPiece.freeMetres, 0.001));
    }
  });
}
