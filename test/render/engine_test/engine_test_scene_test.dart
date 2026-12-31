// The test scene without a GPU: real models, real parts, no drawing.
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' show Color;

import 'package:flame_3d/core.dart' show Matrix4, Vector3;
import 'package:flutter_test/flutter_test.dart';
import 'package:smashwell/render/engine_test/engine_test_scene.dart';
import 'package:smashwell/render/flame3d/flame3d_scene_renderer.dart';
import 'package:smashwell/render/flame3d/scene_part.dart';
import 'package:smashwell/render/scene_renderer.dart';

import '../style_colors.dart';

typedef _Added = ({SceneModel model, SceneLook look, List<PlacedPart> parts});

/// Remembers what the scene adds and where it puts the camera.
class _WatchedRenderer extends Flame3dSceneRenderer {
  final List<_Added> added = [];
  double cameraDepth = 0;
  double fieldOfView = 0;

  @override
  List<ScenePart> add(SceneModel model, SceneLook look) {
    final parts = super.add(model, look);
    added.add((model: model, look: look, parts: parts.cast<PlacedPart>()));
    return parts;
  }

  @override
  void clear() {
    super.clear();
    added.clear();
  }

  @override
  void placeCamera({required double depth, double fieldOfView = 60}) {
    cameraDepth = depth;
    this.fieldOfView = fieldOfView;
  }

  // The real one makes the game, which needs a GPU.
  @override
  void setFog({
    required Color color,
    required double start,
    required double end,
  }) {}

  List<PlacedPart> partsOf(SceneModel model) => [
    for (final entry in added)
      if (entry.model == model) ...entry.parts,
  ];

  SceneLook lookOf(SceneModel model) =>
      added.firstWhere((entry) => entry.model == model).look;
}

/// How far below the camera a part's middle is.
double _below(_WatchedRenderer renderer, PlacedPart part) {
  final center = Vector3.zero();
  part.writeCenter(center);
  return -center.y - renderer.cameraDepth;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _WatchedRenderer renderer;
  late EngineTestModels models;
  late EngineTestScene scene;

  setUpAll(() async {
    renderer = _WatchedRenderer();
    models = await EngineTestModels.load(renderer);
  });

  setUp(() => scene = EngineTestScene(renderer, models, TestWorld.w03));

  Iterable<PlacedPart> shards() =>
      renderer.partsOf(models.shards).where((part) => part.visible);

  test('numbers match the specs', () {
    final spec = File('docs/gameplay.md').readAsStringSync();
    final balance = jsonDecode(
      RegExp(r'```json\n([\s\S]*?)```').firstMatch(spec)!.group(1)!,
    ) as Map<String, dynamic>;
    final physics = balance['physics'] as Map<String, dynamic>;
    expect(EngineTestScene.fallSpeed, balance['endlessMaxSpeed']);
    expect(EngineTestScene.fieldOfView, physics['verticalFovDegrees']);
    expect(EngineTestScene.ballSpeed, physics['ballSpeedRelativeToCamera']);
    expect(EngineTestScene.gravity, physics['ballGravity']);
    expect(
      EngineTestScene.ballsPerThrow,
      (balance['streakLevels'] as List).length + 1,
    );
    expect(spec, contains('keeps 60% of its speed'));
    expect(EngineTestScene.ballSpeedKept, 0.6);
    expect(spec, contains('circle 0.25 m around the aimed line'));
    expect(EngineTestScene.throwRing, 0.25);

    final limits = File('docs/architecture.md').readAsStringSync();
    expect(limits, contains('60, from a pool, faded out within 1.5 s'));
    expect(EngineTestScene.poolSize, 60);
    expect(EngineTestScene.shardLife, 1.5);

    final style = jsonDecode(
      File('tools/assets/style.json').readAsStringSync(),
    ) as Map<String, dynamic>;
    final choices = style['choices'] as Map<String, dynamic>;
    expect(EngineTestScene.sectionMetres, choices['wallSectionHeightM']);
  });

  test('fog starts beyond 30 m, as the specs ask', () {
    expect(
      File('docs/style-old.md').readAsStringSync(),
      contains('starts beyond 30 m'),
    );
    expect(EngineTestScene.fogStart, greaterThan(30));
  });

  test('colours match the style file', () {
    final style = StyleColors();
    for (final world in TestWorld.values) {
      expect(world.main, style.world(world.name, 'main'));
      expect(world.dark, style.world(world.name, 'dark'));
      expect(world.accent, style.world(world.name, 'accent'));
    }
    expect(renderer.lookOf(models.wall).color, TestWorld.w03.main);
    final glass = renderer.lookOf(models.pane);
    expect(glass.color.toARGB32(), style.glass.toARGB32());
    expect(glass.edgeColor, style.glassEdge);
    expect(glass.edgeStrength, 1);
    expect(renderer.lookOf(models.shards).color, glass.color);
    expect(renderer.lookOf(models.gem).color, style.amber);
    expect(renderer.lookOf(models.ball).color, style.ball);
  });

  test('the test shaft fits the specs and the triangle limits', () {
    final shaft = (models.wall as LoadedModel).shapes.single;
    final box = shaft.surface.aabb;
    // The y axis of a GLB is up.
    expect(box.max.y - box.min.y, closeTo(EngineTestScene.sectionMetres, 1e-4));
    expect(models.wall.triangleCount, lessThanOrEqualTo(1500));
    expect(models.ring.triangleCount, lessThanOrEqualTo(800));
    final positions = shaft.surface.positions;
    var inside = double.infinity;
    for (var i = 0; i < positions.length; i += 3) {
      inside = math.min(
        inside,
        math.sqrt(
          positions[i] * positions[i] + positions[i + 2] * positions[i + 2],
        ),
      );
    }
    expect(inside, closeTo(3, 1e-3));
  });

  test('60 different shards fly and 10 panes wait for a whole run', () {
    const steps = 310 * 60;
    for (var step = 0; step <= steps; step++) {
      final time = step / 60;
      scene.update(time);
      if (time < 1.25) continue; // The third pane has just broken.
      expect(scene.liveShards, 60, reason: 'at $time');
      if (step % 7 != 0) continue;
      final flying = shards().toList();
      expect(flying, hasLength(60), reason: 'at $time');
      for (final shard in flying) {
        expect(shard.fade, inInclusiveRange(0.0001, 1), reason: 'at $time');
      }
      final panes = renderer.partsOf(models.pane);
      expect(panes, hasLength(10));
      final depths = {
        for (final pane in panes) _below(renderer, pane).toStringAsFixed(3),
      };
      expect(depths, hasLength(10));
      expect(
        panes.map((pane) => _below(renderer, pane)).reduce(math.min),
        greaterThan(EngineTestScene.breakDistance - 1e-6),
      );
      // Fog leaves at least a tenth of the colour of the farthest one.
      const fogLength = EngineTestScene.fogEnd - EngineTestScene.fogStart;
      expect(
        panes.map((pane) => _below(renderer, pane)).reduce(math.max),
        lessThan(EngineTestScene.fogEnd - fogLength / 10),
      );
    }
  });

  test('a slow phone keeps the pool full too', () {
    for (var time = 1.25; time < 60; time += 0.37) {
      scene.update(time);
      expect(shards(), hasLength(60), reason: 'at $time');
    }
  });

  test('every flying shard stays inside the shaft and on the screen', () {
    // The narrowest common screen, 9 by 21, shows the least to the sides.
    final across =
        math.tan(EngineTestScene.fieldOfView * math.pi / 360) * 9 / 21;
    for (var step = 80; step < 80 + 300; step++) {
      scene.update(step / 60);
      for (final shard in shards()) {
        final center = Vector3.zero();
        shard.writeCenter(center);
        final below = _below(renderer, shard);
        expect(below, inInclusiveRange(6.5, 9.5));
        expect(center.x.abs(), lessThan(below * across));
        final matrix = shard.matrix;
        final positions = shard.shape.surface.positions;
        for (var i = 0; i < positions.length; i += 3) {
          final p = matrix.transformed3(
            Vector3(positions[i], positions[i + 1], positions[i + 2]),
          );
          expect(
            math.sqrt(p.x * p.x + p.z * p.z),
            // The gaps between the wall blocks are cut back 0.08 m.
            lessThan(3.08),
            reason: '${shard.name} at ${step / 60}',
          );
        }
      }
    }
  });

  test('walls cover the whole view and there are gems and balls', () {
    for (final time in [0.0, 3.3, 47.77]) {
      scene.update(time);
      final walls = [
        for (final wall in renderer.partsOf(models.wall))
          _below(renderer, wall),
      ]..sort();
      expect(walls.first, inInclusiveRange(-3.001, 3));
      expect(walls.last + 3, greaterThan(EngineTestScene.fogEnd));
      for (var i = 1; i < walls.length; i++) {
        expect(walls[i] - walls[i - 1], closeTo(6, 1e-4));
      }
      expect(renderer.partsOf(models.gem), hasLength(10));
      expect(renderer.partsOf(models.ring), hasLength(30));
    }
    var balls = 0;
    for (var step = 0; step < 300; step++) {
      scene.update(50 + step / 60);
      balls = math.max(
        balls,
        renderer.partsOf(models.ball).where((ball) => ball.visible).length,
      );
    }
    expect(balls, greaterThanOrEqualTo(EngineTestScene.ballsPerThrow));
  });

  test('a ball meets the pane when it breaks', () {
    // Pane 2 is at 15 m and breaks at 0.5 s, 9 m ahead.
    scene.update(0.5);
    final ball = renderer
        .partsOf(models.ball)
        .firstWhere((ball) => ball.visible);
    expect(_below(renderer, ball), closeTo(9, 1e-6));
    expect(renderer.cameraDepth, closeTo(6, 1e-9));
  });

  test('the scene repeats after one loop and again after a restart', () {
    List<String> picture(double time) {
      scene.update(time);
      return [
        for (final entry in renderer.added)
          for (final part in entry.parts)
            if (part.visible) _describe(part),
      ]..sort();
    }

    const loop = EngineTestScene.loopMetres / EngineTestScene.fallSpeed;
    expect(loop, 5);
    final early = picture(2.3);
    expect(picture(2.3 + loop), early);
    expect(picture(2.3 + 60 * loop), early);
    scene.restart();
    // Only the pane that breaks at time 0.
    expect(scene.liveShards, 22);
    expect(shards(), hasLength(22));
    expect(picture(2.3), early);
    expect(renderer.fieldOfView, EngineTestScene.fieldOfView);
  });

  test('scene numbers stay small', () {
    for (final time in [0.0, 100.0, 310.0, 100000.0]) {
      scene
        ..restart()
        ..update(time);
      expect(renderer.cameraDepth, inInclusiveRange(0, 60));
    }
  });
}

String _describe(PlacedPart part) =>
    '${part.name} ${part.fade.toStringAsFixed(4)} ${_rounded(part.matrix)}';

String _rounded(Matrix4 matrix) => matrix.storage
    // Adding 0 turns -0.000 into 0.000.
    .map((n) => ((n * 1000).round() / 1000 + 0).toStringAsFixed(3))
    .join(',');
