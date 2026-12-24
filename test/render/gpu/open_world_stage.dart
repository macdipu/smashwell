// Shows the prototype of the open worlds on a view as large as a phone's.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smashwell/render/open_world/open_world.dart';
import 'package:smashwell/render/open_world/place.dart';
import 'package:smashwell/render/well/well_models.dart';
import 'package:smashwell/render/well/well_scene.dart';
import 'package:smashwell_core/smashwell_core.dart';

import '../well/fake_sim.dart';
import '../well/watched_renderer.dart';

const roomMetres = 120.0;
const double worldMetres = roomMetres * OpenWorld.roomsInWorld;

/// A camera [depth] metres into world [world], with nothing else.
FakeState emptyState(int world, double depth) {
  final start = (world - 1) * worldMetres;
  final room = (depth ~/ roomMetres).clamp(0, OpenWorld.roomsInWorld - 1);
  return FakeState()
    ..world = world
    ..room = room + 1
    ..roomStartDepth = start + room * roomMetres
    ..roomEndDepth = start + (room + 1) * roomMetres
    ..cameraDepth = start + depth
    ..previousCameraDepth = start + depth;
}

/// Panes, gems and balls as in the drafts of the look.
FakeState fullState(int world, double depth) {
  final state = emptyState(world, depth);
  final at = state.cameraDepth;
  state.panes.addAll([
    FakePane(id: 1, depth: at + 6.5, pattern: 2)..released.addAll([0, 3, 5]),
    FakePane(id: 2, depth: at + 14),
    FakePane(id: 3, depth: at + 24),
    FakePane(id: 4, depth: at + 36),
    FakePane(id: 5, depth: at + 50),
  ]);
  state.gems.addAll([
    FakeGem(id: 1, depth: at + 5.5, x: -1, z: 1.4),
    FakeGem(id: 2, depth: at + 6, x: 1.2, z: -1.3, kind: GemKind.jade),
    FakeGem(id: 3, depth: at + 6, x: -1.1, z: -1.7, kind: GemKind.star),
    FakeGem(id: 4, depth: at + 19, x: 0.8, z: 1),
    FakeGem(id: 5, depth: at + 20, x: -0.9, z: -0.6, kind: GemKind.jade),
    FakeGem(id: 6, depth: at + 21, x: 0.9, z: -1, kind: GemKind.star),
  ]);
  for (final (i, x, z, down) in [(0, 0.5, 1.2, 5.0), (1, 0.7, -0.4, 13.0)]) {
    state.balls[i]
      ..active = true
      ..x = x
      ..previousX = x
      ..z = z
      ..previousZ = z
      ..depth = at + down
      ..previousDepth = at + down;
  }
  return state;
}

class Stage {
  Stage._(this.tester, this.renderer, this.scene, this._key);

  final WidgetTester tester;
  final WatchedRenderer renderer;
  final WellScene scene;
  final GlobalKey _key;

  static Future<Stage> open(WidgetTester tester, {bool well = false}) async {
    tester.view
      ..physicalSize = const Size(1080, 2340)
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final key = GlobalKey();
    final renderer = WatchedRenderer();
    final balance = Balance.parse(
      File('assets/config/balance.json').readAsStringSync(),
    );
    late final WellScene scene;
    await tester.runAsync(() async {
      await renderer.initialize();
      final models = await WellModels.load(renderer);
      scene = WellScene(
        renderer,
        models,
        balance,
        surroundings: well ? null : () => OpenWorld(renderer, Place.all),
      )..draw(emptyState(1, 0), 1);
    });
    await tester.pumpWidget(
      RepaintBoundary(key: key, child: renderer.buildView()),
    );
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    return Stage._(tester, renderer, scene, key);
  }

  Future<ui.Image> _image(double scale) async {
    final boundary =
        _key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    return await boundary.toImage(pixelRatio: 3 * scale);
  }

  Future<void> show(FakeState state) async {
    // Things of another state may have the same ID.
    scene
      ..restart()
      ..draw(state, 1);
    await redraw();
  }

  Future<void> redraw() async {
    await tester.pump(const Duration(milliseconds: 16));
    await tester.pump(const Duration(milliseconds: 16));
  }

  /// Bytes of the picture that is on the screen now.
  Future<List<int>> bytes({bool png = false}) async {
    final data = await tester.runAsync(() async {
      final image = await _image(1);
      final data = await image.toByteData(
        format: png ? ui.ImageByteFormat.png : ui.ImageByteFormat.rawRgba,
      );
      image.dispose();
      return data!.buffer.asUint8List();
    });
    return data!;
  }

  /// Milliseconds for one picture, from the median of 5 times [frames].
  Future<double> cost(FakeState state, {int frames = 20}) async {
    final times = <double>[];
    for (var round = 0; round < 6; round++) {
      final clock = Stopwatch()..start();
      for (var i = 0; i < frames; i++) {
        state.previousCameraDepth = state.cameraDepth - 0.01 * (i % 2);
        scene.draw(state, i % 2 * 1);
        await tester.pump(const Duration(milliseconds: 16));
        await tester.runAsync(() async {
          final image = await _image(1);
          // So that the GPU has finished them all.
          if (i == frames - 1) await image.toByteData();
          image.dispose();
        });
      }
      if (round > 0) times.add(clock.elapsedMicroseconds / 1000 / frames);
    }
    times.sort();
    return times[times.length ~/ 2];
  }
}
