import 'dart:math' as math;

import 'package:flutter/widgets.dart' show Color;
import 'package:flutter_test/flutter_test.dart';
import 'package:smashwell/render/open_world/halos.dart';
import 'package:smashwell/render/scene_renderer.dart';

import '../well/fake_renderer.dart';

void main() {
  const look = SceneLook(color: Color(0xFF63E9C4), finish: SceneFinish.halo);
  const camera = 100.0;
  late FakeRenderer renderer;
  late Halos halos;

  setUp(() {
    renderer = FakeRenderer();
    halos = Halos(renderer, fovDegrees: 75, aspect: 0.428);
  });

  void wish(
    double down, {
    double x = 0,
    double z = 0,
    double radius = 3,
    double strength = 0.6,
    bool isFrame = false,
  }) => halos.add()
    ..x = x
    ..z = z
    ..depth = camera + down
    ..radius = radius
    ..isFrame = isFrame
    ..look = look
    ..strength = strength;

  List<double> show(int count, void Function() wishes) {
    halos.begin();
    wishes();
    halos.end(camera, count);
    return [for (final halo in halos.shown) halo.strength];
  }

  test('no more than the room allows, the nearest first', () {
    show(4, () {
      for (var i = 9; i >= 0; i--) {
        // Side by side, so that they do not overlap.
        wish(20.0 + i, x: -5.0 + i, z: 10.0 * math.sin(i * 2), radius: 0.8);
      }
    });
    expect(halos.shown, hasLength(4));
    expect([for (final halo in halos.shown) halo.depth], [120, 121, 122, 123]);
    expect(renderer.slots.where((slot) => slot.visible), hasLength(4));
    show(4, () {});
    expect(renderer.slots.where((slot) => slot.visible), isEmpty);
  });

  test('light is gone at 4 m, and around frames nearer than 12 m', () {
    expect(show(8, () => wish(3.9, radius: 0.3)), isEmpty);
    expect(show(8, () => wish(9, radius: 0.3)), [0.6]);
    expect(show(8, () => wish(12, radius: 4.4, isFrame: true)), isEmpty);
    // A small one, or its share of the picture would hide it.
    final [half] = show(8, () => wish(14, radius: 1, isFrame: true));
    expect(half, closeTo(0.3, 1e-9));
    expect(show(8, () => wish(16, radius: 1, isFrame: true)), [0.6]);
    // One of the real size is there in full from 22 m on.
    expect(show(8, () => wish(16, radius: 4.4, isFrame: true)), isEmpty);
    expect(show(8, () => wish(22, radius: 4.4, isFrame: true)), [0.6]);
  });

  test('none covers more than its share of the picture, nor all together', () {
    for (var down = 4.0; down < 48; down += 0.5) {
      for (final isFrame in [false, true]) {
        show(8, () => wish(down, radius: 4.4, isFrame: isFrame));
        if (halos.shown.isEmpty) continue;
        expect(
          halos.shareOf(halos.shown.single, camera),
          lessThanOrEqualTo(isFrame ? 0.2 : 0.12),
        );
      }
    }
    show(8, () {
      for (var i = 0; i < 8; i++) {
        wish(20, x: i.isEven ? -3 : 3, z: -14.0 + 4 * i, radius: 3.8);
      }
    });
    expect(halos.shown.length, greaterThan(3));
    var together = 0.0;
    for (final halo in halos.shown) {
      if (halo.strength > 0.3) together += halos.shareOf(halo, camera);
    }
    expect(together, lessThanOrEqualTo(0.4 + 1e-9));
  });

  test('of two that lie on each other, the one further away is dark', () {
    final shown = show(8, () {
      wish(30);
      wish(20);
    });
    expect(shown, [0.6]);
    expect(halos.shown.single.depth, 120);
    // Far enough apart, both are there in full.
    expect(
      show(8, () {
        wish(30, z: 14);
        wish(20, z: -8);
      }),
      [0.6, 0.6],
    );
  });
}
