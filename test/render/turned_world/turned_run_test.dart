// The turned world is only a picture: the same taps give the same throws and
// the same run as in the game before it.
import 'dart:io';
import 'dart:math' as math;

import 'package:flame_3d/core.dart' show Vector2;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smashwell/render/flame3d/well_camera.dart';
import 'package:smashwell/render/open_world/kit_library.dart';
import 'package:smashwell/render/scene_space.dart';
import 'package:smashwell/render/turned_world/turned_style.dart';
import 'package:smashwell/render/well/well_models.dart';
import 'package:smashwell/render/well/well_scene.dart';
import 'package:smashwell_core/smashwell_core.dart';

import '../../app/runs/game_levels.dart';
import '../well/watched_renderer.dart';
import 'dry_renderer.dart';

const _seeds = int.fromEnvironment('RUN_SEEDS', defaultValue: 80);
const _seconds = 45;

/// One game, drawn in its own way.
class _Game {
  _Game(this.scene, this.renderer, this.size, this.fov);

  final WellScene scene;
  final WatchedRenderer renderer;
  final Size size;
  final double fov;

  /// What the renderer answers to a tap, from the camera that it was given.
  ({double x, double z}) slopeAt(Offset tap) {
    final space = SceneSpace()..follow(renderer.cameraDepth);
    final camera = WellCamera(space)
      ..viewport.size = Vector2(size.width, size.height)
      ..tiltX = renderer.tiltX
      ..tiltZ = renderer.tiltZ
      ..placeAt(depth: renderer.cameraDepth, fieldOfView: fov);
    return camera.slopeAt(tap.dx, tap.dy);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final balance = Balance.parse(
    File('assets/config/balance.json').readAsStringSync(),
  );
  const size = Size(393, 851);

  Future<_Game> game(TurnedStyle? turned) async {
    final renderer = DryRenderer();
    final models = await WellModels.load(renderer);
    final scene = WellScene(
      renderer,
      models,
      balance,
      kits: KitLibrary(AssetKits(const {})),
      turned: turned,
    );
    return _Game(scene, renderer, size, balance.physics.verticalFovDegrees);
  }

  /// All that happens in a run of [seed]: aims, events, balls and the camera.
  Future<({List<Object> log, int throws, int crashes, int shaken})> play(
    _Game game,
    int seed,
    RoomBuilder builder,
  ) async {
    final sim = await Future.value(
      gameRuns(
        balance,
        builder: builder,
        firstSeed: seed,
        // The worlds with other obstacles too.
        firstWorld: 1 + seed % 12,
      ).start(),
    );
    final random = SeededRandom(seed, stream: 99);
    final log = <Object>[];
    var (throws, crashes, shaken) = (0, 0, 0);
    game.scene
      ..restart()
      ..draw(sim.state, 0);
    for (var step = 0; step < _seconds * 60; step++) {
      if (sim.state.phase == RunPhase.ended) break;
      if (random.nextInt(30) == 0) {
        // Mostly near the middle, where panes and gems are.
        final reach = random.nextInt(4) == 0 ? 0.5 : 0.18;
        final tap = Offset(
          size.width * (0.5 + reach * (2 * random.nextDouble() - 1)),
          size.height * (0.5 + reach * (2 * random.nextDouble() - 1)),
        );
        final slope = game.slopeAt(tap);
        log.add(slope);
        sim.throwBall(Aim(x: slope.x, depth: 1, z: slope.z));
      }
      final events = sim.step();
      for (final event in events) {
        if (event is BallThrown) throws++;
        if (event is Crashed) crashes++;
      }
      log.addAll(events);
      final state = sim.state;
      for (final ball in state.balls) {
        if (ball.active) log.add((ball.id, ball.x, ball.depth, ball.z));
      }
      log.add((state.cameraDepth, state.ballCount, state.streak));
      game.scene
        ..afterStep(state, events)
        ..draw(state, random.nextDouble());
      if (game.scene.shaking) {
        shaken++;
        log.add((game.renderer.tiltX, game.renderer.tiltZ));
      }
    }
    return (log: log, throws: throws, crashes: crashes, shaken: shaken);
  }

  final builder = gameBuilder(balance);
  for (final slope in [0.0, 5.0, 10.0]) {
    test('the same taps give the same run at a slope of $slope, over $_seeds '
        'seeds', () async {
      final before = await game(null);
      final after = await game(TurnedStyle.standIn(slopeDegrees: slope));
      var (throws, crashes, shaken) = (0, 0, 0);
      for (var seed = 1; seed <= _seeds; seed++) {
        // Other seeds for each slope.
        final own = seed + 1000 * slope.round();
        final expected = await play(before, own, builder);
        final found = await play(after, own, builder);
        expect(found.log.length, expected.log.length, reason: 'seed $own');
        for (var i = 0; i < found.log.length; i++) {
          if (found.log[i] != expected.log[i]) {
            fail('seed $own: ${found.log[i]} is not ${expected.log[i]}');
          }
        }
        throws += found.throws;
        crashes += found.crashes;
        shaken += found.shaken;
      }
      debugPrint(
        'slope $slope: $throws throws, $crashes crashes and $shaken shaken '
        'pictures were the same',
      );
      // Or the test would say nothing.
      expect(throws, greaterThan(20 * _seeds));
      expect(crashes, greaterThan(math.min(5, _seeds)));
      expect(shaken, greaterThan(50));
    });
  }
}
