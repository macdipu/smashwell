// Gems and power-ups with their own models, and gems that fly apart, in real
// pixels and in real rooms. Pictures come with --dart-define=PICTURES=<folder>.
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' show Color;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:smashwell/render/open_world/colour_maths.dart';
import 'package:smashwell/render/well/well_models.dart';
import 'package:smashwell_core/smashwell_core.dart';

import '../well/fake_sim.dart';
import '../well/obstacle_room.dart';
import 'harness.dart';
import 'open_stage.dart';

void main() {
  if (!setUpGpuTests('gems')) return;

  void stageTest(
    String name,
    Set<int> open,
    Future<void> Function(OpenStage stage) body,
  ) => testWidgets(name, (tester) async {
    final stage = OpenStage(tester, open);
    await stage.open();
    if (OpenStage.large) stage.showLarge();
    await body(stage);
  });

  /// Which pixels differ between two pictures.
  Set<int> changed(ByteData a, ByteData b) => {
    for (var i = 0; i < OpenStage.width * OpenStage.height; i++)
      if ([
        0,
        1,
        2,
      ].any((c) => (a.getUint8(4 * i + c) - b.getUint8(4 * i + c)).abs() > 5))
        i,
  };

  /// How far [pixels] of two pictures are from each other, on average.
  double meanChange(ByteData a, ByteData b, Set<int> pixels) {
    Color at(ByteData image, int i) => Color.fromARGB(
      255,
      image.getUint8(4 * i),
      image.getUint8(4 * i + 1),
      image.getUint8(4 * i + 2),
    );
    var sum = 0.0;
    for (final i in pixels) {
      sum += colourDistance(at(a, i), at(b, i));
    }
    return sum / pixels.length;
  }

  /// The picture as it is now, but without the rims of broken gems.
  Future<ByteData> withoutRims(OpenStage stage) async {
    final shown = [
      for (final slot in stage.renderer.slots)
        if (slot.visible && slot.look.rimOnly) slot,
    ];
    expect(shown, isNotEmpty);
    for (final slot in shown) {
      slot.visible = false;
    }
    final image = await stage.picture();
    for (final slot in shown) {
      slot.visible = true;
    }
    return image;
  }

  /// A gem that breaks in the next step.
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

  stageTest('nothing jumps when a gem breaks, and then it flies apart', {}, (
    stage,
  ) async {
    for (final (world, kind) in [
      for (final kind in GemKind.values) (1, kind),
      // With a white rim.
      (2, GemKind.jade),
      (7, GemKind.jade),
      (11, GemKind.star),
      (12, GemKind.amber),
    ]) {
      final where = 'world $world, ${kind.name}';
      final rims = world == 1 ? 0 : 1;
      stage.scene.restart();
      final state = openState(world: world, start: 0, into: 10);
      final camera = state.cameraDepth;
      final empty = await stage.draw(state);
      final calls = stage.calls;
      final gem = FakeGem(id: 5, depth: camera + 4, x: 0.5, z: 0.4, kind: kind);
      state.gems.add(gem);
      stage.scene.afterStep(state, const []);
      final before = await stage.draw(state, 'break_w${world}_before');
      final whole = changed(empty, before);
      expect(whole.length, greaterThan(3000));
      expect(stage.calls - calls, 1 + rims);

      stage.scene.restart();
      gem.isBroken = true;
      stage.scene.afterStep(state, [hit(gem)]);
      final after = await stage.draw(state, 'break_w${world}_0');
      final broken = changed(empty, after);
      expect(
        whole.difference(broken).length + broken.difference(whole).length,
        lessThan(whole.length * 0.03),
        reason: '$where: the same outline',
      );
      final shift = meanChange(before, after, whole);
      debugPrint('$where: the colours shift by ${shift.toStringAsFixed(3)}');
      expect(shift, lessThan(0.02), reason: '$where: the same colours');
      // Each piece costs one draw call, at the hit and while it fades, and a
      // rim that leaves costs one more.
      expect(stage.calls - calls, WellModels.gemPieces + rims);

      // What the rim adds to the picture gets less in every step.
      if (rims > 0) {
        var image = after;
        var last = double.infinity;
        for (var i = 0; i < 5; i++) {
          final without = await withoutRims(stage);
          final edge = changed(without, image);
          final now = edge.length * meanChange(without, image, edge);
          debugPrint('$where, step $i: rim ${now.round()}');
          expect(now, lessThan(last), reason: '$where, step $i');
          last = now;
          stage.scene.afterStep(state, const []);
          image = await stage.draw(state, 'break_w${world}_${i + 1}');
        }
        expect(stage.calls - calls, WellModels.gemPieces);
      }
      for (var i = rims * 5; i < 18; i++) {
        stage.scene.afterStep(state, const []);
      }
      final flying = changed(empty, await stage.draw(state));
      expect(stage.calls - calls, WellModels.gemPieces);
      double reach(Set<int> pixels) {
        final xs = pixels.map((i) => i % OpenStage.width);
        return (xs.reduce(math.max) - xs.reduce(math.min)).toDouble();
      }

      expect(reach(flying), greaterThan(reach(whole) * 1.4));
      for (var i = 0; i < 90; i++) {
        stage.scene.afterStep(state, const []);
      }
      expect(changed(empty, await stage.draw(state)), isEmpty);
    }
  });

  // The worst case of all gems in the walled worlds 1 to 12: dark blue walls
  // are close to jade in the shade, and glass above it makes both paler.
  stageTest('jade stands out under glass in the walled world 7', {}, (
    stage,
  ) async {
    stage.lookClosely();
    const down = 7.0;
    var least = double.infinity;
    for (final into in [40.0, 63.0]) {
      FakeState state() =>
          openState(world: 7, start: 0, into: into)
            ..panes.add(FakePane(id: 1, depth: into + down - 1.5));
      stage.scene.restart();
      final behind = await stage.draw(state());
      for (var turn = 0; turn < 4; turn++) {
        final places = [
          for (var i = 0; i < 6; i++)
            (
              x: 1.6 * math.sin((i + turn / 2) * math.pi / 3),
              z: -1.6 * math.cos((i + turn / 2) * math.pi / 3),
            ),
        ];
        final image = await stage.draw(
          state()
            ..gems.addAll([
              for (final (:x, :z) in places)
                FakeGem(
                  id: turn,
                  depth: into + down,
                  x: x,
                  z: z,
                  kind: GemKind.jade,
                ),
            ]),
        );
        for (final (:x, :z) in places) {
          final value = stage.contrast(
            behind,
            image,
            down,
            x: x,
            z: z,
            within: 0.7,
          );
          least = math.min(least, value);
        }
      }
    }
    debugPrint('jade under glass in world 7: ${least.toStringAsFixed(3)}');
    expect(least, greaterThan(0.16));
  });

  stageTest('the outlines tell all gems and the Feather apart', {}, (
    stage,
  ) async {
    final state = openState(world: 1, start: 0, into: 10);
    final camera = state.cameraDepth;
    final empty = await stage.draw(state);
    final outlines = <String, Set<int>>{};
    for (final kind in GemKind.values) {
      state.gems
        ..clear()
        ..add(FakeGem(id: 0, depth: camera + 4, kind: kind));
      outlines[kind.name] = changed(empty, await stage.draw(state));
    }
    state.gems.clear();
    for (final kind in [PowerUpKind.feather, PowerUpKind.rain]) {
      state.powerUps
        ..clear()
        ..add(FakePowerUp(id: 0, depth: camera + 4, kind: kind));
      outlines[kind.name] = changed(empty, await stage.draw(state));
    }
    final names = outlines.keys.toList();
    for (final a in names) {
      for (final b in names) {
        if (a == b) continue;
        final (p, q) = (outlines[a]!, outlines[b]!);
        final same = p.intersection(q).length / p.union(q).length;
        expect(same, lessThan(0.85), reason: '$a and $b');
      }
    }
  });

  for (final world in [1, 2]) {
    stageTest('close by in world $world', {2}, (stage) async {
      if (!OpenStage.large) {
        markTestSkipped('Only draws pictures.');
        return;
      }
      FakeState state() =>
          openState(world: world, start: world == 1 ? 0 : 720, into: 40);
      final whole = state();
      final camera = whole.cameraDepth;
      const spots = [(-0.9, -2.0), (0.9, -2.0), (-0.9, 0.0)];
      for (final (i, (x, z)) in spots.indexed) {
        whole
          ..gems.add(
            FakeGem(
              id: i,
              depth: camera + 4,
              x: x,
              z: z,
              kind: GemKind.values[i],
            ),
          )
          ..powerUps.add(
            FakePowerUp(
              id: i,
              depth: camera + 4,
              x: [0.9, -0.9, 0.9][i],
              z: [0.0, 1.8, 1.8][i],
              kind: PowerUpKind.values[i],
            ),
          );
      }
      await stage.draw(whole, 'w0${world}_close');
      final breaking = state();
      final gems = [
        for (final (i, (x, z)) in const [
          (-0.8, -1.8),
          (0.8, 0.0),
          (-0.6, 1.8),
        ].indexed)
          FakeGem(id: i, depth: camera + 6, x: x, z: z, kind: GemKind.values[i])
            ..isBroken = true,
      ];
      stage.scene
        ..restart()
        ..afterStep(breaking, [for (final gem in gems) hit(gem)]);
      for (var step = 0; step <= 60; step++) {
        if (const {0, 4, 10, 20, 40, 60}.contains(step)) {
          await stage.draw(breaking, 'w0${world}_break_$step');
        }
        stage.scene.afterStep(breaking, const []);
      }
    });

    stageTest('real rooms of world $world are inside the limits', {2}, (
      stage,
    ) async {
      final glass = await stage.tester.runAsync(
        () => WellModels.loadShards(rootBundle),
      );
      Map<String, String> texts(String folder) => {
        for (final file in Directory(folder).listSync().whereType<File>().where(
          (file) => file.path.endsWith('.json'),
        ))
          if (file.uri.pathSegments.last case final name
              when name != 'w01_room.json')
            name: file.readAsStringSync(),
      };
      final segments = loadSegments(texts('assets/levels'), stage.balance);
      final builder = RoomBuilder(
        stage.balance,
        segments: segments,
        safeRooms: loadSafeRooms(
          texts('assets/levels/safe'),
          segments,
          stage.balance,
        ),
      );
      // With balls to spare, because this player crashes often.
      final rules = Balance.parse(
        File('assets/config/balance.json')
            .readAsStringSync()
            .replaceFirst('"startBalls": 30', '"startBalls": 999'),
      );
      final sim = WellGameSim(
        rules,
        seed: 9,
        glass: glass!,
        rooms: RunRooms(builder, seed: 9, firstWorld: world).planOf,
      );
      var (calls, triangles, shards, broken) = (0, 0, 0, 0);
      final kinds = <GemKind>{};
      final seen = <PowerUpKind>{};
      while (sim.state.phase == RunPhase.playing &&
          sim.state.world == world &&
          sim.state.room <= 2) {
        final state = sim.state;
        // Aims at the next gem or pane.
        if (state.step % 14 == 0) {
          bool near(double depth, double reach) =>
              depth > state.cameraDepth + 3 &&
              depth < state.cameraDepth + reach;
          final gem = state.gems
              .where((gem) => !gem.isBroken && near(gem.depth, 13))
              .firstOrNull;
          final item = state.powerUps
              .where((item) => !item.isCollected && near(item.depth, 13))
              .firstOrNull;
          final pane = state.panes
              .where((pane) => pane.isWhole && near(pane.depth, 8))
              .firstOrNull;
          if (gem != null) {
            throwAt(sim, gem.x, gem.depth, gem.z);
          } else if (item != null && state.step % 28 == 0) {
            throwAt(sim, item.x, item.depth, item.z);
          } else if (pane != null) {
            throwAt(sim, 0.1, pane.depth, 0.1);
          }
        }
        var breaks = false;
        final events = sim.step();
        stage.scene.afterStep(state, events);
        for (final event in events) {
          if (event is GemBroken) {
            broken++;
            kinds.add(event.kind);
            breaks = true;
          }
        }
        final inView = state.powerUps.where(
          (item) =>
              !item.isCollected &&
              item.depth > state.cameraDepth &&
              item.depth < state.cameraDepth + 30,
        );
        seen.addAll(inView.map((item) => item.kind));
        if (!breaks && state.step % 120 != 12) continue;
        final name = state.step % 300 < 30 || inView.isNotEmpty && breaks
            ? 'w0${world}_run_${'${state.step}'.padLeft(5, '0')}'
            : null;
        await stage.draw(state, name);
        calls = math.max(calls, stage.calls);
        triangles = math.max(triangles, stage.triangles);
        shards = math.max(shards, stage.scene.liveShards);
      }
      debugPrint(
        'world $world, ${sim.state.step} steps to room ${sim.state.room}: '
        '$broken gems broken of ${kinds.map((k) => k.name)}, '
        '${seen.map((k) => k.name)} seen, at most $calls calls, $triangles '
        'triangles and $shards flying shards',
      );
      expect(broken, greaterThan(15));
      expect(sim.state.room, 3);
      expect(kinds, contains(GemKind.amber));
      if (world == 2) {
        expect(kinds, contains(GemKind.jade));
        expect(seen, contains(PowerUpKind.feather));
      }
      expect(calls, lessThanOrEqualTo(200));
      expect(triangles, lessThanOrEqualTo(60000));
      expect(shards, lessThanOrEqualTo(60));
    });
  }
}
