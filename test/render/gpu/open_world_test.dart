// The open worlds in the real scene, with the kit of world 2. Pictures of them
// come with --dart-define=PICTURES=<folder>.
import 'dart:math' as math;

import 'package:flame_3d/core.dart' show Vector3;
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smashwell/render/flame3d/scene_batch.dart';
import 'package:smashwell/render/flame3d/scene_part.dart';
import 'package:smashwell/render/open_world/kit.dart';
import 'package:smashwell/render/open_world/kit_library.dart';
import 'package:smashwell/render/well/flying_shards.dart';
import 'package:smashwell_core/smashwell_core.dart';

import '../well/fake_sim.dart';
import '../well/obstacle_room.dart';
import '../well/watched_renderer.dart';
import 'harness.dart';
import 'in_world.dart';
import 'open_stage.dart';
import 'stands_out.dart';

void main() {
  if (!setUpGpuTests('open worlds')) return;

  void openTest(
    String name,
    Set<int> open,
    Future<void> Function(OpenStage stage) body, {
    Timeout? timeout,
  }) => testWidgets(name, (tester) async {
    final stage = OpenStage(tester, open);
    await stage.open();
    await body(stage);
  }, timeout: timeout);

  openTest('every room of world 2 in play', {2}, (stage) async {
    if (OpenStage.large) stage.showLarge();
    for (final (room, into) in [
      (1, 6.0),
      (1, 45.0),
      (2, 90.0),
      (3, 60.0),
      (4, 30.0),
      (5, 110.0),
      // The well after it is not in view yet.
      (6, 60.0),
    ]) {
      final state = openState(
        room: room,
        into: into,
        start: 720 + 138.0 * (room - 1),
      );
      fillUsual(state);
      await stage.draw(state, 'w02_room${room}_${into.round()}');
      final cost = await stage.costOf(stage.renderer.land);
      debugPrint(
        'room $room, ${into.round()} m: ${stage.calls + cost.calls} calls, '
        'of the world ${cost.calls} and ${cost.triangles} triangles; '
        '${stage.scene.surroundings.shownHalos}',
      );
      expect(cost.calls, inInclusiveRange(10, mostLandCalls));
      expect(cost.triangles, inInclusiveRange(8000, mostLandTriangles));
      expect(stage.renderer.walls(stage.models), isEmpty);
    }
  });

  openTest('the border between two worlds', {2, 3}, (stage) async {
    if (OpenStage.large) stage.showLarge();
    for (final (name, world, end) in [
      ('well_to_open', 1, 720.0),
      ('open_to_open', 2, 1548.0),
      ('open_to_well', 3, 2484.0),
    ]) {
      for (final off in [-45.0, -20.0, -6.0, 1.0, 8.0, 16.0]) {
        final before = off < 0;
        final state = openState(
          world: before ? world : world + 1,
          room: before ? 6 : 1,
          start: before ? end - 138 : end,
          into: before ? 138 + off : off,
        );
        fillUsual(state);
        await stage.draw(state, '${name}_${off.round()}');
        final calls = stage.calls;
        final land = stage.renderer.land;
        final cost = await stage.costOf(land);
        debugPrint(
          '$name, $off m: $calls calls, of the open worlds ${cost.calls} and '
          '${cost.triangles} triangles',
        );
        expect(calls, lessThanOrEqualTo(mostCalls));
        expect(cost.calls, lessThanOrEqualTo(mostLandCalls));
        expect(cost.triangles, lessThanOrEqualTo(mostLandTriangles));
        // Walls never reach into an open world, by more than half a section.
        for (final wall in stage.renderer.walls(stage.models)) {
          // The scene is moved back to its origin every 1,000 m.
          var depth = placeOf(wall).y;
          while (depth < state.cameraDepth - 500) {
            depth += 1000;
          }
          expect(
            stage.scene.surroundings.isOpenAt(depth),
            isFalse,
            reason: '$name $off: a wall at $depth',
          );
        }
      }
    }
  });

  openTest('the fullest Calm room is inside the limits', {2}, (stage) async {
    if (OpenStage.large) stage.showLarge();
    const start = 720 + 2 * 138.0;
    var most = (calls: 0, triangles: 0);
    var land = (calls: 0, triangles: 0);
    var gems = (calls: 0, triangles: 0);
    var made = (calls: 0, triangles: 0);
    for (var into = 0.0; into < 138; into += 6) {
      stage.scene.restart();
      final state = openState(room: 3, start: start, into: into);
      fillAll(state);
      stage.breakThree(state, exploding: true);
      await stage.draw(state, into == 60 ? 'calm_full' : null);
      expect(stage.renderer.flashes, hasLength(4));
      expect(stage.scene.liveShards, FlyingShards.capacity);
      final all = (calls: stage.calls, triangles: stage.triangles);
      final cost = await stage.costOf(stage.renderer.land);
      most = larger(most, all);
      land = larger(land, cost);

      // No room does this: four explosions, and eight gems with rims in the
      // two steps after them.
      stage.breakGems(state, steps: 0, kind: GemKind.jade);
      await stage.draw(state, into == 60 ? 'calm_everything' : null);
      expect(stage.renderer.flashes, hasLength(4));
      made = larger(made, (calls: stage.calls, triangles: stage.triangles));

      // The same with pieces of gems instead of glass: at the hit, while rims
      // fade, and later.
      for (final steps in [0, 2, 12]) {
        stage.scene.restart();
        final state = openState(room: 3, start: start, into: into);
        fillAll(state);
        stage.breakGems(state, steps: steps);
        await stage.draw(state, into == 60 ? 'calm_gems_$steps' : null);
        expect(stage.scene.liveShards, FlyingShards.capacity);
        gems = larger(gems, (calls: stage.calls, triangles: stage.triangles));
      }
    }
    debugPrint(
      'fullest Calm room: at most $most with glass flying, $gems with gems, '
      'of the world $land, and $made with explosions and then gems',
    );
    expect(made.calls, lessThanOrEqualTo(mostCalls));
    expect(made.triangles, lessThanOrEqualTo(mostTriangles));
    expect(gems.calls, lessThanOrEqualTo(mostCalls));
    expect(gems.triangles, lessThanOrEqualTo(mostTriangles));
    expect(most.calls, lessThanOrEqualTo(mostCalls));
    expect(most.triangles, lessThanOrEqualTo(mostTriangles));
    expect(land.calls, inInclusiveRange(20, mostLandCalls));
    expect(land.triangles, inInclusiveRange(20000, mostLandTriangles));
  });

  for (final late in [false, true]) {
    final name = late ? 'late' : 'early';
    openTest('all $name obstacles in an open world', {2}, (stage) async {
      if (OpenStage.large) stage.showLarge();
      final plans = [
        ('test', late ? stage.rooms.lateRoom() : stage.rooms.testRoom()),
        ('full', late ? stage.rooms.fullLateRoom() : stage.rooms.fullRoom()),
      ];
      for (final (kind, plan) in plans) {
        stage.scene.restart();
        final sim = stage.rooms.start(plan);
        final random = SeededRandom(4);
        var most = (calls: 0, triangles: 0);
        var land = (calls: 0, triangles: 0);
        while (sim.state.phase == RunPhase.playing && sim.state.step < 720) {
          stage.scene.afterStep(sim.state, sim.step());
          final step = sim.state.step;
          if (kind == 'full' && step % 9 == 0) {
            sim.throwBall(
              Aim(
                x: random.nextDouble() * 4 - 2,
                depth: 8,
                z: random.nextDouble() * 4 - 2,
              ),
            );
          }
          // The button of the door at 46 m, so that it slides open.
          if (kind == 'test' && !late && step == 330) {
            throwAt(sim, 1, 38, 1.5);
          }
          if (step % 60 != 1 && !(step > 350 && step % 20 == 1)) continue;
          await stage.draw(
            InWorld(2, sim.state, room: 3),
            '${name}_${kind}_$step',
          );
          most = larger(most, (calls: stage.calls, triangles: stage.triangles));
          land = larger(land, await stage.costOf(stage.renderer.land));
        }
        debugPrint('$name $kind: at most $most, of the world $land');
        expect(most.calls, lessThanOrEqualTo(mostCalls));
        expect(most.triangles, lessThanOrEqualTo(mostTriangles));
        expect(land.calls, lessThanOrEqualTo(mostLandCalls));
        expect(land.triangles, lessThanOrEqualTo(mostLandTriangles));
      }
    });
  }

  openTest('a freed kit leaves nothing in the scene', {2}, (stage) async {
    final renderer = stage.renderer;
    final before = renderer.units.toList();
    await stage.draw(openState());
    expect(
      renderer.units.whereType<MergedUnit>().length,
      greaterThan(before.whereType<MergedUnit>().length + 4),
    );
    await stage.draw(openState(world: 4, room: 2, start: 3000));
    expect(stage.kits.loaded, isEmpty);
    expect(renderer.units, unorderedEquals(before));
  });

  openTest('a model too large to be joined fails while it loads', {2}, (
    stage,
  ) async {
    await stage.draw(openState());
    final kit = stage.kits[2]!;
    stage.renderer.upload(kit.frame, copies: OpenKit.framesTogether);
    // As a landmark, 32 of it have more corners than a draw call can count.
    expect(
      () => stage.renderer.upload(kit.ground, copies: 64),
      throwsStateError,
    );
  });

  openTest('nothing but frames is near the play zone', {2}, (stage) async {
    for (var into = 0.0; into < 138; into += 23) {
      for (final room in [3, 6]) {
        final state = openState(room: room, into: into);
        fillUsual(state);
        await stage.draw(state);
        final kit = stage.kits[2]!;
        for (final part in stage.renderer.land) {
          final shape = part.shape;
          final least = _fromAxis(part);
          if (shape == _shapeOf(kit.frame)) {
            expect(least, greaterThan(3.0));
          } else if (kit.marks.any((m) => _shapeOf(m.model) == shape) ||
              kit.things.any((m) => _shapeOf(m.model) == shape)) {
            expect(least, greaterThan(KitPiece.freeMetres - 0.001));
          }
        }
      }
    }
  });

  openTest(
    'a kit loads beside the frames, and is ready before it is drawn',
    {2},
    (stage) async {
      final kits = stage.kits;
      final state = openState(world: 1, room: 5, start: 480);
      var longest = Duration.zero;
      final whole = Stopwatch()..start();
      await stage.tester.runAsync(() async {
        stage.scene.draw(state, 1);
        // Whatever holds up this loop would hold up a frame.
        while (kits.loaded.isEmpty) {
          final wait = Stopwatch()..start();
          await Future<void>.delayed(const Duration(milliseconds: 1));
          if (wait.elapsed > longest) longest = wait.elapsed;
        }
      });
      final read = whole.elapsed;
      final frames = <Duration>[];
      while (kits[2] == null || frames.length < 12) {
        final frame = Stopwatch()..start();
        stage.scene.draw(state, 1);
        frames.add(frame.elapsed);
      }
      for (final model in kits[2]!.all) {
        final surface = (model as LoadedModel).shapes.single.surface;
        expect(surface.recreateResource, isFalse, reason: 'not on the GPU yet');
      }
      // The first frames in which the place is seen, and in which the camera is
      // there.
      final first = <Duration>[];
      for (final (room, into) in [(6, 95.0), (6, 97.0), (1, 0.5), (1, 24.0)]) {
        final frame = Stopwatch()..start();
        stage.scene.draw(
          room == 6
              ? openState(world: 1, room: 6, start: 600, depth: 120, into: into)
              : openState(into: into),
          1,
        );
        first.add(frame.elapsed);
      }
      String ms(Duration time) =>
          (time.inMicroseconds / 1000).toStringAsFixed(1);
      debugPrint(
        'kit of world 2: read in ${ms(read)} ms, the longest wait for it '
        '${ms(longest)} ms; draws while it goes to the GPU: '
        '${frames.map(ms).join(' ')} ms; first draws with it: '
        '${first.map(ms).join(' ')} ms',
      );
      expect(read, lessThan(KitLibrary.loadLimit));
    },
  );

  for (final (world, rooms) in [
    (1, [1]),
    (2, [1, 3, 6]),
    (12, [1, 6]),
  ]) {
    // World 1 is the walled well.
    openTest('everything stands out in world $world', {2, 12}, (stage) async {
      await expectStandsOut(stage, world, rooms);
    });
  }

  // The places are the worst of scans of all rooms. To scan them again, about
  // an hour: --dart-define=EDGE_SCAN=true. That takes every 1.5 m, with panes 6
  // to 9 m away whose number changes from one to the next. EDGE_WORLD scans
  // another world, with the models of world 2.
  openTest(
    'the edge of glass stands out in all rooms of world $_edgeWorld',
    {_edgeWorld},
    (stage) async {
      stage.lookClosely();
      final world = stage.source.worlds.single;
      final length = stage.balance.roomDepth(world);
      final places = _edgeScan
          ? [
              for (var room = 1; room <= roomsPerWorld; room++)
                for (var n = 0; n * 1.5 < length; n++)
                  for (final (i, down) in _edgeDistances.indexed)
                    (room, n * 1.5, down, _edgePanes[(n * 3 + i) % 7]),
            ]
          : _worstEdges;
      final found = <String, double>{};
      (int, double)? drawn;
      late ByteData empty;
      for (final (room, into, down, id) in places) {
        FakeState state() => openState(
          world: world,
          room: room,
          start: startOf(stage, world) + (room - 1) * length,
          depth: length,
          into: into,
        );
        if ((room, into) != drawn) empty = await stage.draw(state());
        drawn = (room, into);
        final now = state();
        now.panes.add(FakePane(id: id, depth: now.cameraDepth + down));
        final image = await stage.draw(now);
        found['room $room, $into m, pane $id $down m away'] = stage.contrast(
          empty,
          image,
          down,
          rim: true,
        );
      }
      final worst = found.entries.toList()
        ..sort((a, b) => a.value.compareTo(b.value));
      for (final MapEntry(:key, :value) in worst.take(30)) {
        debugPrint('world $world, $key: ${value.toStringAsFixed(4)}');
      }
      expect(
        worst.first.value,
        greaterThanOrEqualTo(0.25),
        reason: worst.first.key,
      );
    },
    timeout: const Timeout(Duration(hours: 3)),
  );

  // Its second light leads there. Worlds 2 and 12 are measured above. Only the
  // edge of glass at 7 m comes near its limit, so one place is enough for each
  // world: in 7 and 24, the nearest to it, the worst of 24 places.
  for (var world = 1; world <= 24; world++) {
    if (world == 2 || world == 12) continue;
    openTest(
      'everything stands out in the Test room of world $world',
      {world},
      (stage) async {
        if (OpenStage.large) {
          stage.showLarge();
          final length = stage.balance.roomDepth(world);
          final state = openState(
            world: world,
            room: 6,
            into: 60,
            start: startOf(stage, world) + 5 * length,
            depth: length,
          );
          fillUsual(state);
          await stage.draw(state, 'w${'$world'.padLeft(2, '0')}_test');
        }
        await expectStandsOut(
          stage,
          world,
          [6],
          places: [if (world == 7) 0.52 else 0.4],
          depths: const [7],
        );
      },
    );
  }
}

/// Scans whole rooms instead of their worst places.
const _edgeScan = bool.fromEnvironment('EDGE_SCAN');
const _edgeWorld = int.fromEnvironment('EDGE_WORLD', defaultValue: 2);

const _edgeDistances = [6.0, 6.5, 7.0, 7.5, 8.0, 9.0];
const _edgePanes = [1, 2, 3, 4, 6, 8, 11];

/// The room of world 2, metres into it, how far below the camera the pane is,
/// and its number, from which the turn of its frame follows.
const _worstEdges = [
  // Under 0.25 while landmarks, props and halos had all of the main light.
  (1, 133.5, 6.0, 2),
  (1, 135.0, 6.0, 6),
  (2, 67.5, 6.0, 3),
  (2, 130.5, 6.0, 3),
  (3, 37.5, 7.0, 1),
  (3, 39.75, 6.0, 8),
  (3, 49.5, 6.0, 2),
  (4, 6.25, 6.0, 2),
  (4, 7.5, 7.0, 4),
  (5, 97.5, 8.0, 4),
  (5, 133.5, 6.0, 2),
  // Still in the light of Push, then while the lights change.
  (6, 0.0, 7.5, 1),
  (6, 0.0, 8.0, 4),
  (6, 4.5, 8.0, 1),
  (6, 42.0, 7.0, 1),
  (6, 42.0, 7.0, 4),
  (6, 43.5, 7.0, 6),
  (6, 93.0, 6.5, 1),
  (6, 103.5, 7.0, 6),
  (6, 106.5, 6.5, 1),
];

Object _shapeOf(Object model) => (model as LoadedModel).shapes.single;

/// The distance of the nearest corner of [part] from the axis.
double _fromAxis(PlacedPart part) {
  final at = part.shape.surface.positions;
  var least = double.infinity;
  final corner = Vector3.zero();
  for (var i = 0; i < at.length; i += 3) {
    corner.setValues(at[i], at[i + 1], at[i + 2]);
    part.matrix.transform3(corner);
    least = math.min(
      least,
      math.sqrt(corner.x * corner.x + corner.z * corner.z),
    );
  }
  return least;
}
