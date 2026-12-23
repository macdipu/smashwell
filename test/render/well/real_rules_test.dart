// The real rules and the real room, with real models and no GPU: what the
// player sees must be what the rules play with.
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flame_3d/core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smashwell/app/screens/room_runs.dart';
import 'package:smashwell/render/flame3d/scene_part.dart';
import 'package:smashwell/render/flame3d/well_camera.dart';
import 'package:smashwell/render/scene_space.dart';
import 'package:smashwell/render/well/frame_clock.dart';
import 'package:smashwell/render/well/well_models.dart';
import 'package:smashwell/render/well/well_scene.dart';
import 'package:smashwell_core/smashwell_core.dart';

import 'watched_renderer.dart';

/// Without a GPU, the fog has nowhere to go.
class _Renderer extends WatchedRenderer {
  /// There is no view on the screen that has a size, so a test gives a camera.
  late WellCamera Function() cameraNow;

  @override
  ({double x, double z}) slopeAt(Offset point) =>
      cameraNow().slopeAt(point.dx, point.dy);

  @override
  void setFog({
    required Color color,
    required double start,
    required double end,
  }) {}
}

const _screen = Size(393, 851);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final balance = Balance.parse(
    File('assets/config/balance.json').readAsStringSync(),
  );
  final runs = RoomRuns(balance, [
    for (final pattern in WellModels.flatPatterns)
      ShardLayout.parse(
        File('assets/models/glass_flat_break_0$pattern.json')
            .readAsStringSync(),
      ),
  ], File(RoomRuns.roomPath).readAsStringSync());

  late _Renderer renderer;
  late WellModels models;
  late WellScene scene;

  setUp(() async {
    renderer = _Renderer();
    models = await WellModels.load(renderer);
    scene = WellScene(renderer, models, balance);
  });

  /// The game's own camera, where the last picture was drawn from.
  WellCamera camera() {
    final space = SceneSpace()..follow(renderer.cameraDepth);
    return WellCamera(space)
      ..viewport.size = Vector2(_screen.width, _screen.height)
      ..tiltX = renderer.drawnTiltX
      ..tiltZ = renderer.drawnTiltZ
      ..placeAt(
        depth: renderer.cameraDepth,
        fieldOfView: balance.physics.verticalFovDegrees,
      );
  }

  setUp(() => renderer.cameraNow = camera);

  Offset onScreen(PlacedPart part) {
    final middle = Vector3.zero();
    part.writeCenter(middle);
    final at = Vector4(middle.x, middle.y, middle.z, 1);
    camera().viewProjectionMatrix.transform(at);
    return Offset(
      (at.x / at.w + 1) / 2 * _screen.width,
      (1 - at.y / at.w) / 2 * _screen.height,
    );
  }

  List<PlacedPart> balls() => renderer.showing(models.ball);

  /// Plays as the view does, in frames of [micros].
  void playFrames(
    GameSim sim,
    int frames, {
    required int micros,
    required void Function(List<GameEvent> events) onFrame,
  }) {
    final clock = FrameClock();
    scene
      ..restart()
      ..draw(sim.state, 0);
    for (var i = 0; i < frames; i++) {
      final happened = <GameEvent>[];
      final steps = clock.advance(Duration(microseconds: micros));
      for (var s = 0; s < steps; s++) {
        final events = sim.step();
        scene.afterStep(sim.state, events);
        happened.addAll(events);
      }
      scene.draw(sim.state, clock.alpha);
      onFrame(happened);
    }
  }

  for (final tap in const [
    Offset(196, 425),
    Offset(150, 380),
    Offset(300, 500),
    Offset(20, 60),
    Offset(380, 800),
  ]) {
    test('a ball thrown at $tap is seen flying there', () {
      final sim = runs.start(3);
      scene.draw(sim.state, 0);
      final slope = camera().slopeAt(tap.dx, tap.dy);
      sim.throwBall(Aim(x: slope.x, depth: 1, z: slope.z));
      final fromMiddle = (tap - _screen.center(Offset.zero)).distance;
      var seen = 0;
      // Until it could reach the wall or a gem.
      final sideways = math.sqrt(slope.x * slope.x + slope.z * slope.z);
      final free = math.min(12, 2.6 / math.max(sideways, 0.01));
      playFrames(
        sim,
        60,
        micros: 8333,
        onFrame: (_) {
          final shown = balls();
          if (shown.isEmpty) return;
          final ahead = placeOf(shown.single).y - renderer.cameraDepth;
          if (ahead > free) return;
          seen++;
          expect(
            (onScreen(shown.single) - tap).distance,
            // It falls a little on its way, so it drifts towards the middle.
            lessThan(1 + fromMiddle * 0.05),
            reason: '$ahead m ahead',
          );
        },
      );
      expect(seen, greaterThan(5));
    });
  }

  group('while a crash shakes the picture', () {
    /// Falls without a throw until the first crash, and calls [onShake] with
    /// each shaken picture.
    void shake(void Function(GameSim sim) onShake) {
      final sim = runs.start(3);
      var shaken = 0;
      playFrames(
        sim,
        1500,
        micros: 11111,
        onFrame: (_) {
          if (!scene.isShaking) return;
          shaken++;
          onShake(sim);
        },
      );
      expect(shaken, greaterThan(30));
    }

    test('a tap aims as if it did not, and the picture stays', () {
      const taps = [Offset(196, 425), Offset(20, 60), Offset(300, 700)];
      scene.draw(runs.start(3).state, 0);
      final calm = [for (final tap in taps) camera().slopeAt(tap.dx, tap.dy)];
      shake((_) {
        final tilt = (renderer.drawnTiltX, renderer.drawnTiltZ);
        for (final (i, tap) in taps.indexed) {
          final slope = scene.slopeAt(tap);
          expect(slope.x, closeTo(calm[i].x, 1e-5));
          expect(slope.z, closeTo(calm[i].z, 1e-5));
        }
        expect((renderer.drawnTiltX, renderer.drawnTiltZ), tilt);
      });
    });

    test('nothing outside of the shaft comes into view', () {
      shake((_) {
        final walls = renderer.showing(models.wall);
        // Each is 6 m high, around its own middle.
        final top = walls.map((wall) => placeOf(wall).y).reduce(math.min) - 3;
        for (final corner in [
          Offset.zero,
          Offset(_screen.width, 0),
          Offset(0, _screen.height),
          Offset(_screen.width, _screen.height),
        ]) {
          final slope = camera().slopeAt(corner.dx, corner.dy);
          final sideways = math.sqrt(slope.x * slope.x + slope.z * slope.z);
          // Tilted too far, a line would go up, and its slope change sign.
          expect(slope.x.sign, corner.dx == 0 ? -1 : 1);
          expect(slope.z.sign, corner.dy == 0 ? -1 : 1);
          final hit =
              renderer.cameraDepth + balance.physics.shaftRadius / sideways;
          expect(hit, greaterThan(top));
        }
      });
    });
  });

  test('a new ball never flashes, whatever ball had its place before', () {
    final sim = runs.start(3);
    final random = SeededRandom(5);
    final starts = <int, double>{};
    var firstSeen = 0;
    playFrames(
      sim,
      1500,
      micros: 6944,
      onFrame: (_) {
        if (sim.state.step.isEven) {
          sim.throwBall(
            Aim(
              x: random.nextDouble() * 0.6 - 0.3,
              depth: 1,
              z: random.nextDouble() * 0.6 - 0.3,
            ),
          );
        }
        for (var i = 0; i < maxLiveBalls; i++) {
          final ball = sim.state.balls[i];
          if (ball.active) starts.putIfAbsent(ball.id, () => ball.depth);
        }
        for (final slot in balls()) {
          final at = placeOf(slot);
          final ahead = at.y - renderer.cameraDepth;
          expect(ahead, greaterThan(0.7), reason: 'too close');
          // So near that it would cover a third of the screen, it is faint.
          final width = 0.3 / ahead / 0.767 * _screen.height / 2;
          if (width > _screen.width / 3) expect(slot.fade, lessThan(0.4));
          expect(slot.fade, ahead > 2.5 ? 1 : lessThanOrEqualTo(1));
          // Each one shown is where an active ball is, between its last steps.
          expect(
            sim.state.balls.where(
              (ball) =>
                  ball.active &&
                  at.y >= ball.previousDepth - 0.8 &&
                  at.y <= ball.depth + 0.8 &&
                  (at.x - ball.x).abs() < 0.8 &&
                  (at.z - ball.z).abs() < 0.8,
            ),
            isNotEmpty,
          );
          firstSeen++;
        }
      },
    );
    expect(starts.length, greaterThan(20));
    expect(firstSeen, greaterThan(500));
  });

  test('moves smoothly through a change of speed', () {
    final sim = runs.start(9);
    final tried = <int>{};
    var last = 0.0;
    var speed = 4.0;
    playFrames(
      sim,
      // 33 s at 144 Hz.
      4750,
      micros: 6944,
      onFrame: (events) {
        // Stay alive.
        final pane = sim.state.panes.first;
        if (pane.depth - sim.state.cameraDepth < 12 && tried.add(pane.id)) {
          sim.throwBall(Aim(x: 0, depth: 1, z: 0));
        }
        final depth = renderer.cameraDepth;
        final now = (depth - last) / 0.006944;
        last = depth;
        // The first step has not come yet.
        if (sim.state.step < 3) return;
        expect(now, inInclusiveRange(speed - 0.01, 4.61));
        speed = math.min(now, 4.6);
      },
    );
    expect(sim.state.room, 2);
    expect(speed, closeTo(4.6, 0.01));
  });

  /// How near the drawn glass at [depth] comes to the middle of the shaft.
  double nearestGlass(double depth) {
    var nearest = double.infinity;
    final parts = [
      ...renderer.inPlace,
      ...renderer.showing(models.pane(PaneType.flat)),
    ];
    for (final part in parts) {
      if ((placeOf(part).y - depth).abs() > 0.01) continue;
      final surface = part.shape.surface;
      final points = [
        for (var i = 0; i < surface.positions.length; i += 3)
          part.matrix.transformed3(
            Vector3(
              surface.positions[i],
              surface.positions[i + 1],
              surface.positions[i + 2],
            ),
          ),
      ];
      for (var i = 0; i < surface.indices.length; i += 3) {
        final corners = [
          for (var c = 0; c < 3; c++) points[surface.indices[i + c]],
        ];
        nearest = math.min(nearest, _toTriangle(corners));
      }
    }
    return nearest;
  }

  test('glass and gems are drawn exactly as the rules have them', () {
    var crashes = 0;
    var open = 0;
    var partly = 0;
    for (final seed in [1, 2, 3, 4]) {
      final sim = runs.start(seed);
      final random = SeededRandom(seed);
      var next = 60;
      // The nearest glass of each pane in the last picture that had it.
      final lastSeen = <int, double>{};
      final depths = <int, double>{};
      playFrames(
        sim,
        5400,
        micros: 11111,
        onFrame: (events) {
          final state = sim.state;
          if (state.step >= next && state.panes.isNotEmpty) {
            next = state.step + 70;
            // A careless player: often off centre.
            final pane = state.panes.first;
            final ahead = pane.depth - state.cameraDepth;
            if (ahead > 2) {
              sim.throwBall(
                Aim(
                  x: random.nextDouble() * 5 - 2.5,
                  depth: ahead,
                  z: random.nextDouble() * 5 - 2.5,
                ),
              );
            }
          }
          final crashed = events.whereType<Crashed>().map((e) => e.paneId);
          final shattered = events
              .whereType<PaneBroken>()
              .where((e) => e.cause == BreakCause.crash)
              .map((e) => e.paneId);
          crashes += crashed.length;
          for (final MapEntry(key: id, value: depth) in depths.entries) {
            if (depth > state.cameraDepth || !lastSeen.containsKey(id)) {
              continue;
            }
            final nearest = lastSeen.remove(id)!;
            // Closer than the bevels and rounding of the models can tell.
            if ((nearest - balance.physics.cameraRadius).abs() < 0.01) continue;
            expect(
              shattered.contains(id),
              nearest < balance.physics.cameraRadius,
              reason: 'pane $id was open up to $nearest m',
            );
            if (!shattered.contains(id)) open++;
          }
          var inPlace = 0;
          var whole = 0;
          for (final pane in state.panes) {
            final ahead = pane.depth - renderer.cameraDepth;
            if (ahead < 0 || ahead >= WellScene.fogEnd) continue;
            if (pane.isWhole) {
              whole++;
            } else {
              final model = models.brokenPane(pane.type, pane.pattern);
              for (var i = 0; i < model.partNames.length; i++) {
                if (!pane.isReleased(i)) inPlace++;
              }
            }
            if (ahead < 0.5) {
              depths[pane.id] = pane.depth;
              lastSeen[pane.id] = nearestGlass(pane.depth);
              if (!pane.isWhole) partly++;
            }
          }
          expect(renderer.inPlace, hasLength(inPlace));
          expect(
            renderer.showing(models.pane(PaneType.flat)),
            hasLength(whole),
          );
          final gems = [
            for (final gem in state.gems)
              if (!gem.isBroken &&
                  gem.depth >= renderer.cameraDepth &&
                  gem.depth - renderer.cameraDepth < WellScene.fogEnd)
                gem,
          ];
          final shown = renderer.showing(models.gem(GemKind.amber));
          expect(shown, hasLength(gems.length));
          for (final (i, gem) in gems.indexed) {
            final gap = placeOf(shown[i]) - Vector3(gem.x, gem.depth, gem.z);
            expect(gap.length, lessThan(1e-3));
          }
        },
      );
    }
    // All of it happened.
    expect(crashes, greaterThan(3));
    expect(open, greaterThan(10));
    expect(partly, greaterThan(10));
  });
}

/// Distance on the level from the middle of the shaft to a triangle.
double _toTriangle(List<Vector3> corners) {
  var nearest = double.infinity;
  var positive = 0;
  var negative = 0;
  for (var i = 0; i < 3; i++) {
    final a = corners[i];
    final b = corners[(i + 1) % 3];
    final (ex, ez) = (b.x - a.x, b.z - a.z);
    final square = ex * ex + ez * ez;
    final t = square == 0
        ? 0.0
        : (-(a.x * ex + a.z * ez) / square).clamp(0.0, 1.0);
    final (px, pz) = (a.x + ex * t, a.z + ez * t);
    nearest = math.min(nearest, math.sqrt(px * px + pz * pz));
    final side = ex * -a.z - ez * -a.x;
    if (side > 1e-9) positive++;
    if (side < -1e-9) negative++;
  }
  final flat = positive + negative < 3;
  final inside = !flat && (positive == 0 || negative == 0);
  return inside ? 0 : nearest;
}
