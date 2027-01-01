import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smashwell/render/open_world/kit_library.dart';
import 'package:smashwell/render/well/well_models.dart';
import 'package:smashwell/render/well/well_scene.dart';
import 'package:smashwell_core/smashwell_core.dart';

import '../../app/runs/game_levels.dart';
import '../open_world/kits.dart';
import '../well/fake_sim.dart';
import '../well/watched_renderer.dart';

/// The scene of the game in the turned world, on the screen of a phone. All
/// worlds have the land of world 1, if there is no other source.
class TurnedStage {
  TurnedStage(
    this.tester, {
    double slope = 5,
    this.size = const Size(360, 780),
    KitSource? source,
    this.arcs = true,
  }) : kits = KitLibrary(source ?? BorrowedKits.allTurned(slope: slope));

  final WidgetTester tester;
  final KitLibrary kits;
  final Size size;

  /// Whether balls fall to the land. If not, they are drawn as by the rules.
  final bool arcs;
  final GlobalKey _key = GlobalKey();
  final WatchedRenderer renderer = WatchedRenderer();
  final Balance balance = gameBalance();
  late final WellModels models;
  late final WellScene scene;

  /// Pixels for each of [size] in a picture. 3 is that of a phone.
  int density = 1;

  int get width => size.width.round() * density;
  int get height => size.height.round() * density;

  Future<void> open({int density = 1}) async {
    this.density = density;
    tester.view
      ..physicalSize = size * density.toDouble()
      ..devicePixelRatio = density.toDouble();
    addTearDown(tester.view.reset);
    await tester.runAsync(() async {
      await renderer.initialize();
      models = await WellModels.load(renderer, withBreaks: arcs);
      scene = WellScene(renderer, models, balance, kits: kits);
      final state = FakeState();
      await scene.prepare(state, limit: KitLibrary.loadLimit);
      scene.draw(state, 0);
    });
    await tester.pumpWidget(
      RepaintBoundary(key: _key, child: renderer.buildView()),
    );
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
  }

  /// What the scene shows now. Written to [file] too, if that is given.
  Future<ByteData> picture([String? file]) async {
    await tester.pump(const Duration(milliseconds: 16));
    await tester.pump(const Duration(milliseconds: 16));
    final data = await tester.runAsync(() async {
      final boundary =
          _key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: density.toDouble());
      if (file != null) {
        final png = await image.toByteData(format: ui.ImageByteFormat.png);
        File(file).writeAsBytesSync(png!.buffer.asUint8List());
      }
      final data = await image.toByteData();
      image.dispose();
      return data;
    });
    return data!;
  }

  int get calls => renderer.stats.drawCalls;
  int get triangles => renderer.stats.triangles;
}

/// Plays a run by itself: throws at the next gem or pane, twice a second.
class SelfPlayer {
  final Set<int> _thrownAt = {};

  void play(GameSim sim) {
    final state = sim.state;
    if (state.phase == RunPhase.ended || state.step % 24 != 0) return;
    final camera = state.cameraDepth;
    ({double x, double depth, double z, int id})? next;
    void offer(double x, double depth, double z, int id) {
      final down = depth - camera;
      if (down < 6 || down > 22 || _thrownAt.contains(id)) return;
      if (next == null || depth < next!.depth) {
        next = (x: x, depth: depth, z: z, id: id);
      }
    }

    for (final gem in state.gems) {
      if (!gem.isBroken) offer(gem.x, gem.depth, gem.z, gem.id);
    }
    for (final pane in state.panes) {
      if (pane.isWhole) offer(0.2, pane.depth, 0.1, 10000 + pane.id);
    }
    if (next case (:final x, :final depth, :final z, :final id)) {
      _thrownAt.add(id);
      final down = depth - camera;
      sim.throwBall(Aim(x: x / down, depth: 1, z: z / down));
    }
  }
}
