// What is placed where, with real models and no GPU.
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' show Color;

import 'package:flame_3d/core.dart' show Vector3;
import 'package:flutter/foundation.dart' show FlutterError;
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:smashwell/render/flame3d/scene_batch.dart';
import 'package:smashwell/render/flame3d/scene_part.dart';
import 'package:smashwell/render/open_world/kit_library.dart';
import 'package:smashwell/render/well/flying_shards.dart';
import 'package:smashwell/render/well/frame_clock.dart';
import 'package:smashwell/render/well/glints.dart';
import 'package:smashwell/render/well/shaft.dart';
import 'package:smashwell/render/well/well_models.dart';
import 'package:smashwell/render/well/well_scene.dart';
import 'package:smashwell/render/well/world_look.dart';
import 'package:smashwell_core/scripted.dart';
import 'package:smashwell_core/smashwell_core.dart';

import 'fake_sim.dart';
import 'watched_renderer.dart';

/// Without a GPU, the fog has nowhere to go.
class _Renderer extends WatchedRenderer {
  Color? fog;

  @override
  void setFog({
    required Color color,
    required double start,
    required double end,
  }) => fog = color;
}

typedef _Point = ({double x, double z});

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final balance = Balance.parse(
    File('assets/config/balance.json').readAsStringSync(),
  );
  final outlines = [
    for (final shard
        in ((jsonDecode(
                  File('assets/models/glass_flat_break_01.json')
                      .readAsStringSync(),
                ) as Map<String, dynamic>)['shards']
                as List)
            .cast<Map<String, dynamic>>())
      <_Point>[
        for (final corner in (shard['outline'] as List).cast<List<dynamic>>())
          (x: (corner[0] as num).toDouble(), z: (corner[1] as num).toDouble()),
      ],
  ];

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
      // The places of the slots below are those of the walled well.
      kits: KitLibrary(AssetKits(const {})),
    );
  });

  void step(GameSim sim) => scene.afterStep(sim.state, sim.step());

  List<SlotPart> balls() => renderer.showing(models.ball);
  List<SlotPart> flying() =>
      renderer.showing(models.brokenPane(PaneType.flat, 1));

  /// Checks every corner of a shard against the formula in [PaneState.angle].
  void expectShardAt(PlacedPart part, int shard, double angle, double depth) {
    final positions = part.shape.surface.positions;
    final points = [
      for (var i = 0; i < positions.length; i += 3)
        part.matrix.transformed3(
          Vector3(positions[i], positions[i + 1], positions[i + 2]),
        ),
    ];
    for (final corner in outlines[shard]) {
      final x = corner.x * math.cos(angle) - corner.z * math.sin(angle);
      final z = corner.x * math.sin(angle) + corner.z * math.cos(angle);
      final gap = points
          .map((p) => math.sqrt(math.pow(p.x - x, 2) + math.pow(p.z - z, 2)))
          .reduce(math.min);
      expect(gap, lessThan(2e-4), reason: 'shard $shard');
    }
    final middle = Vector3.zero();
    part.writeCenter(middle);
    expect(-middle.y, closeTo(depth, 0.03), reason: 'shard $shard');
  }

  group('glass', () {
    test('a whole pane is one part, turned like the state', () {
      final state = FakeState()
        ..panes.add(FakePane(id: 1, depth: 9, angle: 0.13));
      scene.draw(state, 1);
      final pane = renderer.showing(models.pane(PaneType.flat)).single;
      expect(renderer.inPlace, isEmpty);
      expect(placeOf(pane), Vector3(0, 9, 0));
      // The first corner of the rim is on +x before the turn.
      final corner = pane.matrix.transformed3(Vector3(3, 0, 0));
      expect(corner.x, closeTo(3 * math.cos(0.13), 1e-5));
      expect(corner.z, closeTo(3 * math.sin(0.13), 1e-5));
    });

    test('shards in place follow the state exactly', () {
      final pane = FakePane(id: 1, depth: 9, angle: 1.2)
        ..released.addAll([0, 1, 2, 3, 4, 5, 6, 7, 8, 11]);
      scene.draw(FakeState()..panes.add(pane), 1);
      expect(renderer.showing(models.pane(PaneType.flat)), isEmpty);
      final parts = renderer.inPlace;
      expect(parts.map((p) => p.name), [
        for (final id in [9, 10, for (var i = 12; i < 22; i++) i])
          'shard_${'$id'.padLeft(2, '0')}',
      ]);
      for (final part in parts) {
        expectShardAt(part, int.parse(part.name.substring(6)), 1.2, 9);
      }
    });

    test('thick glass shows its shards once it is cracked', () {
      final pane = FakePane(
        id: 1,
        depth: 9,
        type: PaneType.thick,
        hitsLeft: balance.thickPaneHits,
      );
      final state = FakeState()..panes.add(pane);
      scene.draw(state, 1);
      final whole = renderer.showing(models.pane(PaneType.thick)).single;
      expect(whole.look, ItemLooks.thickGlass);
      expect(renderer.inPlace, isEmpty);
      pane.hitsLeft--;
      scene.draw(state, 1);
      expect(renderer.showing(models.pane(PaneType.thick)), isEmpty);
      expect(renderer.inPlace, hasLength(22));
      for (final part in renderer.inPlace) {
        expect(renderer.batchedLooks[part], ItemLooks.thickGlass);
      }
      state.panes.add(FakePane(id: 2, depth: 12)..released.add(0));
      scene.draw(state, 1);
      final flat = renderer.inPlace.where((p) => placeOf(p).y == 12);
      expect(flat, hasLength(21));
      expect(flat.map((p) => renderer.batchedLooks[p]).toSet(), {
        ItemLooks.flatGlass,
      });
    });

    test('a pattern without a model fails as soon as its pane appears', () {
      for (final type in PaneType.values) {
        for (final pattern in [0, 5]) {
          // Whole, and still hidden by the fog.
          final state = FakeState()
            ..panes.add(
              FakePane(
                id: 1,
                depth: 100,
                type: type,
                pattern: pattern,
                hitsLeft: 2,
              ),
            );
          expect(
            () => scene.draw(state, 0),
            throwsA(
              isStateError.having(
                (e) => e.message,
                'message',
                allOf(contains('pattern $pattern'), contains(type.name)),
              ),
            ),
          );
        }
      }
    });

    test('every listed pattern has its own model, like its shard file', () {
      expect(WellModels.flatPatterns, [1, 2, 3, 4]);
      expect(WellModels.gapPatterns, [1, 2, 3, 4]);
      expect(WellModels.rotatingPatterns, [1, 2, 3, 4]);
      expect(WellModels.thickPatterns, [1, 2, 3, 4]);
      final seen = <Object>{};
      for (final (type, patterns) in [
        (PaneType.flat, WellModels.flatPatterns),
        (PaneType.gap, WellModels.gapPatterns),
        (PaneType.rotating, WellModels.rotatingPatterns),
        (PaneType.thick, WellModels.thickPatterns),
      ]) {
        expect(models.patterns(type), patterns);
        for (final pattern in patterns) {
          final name = 'glass_${type.name}_break_${'$pattern'.padLeft(2, '0')}';
          final json = jsonDecode(
            File('assets/models/$name.json').readAsStringSync(),
          ) as Map<String, dynamic>;
          final model = models.brokenPane(type, pattern);
          expect(model.partNames, hasLength((json['shards'] as List).length));
          expect(json['pattern'], pattern);
          expect(seen.add(model), isTrue);
        }
      }
    });

    test('the shard files for the rules cover all glass drawn', () async {
      final shards = await WellModels.loadShards(rootBundle);
      expect(
        [for (final layout in shards) (layout.type, layout.pattern)],
        [
          for (final type in [
            PaneType.flat,
            PaneType.gap,
            PaneType.rotating,
            PaneType.thick,
            PaneType.frosted,
            PaneType.iris,
            PaneType.linked,
            PaneType.heart,
          ])
            for (var pattern = 1; pattern <= 4; pattern++) (type, pattern),
        ],
      );
    });

    test('a gap pane has its opening where the rules have it', () async {
      final shards = await WellModels.loadShards(rootBundle);
      final reach = balance.gapDistance * balance.physics.shaftRadius;
      final size = balance.gapSize * balance.physics.shaftRadius;
      for (final (x, z) in [
        (0.6, 0.8),
        (-0.6, 0.8),
        (-0.8, -0.6),
        (0.8, -0.6),
      ]) {
        final gapX = x * reach;
        final gapZ = z * reach;
        final sim = WellGameSim(
          balance,
          seed: 3,
          glass: shards,
          rooms: (_) => RoomPlan(
            world: 2,
            depth: 138,
            speed: 4.6,
            panes: [PanePlacement.gap(depth: 9, gapX: gapX, gapZ: gapZ)],
          ),
        );

        /// From the middle of the opening to the nearest corner of a shape.
        double nearest(Iterable<PlacedPart> parts) {
          var least = double.infinity;
          for (final part in parts) {
            final points = part.shape.surface.positions;
            for (var i = 0; i < points.length; i += 3) {
              final p = part.matrix.transformed3(
                Vector3(points[i], points[i + 1], points[i + 2]),
              );
              final dx = p.x - gapX;
              final dz = p.z - gapZ;
              least = math.min(least, math.sqrt(dx * dx + dz * dz));
            }
          }
          return least;
        }

        scene.draw(sim.state, 1);
        final whole = renderer.showing(models.pane(PaneType.gap)).single;
        expect(whole.look, ItemLooks.flatGlass);
        expect(renderer.showing(models.pane(PaneType.flat)), isEmpty);
        expect(placeOf(whole).y, 9);
        expect(nearest([whole]), closeTo(size, 0.04));

        // Hit in the middle, the rest stays around the same opening.
        sim.throwBall(Aim(x: 0, depth: 1, z: 0));
        while (sim.state.panes.first.isWhole) {
          step(sim);
        }
        scene.draw(sim.state, 1);
        expect(renderer.showing(models.pane(PaneType.gap)), isEmpty);
        expect(renderer.inPlace, isNotEmpty);
        expect(nearest(renderer.inPlace), closeTo(size, 0.04));
        scene.restart();
      }
    });

    test('sets for every pattern exist before the first frame', () {
      final built = renderer.batched.length;
      final state = FakeState();
      for (final type in PaneType.values) {
        for (final pattern in models.patterns(type)) {
          for (var i = 0; i < 3; i++) {
            state.panes.add(
              FakePane(
                id: state.panes.length,
                depth: 5.0 + state.panes.length,
                type: type,
                pattern: pattern,
              )..released.add(0),
            );
          }
        }
      }
      scene.draw(state, 1);
      expect(renderer.inPlace, isNotEmpty);
      expect(renderer.batched, hasLength(built));
    });

    test('released shards start exactly where they were', () {
      const released = [0, 3, 9, 21];
      final sim = FakeSim((state) {
        state.panes.single.released.addAll(released);
        return const [
          PaneBroken(
            paneId: 1,
            type: PaneType.flat,
            cause: BreakCause.ball,
            releasedShards: released,
            x: 0.2,
            depth: 9,
            z: 0,
          ),
        ];
      });
      sim.state.panes.add(FakePane(id: 1, depth: 9, angle: 2.5));
      step(sim);
      for (final alpha in [0.0, 0.7, 1.0]) {
        scene.draw(sim.state, alpha);
        expect(renderer.inPlace, hasLength(18));
        expect(flying(), hasLength(4));
        for (final (i, part) in flying().indexed) {
          expectShardAt(part, released[i], 2.5, 9);
          expect(part.fade, 1);
        }
      }
    });

    test('many broken panes at once are all drawn', () {
      final state = FakeState();
      for (var i = 0; i < 8; i++) {
        state.panes.add(FakePane(id: i, depth: 5.0 + i)..released.add(0));
      }
      scene.draw(state, 1);
      expect(renderer.inPlace, hasLength(8 * 21));
      state.panes.clear();
      scene.draw(state, 1);
      expect(renderer.inPlace, isEmpty);
    });
  });

  group('flying shards', () {
    FakeSim breaker() => FakeSim((state) {
      if (state.step > 5) return const [];
      final id = state.step;
      state.panes.add(
        FakePane(id: id, depth: 20)
          ..released.addAll([for (var i = 0; i < 22; i++) i]),
      );
      return [
        PaneBroken(
          paneId: id,
          type: PaneType.flat,
          cause: BreakCause.ball,
          releasedShards: [for (var i = 0; i < 22; i++) i],
          x: 0,
          depth: 20,
          z: 0,
        ),
      ];
    });

    test('never more than 60, and the oldest make room', () {
      final sim = breaker();
      for (var i = 0; i < 5; i++) {
        step(sim);
        scene.draw(sim.state, 1);
        expect(scene.liveShards, math.min(60, 22 * (i + 1)));
        expect(flying(), hasLength(scene.liveShards));
      }
    });

    test('fall, fade and are gone after 1.5 s', () {
      final sim = breaker();
      while (sim.state.step < 5) {
        step(sim);
      }
      scene.draw(sim.state, 1);
      // The last place filled: 110 shards went into 60 places.
      final part = flying()[49];
      final from = placeOf(part).y;
      while (sim.state.step < 5 + 89) {
        final fade = part.fade;
        step(sim);
        scene.draw(sim.state, 1);
        expect(part.fade, lessThan(fade));
      }
      expect(part.visible, isTrue);
      expect(placeOf(part).y, greaterThan(from + 4));
      step(sim);
      scene.draw(sim.state, 1);
      expect(scene.liveShards, 0);
      expect(flying(), isEmpty);
      expect(FlyingShards.lifeSeconds, 1.5);
    });
  });

  group('glints', () {
    PaneBroken hit(
      int id, {
      double x = 0,
      double z = 0,
      double depth = 20,
      BreakCause cause = BreakCause.ball,
    }) => PaneBroken(
      paneId: id,
      type: PaneType.flat,
      cause: cause,
      releasedShards: const [],
      x: x,
      depth: depth,
      z: z,
    );

    /// Hits one pane in each of the first steps.
    FakeSim hits(List<PaneBroken> events) {
      final sim = FakeSim(
        (state) =>
            state.step <= events.length ? [events[state.step - 1]] : const [],
      );
      for (final event in events) {
        sim.state.panes.add(FakePane(id: event.paneId, depth: event.depth));
      }
      return sim;
    }

    test('start at the hit, fly out fast, fade and are gone after 0.3 s', () {
      final sim = hits([hit(1, x: 0.5, z: -1)]);
      step(sim);
      scene.draw(sim.state, 1);
      expect(renderer.glints, hasLength(12));
      for (final part in renderer.glints) {
        expect(placeOf(part).distanceTo(Vector3(0.5, 20, -1)), lessThan(1e-3));
        expect(part.fade, 1);
      }
      final part = renderer.glints.first;
      var lastWay = double.infinity;
      for (var i = 1; i < 18; i++) {
        final (from, fade) = (placeOf(part), part.fade);
        step(sim);
        scene.draw(sim.state, 1);
        final way = placeOf(part).distanceTo(from);
        expect(way, lessThan(lastWay));
        expect(part.fade, lessThan(fade));
        lastWay = way;
      }
      for (final part in renderer.glints) {
        final way = placeOf(part) - Vector3(0.5, 20, -1);
        expect(math.sqrt(way.x * way.x + way.z * way.z), greaterThan(0.6));
        // Towards the camera, so the glass still in place does not hide it.
        expect(way.y, lessThan(0));
      }
      step(sim);
      scene.draw(sim.state, 1);
      expect(renderer.glints, isEmpty);
      expect(scene.liveGlints, 0);
    });

    test('point the way they fly', () {
      final sim = hits([hit(1)]);
      for (var i = 0; i < 6; i++) {
        step(sim);
      }
      scene.draw(sim.state, 1);
      for (final part in renderer.glints) {
        final at = placeOf(part);
        final nose = part.matrix.transformed3(Vector3(1, 0, 0));
        final way = Vector3(at.x, 0, at.z)..normalize();
        expect(nose.x - at.x, closeTo(way.x, 1e-3));
        expect(nose.z - at.z, closeTo(way.z, 1e-3));
      }
    });

    test('stay inside the shaft', () {
      final sim = hits([hit(1, x: 2.7), hit(2, x: -1.9, z: 1.9)]);
      for (var i = 0; i < 18; i++) {
        step(sim);
        scene.draw(sim.state, 1);
        for (final part in renderer.glints) {
          final at = placeOf(part);
          expect(math.sqrt(at.x * at.x + at.z * at.z), lessThan(2.9));
        }
      }
    });

    test('are the same however many pictures were drawn before', () {
      List<Object> after(List<double> alphas) {
        scene.restart();
        final sim = hits([hit(1), hit(2, x: 1), hit(3, z: 1)]);
        for (var i = 0; i < 9; i++) {
          step(sim);
          for (final alpha in alphas) {
            scene.draw(sim.state, alpha);
          }
        }
        scene.draw(sim.state, 0.4);
        // In the order of the parts, because each has a length of its own.
        return [
          for (final part in renderer.glints)
            (part.fade, '${placeOf(part)}', '${part.matrix}'),
        ];
      }

      final once = after(const []);
      expect(once, hasLength(Glints.capacity));
      expect(after(const [1]), once);
      expect(after(const [0, 0.3, 0.9]), once);
    });

    test('never more than the pool, and it makes no new parts', () {
      final built = renderer.batched.length;
      final sim = hits([for (var id = 0; id < 6; id++) hit(id)]);
      for (var i = 0; i < 6; i++) {
        step(sim);
        scene.draw(sim.state, 1);
        expect(scene.liveGlints, math.min(Glints.capacity, 12 * (i + 1)));
        expect(renderer.glints, hasLength(scene.liveGlints));
      }
      expect(renderer.batched, hasLength(built));
    });

    test('of a crash fly ahead of the falling camera', () {
      final sim = hits([hit(1, cause: BreakCause.crash)]);
      sim.state.fallSpeed = 12;
      var seen = 0;
      for (var i = 0; i < 18; i++) {
        step(sim);
        sim.state
          ..previousCameraDepth = sim.state.cameraDepth
          ..cameraDepth = 20 + 12 * i / 60;
        scene.draw(sim.state, 1);
        for (final part in renderer.glints) {
          expect(placeOf(part).y - sim.state.cameraDepth, greaterThan(1.5));
        }
        seen = math.max(seen, renderer.glints.length);
      }
      expect(seen, 24);
    });

    test('are hidden close to the camera, then fade in', () {
      final sim = hits([hit(1)]);
      step(sim);
      void cameraAt(double depth) {
        sim.state
          ..cameraDepth = depth
          ..previousCameraDepth = depth;
        scene.draw(sim.state, 1);
      }

      cameraAt(18.6);
      expect(renderer.glints, isEmpty);
      cameraAt(17.75);
      expect(renderer.glints.first.fade, closeTo(0.5, 0.01));
      cameraAt(10);
      expect(renderer.glints.first.fade, 1);
    });

    test('are left out with reduced motion, and cleared by a restart', () {
      final sim = hits([hit(1), hit(2)]);
      step(sim);
      scene.draw(sim.state, 1);
      expect(renderer.glints, isNotEmpty);
      scene.reducedMotion = true;
      expect(renderer.glints, isEmpty);
      step(sim);
      scene.draw(sim.state, 1);
      expect(renderer.glints, isEmpty);

      scene
        ..reducedMotion = false
        ..restart();
      final again = hits([hit(1)]);
      step(again);
      scene.draw(again.state, 1);
      expect(renderer.glints, isNotEmpty);
      scene.restart();
      expect(renderer.glints, isEmpty);
    });
  });

  test('a shard right in front of the camera is hidden, then fades in', () {
    final sim = FakeSim((state) {
      if (state.step > 1) return const [];
      state.panes.single.released.add(0);
      return const [
        PaneBroken(
          paneId: 1,
          type: PaneType.flat,
          cause: BreakCause.ball,
          releasedShards: [0],
          x: 0,
          depth: 9,
          z: 0,
        ),
      ];
    });
    sim.state.panes.add(FakePane(id: 1, depth: 9));
    step(sim);
    void cameraAt(double depth) {
      sim.state
        ..cameraDepth = depth
        ..previousCameraDepth = depth;
      scene.draw(sim.state, 1);
    }

    cameraAt(8.93);
    expect(flying(), isEmpty);
    cameraAt(9.5);
    expect(flying(), isEmpty, reason: 'behind the camera');
    cameraAt(8.77);
    expect(flying().single.fade, closeTo(0.5, 0.01));
    cameraAt(8);
    expect(flying().single.fade, 1);
  });

  group('power-ups', () {
    test('have the colour of their kind', () {
      final state = FakeState();
      for (final kind in PowerUpKind.values) {
        state.powerUps.add(
          FakePowerUp(id: kind.index, depth: 5.0 + kind.index, kind: kind),
        );
      }
      scene.draw(state, 1);
      for (final kind in PowerUpKind.values) {
        final slot = renderer
            .showing(models.powerUp(kind))
            .singleWhere((s) => placeOf(s).y == 5 + kind.index);
        expect(slot.look.color, ItemLooks.powerUps[kind.index].color);
        // Only Rain needs a rim, and only in the walled well.
        final isRain = kind == PowerUpKind.rain;
        expect(slot.look.rimWidth, isRain ? greaterThan(0) : 0);
        expect(WorldLook.open(2).powerUps[kind.index].rimWidth, 0);
      }
    });

    test('are hidden once collected', () {
      final state = FakeState()
        ..powerUps.addAll([
          FakePowerUp(id: 1, depth: 5, kind: PowerUpKind.feather),
          FakePowerUp(id: 2, depth: 8, kind: PowerUpKind.feather),
        ]);
      scene.draw(state, 1);
      final ring = models.powerUp(PowerUpKind.feather);
      expect(renderer.showing(ring), hasLength(2));
      state.powerUps.first.isCollected = true;
      scene.draw(state, 1);
      expect(placeOf(renderer.showing(ring).single).y, 8);
    });
  });

  test('says once per run when there is too much to draw', () {
    final reported = <String>[];
    final before = FlutterError.onError;
    FlutterError.onError = (details) =>
        reported.add(details.exceptionAsString());
    addTearDown(() => FlutterError.onError = before);
    final state = FakeState();
    for (var i = 0; i < 48; i++) {
      state.panes.add(FakePane(id: 1000 + i, depth: 1.0 + i));
    }
    for (var i = 0; i < 20; i++) {
      state.gems.add(FakeGem(id: 100 + i, depth: 1.0 + i));
    }
    for (var i = 0; i < 4; i++) {
      state.powerUps.add(
        FakePowerUp(id: 200 + i, depth: 1.0 + i, kind: PowerUpKind.rain),
      );
    }
    scene.draw(state, 1);
    expect(reported, isEmpty, reason: 'exactly full');
    state.panes.add(FakePane(id: 50, depth: 60));
    state.gems.add(FakeGem(id: 150, depth: 30));
    state.powerUps.add(FakePowerUp(id: 250, depth: 30, kind: PowerUpKind.rain));
    scene
      ..draw(state, 1)
      ..draw(state, 1);
    expect(reported, [
      contains('48 whole panes'),
      contains('20 gems'),
      contains('4 power-ups'),
    ]);
    scene
      ..restart()
      ..draw(state, 1);
    expect(reported, hasLength(6));
  });

  test('broken panes behind too many whole ones are still drawn', () {
    final before = FlutterError.onError;
    FlutterError.onError = (_) {};
    addTearDown(() => FlutterError.onError = before);
    final state = FakeState();
    for (var i = 0; i < 50; i++) {
      state.panes.add(FakePane(id: i, depth: 1.0 + i));
    }
    state.panes.add(FakePane(id: 50, depth: 60)..released.add(0));
    scene.draw(state, 1);
    expect(renderer.showing(models.pane(PaneType.flat)), hasLength(48));
    expect(renderer.inPlace, hasLength(21));
  });

  test('all sets of a model share one joined shape, in every view', () {
    final again = _Renderer();
    WellScene(again, models, balance);
    final merged = [
      for (final r in [renderer, again]) ...r.units.whereType<MergedUnit>(),
    ];
    // Of each of 4 patterns, 3 sets for flat, gap, rotating, thick, frosted and
    // iris glass and 1 for the Heart pane. Then 12 whole iris panes, 4 batches
    // of dust, the glints and the flashes. All twice.
    expect(merged, hasLength(2 * (4 * (6 * 3 + 1) + 12 + 4 + 1 + 1)));
    expect(
      merged.map((unit) => unit.surface).toSet(),
      hasLength(4 * 7 + 1 + 1 + 1 + 1),
    );
  });

  group('balls', () {
    FakeSim oneBall() => FakeSim((state) {
      state.balls[3]
        ..active = true
        ..previousX = -1
        ..previousDepth = 20
        ..x = 1
        ..depth = 22
        // From the third step on, another ball is in the same place.
        ..id = state.step < 3 ? 7 : 8;
      return const [];
    });

    test('are drawn between two steps', () {
      final sim = oneBall();
      step(sim);
      step(sim);
      scene.draw(sim.state, 0.25);
      expect(placeOf(balls().single), Vector3(-0.5, 20.5, 0));
    });

    test('a reused place does not streak, even with an old position in it', () {
      final sim = oneBall();
      step(sim);
      scene.draw(sim.state, 0.25);
      expect(placeOf(balls().single), Vector3(1, 22, 0));
      step(sim);
      step(sim);
      scene.draw(sim.state, 0.25);
      expect(placeOf(balls().single), Vector3(1, 22, 0));
      step(sim);
      scene.draw(sim.state, 0.25);
      expect(placeOf(balls().single), Vector3(-0.5, 20.5, 0));
    });

    test('are not drawn once removed, or on top of the camera', () {
      final sim = oneBall();
      step(sim);
      sim.state.balls[3].active = false;
      scene.draw(sim.state, 0.5);
      expect(balls(), isEmpty);
      sim.state.balls[3].active = true;
      scene.draw(sim.state, 1);
      expect(balls(), hasLength(1));
      sim.state
        ..cameraDepth = 21.9
        ..previousCameraDepth = 21.9;
      scene.draw(sim.state, 1);
      expect(balls(), isEmpty);
    });
  });

  test('broken gems are hidden at once, others stay', () {
    final state = FakeState()
      ..gems.addAll([
        FakeGem(id: 1, depth: 5, x: 1),
        FakeGem(id: 2, depth: 7, x: -1, kind: GemKind.star),
      ]);
    scene.draw(state, 1);
    expect(renderer.showing(models.gem(GemKind.amber)), hasLength(1));
    expect(renderer.showing(models.gem(GemKind.star)), hasLength(1));
    state.gems.first.isBroken = true;
    scene.draw(state, 1);
    expect(renderer.showing(models.gem(GemKind.amber)), isEmpty);
    final left = renderer.showing(models.gem(GemKind.star)).single;
    expect(left.look.color, ItemLooks.gemColors[GemKind.star.index]);
    expect(placeOf(left), Vector3(-1, 7, 0));
  });

  test('a crash shakes the camera for a short time only', () {
    final sim = FakeSim(
      (state) => state.step == 1
          ? const [
              Crashed(
                paneId: 1,
                type: PaneType.flat,
                ballsLost: 8,
                ballsLeft: 22,
              ),
            ]
          : const [],
    );
    var most = 0.0;
    for (var i = 0; i < 40; i++) {
      step(sim);
      scene.draw(sim.state, 0.5);
      final tilt = math.max(renderer.tiltX.abs(), renderer.tiltZ.abs());
      if (i < 25) most = math.max(most, tilt);
      if (i >= 25) expect(tilt, 0);
    }
    expect(most, inInclusiveRange(0.01, 0.05));

    scene
      ..restart()
      ..reducedMotion = true;
    final again = FakeSim(sim.onStep);
    for (var i = 0; i < 10; i++) {
      step(again);
      scene.draw(again.state, 0.5);
      expect(renderer.tiltX, 0);
      expect(renderer.tiltZ, 0);
    }
  });

  test('the first picture after a crash shows the shake', () {
    const crash = Crashed(
      paneId: 1,
      type: PaneType.flat,
      ballsLost: 8,
      ballsLeft: 22,
    );
    for (final alpha in [0.0, 0.3, 0.99]) {
      scene.restart();
      final sim = FakeSim(
        (state) => state.step == 3 ? const [crash] : const [],
      );
      for (var i = 0; i < 2; i++) {
        step(sim);
        scene.draw(sim.state, alpha);
        expect(scene.shaking, isFalse);
      }
      step(sim);
      scene.draw(sim.state, alpha);
      expect(scene.shaking, isTrue);
      final tilt = math.max(renderer.tiltX.abs(), renderer.tiltZ.abs());
      expect(tilt, greaterThan(0.015), reason: 'alpha $alpha');
    }
    scene
      ..reducedMotion = true
      ..draw(FakeState(), 0.5);
    expect(scene.shaking, isFalse);
  });

  test('a new world changes the walls and the fog', () {
    final state = FakeState();
    for (final world in [1, 2]) {
      state.world = world;
      scene.draw(state, 1);
      final look = WorldLook.of(world: world, room: 1);
      expect(renderer.fog, look.fog);
      final walls = renderer.walls(models);
      expect(walls, hasLength(Shaft.sections));
      expect(walls.map((w) => w.look).toSet(), {look.wall});
    }
  });

  test('the shaft has no gaps, and scene numbers stay small', () {
    final state = FakeState()
      ..panes.add(FakePane(id: 1, depth: 1006)..released.add(0));
    for (final camera in [0.0, 5.99, 6.0, 998.0, 1001.0, 9990.0]) {
      state
        ..cameraDepth = camera
        ..previousCameraDepth = camera;
      scene.draw(state, 1);
      final origin = (camera / 1000).floor() * 1000;
      final tops = [
        for (final wall in renderer.walls(models)) origin + placeOf(wall).y - 3,
      ]..sort();
      expect(tops.first, lessThanOrEqualTo(camera));
      // Walls further away than this cannot be told from the fog.
      expect(tops.last + 6, greaterThanOrEqualTo(camera + 54));
      for (var i = 1; i < tops.length; i++) {
        expect(tops[i] - tops[i - 1], closeTo(6, 1e-3));
      }
      // Glass that was placed before the origin moved has moved with it.
      for (final part in renderer.inPlace) {
        expect(placeOf(part).y, closeTo(1006 - origin, 1e-3));
      }
      expect(
        renderer.inPlace,
        hasLength(camera > 900 && camera < 1006 ? 21 : 0),
      );
    }
  });

  group('the scripted run', () {
    for (final (name, frames) in [
      ('60 Hz', [16667]),
      ('90 Hz', [11111]),
      ('uneven frames', [16667, 9000, 33400, 11111, 25000, 400, 83000]),
    ]) {
      test('is smooth at $name', () {
        final sim = ScriptedGameSim(balance);
        final clock = FrameClock();
        final lastPlace = <SlotPart, Vector3>{};
        final lastBall = <SlotPart, int>{};
        double? lastCamera;
        var lastSpeeds = {sim.state.fallSpeed};
        var ballFrames = 0;
        var shardFrames = 0;
        final slots = renderer.slots;
        final ballSlots = slots
            .sublist(Shaft.sections + 6 + 48 + 20 + 4)
            .take(maxLiveBalls);

        for (var i = 0; sim.state.phase == RunPhase.playing; i++) {
          final frame = frames[i % frames.length];
          final speeds = {sim.state.fallSpeed};
          for (
            var s = clock.advance(Duration(microseconds: frame));
            s > 0;
            s--
          ) {
            step(sim);
            speeds.add(sim.state.fallSpeed);
          }
          scene.draw(sim.state, clock.alpha);
          final seconds = frame / 1e6;

          // At a steady speed the camera moves exactly with time.
          final camera = renderer.cameraDepth;
          if (lastCamera != null &&
              i > 5 &&
              speeds.length == 1 &&
              lastSpeeds.length == 1 &&
              sim.state.phase == RunPhase.playing) {
            expect(
              camera - lastCamera,
              closeTo(speeds.single * seconds, 1e-6),
              reason: 'camera at step ${sim.state.step}',
            );
          }
          lastCamera = camera;
          lastSpeeds = speeds;

          for (final (b, slot) in ballSlots.indexed) {
            final ball = sim.state.balls[b];
            if (!slot.visible) {
              lastPlace.remove(slot);
              continue;
            }
            final place = placeOf(slot);
            final before = lastPlace[slot];
            if (before != null && lastBall[slot] == ball.id) {
              // 30 m/s from the camera's view, on top of its own fall.
              expect(
                place.distanceTo(before),
                lessThan(35 * seconds + 1e-3),
                reason: 'ball ${ball.id} at step ${sim.state.step}',
              );
              ballFrames++;
            } else {
              // A ball new on the screen is one the camera just threw.
              expect(
                place.y - camera,
                lessThan(0.75 + 35 * (seconds + 1 / 60)),
                reason: 'new ball ${ball.id} at step ${sim.state.step}',
              );
            }
            lastPlace[slot] = place;
            lastBall[slot] = ball.id;
          }
          shardFrames += flying().length;
        }
        expect(ballFrames, greaterThan(500));
        expect(shardFrames, greaterThan(1000));
      });
    }

    test('every shard named in an event flies, at 5 steps a frame', () {
      final sim = ScriptedGameSim(balance);
      var most = 0;
      while (sim.state.phase == RunPhase.playing) {
        var released = 0;
        final before = scene.liveShards;
        for (var s = 0; s < 5; s++) {
          final events = sim.step();
          scene.afterStep(sim.state, events);
          for (final event in events) {
            if (event is PaneBroken) released += event.releasedShards.length;
            if (event is GemBroken) released += WellModels.gemPieces;
          }
        }
        if (released > 0) {
          expect(scene.liveShards, math.min(60, before + released));
        }
        scene.draw(sim.state, 0);
        most = math.max(most, scene.liveShards);
        // Broken glass matches the state after the last of the 5 steps.
        final ahead = sim.state.panes.where(
          (p) =>
              !p.isWhole &&
              p.depth >= renderer.cameraDepth &&
              p.depth - renderer.cameraDepth < WellScene.fogEnd,
        );
        final inPlace = [
          for (final pane in ahead)
            for (var id = 0; id < 22; id++)
              if (!pane.isReleased(id)) id,
        ];
        final cracked = sim.state.panes.where(
          (p) => p.isWhole && p.type == PaneType.thick && p.hitsLeft == 1,
        );
        expect(
          renderer.inPlace,
          hasLength(inPlace.length + 22 * cracked.length),
        );
      }
      // 17 of the crash at step 1320, 8 of the next pane and 8 of a gem.
      expect(most, 33);
    });

    test('the picture stands still after the end, but shards still fall', () {
      final sim = ScriptedGameSim(balance);
      while (sim.state.phase == RunPhase.playing) {
        step(sim);
      }
      scene.draw(sim.state, 1);
      expect(scene.liveShards, 22);
      final camera = renderer.cameraDepth;
      for (var i = 0; i < 90; i++) {
        step(sim);
        scene.draw(sim.state, i % 7 / 7);
        expect(renderer.cameraDepth, camera);
      }
      scene.draw(sim.state, 1);
      expect(scene.liveShards, 0);
    });

    test('a restart leaves nothing of the old run', () {
      final sim = ScriptedGameSim(balance);
      while (sim.state.step < 720) {
        step(sim);
      }
      scene.draw(sim.state, 1);
      expect(scene.liveShards, greaterThan(0));
      scene
        ..restart()
        ..draw(ScriptedGameSim(balance).state, 0);
      expect(scene.liveShards, 0);
      expect(flying(), isEmpty);
      expect(renderer.inPlace, isEmpty);
      expect(balls(), isEmpty);
      expect(renderer.cameraDepth, 0);
    });
  });
}
