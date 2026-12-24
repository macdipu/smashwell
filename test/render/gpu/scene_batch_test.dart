import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flame_3d/game.dart';
import 'package:flame_3d/resources.dart';
import 'package:flutter/foundation.dart' show debugPrint;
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
  double? shade,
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
    shades: shade == null ? null : List.filled(24, shade),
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
              color: ModelShape.shadeAsColor(shade ?? 1),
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

  gpuTest('only the near side of glass is drawn', () async {
    const glass = SceneLook(
      color: ui.Color(0x40FF0000),
      finish: SceneFinish.glass,
    );
    final batch = SceneBatch()..addUnit(SingleUnit(place(_box()), glass));
    final p = pixel(await render(batch));
    expect(p, near([57, 0, 194, 255]), reason: 'got $p');
    expect(batch.stats.drawCalls, 1);
  });

  gpuTest('both faces of a dull see-through box blend', () async {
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

  // The expected colours are worked out from surface_color.glsl. The light
  // meets a level face at a cosine of 0.9045, and the camera sees it face on.
  group('finish', () {
    const blue = ui.Color(0xFF0000FF);

    Future<ByteData> draw(
      SceneLook look, {
      double turn = 0,
      double fogStart = 100,
      double fogEnd = 200,
    }) => render(
      SceneBatch()
        ..addUnit(SingleUnit(place(_box())..turnTo(x: 0, y: 0, z: turn), look))
        ..fogColor.setColor(blue, 1)
        ..fogStart = fogStart
        ..fogEnd = fogEnd,
    );

    gpuTest('a wall is on its way to the dark colour before fog', () async {
      const wall = SceneLook(
        color: ui.Color(0xFFFF0000),
        finish: SceneFinish.wall,
      );
      // 0.61 of its colour and 0.28 of shine, times 0.5025 squared, half way to
      // the end of the fog.
      final p = pixel(await draw(wall, fogStart: 9, fogEnd: 10));
      expect(p, near([62, 18, 209, 255]), reason: 'got $p');
      final end = pixel(await draw(wall, fogStart: 3, fogEnd: 4));
      expect(end, near([0, 0, 255, 255]), reason: 'got $end');
    });

    gpuTest('a wall is shaded by its file, and shifts to its shade', () async {
      const wall = SceneLook(
        color: ui.Color(0xFFFF0000),
        finish: SceneFinish.wall,
        shadeColor: ui.Color(0xFF00FF00),
        edgeColor: ui.Color(0xFF000000),
      );
      for (final (shade, colour) in [
        (null, [42, 11, 189, 255]),
        (1.0, [42, 11, 189, 255]),
        (0.5, [13, 21, 190, 255]),
        (0.0, [0, 14, 190, 255]),
      ]) {
        final part = place(_box(shade: shade));
        // Alone, and as a part of a batch.
        for (final unit in [
          SingleUnit(part, wall),
          MergedUnit([part], wall),
        ]) {
          final batch = SceneBatch()
            ..addUnit(unit)
            ..fogColor.setColor(blue, 1)
            ..fogStart = 9
            ..fogEnd = 10;
          final p = pixel(await render(batch));
          expect(p, near(colour), reason: 'shade $shade of $unit got $p');
        }
      }
    });

    gpuTest('a near edge of glass is dark between two bright lines', () async {
      const glass = SceneLook(
        color: ui.Color(0x40FFFFFF),
        finish: SceneFinish.glass,
        edgeStrength: 1,
      );
      // One side of a pane, 0.05 m high, from 0.2 m away. That is 27 pixels.
      // Like the models, it has corners where the two bevels meet.
      final side = ModelShape(
        name: 'side',
        restTransform: Matrix4.identity(),
        surface: Surface(
          vertices: [
            for (final y in [-0.025, 0.0, 0.025])
              for (final z in [-1.0, 1.0])
                Vertex(position: Vector3(1, y, z), texCoord: Vector2.zero()),
          ],
          indices: [0, 2, 1, 1, 2, 3, 2, 4, 3, 3, 4, 5],
        ),
      );
      final batch = SceneBatch()
        ..addUnit(
          SingleUnit(place(side)..turnTo(x: 0, y: 0, z: math.pi / 2), glass),
        );
      final image = await render(batch, height: 1.2);
      // Its middle, where two bevels would meet, and 8 and 21 mm from there.
      final [outer, inside, inner] = [
        for (final x in [0, 4, 12]) pixel(image, 64 + x),
      ];
      expect(inner, near([255, 255, 255, 255]), reason: 'got $inner');
      expect(inside[0], lessThan(80), reason: 'got $inside');
      expect(outer[0], inInclusiveRange(130, 200), reason: 'got $outer');
      // It is tinted, not grey.
      expect(inside[2], greaterThan(inside[0] + 40), reason: 'got $inside');
    });

    gpuTest('a spark is white in the middle and hides little', () async {
      const spark = SceneLook(
        color: ui.Color(0x80FFFFFF),
        finish: SceneFinish.spark,
        edgeColor: ui.Color(0xFFFF0000),
      );
      // The top of the box is 0.025 m up, which is the middle of a spark.
      final batch = SceneBatch()..addUnit(SingleUnit(place(_box()), spark));
      final p = pixel(await render(batch));
      // Opacity 0.4 over the blue, and all of its own light on top.
      expect(p, near([255, 255, 255, 255]), reason: 'got $p');
      expect(batch.stats.drawCalls, 1);
      final tip = pixel(
        await render(
          SceneBatch()..addUnit(SingleUnit(place(_box(height: 0)), spark)),
        ),
      );
      expect(tip, near([102, 0, 153, 255]), reason: 'got $tip');
    });

    gpuTest('glass is brighter and less clear at a flat angle', () async {
      const glass = SceneLook(
        color: ui.Color(0x40FF0000),
        finish: SceneFinish.glass,
      );
      final level = pixel(await draw(glass));
      expect(level, near([57, 0, 194, 255]), reason: 'got $level');
      // At 60 degrees it shines by 0.272, so it hides 0.448.
      final tilted = pixel(await draw(glass, turn: math.pi / 3));
      expect(tilted, near([83, 31, 172, 255]), reason: 'got $tilted');
    });

    gpuTest('glass mirrors a bright stripe at one angle only', () async {
      const glass = SceneLook(
        color: ui.Color(0x40FF0000),
        finish: SceneFinish.glass,
      );
      // Turned by half of the angle whose sine is 0.24 / 0.8.
      final turn = math.asin(0.3) / 2;
      final on = pixel(await draw(glass, turn: -turn));
      final off = pixel(await draw(glass, turn: turn));
      // Only the stripe adds green. This pixel's middle is half a pixel beside
      // the middle of the view, where the stripe has 0.87 of its strength. So
      // 0.173 of light.
      expect(on[1], closeTo(44, 3), reason: 'got $on');
      expect(off[1], lessThan(4), reason: 'got $off');
    });

    gpuTest('the stripe of a pane hides nothing behind it', () async {
      const glass = SceneLook(color: ui.Color(0x40E6F7FF), edgeStrength: 1);
      final turn = -math.asin(0.3) / 2;
      Future<int> over(int back, {required bool pane}) async {
        final look = SceneLook(color: ui.Color(back));
        final p = await middle([
          SingleUnit(place(_box()), look),
          if (pane)
            SingleUnit(
              place(_box(), depth: -1)..turnTo(x: 0, y: 0, z: turn),
              glass,
            ),
        ]);
        return p[0];
      }

      const grey = 0xFF808080;
      const black = 0xFF000000;
      final open =
          await over(grey, pane: false) - await over(black, pane: false);
      final seen = await over(grey, pane: true) - await over(black, pane: true);
      debugPrint('one pane lets ${seen / open} through at its stripe');
      // A little less than 0.75, because it leans.
      expect(seen / open, closeTo(0.75, 0.02));
    });

    gpuTest('fog hides the rim of a gem as late as the gem', () async {
      const gem = SceneLook(
        color: ui.Color(0xFF000000),
        finish: SceneFinish.gem,
        rimWidth: 0.5,
      );
      // The rim is a copy 1.35 times as large. 1.16 m to the right it is
      // 5.166 m away, which is half way into this fog.
      final image = await draw(gem, fogStart: 1, fogEnd: 9.331);
      final rim = pixel(image, 64 + 25);
      expect(rim, near([191, 191, 255, 255]), reason: 'got $rim');
    });

    gpuTest('metal mirrors a bright sky, a dark band and walls', () async {
      const metal = SceneLook(
        color: ui.Color(0xFFFFFFFF),
        finish: SceneFinish.metal,
        mirrorColor: ui.Color(0xFFFF0000),
      );
      // It fades from 0.95 at the horizon to a mix with the walls above.
      final sky = pixel(await draw(metal));
      expect(sky, near([232, 212, 212, 255]), reason: 'got $sky');
      final band = pixel(await draw(metal, turn: 24 * math.pi / 180));
      expect(band, near([83, 7, 7, 255]), reason: 'got $band');
      final walls = pixel(await draw(metal, turn: math.pi / 4));
      expect(walls, near([216, 8, 8, 255]), reason: 'got $walls');
    });

    gpuTest('a gem glows at its heart and shows through fog', () async {
      const color = ui.Color(0xFF664000);
      const gem = SceneLook(color: color, finish: SceneFinish.gem);
      final clear = await draw(gem);
      final heart = pixel(clear);
      expect(heart, near([158, 122, 63, 255]), reason: 'got $heart');
      // 0.95 m to the right, on the same flat face.
      final side = pixel(clear, 64 + 21);
      expect(side, near([75, 46, 0, 255]), reason: 'got $side');
      // Half way into the fog, which hides half of anything else.
      final inFog = pixel(await draw(gem, fogStart: 1, fogEnd: 8.95));
      expect(inFog, near([119, 92, 111, 255]), reason: 'got $inFog');
      final dull = pixel(
        await draw(const SceneLook(color: color), fogStart: 1, fogEnd: 8.95),
      );
      expect(dull, near([49, 31, 128, 255]), reason: 'got $dull');
    });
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
    expect(separateCalls, 3);
    expect(mergedCalls, 1);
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
