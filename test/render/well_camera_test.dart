// A tap must go where the player sees it land, in any size of picture.
import 'dart:math' as math;
import 'dart:ui';

import 'package:flame_3d/core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smashwell/render/flame3d/well_camera.dart';
import 'package:smashwell/render/scene_space.dart';

void main() {
  const sizes = [
    Size(360, 780),
    Size(411, 891),
    Size(320, 568),
    Size(800, 600),
  ];
  final space = SceneSpace();

  WellCamera cameraFor(Size size, {double depth = 0, double tilt = 0}) {
    space.follow(depth);
    return WellCamera(space)
      ..viewport.size = Vector2(size.width, size.height)
      ..tiltX = tilt
      ..tiltZ = -tilt / 2
      ..placeAt(depth: depth, fieldOfView: 75);
  }

  /// Where the camera draws a point of the well.
  Offset project(
    WellCamera camera,
    Size size,
    double x,
    double depth,
    double z,
  ) {
    final at = Vector4(x, space.yFromDepth(depth), z, 1);
    camera.viewProjectionMatrix.transform(at);
    return Offset(
      (at.x / at.w + 1) / 2 * size.width,
      (1 - at.y / at.w) / 2 * size.height,
    );
  }

  for (final size in sizes) {
    for (final (depth, tilt) in [(0.0, 0.0), (2345.6, 0.0), (77.0, 0.035)]) {
      test('$size at $depth m, tilted by $tilt', () {
        final camera = cameraFor(size, depth: depth, tilt: tilt);
        for (final u in [0.02, 0.3, 0.5, 0.9]) {
          for (final v in [0.01, 0.25, 0.5, 0.97]) {
            final tap = Offset(u * size.width, v * size.height);
            final slope = camera.slopeAt(tap.dx, tap.dy);
            for (final down in [2.0, 15.0, 30.0]) {
              final seen = project(
                camera,
                size,
                slope.x * down,
                depth + down,
                slope.z * down,
              );
              expect((seen - tap).distance, lessThan(0.5), reason: '$tap');
            }
          }
        }
      });
    }
  }

  test('right is +x, down is +z, and the field of view is upright', () {
    const size = Size(400, 800);
    final camera = cameraFor(size);
    final corner = camera.slopeAt(400, 800);
    final reach = math.tan(75 * math.pi / 360);
    expect(corner.z, closeTo(reach, 1e-5));
    expect(corner.x, closeTo(reach / 2, 1e-5));
    final middle = camera.slopeAt(200, 400);
    expect(middle.x, closeTo(0, 1e-7));
    expect(middle.z, closeTo(0, 1e-7));
  });
}
