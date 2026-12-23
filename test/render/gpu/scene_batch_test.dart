import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flame_3d/game.dart';
import 'package:flame_3d/resources.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smashwell/render/flame3d/scene_batch.dart';
import 'package:smashwell/render/flame3d/scene_material.dart';
import 'package:smashwell/render/flame3d/scene_part.dart';
import 'package:smashwell/render/scene_renderer.dart';

import 'harness.dart';

const _red = SceneLook(color: ui.Color(0xFFFF0000));
const _green = SceneLook(color: ui.Color(0xFF00FF00));
const _redGlass = SceneLook(color: ui.Color(0x40FF0000));

/// A closed box with its faces turned outwards, like the Blender models.
ModelShape _box({
  double width = 2,
  double height = 0.05,
  Matrix4? restTransform,
}) {
  const corners = [
    [-1, -1, -1], [1, -1, -1], [1, 1, -1], [-1, 1, -1], //
    [-1, -1, 1], [1, -1, 1], [1, 1, 1], [-1, 1, 1],
  ];
  const faces = [
    [0, 3, 2, 1], [4, 5, 6, 7], [0, 1, 5, 4], //
    [1, 2, 6, 5], [2, 3, 7, 6], [3, 0, 4, 7],
  ];
  return ModelShape(
    name: 'box',
    restTransform: restTransform ?? Matrix4.identity(),
    surface: Surface(
      vertices: [
        for (final face in faces)
          for (final corner in face)
            Vertex(
              position: Vector3(
                corners[corner][0] * width / 2,
                corners[corner][1] * height / 2,
                corners[corner][2] * width / 2,
              ),
              texCoord: Vector2.zero(),
            ),
      ],
      indices: [
        for (var i = 0; i < 24; i += 4) ...[i, i + 1, i + 2, i, i + 2, i + 3],
      ],
    ),
  );
}

void main() {
  if (!setUpGpuTests('SceneBatch pixels')) return;

  // The light is slightly tilted, so a lit flat face is a little under 255.
  group('fading', () {
    gpuTest('a half faded solid shows the solid behind it', () async {
      final shape = _box();
      for (final nearFirst in [true, false]) {
        final units = [
          SingleUnit(place(shape, depth: -1, fade: 0.5), _red),
          SingleUnit(place(shape), _green),
        ];
        final p = await middle(nearFirst ? units : units.reversed.toList());
        // Both faces of the red box at 50% leave a quarter of the green.
        expect(p, near([183, 61, 0, 255], 4), reason: 'got $p');
      }
    });

    gpuTest('a part faded to nothing hides nothing', () async {
      final shape = _box();
      final gone = place(shape, depth: -3, fade: 0);
      // Near the camera too, so this batch is drawn before the solid.
      final beside = place(shape, x: 2.2, depth: -3);
      final solid = SingleUnit(place(shape), _green);
      for (final look in [_red, _redGlass]) {
        for (final unit in [
          SingleUnit(gone, look),
          MergedUnit([gone], look),
          MergedUnit([gone, beside], look),
        ]) {
          final p = await middle([unit, solid]);
          expect(p, near([0, 245, 0, 255], 4), reason: '$unit got $p');
        }
      }
    });

    gpuTest('a faded part of a batch shows a solid part of it', () async {
      final shape = _box();
      final faded = place(shape, depth: -1, fade: 0.5);
      final solid = place(shape);
      for (final parts in [
        [faded, solid],
        [solid, faded],
      ]) {
        final fogged = SceneBatch()
          ..addUnit(MergedUnit(parts, _red))
          ..fogColor.setColor(const ui.Color(0xFF00FF00), 1)
          ..fogStart = 4.5
          ..fogEnd = 4.6;
        // Fog paints only the far, solid part green.
        final p = pixel(await render(fogged));
        expect(p, near([183, 64, 0, 255], 4), reason: 'got $p');
        expect(fogged.stats.parts, 2);
      }
    });

    gpuTest('a faded part of a batch shows other solids behind it', () async {
      final shape = _box();
      final p = await middle([
        MergedUnit([
          place(shape, depth: -1, fade: 0.5),
          place(shape, x: 50),
        ], _red),
        SingleUnit(place(shape), _green),
      ]);
      expect(p, near([183, 61, 0, 255], 4), reason: 'got $p');
    });
  });

  gpuTest('a solid behind glass shows, in either order', () async {
    final shape = _box();
    for (final glassFirst in [true, false]) {
      final units = [
        SingleUnit(place(shape, depth: -1), _redGlass),
        SingleUnit(place(shape), _green),
      ];
      final p = await middle(glassFirst ? units : units.reversed.toList());
      expect(p, near([107, 137, 0, 255]), reason: 'got $p');
    }
  });

  gpuTest('far glass is drawn before near glass, in either order', () async {
    final shape = _box();
    const greenGlass = SceneLook(color: ui.Color(0x4000FF00));
    for (final nearFirst in [true, false]) {
      final units = [
        SingleUnit(place(shape, depth: -1), _redGlass),
        SingleUnit(place(shape), greenGlass),
      ];
      final p = await middle(nearFirst ? units : units.reversed.toList());
      expect(p, near([107, 60, 81, 255]), reason: 'got $p');
    }
  });

  gpuTest('both faces of a glass box blend', () async {
    final p = await middle([SingleUnit(place(_box()), _redGlass)]);
    expect(p, near([107, 0, 143, 255]), reason: 'got $p');
  });

  gpuTest('a solid shows its near face only', () async {
    // The top is 2.5 m from the camera, before the fog. The base is inside it.
    final batch = SceneBatch()
      ..addUnit(SingleUnit(place(_box(width: 1, height: 5)), _red))
      ..fogColor.setColor(const ui.Color(0xFFFFFFFF), 1)
      ..fogStart = 3
      ..fogEnd = 4;
    final p = pixel(await render(batch));
    expect(p, near([244, 0, 0, 255], 4), reason: 'got $p');
  });

  gpuTest('one batched call matches separate calls', () async {
    final shape = _box(width: 0.9);
    Future<(ByteData, int)> draw({required bool merged}) async {
      final parts = [
        place(shape, x: -1.3)..turnTo(x: 0.6, y: 0.3, z: 0.2),
        place(shape, fade: 0.5),
        place(shape, x: 1.2),
        place(shape, depth: -1)..visible = false,
      ];
      const look = SceneLook(color: ui.Color(0x40E6F7FF), edgeStrength: 1);
      final batch = SceneBatch();
      if (merged) {
        batch.addUnit(MergedUnit(parts, look));
      } else {
        for (final part in parts) {
          batch.addUnit(SingleUnit(part, look));
        }
      }
      return (await render(batch), batch.stats.drawCalls);
    }

    final (separate, separateCalls) = await draw(merged: false);
    final (merged, mergedCalls) = await draw(merged: true);
    var touched = 0;
    var different = 0;
    for (var y = 0; y < imageSize; y++) {
      for (var x = 0; x < imageSize; x++) {
        final p = pixel(separate, x, y);
        if (p[0] > 3) touched++;
        if (!near(p).matches(pixel(merged, x, y), {})) different++;
      }
    }
    expect(separateCalls, 6);
    expect(mergedCalls, 2);
    expect(touched, greaterThan(1000));
    expect(different, 0);
  });

  group('culling', () {
    Future<int> calls(PlacedPart part) async {
      final batch = SceneBatch()..addUnit(SingleUnit(part, _red));
      await render(batch);
      return batch.stats.drawCalls;
    }

    gpuTest('skips what is beside or behind the camera', () async {
      final shape = _box();
      expect(await calls(place(shape)), 1);
      expect(await calls(place(shape, x: 50)), 0);
      expect(await calls(place(shape, depth: -20)), 0);
    });

    gpuTest('keeps a part that its file scales into view', () async {
      final shape = _box(restTransform: Matrix4.diagonal3(Vector3.all(4)));
      final part = place(shape, x: 6);
      expect(await calls(part), 1);
      // Its edge is 2 m right of the middle, and the view ends at 2.9 m.
      final batch = SceneBatch()..addUnit(SingleUnit(part, _red));
      final p = pixel(await render(batch), imageSize - 5);
      expect(p[0], greaterThan(200), reason: 'got $p');
    });
  });

  gpuTest('fog reaches its colour at the end distance', () async {
    final batch = SceneBatch()
      ..addUnit(SingleUnit(place(_box()), _red))
      ..fogColor.setColor(const ui.Color(0xFF102030), 1)
      ..fogStart = 1
      ..fogEnd = 4;
    final p = pixel(await render(batch));
    expect(p, near([16, 32, 48, 255]), reason: 'got $p');
  });
}
