// Temporary: obstacles in the walled well, to compare two versions.
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smashwell/render/well/well_models.dart';
import 'package:smashwell/render/well/well_scene.dart';
import 'package:smashwell_core/smashwell_core.dart';
import '../well/fake_sim.dart';
import '../well/obstacle_room.dart';
import '../well/watched_renderer.dart';
import 'harness.dart';
import 'in_world.dart';

const _pictures = String.fromEnvironment('PICTURES');
void main() {
  if (!setUpGpuTests('x')) return;
  testWidgets('obstacles', (tester) async {
    tester.view
      ..physicalSize = const Size(540, 1170)
      ..devicePixelRatio = 1.5;
    addTearDown(tester.view.reset);
    final key = GlobalKey();
    final renderer = WatchedRenderer();
    final balance = Balance.parse(
      File('assets/config/balance.json').readAsStringSync(),
    );
    late final WellScene scene;
    await tester.runAsync(() async {
      await renderer.initialize();
      scene = WellScene(renderer, await WellModels.load(renderer), balance)
        ..draw(FakeState(), 0);
    });
    await tester.pumpWidget(
      RepaintBoundary(key: key, child: renderer.buildView()),
    );
    final rooms = ObstacleRooms(balance);
    final gaps = RoomPlan(world: 2, depth: 120, speed: 5, panes: [
      for (var i = 0; i < 8; i++)
        PanePlacement.gap(depth: 8.0 + 11 * i, gapX: 0, gapZ: 1.65),
    ]);
    for (final (name, room) in [
      ('gap', gaps), ('test', rooms.testRoom()), ('late', rooms.lateRoom()),
      ('fulllate', rooms.fullLateRoom()), ('full', rooms.fullRoom()),
    ]) {
      for (final world in [1, 2, 5, 8, 12]) {
        scene.restart();
        final sim = rooms.start(room);
        for (final step in [30, 240, 420, 640]) {
          while (sim.state.step < step && sim.state.phase == RunPhase.playing) {
            scene.afterStep(sim.state, sim.step());
          }
          scene.draw(InWorld(world, sim.state), 1);
          await tester.pump(const Duration(milliseconds: 16));
          await tester.pump(const Duration(milliseconds: 16));
          await tester.runAsync(() async {
            final b = key.currentContext!.findRenderObject()!
                as RenderRepaintBoundary;
            final png = await (await b.toImage(pixelRatio: 1.5)).toByteData(
              format: ui.ImageByteFormat.png,
            );
            File('$_pictures/${name}_w${world}_$step.png')
                .writeAsBytesSync(png!.buffer.asUint8List());
          });
        }
      }
    }
  });
}
