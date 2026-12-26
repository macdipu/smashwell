// Gems and power-ups with their own models, and gems that fly apart. With real
// models and no GPU.
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' show Color;

import 'package:flame_3d/core.dart' show Vector3;
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:smashwell/render/flame3d/scene_part.dart';
import 'package:smashwell/render/scene_renderer.dart';
import 'package:smashwell/render/well/flying_shards.dart';
import 'package:smashwell/render/well/well_models.dart';
import 'package:smashwell/render/well/well_scene.dart';
import 'package:smashwell/render/well/world_look.dart';
import 'package:smashwell_core/smashwell_core.dart';

import 'fake_sim.dart';
import 'watched_renderer.dart';

/// Without a GPU, the fog has nowhere to go.
class _Renderer extends WatchedRenderer {
  @override
  void setFog({
    required Color color,
    required double start,
    required double end,
  }) {}
}

GemBroken _broken(GemState gem) => GemBroken(
  gemId: gem.id,
  kind: gem.kind,
  ballsGained: 1,
  ballsLeft: 30,
  streak: 1,
  x: gem.x,
  depth: gem.depth,
  z: gem.z,
);

/// Every corner of [parts], in the scene.
List<Vector3> _corners(Iterable<PlacedPart> parts) => [
  for (final part in parts)
    if (part.shape.surface.positions case final at)
      for (var i = 0; i < at.length; i += 3)
        part.matrix.transformed3(Vector3(at[i], at[i + 1], at[i + 2])),
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final balance = Balance.parse(
    File('assets/config/balance.json').readAsStringSync(),
  );
  late _Renderer renderer;
  late WellModels models;
  late WellScene scene;

  setUp(() async {
    renderer = _Renderer();
    models = await WellModels.load(renderer);
    scene = WellScene(renderer, models, balance);
  });

  void step(GameSim sim) => scene.afterStep(sim.state, sim.step());

  List<SlotPart> pieces([GemKind? kind]) => [
    for (final gem in GemKind.values)
      if (kind == null || gem == kind)
        ...renderer.showing(models.brokenGem(gem)),
  ];

  /// The gems of each step from the first on are hit in that step.
  FakeSim breaker(List<List<FakeGem>> hits) => FakeSim((state) {
    if (state.step > hits.length) return const [];
    return [
      for (final gem in hits[state.step - 1]) _broken(gem..isBroken = true),
    ];
  })..state.gems.addAll(hits.expand((gems) => gems));

  test('each gem and power-up has its own file', () {
    expect(
      [for (final kind in GemKind.values) models.gem(kind).partNames.single],
      ['gem_amber_whole', 'gem_jade_whole', 'gem_star_whole'],
    );
    expect(models.powerUp(PowerUpKind.feather).partNames, ['item_feather_01']);
    for (final kind in PowerUpKind.values) {
      // With more, the fullest frame would pass the limit of 60,000.
      expect(models.powerUp(kind).triangleCount, lessThanOrEqualTo(768));
    }
    for (final kind in GemKind.values) {
      final broken = models.brokenGem(kind) as LoadedModel;
      expect(broken.partNames, hasLength(WellModels.gemPieces));
      for (final shape in broken.shapes) {
        expect(shape.triangleCount, lessThanOrEqualTo(32));
      }
      final look = ItemLooks.gemPieces[kind.index];
      expect(look.color, ItemLooks.gemColors[kind.index]);
      expect(look.finish, SceneFinish.gem);
      expect(look.rimWidth, 0);
    }
  });

  test('the state decides which model is drawn', () {
    final state = FakeState();
    for (final kind in GemKind.values) {
      state.gems.add(FakeGem(id: 1, depth: 5.0 + kind.index, kind: kind));
    }
    for (final kind in PowerUpKind.values) {
      state.powerUps.add(
        FakePowerUp(id: 1, depth: 9.0 + kind.index, kind: kind),
      );
    }
    scene.draw(state, 1);
    for (final kind in GemKind.values) {
      final slot = renderer.showing(models.gem(kind)).single;
      expect(placeOf(slot).y, 5 + kind.index);
      expect(slot.look.color, ItemLooks.gemColors[kind.index]);
    }
    final feather = renderer.showing(models.powerUp(PowerUpKind.feather));
    expect(placeOf(feather.single).y, 9);
    expect(feather.single.look.color, ItemLooks.powerUps[0].color);
  });

  for (final kind in GemKind.values) {
    test('a broken ${kind.name} gem starts as the whole one, at its turn', () {
      final gem = FakeGem(id: 7, depth: 9, x: 1.4, z: -0.6, kind: kind);
      final sim = breaker([
        [],
        [],
        [],
        [],
        [],
        [gem],
      ]);
      while (sim.state.step < 5) {
        step(sim);
      }
      step(sim);
      // As the whole gem would stand in the picture of the hit.
      gem.isBroken = false;
      scene.draw(sim.state, 1);
      final whole = renderer.showing(models.gem(kind)).single;
      final before = _corners([whole]);
      gem.isBroken = true;

      for (final alpha in [0.0, 0.6, 1.0]) {
        scene.draw(sim.state, alpha);
        expect(renderer.showing(models.gem(kind)), isEmpty);
        expect(pieces(), hasLength(WellModels.gemPieces));
        expect(pieces().map((p) => p.shape).toSet(), hasLength(8));
        expect(pieces().map((p) => p.look).toSet(), {
          ItemLooks.gemPieces[kind.index],
        });
        final now = _corners(pieces());
        for (final corner in before) {
          final gap = now.map((p) => p.distanceTo(corner)).reduce(math.min);
          expect(gap, lessThan(1e-3), reason: '$corner');
        }
        for (final part in pieces()) {
          expect(part.fade, 1);
        }
      }
    });
  }

  test('its pieces fly away from each other, fall, fade and go in 1.5 s', () {
    final gem = FakeGem(id: 3, depth: 20, x: 1, z: 1);
    final sim = breaker([
      [gem],
    ]);
    step(sim);
    scene.draw(sim.state, 1);
    final shown = pieces();
    final from = [for (final part in shown) placeOf(part)];
    // Wide enough to see at once: a gem is 0.9 m across.
    double spread() {
      var least = double.infinity;
      for (final a in shown) {
        final at = placeOf(a);
        final beside = Vector3(at.x - 1, 0, at.z - 1).length;
        least = math.min(least, beside);
      }
      return least;
    }

    /// From the highest piece to the lowest.
    double height() {
      final depths = shown.map((part) => placeOf(part).y);
      return depths.reduce(math.max) - depths.reduce(math.min);
    }

    final atFirst = height();
    for (var i = 1; i < 90; i++) {
      final fades = [for (final part in shown) part.fade];
      step(sim);
      scene.draw(sim.state, 1);
      expect(scene.liveShards, WellModels.gemPieces);
      for (final (n, part) in shown.indexed) {
        expect(part.visible, isTrue);
        expect(part.fade, lessThan(fades[n]));
        final at = placeOf(part);
        // Inside the shaft, or they would go through the wall.
        expect(math.sqrt(at.x * at.x + at.z * at.z), lessThan(3));
      }
      if (i == 20) {
        expect(spread(), greaterThan(0.35));
        expect(height(), greaterThan(atFirst + 0.2));
      }
    }
    for (final (n, part) in shown.indexed) {
      expect(placeOf(part).y, greaterThan(from[n].y + 4));
    }
    step(sim);
    scene.draw(sim.state, 1);
    expect(scene.liveShards, 0);
    expect(pieces(), isEmpty);
  });

  test('pieces near the wall stay inside it', () {
    for (var i = 0; i < 12; i++) {
      scene.restart();
      final turn = i * math.pi / 6;
      final gem = FakeGem(
        id: i,
        depth: 20,
        x: 2.55 * math.cos(turn),
        z: 2.55 * math.sin(turn),
      );
      final sim = breaker([
        [gem],
      ]);
      for (var s = 0; s < 90; s++) {
        step(sim);
        scene.draw(sim.state, 1);
        for (final corner in _corners(pieces())) {
          expect(
            math.sqrt(corner.x * corner.x + corner.z * corner.z),
            lessThan(3.02),
            reason: 'gem $i, step $s',
          );
        }
      }
    }
  });

  test('a gem that a real ball hits flies apart where it is', () async {
    final glass = await WellModels.loadShards(rootBundle);
    for (final kind in GemKind.values) {
      scene.restart();
      final sim = WellGameSim(
        balance,
        seed: 3,
        glass: glass,
        rooms: (_) => RoomPlan(
          world: 9,
          depth: 200,
          speed: 6,
          gems: [
            GemPlacement.circling(kind: kind, x: 0.02, depth: 12, z: 0),
            GemPlacement(kind: kind, x: 1, depth: 30, z: 1),
          ],
        ),
      )..throwBall(Aim(x: 0, depth: 12, z: 0));
      final gem = sim.state.gems.first;
      while (!gem.isBroken) {
        scene.draw(sim.state, 1);
        expect(pieces(), isEmpty);
        step(sim);
      }
      scene.draw(sim.state, 1);
      expect(pieces(kind), hasLength(8));
      final middle = pieces().map(placeOf).reduce((a, b) => a + b) / 8;
      expect(middle.distanceTo(Vector3(gem.x, 12, gem.z)), lessThan(0.05));
      expect(renderer.showing(models.gem(kind)), hasLength(1));
    }
  });

  test('many gems at once share the 60 places, and all show pieces', () {
    final slots = renderer.slots.length;
    final gems = [
      for (var i = 0; i < 12; i++)
        FakeGem(id: i, depth: 10.0 + i, kind: GemKind.values[i % 3]),
    ];
    final sim = breaker([gems]);
    step(sim);
    scene.draw(sim.state, 1);
    expect(scene.liveShards, inInclusiveRange(48, FlyingShards.capacity));
    expect(pieces(), hasLength(scene.liveShards));
    for (final gem in gems) {
      final own = pieces(gem.kind)
          .where((part) => (placeOf(part).y - gem.depth).abs() < 0.3);
      expect(own, hasLength(inInclusiveRange(4, 5)), reason: 'gem ${gem.id}');
    }
    expect(renderer.slots, hasLength(slots), reason: 'no new parts');
  });

  test('a gem and a linked group in one step both show pieces', () {
    final gem = FakeGem(id: 1, depth: 9);
    final sim = FakeSim((state) {
      if (state.step > 1) return const [];
      gem.isBroken = true;
      return [
        _broken(gem),
        for (final pane in state.panes)
          PaneBroken(
            paneId: pane.id,
            type: PaneType.linked,
            cause: BreakCause.ball,
            releasedShards: [for (var i = 0; i < 18; i++) i],
            x: 0,
            depth: pane.depth,
            z: 0,
          ),
      ];
    });
    sim.state.gems.add(gem);
    for (var i = 0; i < 4; i++) {
      sim.state.panes.add(
        FakePane(id: 10 + i, depth: 12.0 + i, type: PaneType.linked, link: 1),
      );
    }
    step(sim);
    scene.draw(sim.state, 1);
    expect(scene.liveShards, lessThanOrEqualTo(FlyingShards.capacity));
    expect(pieces(), hasLength(greaterThanOrEqualTo(5)));
    final glass = renderer.showing(models.brokenPane(PaneType.linked, 1));
    expect(glass.length + pieces().length, scene.liveShards);
  });

  test('gem after gem never fills more than the pool, the oldest go first', () {
    final sim = breaker([
      for (var i = 0; i < 20; i++) [FakeGem(id: i, depth: 10.0 + i)],
    ]);
    for (var i = 1; i <= 20; i++) {
      step(sim);
      scene.draw(sim.state, 1);
      expect(scene.liveShards, math.min(FlyingShards.capacity, 8 * i));
      expect(pieces(), hasLength(scene.liveShards));
    }
    expect(
      pieces().map((part) => placeOf(part).y).reduce(math.min),
      greaterThan(20),
    );
  });

  test('a restart takes them away, also with reduced motion', () {
    for (final reduced in [false, true]) {
      scene.reducedMotion = reduced;
      final sim = breaker([
        [FakeGem(id: 1, depth: 9)],
      ]);
      step(sim);
      step(sim);
      scene.draw(sim.state, 1);
      expect(pieces(), hasLength(8), reason: 'they show what broke');
      expect(scene.liveGlints, 0);
      scene.restart();
      expect(scene.liveShards, 0);
      expect(pieces(), isEmpty);
      scene.draw(FakeState(), 0);
      expect(pieces(), isEmpty);
    }
  });

  group('the rim of a gem that needs one', () {
    List<SlotPart> rims() => [
      for (final slot in renderer.slots)
        if (slot.visible && slot.look.rimOnly) slot,
    ];

    /// The game shows a gem before it can be hit.
    FakeSim inWorld(int world, List<List<FakeGem>> hits) {
      final sim = breaker(hits)..state.world = world;
      scene.draw(sim.state, 1);
      return sim;
    }

    test('stays where it was at the hit, and fades within 5 steps', () {
      final gem = FakeGem(id: 7, depth: 9, x: 1.4, z: -0.6, kind: GemKind.star);
      final sim = inWorld(11, [
        [],
        [gem],
      ]);
      step(sim);
      scene.draw(sim.state, 1);
      final whole = renderer.showing(models.gem(gem.kind)).single;
      expect(whole.look.rimWidth, greaterThan(0));
      expect(rims(), isEmpty);
      final before = whole.matrix.clone();
      step(sim);
      // The picture right after the step before the hit.
      scene.draw(sim.state, 0);
      final rim = rims().single;
      expect(rim.look.rimWidth, whole.look.rimWidth);
      expect(rim.look.edgeColor, whole.look.edgeColor);
      expect(rim.fade, 1);
      for (var i = 0; i < 16; i++) {
        expect(rim.matrix.storage[i], closeTo(before.storage[i], 0.03));
      }
      var last = 1.0;
      for (var i = 0; i < 5; i++) {
        scene.draw(sim.state, 1);
        if (rims().isEmpty) break;
        if (i > 0) expect(rim.fade, lessThan(last));
        last = rim.fade;
        step(sim);
      }
      scene.draw(sim.state, 1);
      expect(rims(), isEmpty);
      expect(pieces(), hasLength(8));
    });

    test('is not there for other gems and other worlds', () {
      for (final (world, kind) in [(1, GemKind.jade), (11, GemKind.amber)]) {
        scene.restart();
        final sim = inWorld(world, [
          [FakeGem(id: 1, depth: 9, kind: kind)],
        ]);
        step(sim);
        scene.draw(sim.state, 1);
        expect(pieces(), hasLength(8));
        expect(rims(), isEmpty);
      }
    });

    test('goes with a restart, and near the camera', () {
      final sim = inWorld(11, [
        [FakeGem(id: 1, depth: 9, kind: GemKind.star)],
      ]);
      step(sim);
      void cameraAt(double depth) {
        sim.state
          ..cameraDepth = depth
          ..previousCameraDepth = depth;
        scene.draw(sim.state, 1);
      }

      cameraAt(8.7);
      expect(rims(), isEmpty);
      cameraAt(8.2);
      expect(rims().single.fade, inExclusiveRange(0, 0.7));
      scene.restart();
      expect(rims(), isEmpty);
      scene.draw(FakeState(), 0);
      expect(rims(), isEmpty);
    });

    test('takes the place of the oldest when 9 gems break at once', () {
      final sim = inWorld(11, [
        [
          for (var i = 0; i < 9; i++)
            FakeGem(id: i, depth: 9.0 + i, kind: GemKind.star),
        ],
      ]);
      step(sim);
      scene.draw(sim.state, 1);
      final depths = [for (final rim in rims()) placeOf(rim).y.round()]..sort();
      expect(depths, [for (var i = 1; i < 9; i++) 9 + i]);
    });
  });

  test('they are never large in front of the camera', () {
    final sim = breaker([
      [FakeGem(id: 1, depth: 9)],
    ]);
    step(sim);
    void cameraAt(double depth) {
      sim.state
        ..cameraDepth = depth
        ..previousCameraDepth = depth;
      scene.draw(sim.state, 1);
    }

    cameraAt(8.8);
    expect(pieces(), isEmpty);
    cameraAt(8.2);
    expect(pieces().map((part) => part.fade), everyElement(lessThan(0.7)));
    cameraAt(7);
    expect(pieces().map((part) => part.fade), everyElement(1));
  });

  test('where they are does not depend on the pictures before', () {
    List<Object> after(List<double> alphas) {
      scene.restart();
      final sim = breaker([
        [FakeGem(id: 1, depth: 12)],
        [FakeGem(id: 2, depth: 14, x: 1)],
      ]);
      for (var i = 0; i < 25; i++) {
        step(sim);
        for (final alpha in alphas) {
          scene.draw(sim.state, alpha);
        }
      }
      scene.draw(sim.state, 0.4);
      return [for (final part in pieces()) (part.fade, '${part.matrix}')]
        ..sort((a, b) => '$a'.compareTo('$b'));
    }

    final once = after(const []);
    expect(once, hasLength(16));
    expect(after(const [0, 0.3, 0.9]), once);
  });
}
