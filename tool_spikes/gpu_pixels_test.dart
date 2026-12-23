// T004a: draws real pixels and reads them back. Needs a GPU context:
// flutter test --enable-impeller --enable-flutter-gpu tool_spikes/gpu_pixels_test.dart
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flame/flame.dart';
import 'package:flame_3d/camera.dart';
import 'package:flame_3d/game.dart';
import 'package:flame_3d/graphics.dart';
import 'package:flame_3d/model.dart';
import 'package:flame_3d/parser.dart';
import 'package:flame_3d/resources.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_test/flutter_test.dart';
import 'package:smashwell/render/flame3d/scene_batch.dart';
import 'package:smashwell/render/flame3d/scene_material.dart';
import 'package:smashwell/render/flame3d/scene_part.dart';
import 'package:smashwell/render/scene_renderer.dart';
import 'package:smashwell/render/scene_space.dart';

const _size = 128;

/// Renders [draw] from 5 m above the origin, looking down, over solid blue.
Future<ByteData> render(
  void Function(RenderContext3D context) draw, {
  DepthStencilState depth = DepthStencilState.standard,
  String? saveAs,
}) async {
  final device = GraphicsDevice(clearValue: const ui.Color(0xFF0000FF))
    ..depthStencilState = depth;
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
  draw(context);
  final image = device.endPass();
  device.end();
  final bytes = await image.toByteData();
  if (saveAs != null) {
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    final folder = Directory('build/spikes')..createSync(recursive: true);
    File('${folder.path}/$saveAs').writeAsBytesSync(png!.buffer.asUint8List());
  }
  return bytes!;
}

List<int> pixel(ByteData data, [int x = _size ~/ 2, int y = _size ~/ 2]) => [
  for (var i = 0; i < 4; i++) data.getUint8((y * _size + x) * 4 + i),
];

Matcher near(List<int> rgba, [int slack = 3]) => predicate<List<int>>((p) {
  for (var i = 0; i < 4; i++) {
    if ((p[i] - rgba[i]).abs() > slack) return false;
  }
  return true;
}, 'within $slack of $rgba');

void stock(RenderContext3D context, Mesh mesh, double y) {
  context.model.setTranslationRaw(0, y, 0);
  context.drawMesh(mesh);
}

/// A flat 2 x 2 m sheet that faces up.
Mesh sheet(Material material) =>
    PlaneMesh(size: Vector2(2, 2), material: material);

PlacedPart part(ModelShape shape, {double depth = 0, double x = 0}) =>
    PlacedPart(shape, SceneSpace())..moveTo(x: x, depth: depth, z: 0);

/// A 1.9 x 0.05 x 1.9 m box made by Blender, moved to the origin.
Future<ModelShape> blenderBox() async {
  final model = await ModelParser.parse('pane.glb');
  return ModelShape(
    name: 'box',
    surface: model.nodes.values.first.mesh!.surfaces.single,
    restTransform: Matrix4.identity(),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    Flame.assets.prefix = 'tool_spikes/fixtures/';
    await GpuBackend.initialize();
  });

  void identity(RenderContext3D c) => c.model.setIdentity();

  const red25 = ui.Color(0x40FF0000);

  testWidgets('SpatialMaterial, used by the GLB loader, ignores alpha', (
    tester,
  ) async {
    await tester.runAsync(() async {
      final p = pixel(
        await render((c) {
          identity(c);
          stock(c, sheet(SpatialMaterial(albedoColor: red25)), 0);
        }),
      );
      debugPrint('SpatialMaterial, red at 25% over blue: $p');
      expect(p[3], 255);
      expect(p[2], lessThan(100), reason: 'the blue behind does not show');
    });
  });

  testWidgets('UnlitMaterial blends if its colour is premultiplied', (
    tester,
  ) async {
    await tester.runAsync(() async {
      Future<List<int>> draw(ui.Color color) async => pixel(
        await render((c) {
          identity(c);
          stock(c, sheet(UnlitMaterial(albedoColor: color)), 0);
        }),
      );
      final straight = await draw(red25);
      final premultiplied = await draw(const ui.Color(0x40400000));
      debugPrint(
        'UnlitMaterial straight $straight, premultiplied $premultiplied',
      );
      expect(straight, near([255, 0, 191, 255]));
      expect(premultiplied, near([64, 0, 191, 255]));
    });
  });

  testWidgets('a near sheet drawn first hides a far one: depth is written', (
    tester,
  ) async {
    await tester.runAsync(() async {
      void nearFirst(RenderContext3D c) {
        identity(c);
        stock(
          c,
          sheet(UnlitMaterial(albedoColor: const ui.Color(0x40400000))),
          1,
        );
        stock(
          c,
          sheet(UnlitMaterial(albedoColor: const ui.Color(0xFF00FF00))),
          0,
        );
      }

      final standard = pixel(await render(nearFirst));
      final readOnly = pixel(
        await render(nearFirst, depth: DepthStencilState.depthRead),
      );
      debugPrint('near first: standard $standard, depthRead $readOnly');
      expect(standard, near([64, 0, 191, 255]));
      expect(readOnly, near([0, 255, 0, 255]));
    });
  });

  testWidgets('culling can pick either face of a Blender mesh', (tester) async {
    await tester.runAsync(() async {
      // Fog turns distance into brightness: near face 0.375, far face 0.625.
      final box = await blenderBox();
      Future<int> draw(CullMode cull) async => pixel(
        await render((c) {
          final material = SceneMaterial.single()
            ..resource
            ..cullMode = cull
            ..color.setValues(0, 0, 0, 1)
            ..fogColor.setValues(1, 1, 1, 1)
            ..camera.setValues(0, 5, 0, 4.9)
            ..light.setValues(0, 1, 0, 5.1)
            ..vertexShader.setMatrix4('SceneInfo.model', Matrix4.identity())
            ..vertexShader.setMatrix4(
              'SceneInfo.view_projection',
              c.projection.multiplied(c.view),
            );
          c.device.clearBindings();
          c.applyMaterial(material);
          c.device.bindGeometry(box.surface);
        }),
      )[0];
      final nearFace = await draw(CullMode.backFace);
      final farFace = await draw(CullMode.frontFace);
      debugPrint('culling: backFace shows $nearFace, frontFace $farFace');
      expect(nearFace, closeTo(96, 4));
      expect(farFace, closeTo(159, 4));
    });
  });

  testWidgets('one batched draw call equals separate draws, and parts move', (
    tester,
  ) async {
    await tester.runAsync(() async {
      final model = await ModelParser.parse('pane.glb');
      final placed = model.processNodes(AnimationState());
      final shapes = [
        for (final node in model.nodes.values)
          ModelShape(
            name: node.name!,
            surface: node.mesh!.surfaces.single,
            restTransform: placed[node.nodeIndex]!.combinedTransform,
          ),
      ];
      const look = SceneLook(color: ui.Color(0x40E6F7FF), edgeStrength: 1);
      Future<(ByteData, int)> draw({required bool merged}) async {
        final parts = [for (final shape in shapes) part(shape)];
        parts[0]
          ..moveTo(x: -0.3, depth: 0.5, z: 0.3)
          ..turnTo(x: 0.6, y: 0, z: 0.2);
        parts[1].fade = 0.5;
        parts[2].visible = false;
        final batch = SceneBatch();
        if (merged) {
          batch.addUnit(MergedUnit(parts, look));
        } else {
          for (final p in parts) {
            batch.addUnit(SingleUnit(p, look));
          }
        }
        final data = await render(
          batch.draw,
          saveAs: merged ? 'pane_merged.png' : 'pane_separate.png',
        );
        return (data, batch.stats.drawCalls);
      }

      final (separate, separateCalls) = await draw(merged: false);
      final (merged, mergedCalls) = await draw(merged: true);
      var different = 0;
      var touched = 0;
      for (var i = 0; i < separate.lengthInBytes; i += 4) {
        final a = Uint8List.sublistView(separate, i, i + 4);
        final b = Uint8List.sublistView(merged, i, i + 4);
        if (a[0] > 3) touched++;
        if ([0, 1, 2, 3].any((c) => (a[c] - b[c]).abs() > 3)) different++;
      }
      debugPrint(
        'calls: separate $separateCalls, merged $mergedCalls; '
        'glass pixels $touched, different $different',
      );
      expect(separateCalls, 6);
      expect(mergedCalls, 2);
      expect(touched, greaterThan(1000));
      expect(different, 0);
    });
  });
}
