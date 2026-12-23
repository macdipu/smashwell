// Draws real pixels and reads them back, so it needs a GPU context.
// tools/check.sh runs it like this:
//
// flutter test --enable-impeller --enable-flutter-gpu \
//   --dart-define=GPU_TESTS=true test/render/gpu
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flame_3d/camera.dart';
import 'package:flame_3d/game.dart';
import 'package:flame_3d/graphics.dart';
import 'package:flame_3d/resources.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smashwell/render/flame3d/scene_batch.dart';
import 'package:smashwell/render/flame3d/scene_material.dart';
import 'package:smashwell/render/flame3d/scene_part.dart';
import 'package:smashwell/render/scene_renderer.dart';
import 'package:smashwell/render/scene_space.dart';

/// A flag, not a check for a GPU, so that check.sh fails if the GPU is missing.
const _gpuTests = bool.fromEnvironment('GPU_TESTS');

const _size = 128;

const _red = SceneLook(color: ui.Color(0xFFFF0000));
const _green = SceneLook(color: ui.Color(0xFF00FF00));
const _redGlass = SceneLook(color: ui.Color(0x40FF0000));

/// Renders from 5 m above the origin, looking down, over solid blue.
Future<ByteData> _render(SceneBatch batch) async {
  final device = GraphicsDevice(clearValue: const ui.Color(0xFF0000FF));
  final context = RenderContext3D(device);
  final camera = CameraComponent3D(
    position: Vector3(0, 5, 0),
    target: Vector3(0, 4, 0),
    up: Vector3(0, 0, -1),
  );
  context.setCamera(
    camera.viewMatrix,
    Matrix4.zero()..setAsPerspective(60, 1, 0.01, 1000),
  );
  device
    ..begin()
    ..beginPass(ui.Size.square(_size.toDouble()));
  batch.draw(context);
  final image = device.endPass();
  device.end();
  return (await image.toByteData())!;
}

List<int> _pixel(ByteData data, [int x = _size ~/ 2, int y = _size ~/ 2]) => [
  for (var i = 0; i < 4; i++) data.getUint8((y * _size + x) * 4 + i),
];

Future<List<int>> _middle(List<DrawUnit> units) async {
  final batch = SceneBatch();
  units.forEach(batch.addUnit);
  return _pixel(await _render(batch));
}

Matcher _near(List<int> rgba, [int slack = 3]) => predicate<List<int>>((p) {
  for (var i = 0; i < 4; i++) {
    if ((p[i] - rgba[i]).abs() > slack) return false;
  }
  return true;
}, 'within $slack of $rgba');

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

PlacedPart _part(
  ModelShape shape, {
  double x = 0,
  double depth = 0,
  double fade = 1,
}) => PlacedPart(shape, SceneSpace())
  ..moveTo(x: x, depth: depth, z: 0)
  ..fade = fade;

void _gpuTest(String name, Future<void> Function() body) =>
    testWidgets(name, (tester) => tester.runAsync(body));

void main() {
  if (!_gpuTests) {
    test(
      'SceneBatch pixels',
      () {},
      skip: 'Needs a GPU context. Run tools/check.sh, which passes the flags.',
    );
    return;
  }

  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(GpuBackend.initialize);

  // The light is slightly tilted, so a lit flat face is a little under 255.
  group('fading', () {
    _gpuTest('a half faded solid shows the solid behind it', () async {
      final shape = _box();
      for (final nearFirst in [true, false]) {
        final units = [
          SingleUnit(_part(shape, depth: -1, fade: 0.5), _red),
          SingleUnit(_part(shape), _green),
        ];
        final p = await _middle(nearFirst ? units : units.reversed.toList());
        // Both faces of the red box at 50% leave a quarter of the green.
        expect(p, _near([183, 61, 0, 255], 4), reason: 'got $p');
      }
    });

    _gpuTest('a part faded to nothing hides nothing', () async {
      final shape = _box();
      final gone = _part(shape, depth: -3, fade: 0);
      // Near the camera too, so this batch is drawn before the solid.
      final beside = _part(shape, x: 2.2, depth: -3);
      final solid = SingleUnit(_part(shape), _green);
      for (final look in [_red, _redGlass]) {
        for (final unit in [
          SingleUnit(gone, look),
          MergedUnit([gone], look),
          MergedUnit([gone, beside], look),
        ]) {
          final p = await _middle([unit, solid]);
          expect(p, _near([0, 245, 0, 255], 4), reason: '$unit got $p');
        }
      }
    });

    _gpuTest('a faded part of a batch shows a solid part of it', () async {
      final shape = _box();
      final faded = _part(shape, depth: -1, fade: 0.5);
      final solid = _part(shape);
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
        final p = _pixel(await _render(fogged));
        expect(p, _near([183, 64, 0, 255], 4), reason: 'got $p');
        expect(fogged.stats.parts, 2);
      }
    });

    _gpuTest('a faded part of a batch shows other solids behind it', () async {
      final shape = _box();
      final p = await _middle([
        MergedUnit([
          _part(shape, depth: -1, fade: 0.5),
          _part(shape, x: 50),
        ], _red),
        SingleUnit(_part(shape), _green),
      ]);
      expect(p, _near([183, 61, 0, 255], 4), reason: 'got $p');
    });
  });

  _gpuTest('a solid behind glass shows, in either order', () async {
    final shape = _box();
    for (final glassFirst in [true, false]) {
      final units = [
        SingleUnit(_part(shape, depth: -1), _redGlass),
        SingleUnit(_part(shape), _green),
      ];
      final p = await _middle(glassFirst ? units : units.reversed.toList());
      expect(p, _near([107, 137, 0, 255]), reason: 'got $p');
    }
  });

  _gpuTest('far glass is drawn before near glass, in either order', () async {
    final shape = _box();
    const greenGlass = SceneLook(color: ui.Color(0x4000FF00));
    for (final nearFirst in [true, false]) {
      final units = [
        SingleUnit(_part(shape, depth: -1), _redGlass),
        SingleUnit(_part(shape), greenGlass),
      ];
      final p = await _middle(nearFirst ? units : units.reversed.toList());
      expect(p, _near([107, 60, 81, 255]), reason: 'got $p');
    }
  });

  _gpuTest('both faces of a glass box blend', () async {
    final p = await _middle([SingleUnit(_part(_box()), _redGlass)]);
    expect(p, _near([107, 0, 143, 255]), reason: 'got $p');
  });

  _gpuTest('a solid shows its near face only', () async {
    // The top is 2.5 m from the camera, before the fog. The base is inside it.
    final batch = SceneBatch()
      ..addUnit(SingleUnit(_part(_box(width: 1, height: 5)), _red))
      ..fogColor.setColor(const ui.Color(0xFFFFFFFF), 1)
      ..fogStart = 3
      ..fogEnd = 4;
    final p = _pixel(await _render(batch));
    expect(p, _near([244, 0, 0, 255], 4), reason: 'got $p');
  });

  _gpuTest('one batched call matches separate calls', () async {
    final shape = _box(width: 0.9);
    Future<(ByteData, int)> draw({required bool merged}) async {
      final parts = [
        _part(shape, x: -1.3)..turnTo(x: 0.6, y: 0.3, z: 0.2),
        _part(shape, fade: 0.5),
        _part(shape, x: 1.2),
        _part(shape, depth: -1)..visible = false,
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
      return (await _render(batch), batch.stats.drawCalls);
    }

    final (separate, separateCalls) = await draw(merged: false);
    final (merged, mergedCalls) = await draw(merged: true);
    var touched = 0;
    var different = 0;
    for (var y = 0; y < _size; y++) {
      for (var x = 0; x < _size; x++) {
        final p = _pixel(separate, x, y);
        if (p[0] > 3) touched++;
        if (!_near(p).matches(_pixel(merged, x, y), {})) different++;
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
      await _render(batch);
      return batch.stats.drawCalls;
    }

    _gpuTest('skips what is beside or behind the camera', () async {
      final shape = _box();
      expect(await calls(_part(shape)), 1);
      expect(await calls(_part(shape, x: 50)), 0);
      expect(await calls(_part(shape, depth: -20)), 0);
    });

    _gpuTest('keeps a part that its file scales into view', () async {
      final shape = _box(restTransform: Matrix4.diagonal3(Vector3.all(4)));
      final part = _part(shape, x: 6);
      expect(await calls(part), 1);
      // Its edge is 2 m right of the middle, and the view ends at 2.9 m.
      final batch = SceneBatch()..addUnit(SingleUnit(part, _red));
      final p = _pixel(await _render(batch), _size - 5);
      expect(p[0], greaterThan(200), reason: 'got $p');
    });
  });

  _gpuTest('fog reaches its colour at the end distance', () async {
    final batch = SceneBatch()
      ..addUnit(SingleUnit(_part(_box()), _red))
      ..fogColor.setColor(const ui.Color(0xFF102030), 1)
      ..fogStart = 1
      ..fogEnd = 4;
    final p = _pixel(await _render(batch));
    expect(p, _near([16, 32, 48, 255]), reason: 'got $p');
  });
}
