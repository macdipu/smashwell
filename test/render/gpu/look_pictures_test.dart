// Pictures of the run as a phone shows it, 1080x2340, to judge the look by.
// Runs only with --dart-define=PICTURES=<folder>.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smashwell/render/open_world/kit_library.dart';
import 'package:smashwell/render/well/well_models.dart';
import 'package:smashwell/render/well/well_scene.dart';
import 'package:smashwell_core/scripted.dart';
import 'package:smashwell_core/smashwell_core.dart';

import '../well/fake_sim.dart';
import '../well/watched_renderer.dart';
import 'harness.dart';
import 'in_world.dart';

const _pictures = String.fromEnvironment('PICTURES');

/// Worlds to draw, as in `1,3,7`.
const _worlds = String.fromEnvironment('WORLDS', defaultValue: '1,3,7,10');

/// Steps of the run to draw.
const _steps = String.fromEnvironment(
  'STEPS',
  defaultValue: '60,160,215,340,1000,1326',
);

/// Whether to measure the cost too.
const _cost = bool.fromEnvironment('COST', defaultValue: true);

void main() {
  if (_pictures == '' || !setUpGpuTests('look')) {
    test('look', () {}, skip: 'Draws pictures for people to look at.');
    return;
  }

  testWidgets('pictures and their cost', (tester) async {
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
        // Always the walled well, also in a world that has its own kit.
        kits: KitLibrary(AssetKits(const {})),
      )..draw(FakeSim().state, 0);
    });
    await tester.pumpWidget(
      RepaintBoundary(key: key, child: renderer.buildView()),
    );
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));

    Future<ui.Image> image() async {
      final boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      return await boundary.toImage(pixelRatio: 3);
    }

    Future<void> picture(String name) async {
      await tester.pump(const Duration(milliseconds: 16));
      await tester.pump(const Duration(milliseconds: 16));
      await tester.runAsync(() async {
        final png = await (await image()).toByteData(
          format: ui.ImageByteFormat.png,
        );
        File('$_pictures/$name.png')
            .writeAsBytesSync(png!.buffer.asUint8List());
      });
    }

    for (final world in _worlds.split(',').map(int.parse)) {
      final tag = 'w${'$world'.padLeft(2, '0')}';
      scene.restart();
      final sim = ScriptedGameSim(balance);
      for (final step in _steps.split(',').map(int.parse)) {
        while (sim.state.step < step) {
          final events = sim.step();
          scene.afterStep(sim.state, events);
        }
        scene.draw(InWorld(world, sim.state), 1);
        await picture('${tag}_$step');
      }
      // Close enough to see how each thing catches the light.
      final near = FakeSim();
      near.state
        ..world = world
        ..panes.add(FakePane(id: 1, depth: 11, pattern: 2)..released.add(0))
        ..panes.add(FakePane(id: 2, depth: 19))
        ..gems.addAll([
          FakeGem(id: 1, depth: 4, x: -0.8, z: -1.4),
          FakeGem(id: 2, depth: 4, x: 0.8, z: -1.4, kind: GemKind.jade),
          FakeGem(id: 3, depth: 4, z: -2.2, kind: GemKind.star),
          FakeGem(id: 4, depth: 24, x: -1.5),
          FakeGem(id: 5, depth: 15, x: 1, z: 0.5, kind: GemKind.jade),
          FakeGem(id: 6, depth: 54, x: -1.5, z: 1.5),
        ]);
      for (final (i, x, depth) in [(0, -0.4, 2.0), (1, 0.4, 3.5)]) {
        near.state.balls[i]
          ..active = true
          ..x = x
          ..previousX = x
          ..z = 0.9
          ..previousZ = 0.9
          ..depth = depth
          ..previousDepth = depth;
      }
      scene
        ..restart()
        ..draw(near.state, 1);
      await picture('${tag}_near');

      if (!_cost) continue;
      // Many frames, then one read back, so that the GPU has finished them.
      scene.restart();
      final run = ScriptedGameSim(balance);
      while (run.state.step < 215) {
        scene.afterStep(run.state, run.step());
      }
      Future<double> time(int frames) async {
        final clock = Stopwatch()..start();
        for (var i = 0; i < frames; i++) {
          scene.draw(InWorld(world, run.state), 1 - i % 2 * 0.5);
          await tester.pump(const Duration(milliseconds: 16));
          await tester.runAsync(() async {
            final frame = await image();
            if (i == frames - 1) await frame.toByteData();
            frame.dispose();
          });
        }
        return clock.elapsedMicroseconds / 1000 / frames;
      }

      await time(5);
      final times = [for (var i = 0; i < 5; i++) await time(20)]..sort();
      debugPrint(
        '$tag: ${times[2].toStringAsFixed(2)} ms a frame '
        '(${times.map((t) => t.toStringAsFixed(2)).join(' ')}), '
        '${renderer.stats.drawCalls} draw calls, '
        '${renderer.stats.triangles} triangles',
      );
    }
  }, timeout: const Timeout(Duration(minutes: 10)));
}
