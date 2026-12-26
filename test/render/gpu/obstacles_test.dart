// Draws the obstacles of worlds 3 to 6 with the real rules and reads the pixels
// back: each must be seen where the rules have it, at the time they have it.
//
// To look at the pictures as well, add --dart-define=PICTURES=<folder>.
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

import '../well/obstacle_room.dart';
import '../well/watched_renderer.dart';
import 'harness.dart';
import 'in_world.dart';

const _pictures = String.fromEnvironment('PICTURES');
const _width = 360;
const _height = 780;

/// The pixels that some parts of the picture change.
class _Mask {
  _Mask(this._with, this._without);

  final ByteData _with;
  final ByteData _without;

  bool at(double x, double y) {
    final (i, j) = (x.round(), y.round());
    if (i < 0 || j < 0 || i >= _width || j >= _height) return false;
    final p = pixel(_with, i, j, _width);
    final q = pixel(_without, i, j, _width);
    return [for (var c = 0; c < 3; c++) (p[c] - q[c]).abs()].reduce(math.max) >
        6;
  }

  /// The first and the last changed pixel in row [y] between two columns.
  (int, int)? inRow(int y, int from, int to) {
    int? first;
    var last = 0;
    for (var x = from; x <= to; x++) {
      if (!at(x.toDouble(), y.toDouble())) continue;
      first ??= x;
      last = x;
    }
    return first == null ? null : (first, last);
  }

  int get count {
    var sum = 0;
    for (var y = 0; y < _height; y++) {
      for (var x = 0; x < _width; x++) {
        if (at(x.toDouble(), y.toDouble())) sum++;
      }
    }
    return sum;
  }
}

class _Stage {
  _Stage(this._tester);

  final WidgetTester _tester;
  final GlobalKey _key = GlobalKey();
  final WatchedRenderer renderer = WatchedRenderer();
  final Balance balance = Balance.parse(
    File('assets/config/balance.json').readAsStringSync(),
  );
  late final ObstacleRooms rooms = ObstacleRooms(balance);
  late final WellModels models;
  late final WellScene scene;
  late GameSim sim = rooms.start(rooms.testRoom());

  Future<void> open() async {
    _tester.view
      ..physicalSize = Size(_width.toDouble(), _height.toDouble())
      ..devicePixelRatio = 1;
    addTearDown(_tester.view.reset);
    await _tester.runAsync(() async {
      models = await WellModels.load(renderer);
      scene = WellScene(
        renderer,
        models,
        balance,
        // Always the walled well, also in a world that has its own kit.
        kits: KitLibrary(AssetKits(const {})),
      )..draw(sim.state, 0);
    });
    await _tester.pumpWidget(
      RepaintBoundary(key: _key, child: renderer.buildView()),
    );
    await _tester.runAsync(() => Future<void>.delayed(Duration.zero));
  }

  /// Starts a room of [world] with only these in it.
  void play(
    int world, {
    List<PanePlacement> panes = const [],
    List<DoorPlacement> doors = const [],
    List<RodsPlacement> rods = const [],
  }) {
    scene.restart();
    sim = rooms.start(
      RoomPlan(
        world: world,
        depth: 120,
        speed: 5.8,
        panes: panes,
        doors: doors,
        rods: rods,
      ),
    );
  }

  void step() {
    final events = sim.step();
    scene.afterStep(sim.state, events);
  }

  void playTo(int number) {
    while (sim.state.step < number) {
      step();
    }
  }

  void playUntil(bool Function() done) {
    for (var i = 0; !done(); i++) {
      if (i > 3000) fail('it never happened');
      step();
    }
  }

  Future<ByteData> draw([String? name]) {
    scene.draw(sim.state, 1);
    return picture(name);
  }

  Future<ByteData> picture([String? name]) async {
    await _tester.pump(const Duration(milliseconds: 16));
    await _tester.pump(const Duration(milliseconds: 16));
    final data = await _tester.runAsync(() async {
      final boundary =
          _key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage();
      if (_pictures != '' && name != null) {
        final png = await image.toByteData(format: ui.ImageByteFormat.png);
        File('$_pictures/$name.png')
            .writeAsBytesSync(png!.buffer.asUint8List());
      }
      return await image.toByteData();
    });
    return data!;
  }

  /// What [parts] change in the picture as things are placed now.
  Future<_Mask> maskOf(Iterable<PlacedPart> parts) async {
    final all = await picture();
    final shown = parts.where((part) => part.visible).toList();
    expect(shown, isNotEmpty);
    for (final part in shown) {
      part.visible = false;
    }
    final without = await picture();
    for (final part in shown) {
      part.visible = true;
    }
    return _Mask(all, without);
  }

  /// Pixels for a metre at [depth].
  double scaleAt(double depth) =>
      _height /
      2 /
      math.tan(balance.physics.verticalFovDegrees * math.pi / 360) /
      (depth - sim.state.cameraDepth);

  ({double x, double y}) spot(double x, double depth, double z) => (
    x: (_width - 1) / 2 + x * scaleAt(depth),
    y: (_height - 1) / 2 + z * scaleAt(depth),
  );

  List<SlotPart> get rings => [
    for (final slot in renderer.slots)
      if (slot.visible && slot.name == 'ring') slot,
  ];
}

void main() {
  if (!setUpGpuTests('obstacles')) return;

  void stageTest(String name, Future<void> Function(_Stage stage) body) =>
      testWidgets(name, (tester) async {
        final stage = _Stage(tester);
        await stage.open();
        await body(stage);
      });

  stageTest('the opening of a rotating pane is seen where it is', (
    stage,
  ) async {
    stage.play(3, panes: [stage.rooms.rotating(20, direction: 0.5)]);
    final reach = stage.balance.rotatingDistance * 3;
    final size = stage.balance.rotatingSize * 3;
    for (final step in [10, 40, 75, 110]) {
      stage.playTo(step);
      await stage.draw('rotating_$step');
      final pane = stage.sim.state.panes.first;
      final angle = 0.5 + step / 150 * 2 * math.pi;
      final x = pane.x + reach * math.cos(angle);
      final z = pane.z + reach * math.sin(angle);
      // Half a turn after the start the opening is on the axis.
      if (step == 75) expect(math.sqrt(x * x + z * z), lessThan(1e-6));
      final ring = await stage.maskOf(stage.rings);
      final glass = await stage.maskOf(
        stage.renderer.showing(stage.models.pane(PaneType.rotating)),
      );
      for (var i = 0; i < 12; i++) {
        final (cos, sin) = (
          math.cos(i * math.pi / 6),
          math.sin(i * math.pi / 6),
        );
        ({double x, double y}) out(double metres, double depth) =>
            stage.spot(x + metres * cos, depth, z + metres * sin);
        // The ring is only 0.05 m wide, about a pixel here.
        final line = out(size + 0.025, 19.95);
        final near = [
          for (final dx in [-1.0, 0.0, 1.0])
            for (final dy in [-1.0, 0.0, 1.0])
              ring.at(line.x + dx, line.y + dy),
        ];
        expect(near, contains(true), reason: 'step $step, ring $i');
        final inside = out(size - 0.2, 20);
        expect(ring.at(inside.x, inside.y), isFalse);
        expect(glass.at(inside.x, inside.y), isFalse, reason: 'step $step, $i');
      }
      // Glass is at the far side of the pane, up to its rim.
      final far = stage.spot(
        pane.x - 2.9 * math.cos(angle),
        20,
        pane.z - 2.9 * math.sin(angle),
      );
      final onAxis = math.sqrt(
        math.pow(pane.x - 2.9 * math.cos(angle), 2) +
            math.pow(pane.z - 2.9 * math.sin(angle), 2),
      );
      // The wall hides what is further out.
      if (onAxis < 2.95) expect(glass.at(far.x, far.y), isTrue);
    }
  });

  stageTest('thick glass has a second line until it is cracked', (stage) async {
    stage.play(5, panes: [ObstacleRooms.thick(18)]);
    for (final (step, name) in [(1, 'thick_far'), (60, 'thick_whole')]) {
      stage.playTo(step);
      await stage.draw(name);
      final line = await stage.maskOf(stage.rings);
      for (var i = 0; i < 12; i++) {
        final angle = i * math.pi / 6;
        ({double x, double y}) at(double metres) => stage.spot(
          metres * math.cos(angle),
          17.9,
          metres * math.sin(angle),
        );
        final on = at(2.585);
        expect(line.at(on.x, on.y), isTrue, reason: '$name at $i');
        for (final beside in [2.2, 2.85]) {
          final off = at(beside);
          expect(line.at(off.x, off.y), isFalse, reason: '$name at $i');
        }
      }
    }
    // White, so that it cannot be missed.
    final image = await stage.draw();
    final top = stage.spot(0, 17.9, -2.585);
    expect(
      pixel(image, top.x.round(), top.y.round(), _width).take(3),
      everyElement(greaterThan(215)),
    );

    final pane = stage.sim.state.panes.single;
    throwAt(stage.sim, 0.4, 18, 0.4);
    stage.playUntil(() => pane.hitsLeft == 1);
    stage.playTo(stage.sim.state.step + 15);
    await stage.draw('thick_cracked');
    expect(stage.rings, isEmpty);
    expect(stage.renderer.inPlace, isNotEmpty);
    throwAt(stage.sim, 0.4, 18, 0.4);
    stage.playUntil(() => !pane.isWhole);
    stage.playTo(stage.sim.state.step + 12);
    await stage.draw('thick_broken');
  });

  stageTest('a door opens as wide as the rules say, from the hit on', (
    stage,
  ) async {
    stage
      ..play(4, doors: [ObstacleRooms.door(22, x: 1.2)])
      ..playTo(20);
    await stage.draw('door_closed');
    final halves = stage.renderer.showing(stage.models.obstacles.door);
    var mask = await stage.maskOf(halves);
    // Steel from rim to rim, also over the seam.
    final across = 1.2 * stage.scaleAt(14);
    final reach = (2.9 * stage.scaleAt(22)).floor();
    for (var x = 180 - reach; x < 180 + reach; x++) {
      expect(mask.at(x.toDouble(), _height / 2 - 6), isTrue, reason: 'at $x');
    }
    final button = await stage.maskOf(
      stage.renderer.showing(stage.models.obstacles.button),
    );
    final middle = stage.spot(1.2, 14, 1.5);
    final row = button.inRow(middle.y.round(), 0, _width - 1)!;
    expect((row.$1 + row.$2) / 2, closeTo(middle.x, 1.5));
    expect(row.$2 - row.$1, closeTo(across, 3));

    throwAt(stage.sim, 1.2, 14, 1.5);
    stage.playUntil(() => stage.sim.state.doors.single.isButtonBroken);
    final hit = stage.sim.state.step;
    for (final after in [1, 20, 60, 90]) {
      stage.playTo(hit + after);
      await stage.draw('door_open_+$after');
      expect(
        stage.renderer.showing(stage.models.obstacles.button),
        isEmpty,
        reason: 'the button is gone',
      );
      mask = await stage.maskOf(
        stage.renderer.showing(stage.models.obstacles.door),
      );
      // 0.6 m each in the first second. The edge towards the camera is 0.1 m
      // higher than the middle of the door.
      final slide = 0.6 * after / 60;
      const y = _height ~/ 2 - 6;
      final right = mask.inRow(y, 180, _width - 1)!.$1;
      final left = mask.inRow(y, 0, 179)!.$2;
      final wide = 2 * slide * stage.scaleAt(21.95);
      expect(right - left - 1, closeTo(wide, 2.5), reason: '$after steps on');
      expect((right + left) / 2, closeTo(179.5, 1.5));
    }
  });

  stageTest('rods are seen where they are while they swing', (stage) async {
    stage
      ..play(6, rods: const [RodsPlacement(depth: 18, turn: 0.4)])
      ..playTo(10);

    /// Whether the pixels of a rod turned by [swing] are there, along its whole
    /// length, as a share of the places that are on the screen.
    double seen(_Mask mask, double swing) {
      var found = 0;
      var count = 0;
      for (var rod = 0; rod < 3; rod++) {
        final direction = 0.4 + rod * 2 * math.pi / 3;
        for (var along = 0.2; along <= 2.5; along += 0.1) {
          final at = stage.spot(
            3 * math.cos(direction) - along * math.cos(direction + swing),
            18,
            3 * math.sin(direction) - along * math.sin(direction + swing),
          );
          if (at.x < 1 || at.x > _width - 2) continue;
          count++;
          if (mask.at(at.x, at.y)) found++;
        }
      }
      expect(count, greaterThan(25));
      return found / count;
    }

    await stage.draw('rods_still');
    List<SlotPart> rods() =>
        stage.renderer.showing(stage.models.obstacles.rods);
    var mask = await stage.maskOf(rods());
    expect(seen(mask, 0), 1);
    final free = stage.spot(0.2, 18, 0);
    expect(mask.at(free.x, free.y), isFalse, reason: 'free around the axis');

    throwAt(stage.sim, 1.6, 18, 0.68);
    stage.playUntil(() => stage.sim.state.rods.single.hitsLeft == 1);
    final hit = stage.sim.state.step;
    for (final after in [8, 30, 75]) {
      stage.playTo(hit + after);
      await stage.draw('rods_swing_+$after');
      mask = await stage.maskOf(rods());
      final swing = math.pi / 3 * math.sin(math.pi * after / 150);
      expect(seen(mask, swing), greaterThan(0.97), reason: '+$after');
      // The check can tell: as they hung, and 6 steps earlier or later.
      expect(seen(mask, 0), lessThan(0.75), reason: '+$after');
      if (after == 30) {
        for (final other in [24, 36]) {
          final wrong = math.pi / 3 * math.sin(math.pi * other / 150);
          expect(seen(mask, wrong), lessThan(0.97), reason: '$other');
        }
      }
    }
  });

  stageTest('metal that breaks falls and clears the view', (stage) async {
    // Broken by balls, from still.
    stage
      ..play(6, rods: const [RodsPlacement(depth: 14, turn: 0.4)])
      ..playTo(20);
    throwAt(stage.sim, 1.6, 14, 0.68);
    stage.playTo(28);
    throwAt(stage.sim, 1.6, 14, 0.68);
    stage.playUntil(() => stage.sim.state.rods.single.isBroken);
    var first = stage.sim.state.step;
    for (final after in [0, 15, 30, 92]) {
      stage.playTo(first + after);
      await stage.draw('rods_broken_+$after');
      expect(
        stage.renderer.showing(stage.models.obstacles.rods),
        after == 92 ? isEmpty : isNotEmpty,
      );
    }

    // Burst through by the camera.
    stage
      ..play(4, doors: [ObstacleRooms.door(10, x: 1.6, z: 0)])
      ..playUntil(() => stage.sim.state.doors.isNotEmpty);
    await stage.draw('door_before_crash');
    stage.playUntil(() => stage.sim.state.doors.single.slide > 0);
    first = stage.sim.state.step;
    for (final after in [0, 6, 12, 24, 45]) {
      stage.playTo(first + after);
      await stage.draw('door_crash_+$after');
      if (after != 24) continue;
      final mask = await stage.maskOf(
        stage.renderer.showing(stage.models.obstacles.door),
      );
      for (var x = 90; x < 270; x++) {
        expect(mask.at(x.toDouble(), _height / 2), isFalse, reason: 'at $x');
      }
    }
  });

  stageTest('a second picture without a step is the same', (stage) async {
    stage.sim = stage.rooms.start(stage.rooms.testRoom());
    stage.scene.restart();
    stage.playTo(150);
    final first = await stage.draw();
    stage.renderer.paused = true;
    await stage._tester.pump(const Duration(seconds: 2));
    stage.renderer.paused = false;
    expect(
      (await stage.draw()).buffer.asUint8List(),
      first.buffer.asUint8List(),
    );
  });

  if (_pictures != '') {
    stageTest('pictures of the test room in worlds 3 to 6', (stage) async {
      for (final world in [3, 4, 5, 6]) {
        stage.scene.restart();
        stage.sim = stage.rooms.start(stage.rooms.testRoom());
        for (final step in [30, 120, 340]) {
          stage.playTo(step);
          stage.scene.draw(InWorld(world, stage.sim.state), 1);
          await stage.picture('room_w0${world}_$step');
        }
      }
    });
  }

  for (final (what, broken) in [('whole', false), ('broken', true)]) {
    stageTest('the fullest room is inside the limits, $what', (stage) async {
      stage.scene.restart();
      stage.sim = stage.rooms.start(stage.rooms.fullRoom());
      var calls = 0;
      var triangles = 0;
      final random = SeededRandom(4);
      // A careless player runs out of balls before the end of it.
      while (stage.sim.state.phase == RunPhase.playing &&
          stage.sim.state.cameraDepth < 45) {
        stage.step();
        final state = stage.sim.state;
        // Many throws at all that is ahead, or none.
        if (broken && state.step % 9 == 0) {
          throwAt(
            stage.sim,
            random.nextDouble() * 4 - 2,
            state.cameraDepth + 8,
            random.nextDouble() * 4 - 2,
          );
        }
        if (state.step > 1 && state.step % 6 != 0) continue;
        stage.scene.draw(state, 1);
        await stage._tester.pump(const Duration(milliseconds: 16));
        calls = math.max(calls, stage.renderer.stats.drawCalls);
        triangles = math.max(triangles, stage.renderer.stats.triangles);
        if (state.step == 1 || state.step == 150) {
          await stage.picture('full_${what}_${state.step}');
        }
      }
      debugPrint(
        'fullest room, $what: at most $calls draw calls, $triangles triangles',
      );
      expect(calls, inInclusiveRange(50, 200));
      expect(triangles, inInclusiveRange(30000, 60000));
    });
  }
}
