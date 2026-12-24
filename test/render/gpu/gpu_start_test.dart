// How the renderer starts flame_3d's backend, which is global. This is one test
// in a file of its own, because the start is remembered, and a start that
// belongs to an earlier test would never finish in a later one.
import 'dart:io';
import 'dart:typed_data';

import 'package:flame_3d/graphics.dart' show GpuBackend;
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:smashwell/render/flame3d/flame3d_scene_renderer.dart';
import 'package:smashwell/render/flame3d/smooth_backend.dart';

import 'harness.dart';

void main() {
  if (!setUpGpuTests('GPU start')) return;

  gpuTest(
    'a failed start can be tried again, and a good one is shared',
    () async {
      // The start reads the list of assets. This makes that fail.
      var broken = true;
      final folder = Platform.environment['UNIT_TEST_ASSETS']!;
      rootBundle.clear();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMessageHandler('flutter/assets', (message) async {
            if (broken) return null;
            final key = Uri.decodeFull(
              String.fromCharCodes(message!.buffer.asUint8List()),
            );
            return ByteData.sublistView(File('$folder/$key').readAsBytesSync());
          });
      await expectLater(
        Flame3dSceneRenderer().initialize(),
        throwsA(isA<Object>()),
      );
      broken = false;
      rootBundle.clear();
      // Two views at once, after the failure.
      final renderers = [Flame3dSceneRenderer(), Flame3dSceneRenderer()];
      final starting = [for (final r in renderers) r.initialize()];
      final loading = GpuBackend.instance;
      await Future.wait(starting);
      // One backend was loaded, and it is wrapped once.
      final backend = GpuBackend.instance;
      expect(
        backend,
        isA<SmoothBackend>().having((b) => b.loaded, 'loaded', same(loading)),
      );
      expect(
        backend.loadShaderLibrary('assets/shaders/scene.shaderbundle'),
        isNotNull,
      );
      await Flame3dSceneRenderer().initialize();
      expect(GpuBackend.instance, same(backend));
    },
  );
}
