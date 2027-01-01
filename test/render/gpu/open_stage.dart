import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smashwell/render/flame3d/scene_part.dart';
import 'package:smashwell/render/open_world/colour_maths.dart';
import 'package:smashwell/render/open_world/kit_library.dart';
import 'package:smashwell/render/open_world/route.dart';
import 'package:smashwell/render/well/well_models.dart';
import 'package:smashwell/render/well/well_scene.dart';
import 'package:smashwell_core/smashwell_core.dart';

import '../open_world/kits.dart';
import '../well/fake_sim.dart';
import '../well/obstacle_room.dart';
import '../well/watched_renderer.dart';
import 'harness.dart';

const _pictures = String.fromEnvironment('PICTURES');

/// The well on a small phone screen, with worlds that are open.
class OpenStage {
  OpenStage(this.tester, Set<int> open) : source = BorrowedKits(open);

  /// The game with turned worlds.
  OpenStage.turned(this.tester, {bool all = false})
    : source = all ? BorrowedKits.allTurned() : BorrowedKits.ofGame();

  final WidgetTester tester;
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

  /// Makes pictures as large as those of a phone, to look at them.
  static const bool large = _pictures != '';

  /// Pixels of the picture for each of the 360 across the screen.
  int density = 1;

  static const width = 360;
  static const height = 780;

  Future<void> open() async {
    tester.view
      ..physicalSize = Size(width.toDouble(), height.toDouble())
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.runAsync(() async {
      models = await WellModels.load(renderer, withBreaks: kits.hasTurned);
      scene = WellScene(renderer, models, balance, kits: kits)
        ..draw(FakeState(), 0);
    });
    await tester.pumpWidget(
      RepaintBoundary(key: _key, child: renderer.buildView()),
    );
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
  }

  /// Draws [state] once all kits that it needs are there.
  Future<ByteData> draw(GameState state, [String? name]) async {
    // Reading begins in the draw, and must not wait for the clock of the test.
    await tester.runAsync(() async {
      scene.draw(state, 1);
      await settle();
      // The game has begun to load rooms before, so nothing was too late.
      kits.forgetFailures();
    });
    final place = (world: state.world, room: state.room);
    if (!kits.isReady(place.idIn(scene.seed))) fail('No kit for $place');
    scene.draw(state, 1);
    return await picture(name);
  }

  /// Waits until every kit that was asked for is on the GPU. Not in the time of
  /// the test.
  Future<void> settle() async {
    await kits.allSettled();
    for (var i = 0; i < 40; i++) {
      kits.uploadOne(renderer);
    }
  }

  Future<ByteData> picture([String? name]) async {
    await tester.pump(const Duration(milliseconds: 16));
    await tester.pump(const Duration(milliseconds: 16));
    final data = await tester.runAsync(() async {
      final boundary =
          _key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      if (large && name != null) {
        final large = await boundary.toImage(pixelRatio: 3);
        final png = await large.toByteData(format: ui.ImageByteFormat.png);
        File('$_pictures/$name.png')
            .writeAsBytesSync(png!.buffer.asUint8List());
      }
      final image = await boundary.toImage(pixelRatio: density.toDouble());
      return await image.toByteData();
    });
    return data!;
  }

  /// Large pictures need a view with as many pixels as a phone.
  void showLarge() => tester.view
    ..physicalSize = const Size(width * 3.0, height * 3.0)
    ..devicePixelRatio = 3;

  /// From now on [draw] gives what a phone 1080 pixels wide shows. The app
  /// draws at the full size of the screen: nothing sets `renderScale`.
  void lookClosely() {
    showLarge();
    density = 3;
  }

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

  /// Three panes break in this step, with more shards and glints than fit.
  /// With [exploding], by four balls that explode, one of them at each pane.
  void breakThree(FakeState state, {bool exploding = false}) {
    final panes = [
      for (var i = 0; i < 3; i++)
        FakePane(id: 1 + i, depth: state.cameraDepth + 5 + i, pattern: 3),
    ];
    state.panes.addAll(panes);
    scene.afterStep(state, [
      if (exploding)
        for (var i = 0; i < 4; i++)
          BallExploded(x: i / 2, depth: panes[i % 3].depth, z: 0),
      for (final pane in panes)
        PaneBroken(
          paneId: pane.id,
          type: pane.type,
          cause: BreakCause.ball,
          releasedShards: [for (var shard = 0; shard < 20; shard++) shard],
          x: 0,
          depth: pane.depth,
          z: 0,
        ),
    ]);
    for (final pane in panes) {
      pane.released.addAll([for (var shard = 0; shard < 20; shard++) shard]);
    }
  }

  /// Milliseconds for each frame of what the scene shows now. The test draws
  /// with the processor, so only two times of one computer can be compared.
  Future<double> frameTime(GameState state, {int frames = 4}) async {
    final clock = Stopwatch();
    for (var i = 0; i <= frames; i++) {
      // The first one is not counted.
      if (i == 1) clock.start();
      scene.draw(state, 1);
      await tester.pump(const Duration(milliseconds: 16));
      await tester.runAsync(() async {
        final boundary =
            _key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final frame = await boundary.toImage(pixelRatio: 3);
        // Waits until it is drawn.
        await frame.toByteData();
        frame.dispose();
      });
    }
    return clock.elapsedMicroseconds / 1000 / frames;
  }

  /// Eight gems break in two steps, with more pieces than fit. Then the pieces
  /// fly for [steps], because only then they are see-through. All are of one
  /// [kind], or of all three.
  void breakGems(FakeState state, {int steps = 12, GemKind? kind}) {
    for (final first in [0, 4]) {
      scene.afterStep(state, [
        for (var i = first; i < first + 4; i++)
          GemBroken(
            gemId: 100 + i,
            kind: kind ?? GemKind.values[i % 3],
            ballsGained: 1,
            ballsLeft: 30,
            streak: 1,
            x: 1.5 * math.cos(i * math.pi / 4),
            depth: state.cameraDepth + 5 + i,
            z: 1.5 * math.sin(i * math.pi / 4),
          ),
      ]);
    }
    for (var i = 0; i < steps; i++) {
      scene.afterStep(state, const []);
    }
  }

  /// How far the pixels that differ are from what is [behind] them, on average.
  /// Looks only near a gem, ball or power-up [down] metres below, or at the
  /// [rim] of a pane there. With several things in the picture, [x], [z] and
  /// [within] say which one, in metres.
  double contrast(
    ByteData behind,
    ByteData image,
    double down, {
    bool rim = false,
    double x = 0,
    double z = 0,
    double within = 2.3,
  }) {
    final scale = scaleAt(down) * density;
    final (across, along) = (width * density, height * density);
    var sum = 0.0;
    var count = 0;
    Color colour(List<int> p) => Color.fromARGB(255, p[0], p[1], p[2]);
    // Only the square around the pane or thing, as far as it is on screen.
    final reach = ((rim ? 3.1 : within) * scale).ceil();
    final (middleX, middleY) = (
      (across / 2 + x * scale).floor(),
      (along / 2 + z * scale).floor(),
    );
    for (
      var py = math.max(0, middleY - reach);
      py < math.min(along, middleY + reach);
      py++
    ) {
      for (
        var px = math.max(0, middleX - reach);
        px < math.min(across, middleX + reach);
        px++
      ) {
        final (dx, dy) = (
          (px - (across - 1) / 2) / scale - x,
          (py - (along - 1) / 2) / scale - z,
        );
        final away = math.sqrt(dx * dx + dy * dy);
        // The bright band is at most 0.06 m wide, but never under a pixel.
        final inside = rim
            ? (away - 2.97).abs() < math.max(0.03, 0.6 / scale)
            : away < within;
        if (!inside) continue;
        final p = pixel(behind, px, py, across);
        final q = pixel(image, px, py, across);
        if (!rim &&
            (p[0] - q[0]).abs() < 6 &&
            (p[1] - q[1]).abs() < 6 &&
            (p[2] - q[2]).abs() < 6) {
          continue;
        }
        sum += colourDistance(colour(p), colour(q));
        count++;
      }
    }
    expect(count, greaterThan(0));
    return sum / count;
  }

  /// Pixels for a metre this far down.
  double scaleAt(double down) =>
      height /
      2 /
      math.tan(balance.physics.verticalFovDegrees * math.pi / 360) /
      down;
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

/// As much as the pools hold, and more than any room has: 12 whole panes with
/// an opening and 4 broken ones, 20 gems, 4 power-ups and 24 balls.
void fillAll(FakeState state) {
  final camera = state.cameraDepth;
  for (var i = 0; i < 16; i++) {
    final pane = FakePane(
      id: 10 + i,
      depth: camera + 4 + 3.5 * i,
      type: PaneType.gap,
      pattern: 1 + i % 3,
    );
    if (i % 4 == 3) pane.released.add(0);
    state.panes.add(pane);
  }
  for (var i = 0; i < 20; i++) {
    state.gems.add(
      FakeGem(
        id: i,
        depth: camera + 3 + 2.5 * i,
        x: 1.8 * math.cos(i * 2),
        z: 1.8 * math.sin(i * 2),
        kind: GemKind.values[i % 3],
      ),
    );
  }
  for (var i = 0; i < 4; i++) {
    state.powerUps.add(
      FakePowerUp(
        id: i,
        depth: camera + 7 + 9 * i,
        kind: PowerUpKind.values[i % 3],
      ),
    );
  }
  for (final (i, ball) in state.balls.cast<FakeBall>().indexed) {
    final (x, z) = (1.4 * math.cos(i * 1.7), 2.2 * math.sin(i * 1.7));
    final depth = camera + 3 + 1.6 * i;
    ball
      ..active = true
      ..id = i
      ..x = x
      ..previousX = x
      ..z = z
      ..previousZ = z
      ..depth = depth
      ..previousDepth = depth;
  }
}
