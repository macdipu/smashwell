// The looks of glass, gems and loose pieces near the border of a turned world,
// in the whole scene. The camera is in world 2, and world 1 was turned land.
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:smashwell/render/open_world/kit_library.dart';
import 'package:smashwell/render/scene_renderer.dart';
import 'package:smashwell/render/turned_world/turned_style.dart';
import 'package:smashwell/render/well/flying_metal.dart';
import 'package:smashwell/render/well/obstacle_looks.dart';
import 'package:smashwell/render/well/picture_gravity.dart';
import 'package:smashwell/render/well/well_models.dart';
import 'package:smashwell/render/well/well_scene.dart';
import 'package:smashwell/render/well/world_look.dart';
import 'package:smashwell_core/smashwell_core.dart';

import '../open_world/kits.dart';
import '../well/fake_renderer.dart';
import '../well/fake_sim.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final balance = Balance.parse(
    File('assets/config/balance.json').readAsStringSync(),
  );
  final day = WorldLook.turned(TurnedStyle.snowVillage.haze);
  final night = WorldLook.open(2);

  late FakeRenderer renderer;
  late WellModels models;
  late KitLibrary kits;
  late WellScene scene;

  setUp(() async {
    renderer = FakeRenderer();
    models = await WellModels.load(renderer);
    kits = KitLibrary(BorrowedKits.ofGame());
    scene = WellScene(renderer, models, balance, kits: kits);
  });

  FakeState at(int world, int room, double into) => FakeState()
    ..world = world
    ..room = room
    ..roomStartDepth = 1000
    ..roomEndDepth = 1138
    ..previousCameraDepth = 1000 + into
    ..cameraDepth = 1000 + into;

  Future<void> draw(FakeState state) async {
    scene.draw(state, 1);
    await kits.allSettled();
    for (var i = 0; i < 60; i++) {
      kits.uploadOne(renderer);
    }
    kits.forgetFailures();
    scene.draw(state, 1);
  }

  /// 20 m into world 2. What is nearer than 1077.8 m came into view while the
  /// haze was pale.
  const near = 1030.0;
  const far = 1080.0;
  FakeState border() => at(2, 1, 20);

  Iterable<FakePart> shownAt(double depth) =>
      renderer.slots.where((slot) => slot.visible && slot.depth == depth);

  GemBroken hit(FakeGem gem) => GemBroken(
    gemId: gem.id,
    kind: gem.kind,
    ballsGained: 1,
    ballsLeft: 30,
    streak: 1,
    x: gem.x,
    depth: gem.depth,
    z: gem.z,
  );

  PaneBroken broken(FakePane pane) => PaneBroken(
    paneId: pane.id,
    type: pane.type,
    cause: BreakCause.ball,
    releasedShards: const [0, 1, 2],
    x: 0,
    depth: pane.depth,
    z: 0,
  );

  (Object, Object, Object, Object) colours(SceneLook look) =>
      (look.color, look.finish, look.edgeColor, look.rimWidth);

  test('gems and power-ups', () async {
    for (final (depth, look) in [(near, day), (far, night)]) {
      final state = border();
      for (final kind in GemKind.values) {
        state.gems.add(FakeGem(id: kind.index, depth: depth, kind: kind));
      }
      for (final kind in PowerUpKind.values) {
        state.powerUps.add(
          FakePowerUp(id: kind.index, depth: depth, kind: kind),
        );
      }
      await draw(state);
      expect([
        for (final slot in shownAt(depth))
          if (slot.look!.finish != SceneFinish.land) colours(slot.look!),
      ], unorderedEquals([...look.gems, ...look.powerUps].map(colours)));
    }
  });

  Iterable<SceneLook?> glassLooks(SceneModel model) => {
    for (final part in renderer.batched)
      if (part.visible && identical(part.model, model)) part.look,
  };

  test('cracked panes, also when sets of another look are free', () async {
    // Sets with the old look are there from the start.
    for (final type in [PaneType.thick, PaneType.flat, PaneType.frosted]) {
      FakePane crack(double depth) =>
          FakePane(id: depth.round(), depth: depth, type: type)
            ..released.add(0);
      final model = models.brokenPane(type, 1);
      await draw(border()..panes.add(crack(near)));
      expect(glassLooks(model), {DayLooks.glass(type)});
      await draw(border()..panes.add(crack(far)));
      expect(glassLooks(model), {ItemLooks.glass(type)});
      // And now sets with both looks are free.
      await draw(border()..panes.add(crack(near)));
      expect(glassLooks(model), {DayLooks.glass(type)});
    }
  });

  test('an iris pane has no round line, whole or not', () async {
    for (final state in [at(1, 3, 20), border()]) {
      final pane = FakePane(id: 1, depth: near, type: PaneType.iris);
      await draw(state..panes.add(pane));
      final blades = {
        for (final part in renderer.batched)
          if (part.visible) part.look,
      };
      expect(blades, {ItemLooks.flatGlass});
      pane.released.add(0);
      await draw(state);
      expect(glassLooks(models.brokenPane(PaneType.iris, 1)), {
        ItemLooks.flatGlass,
      });
    }
  });

  test('loose shards', () async {
    for (final type in PaneType.values) {
      final state = border()
        ..panes.add(FakePane(id: 1, depth: near, type: type))
        ..panes.add(FakePane(id: 2, depth: far, type: type));
      await draw(state);
      for (final (pane, look) in [
        (state.panes.first, DayLooks.shard(type)),
        (state.panes.last, ItemLooks.glass(type)),
      ]) {
        scene
          ..restart()
          ..draw(state, 1);
        final before = {
          for (final slot in renderer.slots)
            if (slot.visible) slot,
        };
        pane.released.addAll([0, 1, 2]);
        scene
          ..afterStep(state, [broken(pane)])
          ..draw(state, 1);
        final loose = renderer.slots.where(
          (slot) =>
              slot.visible &&
              !before.contains(slot) &&
              identical(slot.model, models.brokenPane(type, 1)),
        );
        expect(loose, hasLength(3), reason: '$type');
        expect({for (final slot in loose) slot.look}, {look}, reason: '$type');
        pane.released.clear();
      }
    }
  });

  test('rims that stay for a moment', () async {
    final state = border();
    await draw(state);
    for (final kind in GemKind.values) {
      for (final (depth, rim) in [
        (near, DayLooks.leavingRim),
        (far, night.leavingRim(kind)),
      ]) {
        final gem = FakeGem(id: 1, depth: depth, kind: kind);
        scene
          ..restart()
          ..afterStep(state, [hit(gem)])
          ..draw(state, 1);
        final rims = [
          for (final slot in shownAt(depth))
            if (slot.look!.rimOnly) slot.look,
        ];
        expect(rims, [?rim], reason: '$kind at $depth');
      }
    }
  });

  test('loose shards go on falling as they began', () async {
    // The same pane breaks just before the border, and the camera goes on into
    // world 2, or stays.
    Future<List<({double x, double depth, double z})>> flight({
      required bool crosses,
    }) async {
      final pane = FakePane(id: 1, depth: 1150)..released.addAll([0, 1, 2]);
      final state = at(1, 6, 137)..panes.add(pane);
      await draw(state);
      scene
        ..restart()
        ..draw(state, 1)
        ..afterStep(state, [broken(pane)]);
      if (crosses) {
        state
          ..world = 2
          ..room = 1
          ..roomStartDepth = 1138
          ..roomEndDepth = 1276
          ..previousCameraDepth = 1138.5
          ..cameraDepth = 1138.5;
      }
      await draw(state);
      for (var step = 0; step < 50; step++) {
        scene
          ..afterStep(state, const [])
          ..draw(state, 1);
      }
      final model = models.brokenPane(PaneType.flat, 1);
      return [
        for (final slot in renderer.slots)
          if (slot.visible && identical(slot.model, model))
            (x: slot.x, depth: slot.depth, z: slot.z),
      ];
    }

    final stays = await flight(crosses: false);
    expect(stays, hasLength(3));
    expect(stays.every((shard) => shard.z > 1), isTrue);
    expect(await flight(crosses: true), stays);
  });

  test('loose metal goes on falling as it began', () {
    final aside = PictureGravity.inLand(9.8, 0.1);
    List<(double, double)> flight({required bool changes}) {
      final renderer = FakeRenderer();
      final slots = renderer.addSlots(
        FlyingMetal.capacity,
        models.obstacles.rods,
        ObstacleLooks.rods,
      );
      final metal = FlyingMetal(slots, gravity: aside)
        ..releaseRod(
          models.obstacles.rods,
          ObstacleLooks.rods,
          owner: 1,
          rod: 0,
          x: 3,
          depth: 20,
          z: 0,
          turn: 0,
          crash: false,
          fallSpeed: 4,
          now: 0,
        );
      if (changes) metal.gravity = const PictureGravity.down(9.8);
      metal.draw(now: 0.8, cameraDepth: 10);
      return [
        for (final slot in renderer.slots)
          if (slot.visible) (slot.depth, slot.z),
      ];
    }

    final own = flight(changes: false);
    expect(own, hasLength(1));
    expect(own.single.$2.abs(), greaterThan(math.sqrt1_2));
    expect(flight(changes: true), own);
  });
}
