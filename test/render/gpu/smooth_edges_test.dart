import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame_3d/core.dart';
import 'package:flame_3d/resources.dart';
import 'package:flutter/foundation.dart';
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

/// Puts the switch and the hooks back after a test.
void _restoreLater() {
  final enabled = SmoothBackend.enabled;
  final askSupport = SmoothBackend.askSupport;
  final makeSamples = SmoothBackend.makeSamples;
  addTearDown(() {
    SmoothBackend.enabled = enabled;
    SmoothBackend.askSupport = askSupport;
    SmoothBackend.makeSamples = makeSamples;
  });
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
    _restoreLater();
    SmoothBackend.enabled = true;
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

  gpuTest('a device that cannot do it draws jagged edges', () async {
    _restoreLater();
    SmoothBackend.enabled = false;
    final jagged = await render(turned());
    SmoothBackend.enabled = true;
    SmoothBackend.askSupport = () => false;
    SmoothBackend.makeSamples = (_) => fail('It must not even try.');
    final image = await render(turned());
    expect(image.buffer.asUint8List(), jagged.buffer.asUint8List());
    // It is the device, not the switch.
    expect(SmoothBackend.enabled, isTrue);
  });

  gpuTest('edges are jagged once a texture cannot be made', () async {
    _restoreLater();
    SmoothBackend.enabled = false;
    final jagged = await render(turned());
    SmoothBackend.enabled = true;
    SmoothBackend.askSupport = () => true;
    // The second one fails, when the first is there already.
    final make = SmoothBackend.makeSamples;
    var asked = 0;
    SmoothBackend.makeSamples = (like) {
      if (++asked == 2) throw StateError('no memory');
      return make(like);
    };
    final reports = <FlutterErrorDetails>[];
    final onError = FlutterError.onError;
    FlutterError.onError = reports.add;
    final ByteData first;
    final ByteData second;
    try {
      first = await render(turned());
      second = await render(turned());
    } finally {
      FlutterError.onError = onError;
    }
    // Both pictures are whole, the error is reported once, and it does not try
    // again.
    expect(first.buffer.asUint8List(), jagged.buffer.asUint8List());
    expect(second.buffer.asUint8List(), jagged.buffer.asUint8List());
    expect(reports.single.exception, isStateError);
    expect(asked, 2);
    expect(SmoothBackend.enabled, isFalse);
  });
}
