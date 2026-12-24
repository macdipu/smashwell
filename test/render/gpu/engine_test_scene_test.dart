// Draws the engine test through the app's own view, so the game camera, the
// screen shape and the background are all part of the test.
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smashwell/render/engine_test/engine_test_scene.dart';
import 'package:smashwell/render/flame3d/flame3d_scene_renderer.dart';
import 'package:smashwell/render/flame3d/scene_part.dart';
import 'package:smashwell/render/scene_renderer.dart';

import 'harness.dart';

const _width = 360;
const _height = 780;

/// 60 shards, 10 panes and every wall, ring, gem and ball on the screen.
const _partsAt3_1 = 127;

void main() {
  if (!setUpGpuTests('engine test scene')) return;

  for (final world in TestWorld.values) {
    testWidgets('the ${world.name} scene draws', (tester) async {
      tester.view
        ..physicalSize = const Size(360, 780)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final renderer = _WatchedRenderer();
      final key = GlobalKey();
      late EngineTestScene scene;
      await tester.runAsync(() async {
        scene = EngineTestScene(
          renderer,
          await EngineTestModels.load(renderer),
          world,
        );
      });
      await tester.pumpWidget(
        RepaintBoundary(key: key, child: renderer.buildView()),
      );
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));

      Future<ByteData> draw(double time) async {
        scene.update(time);
        await tester.pump(const Duration(milliseconds: 16));
        await tester.pump(const Duration(milliseconds: 16));
        return (await tester.runAsync(() async {
          final boundary =
              key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
          final image = await boundary.toImage();
          return (await image.toByteData())!;
        }))!;
      }

      final image = await draw(3.1);
      // Every part takes one call, glass too, because only its near side is
      // drawn.
      final stats = renderer.stats;
      expect(stats.drawCalls, stats.parts);
      expect(stats.parts, _partsAt3_1);
      expect(renderer.stats.triangles, lessThan(60000));
      debugPrint(
        '${world.name}: ${renderer.stats.parts} parts, '
        '${renderer.stats.drawCalls} draw calls, '
        '${renderer.stats.triangles} triangles',
      );

      List<int> at(int x, int y) {
        final i = (y * _width + x) * 4;
        return [for (var c = 0; c < 3; c++) image.getUint8(i + c)];
      }

      // The edge of the screen shows the nearest wall in its style colour.
      // Light only scales it, by 55% to 100%.
      final main = world.main;
      final wall = at(_width ~/ 2, 12);
      expect(wall[0] / 255 / main.r, inInclusiveRange(0.5, 1.02));
      expect(wall[1] / wall[0], closeTo(main.g / main.r, 0.04));
      expect(wall[2] / wall[0], closeTo(main.b / main.r, 0.04));

      // Glass edges are almost white, and there are a lot of them. Few pixels
      // are inside a line completely.
      var white = 0;
      for (var y = 0; y < _height; y++) {
        for (var x = 0; x < _width; x++) {
          if (at(x, y).reduce(math.min) > 215) white++;
        }
      }
      expect(white, greaterThan(300));

      // It moves, and one loop later it is the same picture.
      final later = await draw(3.4);
      expect(_different(image, later), greaterThan(_width * _height ~/ 10));
      final looped = await draw(8.1);
      expect(_different(image, looped), lessThan(_width * _height ~/ 200));

      // The farthest pane is not lost in the fog. The glass in front of it is
      // taken away, because 9 panes hide it better than fog does.
      renderer.shards.forEach(_hide);
      final byDepth = renderer.panes.toList()
        ..sort((a, b) => _y(a).compareTo(_y(b)));
      byDepth.skip(1).forEach(_hide);
      final withPane = await draw(8.1);
      _hide(byDepth.first);
      final without = await draw(8.1);
      // Smooth edges change fewer pixels this much than jagged ones.
      expect(_different(withPane, without), greaterThan(200));
    });
  }
}

void _hide(PlacedPart part) => part.visible = false;

double _y(PlacedPart part) => part.matrix.getTranslation().y;

/// Gives the test the glass of the scene.
class _WatchedRenderer extends Flame3dSceneRenderer {
  final List<PlacedPart> panes = [];
  final List<PlacedPart> shards = [];

  @override
  List<ScenePart> add(SceneModel model, SceneLook look) {
    final parts = super.add(model, look);
    if (look.isSeeThrough) {
      (parts.length == 1 ? panes : shards).addAll(parts.cast());
    }
    return parts;
  }
}

int _different(ByteData a, ByteData b) {
  var count = 0;
  for (var i = 0; i < a.lengthInBytes; i += 4) {
    for (var c = 0; c < 3; c++) {
      if ((a.getUint8(i + c) - b.getUint8(i + c)).abs() > 8) {
        count++;
        break;
      }
    }
  }
  return count;
}
