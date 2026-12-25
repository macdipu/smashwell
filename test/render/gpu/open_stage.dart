import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smashwell/render/flame3d/scene_part.dart';
import 'package:smashwell/render/open_world/kit_library.dart';
import 'package:smashwell/render/well/well_models.dart';
import 'package:smashwell/render/well/well_scene.dart';
import 'package:smashwell_core/smashwell_core.dart';

import '../open_world/kits.dart';
import '../well/fake_sim.dart';
import '../well/obstacle_room.dart';
import '../well/watched_renderer.dart';
import 'harness.dart';

const _pictures = String.fromEnvironment('PICTURES');

/// Makes pictures as large as those of a phone, to look at them.
const bool _large = _pictures != '';

/// The well on a small phone screen, with worlds that are open.
class OpenStage {
  OpenStage(this._tester, Set<int> open) : source = BorrowedKits(open);

  final WidgetTester _tester;
  final BorrowedKits source;
  final GlobalKey _key = GlobalKey();
  final WatchedRenderer renderer = WatchedRenderer();
  final Balance balance = Balance.parse(
    File('assets/config/balance.json').readAsStringSync(),
  );
  late final ObstacleRooms rooms = ObstacleRooms(balance);
  late final KitLibrary kits = KitLibrary(source);
  late final WellModels models;
  late final WellScene scene;

  static const width = 360;
  static const height = 780;

  Future<void> open() async {
    _tester.view
      ..physicalSize = Size(width.toDouble(), height.toDouble())
      ..devicePixelRatio = 1;
    addTearDown(_tester.view.reset);
    await _tester.runAsync(() async {
      models = await WellModels.load(renderer);
      scene = WellScene(renderer, models, balance, kits: kits)
        ..draw(FakeState(), 0);
    });
    await _tester.pumpWidget(
      RepaintBoundary(key: _key, child: renderer.buildView()),
    );
    await _tester.runAsync(() => Future<void>.delayed(Duration.zero));
  }

  /// Draws [state] once all kits that it needs are there.
  Future<ByteData> draw(GameState state, [String? name]) async {
    // Reading begins in the draw, and must not wait for the clock of the test.
    await _tester.runAsync(() async {
      scene.draw(state, 1);
      await settle();
    });
    scene.draw(state, 1);
    return await picture(name);
  }

  /// Waits until every kit that was asked for is on the GPU. Not in the time of
  /// the test.
  Future<void> settle() async {
    for (final world in source.worlds) {
      await kits.settled(world);
    }
    for (var i = 0; i < 40; i++) {
      kits.uploadOne(renderer);
    }
  }

  Future<ByteData> picture([String? name]) async {
    await _tester.pump(const Duration(milliseconds: 16));
    await _tester.pump(const Duration(milliseconds: 16));
    final data = await _tester.runAsync(() async {
      final boundary =
          _key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      if (_large && name != null) {
        final large = await boundary.toImage(pixelRatio: 3);
        final png = await large.toByteData(format: ui.ImageByteFormat.png);
        File('$_pictures/$name.png')
            .writeAsBytesSync(png!.buffer.asUint8List());
      }
      return await (await boundary.toImage()).toByteData();
    });
    return data!;
  }

  /// Large pictures need a view with as many pixels as a phone.
  void showLarge() => _tester.view
    ..physicalSize = const Size(width * 3.0, height * 3.0)
    ..devicePixelRatio = 3;

  int get calls => renderer.stats.drawCalls;
  int get triangles => renderer.stats.triangles;

  /// The draw calls and triangles that [parts] add as things are placed now.
  Future<({int calls, int triangles})> costOf(
    Iterable<PlacedPart> parts,
  ) async {
    await picture();
    final (calls, triangles) = (this.calls, this.triangles);
    final shown = parts.where((part) => part.visible).toList();
    for (final part in shown) {
      part.visible = false;
    }
    await picture();
    final cost = (
      calls: calls - this.calls,
      triangles: triangles - this.triangles,
    );
    for (final part in shown) {
      part.visible = true;
    }
    return cost;
  }

  /// Pixels for a metre this far down.
  double scaleAt(double down) =>
      height /
      2 /
      math.tan(balance.physics.verticalFovDegrees * math.pi / 360) /
      down;

  ({double x, double y}) spot(double x, double down, double z) => (
    x: (width - 1) / 2 + x * scaleAt(down),
    y: (height - 1) / 2 + z * scaleAt(down),
  );

  static List<int> at(ByteData image, double x, double y) =>
      pixel(image, x.round(), y.round(), width);
}

/// The camera [into] metres into a room of a world, with nothing in it.
FakeState openState({
  int world = 2,
  int room = 1,
  double into = 40,
  double start = 720,
  double depth = 138,
}) => FakeState()
  ..world = world
  ..room = room
  ..roomStartDepth = start
  ..roomEndDepth = start + depth
  ..cameraDepth = start + into
  ..previousCameraDepth = start + into;
