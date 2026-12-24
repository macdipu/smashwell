// Draws real pixels and reads them back, so it needs a GPU context.
// tools/check.sh runs these tests like this:
//
// flutter test --enable-impeller --enable-flutter-gpu \
//   --dart-define=GPU_TESTS=true test/render/gpu
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flame_3d/game.dart';
import 'package:flame_3d/graphics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smashwell/render/flame3d/scene_batch.dart';
import 'package:smashwell/render/flame3d/scene_part.dart';
import 'package:smashwell/render/flame3d/smooth_backend.dart';
import 'package:smashwell/render/flame3d/well_camera.dart';
import 'package:smashwell/render/scene_space.dart';

/// A flag, not a check for a GPU, so that check.sh fails if the GPU is missing.
const _gpuTests = bool.fromEnvironment('GPU_TESTS');

/// Pixels along each side of a rendered image, unless a test asks for more.
const imageSize = 128;

/// Returns false after adding one skipped test if the flags are missing.
bool setUpGpuTests(String name) {
  if (!_gpuTests) {
    test(
      name,
      () {},
      skip: 'Needs a GPU context. Run tools/check.sh, which passes the flags.',
    );
    return false;
  }
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(SmoothBackend.initialize);
  return true;
}

void gpuTest(String name, Future<void> Function() body) =>
    testWidgets(name, (tester) => tester.runAsync(body));

/// Renders from [height] metres above the origin, looking down, over blue.
/// On the image, x goes right and z goes down.
Future<ByteData> render(
  SceneBatch batch, {
  int size = imageSize,
  double height = 5,
  double fieldOfView = 60,
}) async {
  final device = GraphicsDevice(clearValue: const ui.Color(0xFF0000FF));
  final context = RenderContext3D(device);
  // The game's own camera, so these tests fail if it is turned around.
  final camera = WellCamera(SceneSpace())
    ..placeAt(depth: -height, fieldOfView: fieldOfView);
  context.setCamera(
    camera.viewMatrix,
    Matrix4.zero()..setAsPerspective(camera.fovY, 1, 0.01, 1000),
  );
  device
    ..begin()
    ..beginPass(ui.Size.square(size.toDouble()));
  batch.draw(context);
  final image = device.endPass();
  device.end();
  return (await image.toByteData())!;
}

/// One pixel as 0 to 255 values. The middle if no place is given.
List<int> pixel(ByteData data, [int? x, int? y, int size = imageSize]) {
  final start = ((y ?? size ~/ 2) * size + (x ?? size ~/ 2)) * 4;
  return [for (var i = 0; i < 4; i++) data.getUint8(start + i)];
}

Future<List<int>> middle(List<DrawUnit> units) async {
  final batch = SceneBatch();
  units.forEach(batch.addUnit);
  return pixel(await render(batch));
}

Matcher near(List<int> rgba, [int slack = 3]) => predicate<List<int>>((p) {
  for (var i = 0; i < 4; i++) {
    if ((p[i] - rgba[i]).abs() > slack) return false;
  }
  return true;
}, 'within $slack of $rgba');

PlacedPart place(
  ModelShape shape, {
  double x = 0,
  double depth = 0,
  double fade = 1,
}) => PlacedPart(shape, SceneSpace())
  ..moveTo(x: x, depth: depth, z: 0)
  ..fade = fade;
