// Draws the obstacles of worlds 7 to 12 with the real rules and reads the
// pixels back: each must be seen where the rules have it, at the time they have
// it.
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
import 'package:smashwell/render/well/obstacle_looks.dart';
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

/// The most that one colour of a pixel differs between two pictures.
int _change(ByteData a, ByteData b, int x, int y) {
  final p = pixel(a, x, y, _width);
  final q = pixel(b, x, y, _width);
  return [for (var c = 0; c < 3; c++) (p[c] - q[c]).abs()].reduce(math.max);
}

/// Red, green and blue together.
int _light(ByteData image, ({double x, double y}) at) =>
    pixel(image, at.x.round(), at.y.round(), _width).take(3).fold(0, _sum);

int _sum(int a, int b) => a + b;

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
  late GameSim sim = rooms.start(rooms.lateRoom());

  GameState get state => sim.state;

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
      )..draw(state, 0);
    });
    await _tester.pumpWidget(
      RepaintBoundary(key: _key, child: renderer.buildView()),
    );
    await _tester.runAsync(() => Future<void>.delayed(Duration.zero));
  }

  void start(RoomPlan room) {
    scene.restart();
    sim = rooms.start(room);
  }

  /// Starts a room of [world] with only these in it.
  void play(
    int world, {
    List<PanePlacement> panes = const [],
    List<GemPlacement> gems = const [],
    List<WindPlacement> winds = const [],
  }) => start(
    RoomPlan(
      world: world,
      depth: 120,
      speed: 7.8,
      panes: panes,
      gems: gems,
      winds: winds,
    ),
  );

  void step() => scene.afterStep(state, sim.step());

  void playTo(int number) {
    while (state.step < number) {
      step();
    }
  }

  void playUntil(bool Function() done) {
    for (var i = 0; !done(); i++) {
      if (i > 3000) fail('it never happened');
      step();
    }
  }

  Future<ByteData> draw([String? name, double alpha = 1]) {
    scene.draw(state, alpha);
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

  /// The picture as things are placed now, but without [parts].
  Future<ByteData> without(Iterable<PlacedPart> parts) async {
    final shown = parts.where((part) => part.visible).toList();
    expect(shown, isNotEmpty);
    for (final part in shown) {
      part.visible = false;
    }
    final image = await picture();
    for (final part in shown) {
      part.visible = true;
    }
    return image;
  }

  /// Pixels for a metre at [depth].
  double scaleAt(double depth) =>
      _height /
      2 /
      math.tan(balance.physics.verticalFovDegrees * math.pi / 360) /
      (depth - state.cameraDepth);

  ({double x, double y}) spot(double x, double depth, double z) => (
    x: (_width - 1) / 2 + x * scaleAt(depth),
    y: (_height - 1) / 2 + z * scaleAt(depth),
  );

  static bool isOnScreen(({double x, double y}) at) =>
      at.x > 2 && at.y > 2 && at.x < _width - 3 && at.y < _height - 3;

  List<PlacedPart> named(String start) => [
    for (final part in [...renderer.slots, ...renderer.batched])
      if (part.visible && part.name.startsWith(start)) part,
  ];
}

void main() {
  if (!setUpGpuTests('late obstacles')) return;

  void stageTest(String name, Future<void> Function(_Stage stage) body) =>
      testWidgets(name, (tester) async {
        final stage = _Stage(tester);
        await stage.open();
        await body(stage);
      });

  /// The most that anything below [hiding] changes the picture, away from the
  /// rim of the pane at [depth].
  Future<int> seenThrough(_Stage stage, PaneType hiding, double depth) async {
    final all = await stage.draw();
    final below = await stage.without([
      for (final part in [...stage.renderer.slots, ...stage.renderer.batched])
        if (part.visible &&
            placeOf(part).y > depth + 1 &&
            !stage.renderer.walls(stage.models).contains(part) &&
            !stage.renderer.props(stage.models).contains(part))
          part,
    ]);
    final reach = 2.8 * stage.scaleAt(depth);
    var most = 0;
    for (var y = 0; y < _height; y++) {
      for (var x = 0; x < _width; x++) {
        final (dx, dy) = (x - _width / 2, y - _height / 2);
        if (dx * dx + dy * dy > reach * reach) continue;
        most = math.max(most, _change(all, below, x, y));
      }
    }
    return most;
  }

  stageTest('frosted glass hides what is below it from afar and close by', (
    stage,
  ) async {
    for (final (what, below) in [
      ('linked', ObstacleRooms.linked(43)),
      ('heart', [ObstacleRooms.heart(43)]),
      ('iris', [ObstacleRooms.iris(43)]),
    ]) {
      for (final type in [PaneType.flat, PaneType.frosted]) {
        stage.play(
          7,
          panes: [
            PanePlacement(type: type, depth: 30),
            ...below,
          ],
        );
        for (final step in [1, 60, 120, 180, 220]) {
          stage.playTo(step);
          await stage.draw('${type.name}_over_${what}_$step');
          final seen = await seenThrough(stage, type, 30);
          // Only the other glass can be seen through. 5 of 255 is too little to
          // make out a line.
          expect(
            seen,
            type == PaneType.frosted ? lessThan(6) : greaterThan(60),
            reason: '$what under ${type.name} glass at $step',
          );
        }
      }
    }
  });

  stageTest('an iris pane is seen open just as wide as the rules have it', (
    stage,
  ) async {
    stage.play(8, panes: [ObstacleRooms.iris(24)]);
    // Closed, opening, open and closing.
    for (final step in [40, 70, 74, 110, 151, 155]) {
      stage.playTo(step);
      final all = await stage.draw();
      final none = await stage.without(stage.named('blade_'));
      final pane = stage.state.panes.single;
      for (var i = 0; i < 16; i++) {
        // To the middle of each side of the opening, and to each corner.
        final direction = pane.angle + i * math.pi / 8;
        final toEdge = pane.opening / (i.isEven ? math.cos(math.pi / 8) : 1.0);
        bool isGlass(double metres) {
          final at = stage.spot(
            metres * math.cos(direction),
            24,
            metres * math.sin(direction),
          );
          return _change(all, none, at.x.round(), at.y.round()) > 3;
        }

        expect(isGlass(toEdge + 0.12), isTrue, reason: '$step, $i');
        if (toEdge > 0.25) {
          expect(isGlass(toEdge - 0.12), isFalse, reason: '$step, $i');
        }
      }
    }
  });

  stageTest('the lines of the Heart pane can be counted after each hit', (
    stage,
  ) async {
    stage
      ..play(12, panes: [ObstacleRooms.heart(30)])
      ..playTo(20);
    final pane = stage.state.panes.single;
    for (var left = 4; left > 0; left--) {
      final image = await stage.draw();
      for (var line = 0; line < 3; line++) {
        // Between two cracks, somewhere on its way round.
        final reach = 3 - 0.45 * (line + 1) + 0.035;
        var bright = 0;
        for (var i = 0; i < 48; i++) {
          final (cos, sin) = (
            math.cos(i * math.pi / 24),
            math.sin(i * math.pi / 24),
          );
          int lightAt(double metres) =>
              _light(image, stage.spot(metres * cos, 29.86, metres * sin));
          if (lightAt(reach) > lightAt(reach - 0.2) + 60) bright++;
        }
        expect(
          bright,
          line < left - 1 ? greaterThan(28) : lessThan(20),
          reason: '$left hits left, line $line',
        );
      }
      throwAt(stage.sim, 0.2 * left, 30, 0.5 - 0.3 * left);
      stage
        ..playUntil(() => pane.hitsLeft < left)
        ..playTo(stage.state.step + 15);
    }
    expect(stage.named('ring'), isEmpty);
  });

  stageTest('two linked panes 1 m apart are known from 24 m away', (
    stage,
  ) async {
    for (final world in [11, 12]) {
      for (final away in [24.0, 16.0, 8.0]) {
        stage
          ..play(
            world,
            panes: ObstacleRooms.linked(away + 0.1, count: 2, gap: 1),
          )
          ..playTo(1);
        final linked = await stage.draw();
        stage
          ..play(
            world,
            panes: [
              PanePlacement(type: PaneType.flat, depth: away + 0.1),
              PanePlacement(type: PaneType.flat, depth: away + 1.1),
            ],
          )
          ..playTo(1);
        final plain = await stage.draw();
        // How large the difference in each quarter of the screen is.
        final changed = List.filled(4, 0);
        for (var y = 0; y < _height; y++) {
          for (var x = 0; x < _width; x++) {
            if (_change(linked, plain, x, y) > 40) {
              changed[(x < _width / 2 ? 0 : 1) + (y < _height / 2 ? 0 : 2)]++;
            }
          }
        }
        final metre = stage.scaleAt(away + 0.1);
        expect(
          changed,
          everyElement(greaterThan(0.3 * metre * metre)),
          reason: 'world $world, $away m',
        );
        // At least as large as this many pixels at the farthest.
        expect(changed, everyElement(greaterThan(70)));
      }
    }
  });

  stageTest('the lines between linked panes are seen from above', (
    stage,
  ) async {
    for (final world in [8, 11, 24]) {
      stage
        ..play(world, panes: ObstacleRooms.linked(14, gap: 4))
        ..playTo(10);
      final image = await stage.draw();
      final wanted = ObstacleLooks.openingRing(world: world, room: 1).color;
      final none = await stage.without(stage.named('line'));
      expect(stage.named('arcs'), hasLength(3));
      var seen = 0;
      for (final degrees in [60, 120, 240, 300]) {
        final direction = degrees * math.pi / 180;
        // Where no mark is in front of the line or behind it. Above the second
        // pane only one pane is in front of it.
        for (final depth in [15.6, 16.2, 16.8, 20.0, 20.6]) {
          final at = stage.spot(
            2.8 * math.cos(direction),
            depth,
            2.8 * math.sin(direction),
          );
          expect(_Stage.isOnScreen(at), isTrue);
          if (_change(image, none, at.x.round(), at.y.round()) > 25) seen++;
          if (depth != 16.2) continue;
          final p = pixel(image, at.x.round(), at.y.round(), _width);
          // Under a quarter of pale glass.
          final paler = [
            for (final c in [wanted.r, wanted.g, wanted.b]) c * 0.7 + 0.25,
          ];
          for (var c = 0; c < 3; c++) {
            expect(p[c] / 255, closeTo(paler[c], 0.17), reason: '$degrees');
          }
        }
      }
      expect(seen, greaterThan(17), reason: 'world $world');
    }
  });

  stageTest('dust is seen in every world, below glass too', (stage) async {
    for (final world in [7, 8, 9, 10, 11, 12]) {
      stage
        ..play(
          world,
          panes: [const PanePlacement(type: PaneType.flat, depth: 8)],
          winds: const [WindPlacement(depth: 12, height: 14, turn: 1)],
        )
        ..playTo(5);
      final image = await stage.draw();
      final none = await stage.without([
        for (final part in stage.renderer.batched)
          if (part.name == 'spark') part,
      ]);
      var changed = 0;
      for (var y = 0; y < _height; y++) {
        for (var x = 0; x < _width; x++) {
          if (_change(image, none, x, y) > 12) changed++;
        }
      }
      expect(changed, greaterThan(250), reason: 'world $world');
    }
  });

  if (_pictures != '') {
    stageTest('pictures', (stage) async {
      // Frosted, whole and broken.
      stage.play(7, panes: [ObstacleRooms.frosted(22), ObstacleRooms.iris(36)]);
      for (final step in [1, 60, 110]) {
        stage.playTo(step);
        await stage.draw('frosted_$step');
      }
      throwAt(stage.sim, .3, 22, .3);
      stage.playUntil(() => !stage.state.panes.first.isWhole);
      var hit = stage.state.step;
      for (final after in [0, 12, 30]) {
        stage.playTo(hit + after);
        await stage.draw('frosted_broken_+$after');
      }
      // Iris over a whole turn.
      stage.play(8, panes: [ObstacleRooms.iris(26)]);
      for (final step in [1, 30, 66, 72, 78, 110, 146, 150, 156]) {
        stage.playTo(step);
        await stage.draw('iris_$step');
      }
      stage
        ..play(8, panes: [ObstacleRooms.iris(22)])
        ..playTo(80);
      throwAt(stage.sim, 1.3, 22, .8);
      stage.playUntil(() => !stage.state.panes.first.isWhole);
      hit = stage.state.step;
      for (final after in [0, 12, 30]) {
        stage.playTo(hit + after);
        await stage.draw('iris_broken_+$after');
      }
      // Linked.
      stage.play(11, panes: ObstacleRooms.linked(20, count: 4, gap: 1.5));
      for (final step in [1, 60, 100]) {
        stage.playTo(step);
        await stage.draw('linked_$step');
      }
      throwAt(stage.sim, .3, 20, .3);
      stage.playUntil(() => !stage.state.panes.first.isWhole);
      hit = stage.state.step;
      for (final after in [0, 6, 15, 30]) {
        stage.playTo(hit + after);
        await stage.draw('linked_broken_+$after');
      }
      for (final world in [11, 12]) {
        for (final (count, gap) in [(2, 1.0), (4, 1.5), (2, 9.0)]) {
          for (final away in [32, 24, 16, 8, 4]) {
            stage
              ..play(
                world,
                panes: ObstacleRooms.linked(away + 0.1, count: count, gap: gap),
              )
              ..playTo(1);
            await stage.draw('link_w${world}_${gap}m_at_${away}m');
          }
        }
      }
      // Heart.
      stage
        ..play(12, panes: [ObstacleRooms.heart(30)])
        ..playTo(20);
      await stage.draw('heart_4');
      for (var left = 3; left >= 0; left--) {
        throwAt(stage.sim, .2 * left, 30, .5 - .3 * left);
        stage.playUntil(() => stage.state.panes.first.hitsLeft == left);
        stage.playTo(stage.state.step + 12);
        await stage.draw('heart_$left');
      }
      // Wind and circling gems.
      stage.play(
        10,
        winds: const [WindPlacement(depth: 10, height: 14, turn: .6)],
        gems: [
          for (var i = 0; i < 3; i++)
            GemPlacement.circling(
              kind: GemKind.values[i],
              x: 1.5,
              depth: 14.0 + 6 * i,
              z: 0,
            ),
        ],
      );
      for (final step in [1, 40, 80, 120, 150]) {
        stage.playTo(step);
        await stage.draw('wind_$step');
      }
      for (final world in [7, 8, 9, 10, 11, 12]) {
        stage.start(stage.rooms.lateRoom());
        for (final step in [30, 300, 640]) {
          stage.playTo(step);
          stage.scene.draw(InWorld(world, stage.state), 1);
          await stage.picture('room_w${'$world'.padLeft(2, '0')}_$step');
        }
      }
    });
  }

  for (final (what, broken) in [('whole', false), ('broken', true)]) {
    stageTest('the fullest room is inside the limits, $what', (stage) async {
      stage.start(stage.rooms.fullLateRoom());
      var calls = 0;
      var triangles = 0;
      final random = SeededRandom(4);
      // A careless player runs out of balls before the end of it.
      while (stage.state.phase == RunPhase.playing &&
          stage.state.cameraDepth < 60) {
        stage.step();
        final state = stage.state;
        if (broken && state.step % 9 == 0) {
          throwAt(
            stage.sim,
            random.nextDouble() * 4 - 2,
            state.cameraDepth + 8,
            random.nextDouble() * 4 - 2,
          );
        }
        if (state.step > 1 && state.step % 3 != 0) continue;
        stage.scene.draw(state, 1);
        await stage._tester.pump(const Duration(milliseconds: 16));
        calls = math.max(calls, stage.renderer.stats.drawCalls);
        triangles = math.max(triangles, stage.renderer.stats.triangles);
        if (state.step == 1 || state.step == 150) {
          await stage.picture('late_full_${what}_${state.step}');
        }
      }
      debugPrint(
        'fullest late room, $what: at most $calls draw calls, '
        '$triangles triangles',
      );
      expect(calls, inInclusiveRange(50, 200));
      expect(triangles, inInclusiveRange(30000, 60000));
    });
  }
}
