// Draws the scripted run through the app's own view and reads the pixels back.
//
// To look at the pictures as well, add --dart-define=PICTURES=<folder>. With
// it, one more test draws the run in a light and in a dark world.
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smashwell/render/flame3d/scene_part.dart';
import 'package:smashwell/render/well/well_models.dart';
import 'package:smashwell/render/well/well_scene.dart';
import 'package:smashwell/render/well/world_look.dart';
import 'package:smashwell_core/scripted.dart';
import 'package:smashwell_core/smashwell_core.dart';

import '../well/fake_sim.dart';
import '../well/watched_renderer.dart';
import 'harness.dart';

const _pictures = String.fromEnvironment('PICTURES');
const _width = 360;
const _height = 780;

typedef _Spot = ({double x, double y});

/// The pixels that differ between two pictures.
class _Change {
  _Change(ByteData a, ByteData b) {
    for (var y = 0; y < _height; y++) {
      for (var x = 0; x < _width; x++) {
        final p = pixel(a, x, y, _width);
        final q = pixel(b, x, y, _width);
        if ([for (var c = 0; c < 3; c++) (p[c] - q[c]).abs()].reduce(math.max) <
            6) {
          continue;
        }
        count++;
        left = math.min(left, x);
        right = math.max(right, x);
        top = math.min(top, y);
        bottom = math.max(bottom, y);
      }
    }
  }

  int count = 0;
  int left = _width;
  int right = -1;
  int top = _height;
  int bottom = -1;

  _Spot get middle => (x: (left + right + 1) / 2, y: (top + bottom + 1) / 2);

  @override
  String toString() => '$count pixels, x $left to $right, y $top to $bottom';
}

/// A run on the screen, and where to find things in the picture.
class _Stage {
  _Stage(this._tester);

  final WidgetTester _tester;
  final GlobalKey _key = GlobalKey();
  final WatchedRenderer renderer = WatchedRenderer();
  final Balance balance = Balance.parse(
    File('assets/config/balance.json').readAsStringSync(),
  );
  late GameSim sim = ScriptedGameSim(balance);
  late final WellModels models;
  late final WellScene scene;

  Future<void> open() async {
    _tester.view
      ..physicalSize = Size(_width.toDouble(), _height.toDouble())
      ..devicePixelRatio = 1;
    addTearDown(_tester.view.reset);
    await _tester.runAsync(() async {
      models = await WellModels.load(renderer);
      scene = WellScene(renderer, models, balance)..draw(sim.state, 0);
    });
    await _tester.pumpWidget(
      RepaintBoundary(key: _key, child: renderer.buildView()),
    );
    await _tester.runAsync(() => Future<void>.delayed(Duration.zero));
  }

  void playTo(int step) {
    while (sim.state.step < step) {
      final events = sim.step();
      scene.afterStep(sim.state, events);
    }
  }

  /// The picture of the last step.
  Future<ByteData> draw([String? name]) {
    scene.draw(sim.state, 1);
    return picture(name);
  }

  /// The picture as things are placed now.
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

  /// What disappears from the picture without [parts].
  Future<_Change> without(Iterable<PlacedPart> parts) async {
    final all = await picture();
    final shown = [
      for (final part in parts)
        if (part.visible) part,
    ];
    for (final part in shown) {
      part.visible = false;
    }
    final change = _Change(all, await picture());
    for (final part in shown) {
      part.visible = true;
    }
    return change;
  }

  /// Pixels for a metre at [depth].
  double scaleAt(double depth) =>
      _height /
      2 /
      math.tan(balance.physics.verticalFovDegrees * math.pi / 360) /
      (depth - sim.state.cameraDepth);

  _Spot spot(double x, double depth, double z) =>
      (x: _width / 2 + x * scaleAt(depth), y: _height / 2 + z * scaleAt(depth));
}

void _expectNear(_Change change, _Spot place, double slack) {
  expect(change.count, greaterThan(0), reason: '$change');
  expect(change.middle.x, closeTo(place.x, slack), reason: '$change');
  expect(change.middle.y, closeTo(place.y, slack), reason: '$change');
}

bool _isWhite(List<int> p) => p.take(3).reduce(math.min) > 235;

typedef _Corner = ({double x, double z});

/// The outline of each shard in the file of a flat pattern.
List<List<_Corner>> _outlines(int pattern) {
  final json = jsonDecode(
    File('assets/models/glass_flat_break_0$pattern.json').readAsStringSync(),
  ) as Map<String, dynamic>;
  return [
    for (final shard in (json['shards'] as List).cast<Map<String, dynamic>>())
      [
        for (final corner in (shard['outline'] as List).cast<List<dynamic>>())
          (x: (corner[0] as num).toDouble(), z: (corner[1] as num).toDouble()),
      ],
  ];
}

/// Where a point of the shard file is in the picture.
_Spot _shardSpot(_Stage stage, PaneState pane, double x, double z) {
  final cos = math.cos(pane.angle);
  final sin = math.sin(pane.angle);
  return stage.spot(x * cos - z * sin, pane.depth, x * sin + z * cos);
}

/// The share of the middles of these shards' edges that is white, for edges
/// that are inside the pane and on the screen.
double _whiteEdges(
  _Stage stage,
  ByteData image,
  PaneState pane,
  List<List<_Corner>> shards,
  Iterable<int> ids,
) {
  var seen = 0;
  var found = 0;
  for (final id in ids) {
    final outline = shards[id];
    for (var i = 0; i < outline.length; i++) {
      final a = outline[i];
      final b = outline[(i + 1) % outline.length];
      final x = (a.x + b.x) / 2;
      final z = (a.z + b.z) / 2;
      if (math.sqrt(x * x + z * z) > 2.5) continue;
      final at = _shardSpot(stage, pane, x, z);
      final (px, py) = (at.x.round(), at.y.round());
      if (px < 2 || py < 2 || px > _width - 3 || py > _height - 3) continue;
      seen++;
      final near = [
        for (var dx = -1; dx <= 1; dx++)
          for (var dy = -1; dy <= 1; dy++)
            pixel(image, px + dx, py + dy, _width),
      ];
      if (near.any(_isWhite)) found++;
    }
  }
  expect(seen, greaterThan(8));
  return found / seen;
}

/// The same state in another world, for its colours. The script knows only
/// world 1.
class _InWorld implements GameState {
  _InWorld(this.world, this._state);

  final GameState _state;

  @override
  final int world;
  @override
  int get step => _state.step;
  @override
  RunPhase get phase => _state.phase;
  @override
  double get cameraDepth => _state.cameraDepth;
  @override
  double get previousCameraDepth => _state.previousCameraDepth;
  @override
  double get fallSpeed => _state.fallSpeed;
  @override
  int get ballCount => _state.ballCount;
  @override
  int get streak => _state.streak;
  @override
  int get streakLevel => _state.streakLevel;
  @override
  int get ballsPerThrow => _state.ballsPerThrow;
  @override
  int get room => _state.room;
  @override
  double get roomStartDepth => _state.roomStartDepth;
  @override
  double get roomEndDepth => _state.roomEndDepth;
  @override
  PowerUpKind? get heldPowerUp => _state.heldPowerUp;
  @override
  PowerUpKind? get activePowerUp => _state.activePowerUp;
  @override
  int get activePowerUpStepsLeft => _state.activePowerUpStepsLeft;
  @override
  List<BallState> get balls => _state.balls;
  @override
  List<PaneState> get panes => _state.panes;
  @override
  List<GemState> get gems => _state.gems;
  @override
  List<PowerUpState> get powerUps => _state.powerUps;
}

void main() {
  if (!setUpGpuTests('scripted run')) return;

  void stageTest(String name, Future<void> Function(_Stage stage) body) =>
      testWidgets(name, (tester) async {
        final stage = _Stage(tester);
        await stage.open();
        await body(stage);
      });

  stageTest('the shaft is in the colours of world 1', (stage) async {
    stage.playTo(60);
    final image = await stage.draw('start');
    final look = WorldLook.of(world: 1, room: 1);
    final (main, dark) = (look.wall.color, look.dark);
    for (final (x, y) in [(180, 40), (180, 740), (8, 390), (351, 390)]) {
      final p = pixel(image, x, y, _width);
      // Between the two colours of the world, by the same share in each part.
      // That share is the light, from 0.42, times how near the wall is. The
      // sides of the screen show it 9 m down, where that is 0.74.
      double share(int part, double from, double to) =>
          (p[part] / 255 - from) / (to - from);
      final red = share(0, dark.r, main.r);
      expect(red, inInclusiveRange(0.29, 1), reason: '$p');
      expect(share(1, dark.g, main.g), closeTo(red, 0.02), reason: '$p');
      expect(share(2, dark.b, main.b), closeTo(red, 0.02), reason: '$p');
    }
  });

  stageTest('an empty shaft darkens smoothly to the dark colour', (
    stage,
  ) async {
    for (final world in [1, 3]) {
      stage.sim = FakeSim()..state.world = world;
      final image = await stage.draw('empty_w0$world');
      final dark = WorldLook.of(world: world, room: 1).dark;

      /// How far a ring of the picture is from the dark colour, from 0 to 3.
      double brightness(int radius) {
        var sum = 0.0;
        for (var i = 0; i < 360; i++) {
          final angle = i * math.pi / 180;
          final p = pixel(
            image,
            (_width / 2 + radius * math.cos(angle)).round(),
            (_height / 2 + radius * math.sin(angle)).round(),
            _width,
          );
          sum += (p[0] + p[1] + p[2]) / 255 - dark.r - dark.g - dark.b;
        }
        return sum / 360;
      }

      // The wall is 9, 15, 25 and 38 m down at these distances.
      final rings = [
        for (final r in [170, 100, 60, 40]) brightness(r),
      ];
      for (var i = 1; i < rings.length; i++) {
        expect(rings[i], lessThan(rings[i - 1] * 0.85), reason: '$rings');
      }
      expect(rings.last, greaterThan(0), reason: '$rings');
      expect(brightness(5), closeTo(0, 0.02));
    }
  });

  stageTest('gems, balls and the power-up are where the state says', (
    stage,
  ) async {
    // The first gem is in front of all glass.
    stage.playTo(100);
    await stage.draw();
    final gem = stage.sim.state.gems.first;
    final gemSlot = stage.renderer
        .showing(stage.models.gem(gem.kind))
        .reduce((a, b) => placeOf(a).y < placeOf(b).y ? a : b);
    final gemPlace = stage.spot(gem.x, gem.depth, gem.z);
    final gemChange = await stage.without([gemSlot]);
    _expectNear(gemChange, gemPlace, 8);
    expect(gemChange.right - gemChange.left, inInclusiveRange(20, 80));
    final amber = pixel(
      await stage.picture(),
      gemPlace.x.round(),
      gemPlace.y.round(),
      _width,
    );
    expect(amber[0], greaterThan(130));
    expect(amber[1], inInclusiveRange(amber[2] + 40, amber[0]));
    // The light at its heart adds at most 0.4 of white.
    expect(amber[2], inInclusiveRange(40, 105));

    // Its ball is on the way.
    stage.playTo(130);
    await stage.draw('ball_and_gem');
    final ball = stage.sim.state.balls.singleWhere((b) => b.active);
    final ballChange = await stage.without(
      stage.renderer.showing(stage.models.ball),
    );
    _expectNear(ballChange, stage.spot(ball.x, ball.depth, ball.z), 3);
    expect(
      ballChange.right - ballChange.left,
      closeTo(0.3 * stage.scaleAt(ball.depth), 5),
    );

    stage.playTo(425);
    await stage.draw('power_up');
    final item = stage.sim.state.powerUps.single;
    final ring = stage.renderer.showing(stage.models.powerUp(item.kind));
    _expectNear(
      await stage.without(ring),
      stage.spot(item.x, item.depth, item.z),
      6,
    );
  });

  stageTest('a whole pane fills the shaft at its depth', (stage) async {
    stage.playTo(100);
    await stage.draw();
    final pane = stage.sim.state.panes.first;
    final whole = stage.renderer
        .showing(stage.models.pane(pane.type))
        .reduce((a, b) => placeOf(a).y < placeOf(b).y ? a : b);
    final change = await stage.without([whole]);
    _expectNear(change, (x: _width / 2, y: _height / 2), 2);
    final across = 6 * stage.scaleAt(pane.depth);
    expect(change.right - change.left, closeTo(across, 6), reason: '$change');
    expect(change.bottom - change.top, closeTo(across, 6), reason: '$change');
  });

  stageTest('cracks and broken edges follow the shard file and the angle', (
    stage,
  ) async {
    final shards = _outlines(1);
    double white(ByteData image, PaneState pane, Iterable<int> ids) =>
        _whiteEdges(stage, image, pane, shards, ids);
    final all = [for (var id = 0; id < shards.length; id++) id];
    PaneState thick() =>
        stage.sim.state.panes.firstWhere((p) => p.type == PaneType.thick);

    stage.playTo(655);
    expect(white(await stage.draw('thick_whole'), thick(), all), lessThan(0.1));
    stage.playTo(685);
    expect(thick().hitsLeft, 1);
    expect(
      white(await stage.draw('thick_cracked'), thick(), all),
      greaterThan(0.9),
    );

    // From the start again: pane 2 loses its middle and two shards more.
    stage.scene.restart();
    stage
      ..sim = ScriptedGameSim(stage.balance)
      ..playTo(340);
    final image = await stage.draw('partly_broken');
    final pane = stage.sim.state.panes.firstWhere((p) => !p.isWhole);
    final left = all.where((id) => !pane.isReleased(id));
    expect(left, hasLength(12));
    expect(white(image, pane, left), greaterThan(0.9));
    final change = await stage.without(stage.renderer.inPlace);
    expect(change.count, greaterThan(20000));
    final middle = await stage.without(
      stage.renderer.showing(stage.models.brokenPane(PaneType.flat, 1)),
    );
    expect(middle.count, greaterThan(1000), reason: 'flying shards');
    expect(middle.bottom - middle.top, lessThan(change.bottom - change.top));
  });

  for (final pattern in [1, 2, 3, 4]) {
    stageTest('flat pattern $pattern draws its own shards', (stage) async {
      const released = [0, 1, 5];
      final sim = FakeSim((state) {
        state.panes.single.released.addAll(released);
        return const [
          PaneBroken(
            paneId: 1,
            type: PaneType.flat,
            cause: BreakCause.ball,
            releasedShards: released,
            x: 0,
            depth: 9,
            z: 0,
          ),
        ];
      });
      final pane = FakePane(id: 1, depth: 9, angle: 0.8, pattern: pattern);
      sim.state.panes.add(pane);
      stage
        ..sim = sim
        ..playTo(1);
      // The released shards are still where they were in this picture.
      final image = await stage.draw('pattern_$pattern');

      for (var other = 1; other <= 4; other++) {
        final outlines = _outlines(other);
        final share = _whiteEdges(stage, image, pane, outlines, [
          for (var id = 0; id < outlines.length; id++) id,
        ]);
        expect(
          share,
          other == pattern ? greaterThan(0.95) : lessThan(0.7),
          reason: 'the edges of pattern $other',
        );
      }

      final outlines = _outlines(pattern);
      final inPlace = stage.renderer.inPlace;
      final flying = stage.renderer.showing(
        stage.models.brokenPane(PaneType.flat, pattern),
      );
      expect(flying.map((p) => int.parse(p.name.substring(6))), released);
      expect(inPlace, hasLength(outlines.length - released.length));
      for (final part in [...inPlace, ...flying]) {
        final spots = [
          for (final corner in outlines[int.parse(part.name.substring(6))])
            _shardSpot(stage, pane, corner.x, corner.z),
        ];
        final xs = spots.map((s) => s.x);
        final ys = spots.map((s) => s.y);
        final change = await stage.without([part]);
        final reason = '${part.name}: $change';
        expect(change.left, closeTo(xs.reduce(math.min), 3), reason: reason);
        expect(change.right, closeTo(xs.reduce(math.max), 3), reason: reason);
        expect(change.top, closeTo(ys.reduce(math.min), 3), reason: reason);
        expect(change.bottom, closeTo(ys.reduce(math.max), 3), reason: reason);
      }
    });
  }

  stageTest('a crash sends shards ahead of the camera', (stage) async {
    stage.playTo(1319);
    await stage.draw('before_crash');
    stage.playTo(1326);
    await stage.draw('crash');
    stage.scene.reducedMotion = true;
    stage.playTo(1335);
    await stage.draw('after_crash');
    expect(stage.scene.liveShards, greaterThanOrEqualTo(17));
    final change = await stage.without(
      stage.renderer.showing(stage.models.brokenPane(PaneType.flat, 1)),
    );
    // All over the screen.
    expect(change.count, greaterThan(_width * _height ~/ 5));
    expect(change.right - change.left, greaterThan(_width * 0.9));
    expect(change.bottom - change.top, greaterThan(_height * 0.8));
  });

  stageTest('only the gem that needs it has a white rim', (stage) async {
    final sim = FakeSim();
    sim.state.gems.addAll([
      FakeGem(id: 1, depth: 5, z: -1.2),
      FakeGem(id: 2, depth: 5, kind: GemKind.jade),
      FakeGem(id: 3, depth: 5, z: 1.2, kind: GemKind.star),
    ]);
    stage.sim = sim;

    /// White pixels around each gem.
    Future<List<int>> white(int world) async {
      sim.state.world = world;
      final image = await stage.draw('rim_w$world');
      return [
        for (final gem in sim.state.gems)
          () {
            final at = stage.spot(gem.x, gem.depth, gem.z);
            var count = 0;
            for (var y = at.y.round() - 60; y < at.y + 60; y++) {
              for (var x = at.x.round() - 60; x < at.x + 60; x++) {
                if (_isWhite(pixel(image, x, y, _width))) count++;
              }
            }
            return count;
          }(),
      ];
    }

    for (final (world, rimmed) in [
      (1, null),
      (2, 1),
      (4, 1),
      (11, 2),
      (12, 0),
    ]) {
      final counts = await white(world);
      for (var i = 0; i < 3; i++) {
        expect(
          counts[i],
          i == rimmed ? inInclusiveRange(200, 3000) : 0,
          reason: 'world $world: $counts',
        );
      }
    }
  });

  stageTest('3,000 m down it looks the same as at the top', (stage) async {
    FakeSim at(double depth) => FakeSim()
      ..state.cameraDepth = depth
      ..state.previousCameraDepth = depth
      ..state.panes.add(FakePane(id: 1, depth: depth + 9)..released.add(0))
      ..state.gems.add(FakeGem(id: 1, depth: depth + 6, x: 1));
    stage.sim = at(0);
    final top = await stage.draw();
    stage.scene.restart();
    stage.sim = at(3000);
    expect(_Change(top, await stage.draw()).count, 0);
  });

  if (_pictures != '') {
    stageTest('pictures of the run in worlds 1 and 3', (stage) async {
      for (final world in [1, 3]) {
        stage.scene.restart();
        stage.sim = ScriptedGameSim(stage.balance);
        for (final step in [60, 130, 215, 340, 425, 655, 685, 1000, 1326]) {
          stage.playTo(step);
          stage.scene.draw(_InWorld(world, stage.sim.state), 1);
          await stage.picture('run_w0${world}_$step');
        }
        // Close enough to see how each thing catches the light.
        final near = FakeSim();
        near.state
          ..world = world
          ..panes.add(FakePane(id: 1, depth: 11, pattern: 2)..released.add(0))
          ..gems.addAll([
            FakeGem(id: 1, depth: 4, x: -0.8, z: -1.4),
            FakeGem(id: 2, depth: 4, x: 0.8, z: -1.4, kind: GemKind.jade),
            FakeGem(id: 3, depth: 4, z: -2.2, kind: GemKind.star),
            FakeGem(id: 4, depth: 24, x: -1.5),
            FakeGem(id: 5, depth: 45, x: 1.5, kind: GemKind.jade),
            FakeGem(id: 6, depth: 54, x: -1.5, z: 1.5),
          ]);
        for (final (i, x, depth) in [(0, -0.4, 2.6), (1, 0.4, 3.5)]) {
          near.state.balls[i]
            ..active = true
            ..x = x
            ..previousX = x
            ..z = 0.9
            ..previousZ = 0.9
            ..depth = depth
            ..previousDepth = depth;
        }
        stage.scene.restart();
        stage.sim = near;
        await stage.draw('near_w0$world');
      }
    });
  }

  stageTest('stays inside the limits for the whole run', (stage) async {
    var calls = 0;
    var triangles = 0;
    var callsAt = 0;
    var trianglesAt = 0;
    while (stage.sim.state.phase == RunPhase.playing) {
      stage.playTo(math.min(1800, stage.sim.state.step + 5));
      stage.scene.draw(stage.sim.state, 1);
      await stage._tester.pump(const Duration(milliseconds: 16));
      final stats = stage.renderer.stats;
      if (stats.drawCalls > calls) {
        calls = stats.drawCalls;
        callsAt = stage.sim.state.step;
      }
      if (stats.triangles > triangles) {
        triangles = stats.triangles;
        trianglesAt = stage.sim.state.step;
      }
    }
    debugPrint(
      'most draw calls $calls at step $callsAt, '
      'most triangles $triangles at step $trianglesAt',
    );
    expect(calls, inInclusiveRange(30, 200));
    expect(triangles, inInclusiveRange(16000, 60000));
  });
}
