import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flame_3d/core.dart';
import 'package:flame_3d/resources.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smashwell/render/flame3d/scene_batch.dart';
import 'package:smashwell/render/flame3d/scene_part.dart';
import 'package:smashwell/render/flame3d/smooth_backend.dart';
import 'package:smashwell/render/scene_renderer.dart';

import 'harness.dart';

/// A flat square that faces the camera.
ModelShape _square() => ModelShape(
  name: 'square',
  restTransform: Matrix4.identity(),
  surface: Surface(
    vertices: [
      for (final (x, z) in [(-1.0, 1.0), (1.0, 1.0), (1.0, -1.0), (-1.0, -1.0)])
        Vertex(position: Vector3(x, 0, z), texCoord: Vector2.zero()),
    ],
    indices: [0, 1, 2, 0, 2, 3],
  ),
);

/// How many pixels are neither the square nor the blue behind it.
int _between(ByteData image) {
  var count = 0;
  for (var y = 0; y < imageSize; y++) {
    for (var x = 0; x < imageSize; x++) {
      if (pixel(image, x, y)[2] case > 15 && < 240) count++;
    }
  }
  return count;
}

void main() {
  if (!setUpGpuTests('smooth edges')) return;

  SceneBatch turned() => SceneBatch()
    ..addUnit(
      SingleUnit(
        place(_square())..turnTo(x: 0, y: math.pi / 9, z: 0),
        const SceneLook(color: ui.Color(0xFFFF0000)),
      ),
    );

  gpuTest('edges are smooth, and jagged with the switch off', () async {
    addTearDown(() => SmoothBackend.enabled = true);
    // This computer can do it. If not, the test would prove nothing.
    expect(SmoothBackend.supported, isTrue);
    final smooth = await render(turned());
    expect(_between(smooth), greaterThan(60));
    SmoothBackend.enabled = false;
    final jagged = await render(turned());
    expect(_between(jagged), 0);
    // The rest of the picture is the same.
    var different = 0;
    for (var y = 0; y < imageSize; y++) {
      for (var x = 0; x < imageSize; x++) {
        if (!near(pixel(smooth, x, y)).matches(pixel(jagged, x, y), {})) {
          different++;
        }
      }
    }
    expect(different, lessThanOrEqualTo(_between(smooth)));
  });
}
