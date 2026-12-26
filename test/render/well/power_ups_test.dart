// Burst, Rain, the flash of an explosion and free balls: what is placed where,
// with real models and no GPU.
import 'dart:io';
import 'dart:math' as math;

import 'package:flame_3d/core.dart' show Vector3;
import 'package:flutter_test/flutter_test.dart';
import 'package:smashwell/render/open_world/kit_library.dart';
import 'package:smashwell/render/well/flashes.dart';
import 'package:smashwell/render/well/glints.dart';
import 'package:smashwell/render/well/well_models.dart';
import 'package:smashwell/render/well/well_scene.dart';
import 'package:smashwell/render/well/world_look.dart';
import 'package:smashwell_core/smashwell_core.dart';

import 'fake_sim.dart';
import 'obstacle_room.dart';
import 'watched_renderer.dart';

class _Renderer extends WatchedRenderer {
  // Without a GPU, the fog has nowhere to go.
  @override
  void setFog({
    required Object color,
    required double start,
    required double end,
  }) {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final balance = Balance.parse(
    File('assets/config/balance.json').readAsStringSync(),
  );
  final rooms = ObstacleRooms(balance);
  late _Renderer renderer;
  late WellModels models;
  late WellScene scene;

  setUp(() async {
    renderer = _Renderer();
    models = await WellModels.load(renderer);
    scene = WellScene(
      renderer,
      models,
      balance,
      kits: KitLibrary(AssetKits(const {})),
    );
  });

  void step(GameSim sim) => scene.afterStep(sim.state, sim.step());

  /// Sends these events in the steps from 1 on.
  FakeSim script(List<List<GameEvent>> steps) => FakeSim(
    (state) => state.step <= steps.length ? steps[state.step - 1] : const [],
  );

  BallExploded bang(double depth, {double x = 0, double z = 0}) =>
      BallExploded(x: x, depth: depth, z: z);

  /// A door button, because it needs no pane in the state.
  PaneBroken broken(int id, {BreakCause cause = BreakCause.ball}) =>
      PaneBroken.door(paneId: id, cause: cause, x: 0, depth: 9, z: 0);

  test('each power-up has a shape of its own', () {
    final shapes = {
      for (final kind in PowerUpKind.values)
        models.powerUp(kind).partNames.join(' '),
    };
    expect(shapes, hasLength(PowerUpKind.values.length));
    for (final kind in PowerUpKind.values) {
      expect(models.powerUp(kind).partNames, hasLength(1));
    }
  });

  group('the flash of an explosion', () {
    test('grows from the hit to the reach of Burst, fades and is gone', () {
      final sim = script([
        [bang(9, x: 0.5, z: -1)],
      ]);
      step(sim);
      scene.draw(sim.state, 1);
      final star = renderer.flashes.single;
      expect(placeOf(star).distanceTo(Vector3(0.5, 9, -1)), lessThan(0.11));
      expect(placeOf(star).y, lessThan(9), reason: 'in front of the glass');
      expect(star.fade, 1);
      var (size, fade) = (star.size, star.fade);
      expect(size, lessThan(balance.burstRadius / 2));
      for (var i = 1; i < 18; i++) {
        step(sim);
        scene.draw(sim.state, 1);
        expect(star.size, greaterThan(size));
        expect(star.fade, lessThan(fade));
        (size, fade) = (star.size, star.fade);
      }
      expect(size, closeTo(balance.burstRadius, 0.01));
      final tips = star.shape.surface.positions;
      final reach = [
        for (var i = 0; i < tips.length; i += 3)
          star.matrix
              .transformed3(Vector3(tips[i], tips[i + 1], tips[i + 2]))
              .distanceTo(star.matrix.getTranslation()),
      ].reduce(math.max);
      expect(reach, closeTo(size, 1e-3), reason: 'it shows what is cleared');
      step(sim);
      scene.draw(sim.state, 1);
      expect(renderer.flashes, isEmpty);
      expect(scene.liveFlashes, 0);
    });

    test('is the same however many pictures were drawn before', () {
      List<Object> after(List<double> alphas) {
        scene.restart();
        final sim = script([
          [bang(9), bang(12, x: 1)],
          [bang(7, z: 1)],
        ]);
        for (var i = 0; i < 6; i++) {
          step(sim);
          for (final alpha in alphas) {
            scene.draw(sim.state, alpha);
          }
        }
        scene.draw(sim.state, 0.4);
        return [
          for (final part in renderer.flashes) (part.fade, '${part.matrix}'),
        ];
      }

      final once = after(const []);
      expect(once, hasLength(3));
      expect(after(const [1]), once);
      expect(after(const [0, 0.3, 0.9]), once);
    });

    test('never more than the pool, and only one light', () {
      final built = renderer.batched.length;
      final sim = script([
        for (var i = 0; i < 5; i++) [bang(9.0 + i), bang(15.0 + i, x: 1)],
      ]);
      for (var i = 0; i < 5; i++) {
        step(sim);
        scene.draw(sim.state, 1);
        // Room for two throws of four balls.
        final live = math.min(8, 2 * (i + 1));
        expect(scene.liveFlashes, live);
        expect(renderer.flashes, hasLength(live));
        final light = renderer.slots.where(
          (slot) => slot.visible && slot.look == Flashes.lightLook,
        );
        expect(placeOf(light.single).y, closeTo(15 + i, 0.2));
      }
      expect(renderer.batched, hasLength(built));
    });

    test('shares its light with others, and has all of it alone', () {
      double brightest(int count) {
        scene.restart();
        final sim = script([
          [for (var i = 0; i < count; i++) bang(9, x: i / 2)],
        ]);
        step(sim);
        scene.draw(sim.state, 1);
        final fades = [for (final star in renderer.flashes) star.fade];
        expect(fades, hasLength(count));
        expect(fades.toSet(), hasLength(1));
        expect(count * fades.first, lessThanOrEqualTo(1.5 + 1e-9));
        return fades.first;
      }

      expect(brightest(1), 1);
      expect(brightest(4), closeTo(1.5 / 4, 1e-6));
      expect(brightest(8), closeTo(1.5 / 8, 1e-6));
    });

    test('takes its reach from the balance', () {
      final text = File('assets/config/balance.json').readAsStringSync();
      const rule = '"seconds": 6, "radius": 1.5';
      expect(text, contains(rule));
      scene = WellScene(
        renderer,
        models,
        Balance.parse(text.replaceFirst(rule, '"seconds": 6, "radius": 1.1')),
        kits: KitLibrary(AssetKits(const {})),
      );
      final sim = script([
        [bang(9)],
      ]);
      for (var i = 0; i < 18; i++) {
        step(sim);
      }
      scene.draw(sim.state, 1);
      expect(renderer.flashes.single.size, closeTo(1.1, 0.01));
    });

    test('has light that fades, and shines again for the next one', () {
      final sim = script([
        [bang(9)],
        for (var i = 0; i < 8; i++) const [],
        [bang(12)],
      ]);
      final light = <double>[];
      for (var i = 0; i < 10; i++) {
        step(sim);
        scene.draw(sim.state, 1);
        light.add(
          renderer.slots
              .singleWhere(
                (slot) => slot.visible && slot.look == Flashes.lightLook,
              )
              .fade,
        );
      }
      expect(light.first, greaterThan(0.5));
      for (var i = 1; i < 9; i++) {
        expect(light[i], lessThan(light[i - 1]));
      }
      expect(light[9], greaterThan(2 * light[8]));
    });

    test('is hidden close to the camera, then fades in', () {
      final sim = script([
        [bang(20)],
      ]);
      step(sim);
      void cameraAt(double depth) {
        sim.state
          ..cameraDepth = depth
          ..previousCameraDepth = depth;
        scene.draw(sim.state, 1);
      }

      cameraAt(18.5);
      expect(renderer.flashes, isEmpty);
      cameraAt(16.15);
      expect(renderer.flashes.single.fade, closeTo(0.5, 0.01));
      cameraAt(12);
      expect(renderer.flashes.single.fade, 1);
    });

    test('is left out with reduced motion, and cleared by a restart', () {
      FakeSim sim() => script([
        [bang(9)],
        [bang(9)],
      ]);
      bool isLit() => renderer.slots.any(
        (slot) => slot.visible && slot.look == Flashes.lightLook,
      );
      final first = sim();
      step(first);
      scene.draw(first.state, 1);
      expect((renderer.flashes.length, isLit()), (1, true));
      scene.reducedMotion = true;
      expect((renderer.flashes.length, isLit()), (0, false));
      step(first);
      scene.draw(first.state, 1);
      expect((renderer.flashes.length, isLit()), (0, false));

      scene
        ..reducedMotion = false
        ..restart();
      final second = sim();
      step(second);
      scene.draw(second.state, 1);
      expect(isLit(), isTrue);
      scene.restart();
      expect((renderer.flashes.length, isLit()), (0, false));
    });
  });

  test('of an explosion only what the ball hit throws glints, and a crash in '
      'the same step still does', () {
    step(
      script([
        [bang(9), broken(1), broken(2), broken(3)],
      ]),
    );
    expect(scene.liveGlints, 12);
    scene.restart();
    final sim = script([
      [bang(9), broken(1), broken(6, cause: BreakCause.crash)],
    ]);
    sim.state.doors.add(FakeDoor(id: 6, depth: 9));
    step(sim);
    expect(scene.liveGlints, Glints.capacity);
  });

  test('a power-up that is hit leaves glints, but not with reduced motion', () {
    for (final reduced in [false, true]) {
      scene
        ..restart()
        ..reducedMotion = reduced;
      final sim = script([
        [
          const PowerUpCollected(
            powerUpId: 3,
            kind: PowerUpKind.rain,
            x: 1,
            depth: 9,
            z: 0.5,
          ),
        ],
      ]);
      step(sim);
      scene.draw(sim.state, 1);
      expect(renderer.glints, hasLength(reduced ? 0 : 12));
      for (final part in renderer.glints) {
        expect(placeOf(part).distanceTo(Vector3(1, 9, 0.5)), lessThan(1e-3));
      }
    }
  });

  // Also those after it, which take the places of the free ones in the list.
  test('with the real rules, exactly the balls thrown during Rain have its '
      'colour', () {
    final sim = rooms.start(rooms.powerUpRoom());
    final state = sim.state;
    final free = <int, bool>{};
    var used = false;
    while (state.phase == RunPhase.playing && state.cameraDepth < 112) {
      final item = state.powerUps
          .where(
            (item) =>
                item.kind == PowerUpKind.rain &&
                item.depth - state.cameraDepth < 9 &&
                item.depth - state.cameraDepth > 3,
          )
          .firstOrNull;
      if (state.heldPowerUp == PowerUpKind.rain) {
        sim.usePowerUp();
        used = true;
      }
      if (item != null && !used) {
        throwAt(sim, item.x, item.depth, item.z);
      } else if (state.step % 45 == 0) {
        throwAt(sim, 2.6, state.cameraDepth + 9, 0);
      }
      final before = {for (final ball in state.balls) ball.id};
      final events = sim.step();
      scene
        ..afterStep(state, events)
        ..draw(state, 1);
      for (final event in events.whereType<BallThrown>()) {
        for (final ball in state.balls) {
          if (ball.active && !before.contains(ball.id)) {
            free[ball.id] = event.cost == 0;
          }
        }
      }
      for (final ball in state.balls) {
        if (!ball.active || ball.depth - state.cameraDepth < 0.8) continue;
        final slot = renderer
            .showing(models.ball)
            .singleWhere(
              (slot) =>
                  placeOf(slot)
                      .distanceTo(Vector3(ball.x, ball.depth, ball.z)) <
                  1e-3,
            );
        expect(slot.look == ItemLooks.freeBall, free[ball.id]);
      }
    }
    expect(free.values, containsAllInOrder([false, true, false]));
  });
}
