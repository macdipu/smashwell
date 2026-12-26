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
import 'package:smashwell/render/well/world_look.dart';
import 'package:smashwell_core/smashwell_core.dart';

import '../well/fake_sim.dart';
import '../well/obstacle_room.dart';
import '../well/watched_renderer.dart';
import 'harness.dart';
import 'in_world.dart';
import 'open_stage.dart';

/// The limits of `docs/decisions.md` and `docs/assets.md`.
const _mostCalls = 200;
const _mostLandCalls = 70;
const _mostLandTriangles = 30000;
const _mostTriangles = 60000;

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
      _fill(state);
      await stage.draw(state, 'w02_room${room}_${into.round()}');
      final cost = await stage.costOf(stage.renderer.land);
      debugPrint(
        'room $room, ${into.round()} m: ${stage.calls + cost.calls} calls, '
        'of the world ${cost.calls} and ${cost.triangles} triangles; '
        '${stage.scene.surroundings.shownHalos}',
      );
      expect(cost.calls, inInclusiveRange(10, _mostLandCalls));
      expect(cost.triangles, inInclusiveRange(8000, _mostLandTriangles));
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
        _fill(state);
        await stage.draw(state, '${name}_${off.round()}');
        final calls = stage.calls;
        final land = stage.renderer.land;
        final cost = await stage.costOf(land);
        debugPrint(
          '$name, $off m: $calls calls, of the open worlds ${cost.calls} and '
          '${cost.triangles} triangles',
        );
        expect(calls, lessThanOrEqualTo(_mostCalls));
        expect(cost.calls, lessThanOrEqualTo(_mostLandCalls));
        expect(cost.triangles, lessThanOrEqualTo(_mostLandTriangles));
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
      most = _larger(most, all);
      land = _larger(land, cost);

      // No room does this: four explosions, and eight gems with rims in the
      // two steps after them.
      stage.breakGems(state, steps: 0, kind: GemKind.jade);
      await stage.draw(state, into == 60 ? 'calm_everything' : null);
      expect(stage.renderer.flashes, hasLength(4));
      made = _larger(made, (calls: stage.calls, triangles: stage.triangles));

      // The same with pieces of gems instead of glass: at the hit, while rims
      // fade, and later.
      for (final steps in [0, 2, 12]) {
        stage.scene.restart();
        final state = openState(room: 3, start: start, into: into);
        fillAll(state);
        stage.breakGems(state, steps: steps);
        await stage.draw(state, into == 60 ? 'calm_gems_$steps' : null);
        expect(stage.scene.liveShards, FlyingShards.capacity);
        gems = _larger(gems, (calls: stage.calls, triangles: stage.triangles));
      }
    }
    debugPrint(
      'fullest Calm room: at most $most with glass flying, $gems with gems, '
      'of the world $land, and $made with explosions and then gems',
    );
    expect(made.calls, lessThanOrEqualTo(_mostCalls));
    expect(made.triangles, lessThanOrEqualTo(_mostTriangles));
    expect(gems.calls, lessThanOrEqualTo(_mostCalls));
    expect(gems.triangles, lessThanOrEqualTo(_mostTriangles));
    expect(most.calls, lessThanOrEqualTo(_mostCalls));
    expect(most.triangles, lessThanOrEqualTo(_mostTriangles));
    expect(land.calls, inInclusiveRange(20, _mostLandCalls));
    expect(land.triangles, inInclusiveRange(20000, _mostLandTriangles));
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
          most = _larger(most, (
            calls: stage.calls,
            triangles: stage.triangles,
          ));
          land = _larger(land, await stage.costOf(stage.renderer.land));
        }
        debugPrint('$name $kind: at most $most, of the world $land');
        expect(most.calls, lessThanOrEqualTo(_mostCalls));
        expect(most.triangles, lessThanOrEqualTo(_mostTriangles));
        expect(land.calls, lessThanOrEqualTo(_mostLandCalls));
        expect(land.triangles, lessThanOrEqualTo(_mostLandTriangles));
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
        _fill(state);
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
      await _expectContrast(stage, world, rooms);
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
          start: _startOf(stage, world) + (room - 1) * length,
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
            start: _startOf(stage, world) + 5 * length,
            depth: length,
          );
          _fill(state);
          await stage.draw(state, 'w${'$world'.padLeft(2, '0')}_test');
        }
        await _expectContrast(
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

/// Where [world] begins in a run from world 1. What stands around the play zone
/// follows from the depth, so other depths show places that never occur.
double _startOf(OpenStage stage, int world) => [
  for (var before = 1; before < world; before++)
    roomsPerWorld * stage.balance.roomDepth(before),
].fold(0, (sum, depth) => sum + depth);

/// What a player usually sees.
void _fill(FakeState state) {
  final camera = state.cameraDepth;
  state.panes.addAll([
    FakePane(id: 1, depth: camera + 5.5, pattern: 2)..released.add(3),
    FakePane(id: 2, depth: camera + 11.5),
    FakePane(id: 3, depth: camera + 20, type: PaneType.gap),
    FakePane(id: 4, depth: camera + 30),
    FakePane(id: 5, depth: camera + 40, type: PaneType.gap),
  ]);
  state.gems.addAll([
    FakeGem(id: 1, depth: camera + 4.5, x: -0.9, z: 1.3),
    FakeGem(id: 2, depth: camera + 4.5, x: 0.9, z: -1, kind: GemKind.jade),
    FakeGem(id: 3, depth: camera + 4.5, x: -0.9, z: -1.3, kind: GemKind.star),
    FakeGem(id: 4, depth: camera + 16, x: 1, z: 0.5),
  ]);
}

typedef _Cost = ({int calls, int triangles});

_Cost _larger(_Cost a, _Cost b) => (
  calls: math.max(a.calls, b.calls),
  triangles: math.max(a.triangles, b.triangles),
);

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

/// Draws each thing at 7, 15 and 30 m with several backgrounds, and compares
/// its pixels with what is behind it.
Future<void> _expectContrast(
  OpenStage stage,
  int world,
  List<int> rooms, {
  List<double> places = const [0.15, 0.4, 0.65, 0.9],
  List<double> depths = const [7, 15, 30],
}) async {
  final isWalled = !stage.source.worlds.contains(world);
  final start = _startOf(stage, world);
  stage.lookClosely();
  final length = stage.balance.roomDepth(world);
  final found = <String, double>{};
  for (final room in rooms) {
    for (final (place, part) in places.indexed) {
      // So that gems show other facets, and power-ups rock from level to their
      // steepest.
      stage.scene.restart();
      for (var i = 0; i < 11 * place; i++) {
        stage.scene.afterStep(openState(), const []);
      }
      final camera = start + (room - 1 + part) * length;
      FakeState state() => openState(
        world: world,
        room: room,
        start: start + (room - 1) * length,
        depth: length,
        into: camera - start - (room - 1) * length,
      );
      final empty = await stage.draw(state());
      for (final depth in depths) {
        Future<void> measure(
          String what,
          void Function(FakeState state) put, {
          ByteData? behind,
          bool rim = false,
        }) async {
          final now = state();
          put(now);
          final value = stage.contrast(
            behind ?? empty,
            await stage.draw(now),
            depth,
            rim: rim,
          );
          final key = '$what at ${depth.round()} m';
          found[key] = math.min(found[key] ?? 1, value);
        }

        // All gems and power-ups in a circle, alone, 1.5 m above glass and
        // 1.5 m below it.
        for (final (where, glass) in [
          ('', null),
          (' on glass', 1.5),
          (' behind glass', -1.5),
        ]) {
          final bare = state();
          final full = state();
          if (glass != null) {
            for (final s in [bare, full]) {
              s.panes.add(FakePane(id: 1, depth: camera + depth + glass));
            }
          }
          const names = [...GemKind.values, ...PowerUpKind.values];
          double x(int i) => 1.6 * math.sin(i * math.pi / 3);
          double z(int i) => -1.6 * math.cos(i * math.pi / 3);
          for (final (i, kind) in names.indexed) {
            if (kind is GemKind) {
              full.gems.add(
                FakeGem(
                  id: i,
                  depth: camera + depth,
                  x: x(i),
                  z: z(i),
                  kind: kind,
                ),
              );
            } else {
              full.powerUps.add(
                FakePowerUp(
                  id: i,
                  depth: camera + depth,
                  x: x(i),
                  z: z(i),
                  kind: kind as PowerUpKind,
                ),
              );
            }
          }
          final behind = glass == null ? empty : await stage.draw(bare);
          final image = await stage.draw(
            full,
            place == 1 && room == rooms.first
                ? 'w${world}_things_${depth.round()}'
                      '${where.replaceAll(' ', '_')}'
                : null,
          );
          for (final (i, kind) in names.indexed) {
            final key = '${kind.name}$where at ${depth.round()} m';
            final value = stage.contrast(
              behind,
              image,
              depth,
              x: x(i),
              z: z(i),
              within: 0.7,
            );
            found[key] = math.min(found[key] ?? 1, value);
          }
        }
        void ball(FakeState s) => s.balls.first
          ..active = true
          ..x = 0.8
          ..previousX = 0.8
          ..z = -1
          ..previousZ = -1
          ..depth = camera + depth
          ..previousDepth = camera + depth;
        await measure('ball', ball);
        // The same during Rain. It has a place of its own, because a place
        // stays free until its next ball.
        final thrown = state();
        thrown.balls[1]
          ..active = true
          ..id = 1
          ..x = 0.8
          ..previousX = 0.8
          ..z = -1
          ..previousZ = -1
          ..depth = camera + depth
          ..previousDepth = camera + depth;
        stage.scene
          ..afterStep(state(), const [])
          ..afterStep(thrown, const [
            BallThrown(ballsInThrow: 1, cost: 0, ballsLeft: 0),
          ]);
        final without = await stage.draw(state());
        await measure('ball thrown for free', behind: without, (s) {
          s.balls[1] = thrown.balls[1];
        });
        expect(
          stage.renderer.showing(stage.models.ball, look: ItemLooks.freeBall),
          hasLength(1),
        );
        final type = world == 12 ? PaneType.heart : PaneType.flat;
        void pane(FakeState s) => s.panes.add(
          FakePane(
            // Another turn of the frame at each place.
            id: 1 + 3 * place,
            depth: camera + depth,
            type: type,
            hitsLeft: type == PaneType.heart ? 4 : 1,
          ),
        );
        // The frame comes with the pane, so only the rim is compared.
        await measure('edge of ${type.name} glass', pane, rim: true);
        // Things in front of a pane, 1.5 m above it.
        final now = state();
        now.panes.add(
          FakePane(id: 1, depth: camera + depth + 1.5, type: type, hitsLeft: 4),
        );
        final glass = await stage.draw(now);
        if (type == PaneType.heart) {
          for (final kind in GemKind.values) {
            await measure('${kind.name} on Heart glass', behind: glass, (s) {
              s.panes.addAll(now.panes);
              s.gems.add(
                FakeGem(id: 1, depth: camera + depth, x: 0.8, z: 1, kind: kind),
              );
            });
          }
        }
        await measure('ball on ${type.name} glass', behind: glass, (s) {
          s.panes.addAll(now.panes);
          ball(s);
        });
      }
    }
  }
  for (final MapEntry(:key, :value) in found.entries) {
    debugPrint('world $world, $key: ${value.toStringAsFixed(3)}');
  }
  for (final MapEntry(:key, :value) in found.entries) {
    // The limits of glass and ball are for open worlds. In the walled well,
    // whose glass has limits of its own in well_scene_test.dart, the edge of
    // flat glass has only 0.197 at 7 m.
    if (isWalled && (key.startsWith('edge') || key.startsWith('ball'))) {
      continue;
    }
    final least = key.startsWith('edge')
        ? 0.25
        : key.startsWith('ball')
        ? 0.22
        : 0.14;
    expect(value, greaterThanOrEqualTo(least), reason: 'world $world, $key');
  }
}
