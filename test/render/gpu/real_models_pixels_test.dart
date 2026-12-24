import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'dart:ui' show Color;

import 'package:flame_3d/core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smashwell/render/flame3d/flame3d_scene_renderer.dart';
import 'package:smashwell/render/flame3d/scene_batch.dart';
import 'package:smashwell/render/flame3d/scene_material.dart';
import 'package:smashwell/render/flame3d/scene_part.dart';
import 'package:smashwell/render/scene_renderer.dart';

import '../style_colors.dart';
import 'harness.dart';

const _size = 1600;

/// The game's field of view, and the preview's distance (2.5 s of falling).
const _fieldOfView = 75.0;
const _distance = 10.0;

Future<List<ModelShape>> _load(String name) async {
  final model = await Flame3dSceneRenderer().loadModel(
    'assets/models/$name.glb',
  );
  return (model as LoadedModel).shapes;
}

Future<ByteData> _fromAbove(List<DrawUnit> units, {double height = _distance}) {
  final batch = SceneBatch();
  units.forEach(batch.addUnit);
  return render(batch, size: _size, height: height, fieldOfView: _fieldOfView);
}

/// The pixel that shows a point at height [y], for a camera at [height].
(int, int) _project(
  double x,
  double z, {
  double y = 0,
  double height = _distance,
}) {
  final scale =
      _size / 2 / math.tan(_fieldOfView * math.pi / 360) / (height - y);
  return ((_size / 2 + x * scale).floor(), (_size / 2 + z * scale).floor());
}

List<int> _at(ByteData image, (int, int) place) =>
    pixel(image, place.$1, place.$2, _size);

bool _isWhite(List<int> p) => p[0] > 250 && p[1] > 250 && p[2] > 250;

bool _isBackground(List<int> p) => p[0] < 3 && p[1] < 3 && p[2] > 252;

/// Whether a white line is at this place or up to two pixels beside it. It is
/// thin, so its pixels are mixed with the glass beside it, which has red under
/// 90.
bool _whiteNear(ByteData image, (int, int) place) => [
  for (var dx = -2; dx <= 2; dx++)
    for (var dy = -2; dy <= 2; dy++) _at(image, (place.$1 + dx, place.$2 + dy)),
].any((p) => p[0] > 200);

typedef _Shard = ({Vector2 centre, List<Vector2> outline});

List<_Shard> _readShards() {
  final json = jsonDecode(
    File('assets/models/glass_flat_break_01.json').readAsStringSync(),
  ) as Map<String, dynamic>;
  Vector2 point(Object? pair) {
    final numbers = (pair! as List).cast<num>();
    return Vector2(numbers[0].toDouble(), numbers[1].toDouble());
  }

  return [
    for (final shard in (json['shards'] as List).cast<Map<String, dynamic>>())
      (
        centre: point(shard['centre']),
        outline: (shard['outline'] as List).map(point).toList(),
      ),
  ];
}

void main() {
  if (!setUpGpuTests('real model pixels')) return;

  final style = StyleColors();
  final glass = SceneLook(
    color: style.glass,
    edgeColor: style.glassEdge,
    edgeStrength: 1,
  );
  final shards = _readShards();

  gpuTest('each shard is drawn inside its JSON outline', () async {
    final shapes = await _load('glass_flat_break_01');
    for (final (i, shard) in shards.indexed) {
      final image = await _fromAbove([SingleUnit(place(shapes[i]), glass)]);
      List<int> show(Vector2 p) => _at(image, _project(p.x, p.y));
      expect(_isBackground(show(shard.centre)), isFalse, reason: 'shard $i');
      for (final corner in shard.outline) {
        final out = (corner - shard.centre)..normalize();
        final inside = corner - out * 0.08;
        final outside = corner + out * 0.08;
        expect(_isBackground(show(inside)), isFalse, reason: 'shard $i in');
        expect(_isBackground(show(outside)), isTrue, reason: 'shard $i out');
      }
    }
  });

  gpuTest(
    'seams and rim are white from above, and flat glass is not',
    () async {
      final shapes = await _load('glass_flat_break_01');
      // So near that the 0.025 m bevel is 5 pixels wide.
      const height = 5.0;
      (int, int) at(Vector2 p) => _project(p.x, p.y, y: 0.02, height: height);
      final image = await _fromAbove([
        for (final shape in shapes) SingleUnit(place(shape), glass),
      ], height: height);
      var checked = 0;
      for (final (i, shard) in shards.indexed) {
        expect(
          _isWhite(_at(image, at(shard.centre))),
          isFalse,
          reason: 'flat part of shard $i',
        );
        for (var a = 0; a < shard.outline.length; a++) {
          final from = shard.outline[a];
          final to = shard.outline[(a + 1) % shard.outline.length];
          for (final t in [0.25, 0.5, 0.75]) {
            final edge = from + (to - from) * t;
            // The bright line on the inner side of the bevel.
            final inward = Vector2(from.y - to.y, to.x - from.x)..normalize();
            if (inward.dot(shard.centre - edge) < 0) inward.negate();
            final p = edge + inward * 0.02;
            expect(
              _whiteNear(image, at(p)),
              isTrue,
              reason: 'shard $i edge $a at $t',
            );
            checked++;
          }
        }
      }
      expect(checked, greaterThan(200));
    },
  );

  gpuTest('the whole pane has a white rim and pale flat glass', () async {
    final shape = (await _load('glass_flat_whole')).single;
    const height = 5.0;
    final image = await _fromAbove([
      SingleUnit(place(shape), glass),
    ], height: height);
    for (var i = 0; i < 24; i++) {
      // The bright line in the middle of each of the 24 sides, 0.02 m in.
      final angle = (i + 0.5) * math.pi / 12;
      final across = 3 * math.cos(math.pi / 24) - 0.02;
      final p = _project(
        across * math.cos(angle),
        across * math.sin(angle),
        y: 0.02,
        height: height,
      );
      expect(_whiteNear(image, p), isTrue, reason: 'side $i');
    }
    // One layer at 25%, of a red that is 0.9 in this light.
    final flat = _at(image, _project(-1, -1, height: height));
    expect(flat[0], inInclusiveRange(50, 60), reason: 'got $flat');
    expect(flat[2], greaterThan(235), reason: 'got $flat');
  });

  gpuTest('a tumbling shard keeps white edges and clear faces', () async {
    final shape = (await _load('glass_flat_break_01')).first;
    final part = place(shape)..turnTo(x: 1, y: 0.5, z: 0);
    final image = await _fromAbove([SingleUnit(part, glass)], height: 3);
    final origin = part.matrix.getTranslation();
    final face = _at(image, _project(origin.x, origin.z, height: 3));
    expect(_isWhite(face), isFalse, reason: 'got $face');
    expect(_isBackground(face), isFalse, reason: 'got $face');
    var white = 0;
    for (var y = 0; y < _size; y++) {
      for (var x = 0; x < _size; x++) {
        if (_isWhite(_at(image, (x, y)))) white++;
      }
    }
    expect(white, greaterThan(500));
  });

  gpuTest('a batched pane looks the same as separate shards', () async {
    final shapes = await _load('glass_flat_break_01');
    List<PlacedPart> parts() => [
      // Fading shards that still touch do differ, along their shared sides,
      // because a batch draws its parts in a fixed order. So do a few pixels
      // here, where one shard's edge shows through the edge of its neighbour.
      for (final shape in shapes) place(shape),
    ];
    final separate = await _fromAbove([
      for (final part in parts()) SingleUnit(part, glass),
    ]);
    final merged = await _fromAbove([MergedUnit(parts(), glass)]);
    var drawn = 0;
    var different = 0;
    for (var y = 0; y < _size; y++) {
      for (var x = 0; x < _size; x++) {
        final p = _at(separate, (x, y));
        if (_isBackground(p)) continue;
        drawn++;
        if (!near(p).matches(_at(merged, (x, y)), {})) different++;
      }
    }
    expect(drawn, greaterThan(50000));
    expect(different, lessThan(drawn * 0.01), reason: 'of $drawn');
  });

  gpuTest('the gem has the style colour and its point is nearest', () async {
    final shape = (await _load('gem_amber_whole')).single;
    final look = SceneLook(color: style.amber);
    final image = await _fromAbove([SingleUnit(place(shape), look)], height: 3);
    var drawn = 0;
    var mixed = 0;
    for (var y = 0; y < _size; y++) {
      for (var x = 0; x < _size; x++) {
        final p = _at(image, (x, y));
        if (_isBackground(p)) continue;
        // A smooth edge, which the blue behind shows through.
        if (p[2] >= 3) {
          mixed++;
          continue;
        }
        drawn++;
        // Light only scales the colour, from 55% to 100%.
        expect(p[0] / 255, inInclusiveRange(0.54, 1.0), reason: 'got $p');
        expect(
          p[1] / p[0],
          closeTo(style.amber.g / style.amber.r, 0.02),
          reason: 'got $p',
        );
      }
    }
    expect(drawn, greaterThan(10000));
    expect(mixed, lessThan(drawn * 0.05));

    // Fog turns distance into brightness: the point is near, the base far.
    final batch = SceneBatch()
      ..addUnit(
        SingleUnit(place(shape), const SceneLook(color: Color(0xFF000000))),
      )
      ..fogColor.setColor(const Color(0xFFFFFFFF), 1)
      ..fogStart = 2.5
      ..fogEnd = 3.3;
    final depth = await render(
      batch,
      size: _size,
      height: 3,
      fieldOfView: _fieldOfView,
    );
    final tip = _at(depth, _project(0, 0, height: 3))[0];
    expect(tip, closeTo(255 * 0.075 / 0.8, 4));
    for (final (x, z) in [
      (0.35, 0.0),
      (-0.35, 0.0),
      (0.0, 0.35),
      (0.0, -0.35),
    ]) {
      final slope = _at(depth, _project(x, z, height: 3))[0];
      expect(slope, greaterThan(tip + 80), reason: 'at $x, $z');
    }
  });

  gpuTest('a gem at x 1.2, z -1.2 is up and to the right', () async {
    final shape = (await _load('gem_amber_whole')).single;
    final part = place(shape)..moveTo(x: 1.2, depth: 15, z: -1.2);
    // The camera is at depth 10, so the gem is 5 m below it.
    final image = await _fromAbove([
      SingleUnit(part, SceneLook(color: style.amber)),
    ], height: -10);
    final middleOfGem = _project(1.2, -1.2, y: -15, height: -10);
    expect(_isBackground(_at(image, middleOfGem)), isFalse);
    for (var y = 0; y < _size; y++) {
      for (var x = 0; x < _size; x++) {
        if (x > _size / 2 && y < _size / 2) continue;
        expect(_isBackground(_at(image, (x, y))), isTrue, reason: '$x, $y');
      }
    }
  });

  gpuTest('the ball is polished metal and is never black', () async {
    final shape = (await _load('item_ball_01')).single;
    final image = await _fromAbove([
      SingleUnit(
        place(shape),
        SceneLook(
          color: style.ball,
          finish: SceneFinish.metal,
          mirrorColor: const Color(0xFFFF0000),
        ),
      ),
    ], height: 1);
    // Straight up it mirrors a sky that is 0.912 red and 0.837 of the rest.
    final p = _at(image, _project(0, 0, height: 1));
    expect(p[0], closeTo(style.ball.r * 0.912 * 255, 3));
    expect(p[1], closeTo(style.ball.g * 0.837 * 255, 3));
    expect(p[2], closeTo(style.ball.b * 0.837 * 255, 3));
    var white = 0;
    var red = 0;
    var darkest = 255;
    for (var y = 0; y < _size; y++) {
      for (var x = 0; x < _size; x++) {
        final q = _at(image, (x, y));
        // Nor the smooth edge, which the blue behind shows through.
        if (q[2] > q[0] + 10) continue;
        darkest = math.min(darkest, q[0]);
        if (_isWhite(q)) white++;
        if (q[0] > 2 * q[1]) red++;
      }
    }
    // The line between the sky and the walls.
    expect(darkest, inInclusiveRange(15, 60));
    expect(white, greaterThan(20), reason: 'highlight');
    expect(red, greaterThan(1000), reason: 'mirrored walls');
  });
}
