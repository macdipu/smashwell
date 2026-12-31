import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smashwell/render/open_world/route.dart';
import 'package:smashwell/render/well/world_look.dart';
import 'package:smashwell_core/smashwell_core.dart';

import '../well/fake_sim.dart';
import 'open_stage.dart';

/// The limits of `docs/decisions.md` and `docs/assets.md`.
const mostCalls = 200;
const mostLandCalls = 70;
const mostLandTriangles = 30000;
const mostTriangles = 60000;

typedef Cost = ({int calls, int triangles});

Cost larger(Cost a, Cost b) => (
  calls: math.max(a.calls, b.calls),
  triangles: math.max(a.triangles, b.triangles),
);

/// Where [world] begins in a run from world 1. What stands around the play zone
/// follows from the depth, so other depths show places that never occur.
double startOf(OpenStage stage, int world) => [
  for (var before = 1; before < world; before++)
    roomsPerWorld * stage.balance.roomDepth(before),
].fold(0, (sum, depth) => sum + depth);

/// Where a [room] of [world] begins in a run from world 1, and how long it is.
({double start, double length}) roomOf(OpenStage stage, int world, int room) {
  final balance = stage.balance;
  final start = startOf(stage, world == 0 ? balance.worldCount + 1 : world);
  double lengthOf(int room) => world == 0
      ? balance.endlessSpeed(room) * balance.roomSeconds
      : balance.roomDepth(world);
  return (
    start: [for (var before = 1; before < room; before++) lengthOf(before)]
        .fold(start, (sum, length) => sum + length),
    length: lengthOf(room),
  );
}

/// What a player usually sees.
void fillUsual(FakeState state) {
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

/// Draws each thing at 7, 15 and 30 m with several backgrounds, and compares
/// its pixels with what is behind it. Without [hasLimits] it only says what it
/// found. World 0 is Endless in a run with the seed
/// of the scene. Gives the least distance of each thing.
Future<Map<String, double>> expectStandsOut(
  OpenStage stage,
  int world,
  List<int> rooms, {
  List<double> places = const [0.15, 0.4, 0.65, 0.9],
  List<double> depths = const [7, 15, 30],
  bool hasLimits = true,
}) async {
  stage.lookClosely();
  final found = <String, double>{};
  for (final room in rooms) {
    final (:start, :length) = roomOf(stage, world, room);
    final isWalled = !stage.kits.has(
      (world: world, room: room).idIn(stage.scene.seed),
    );
    for (final (place, part) in places.indexed) {
      // So that gems show other facets, and power-ups rock from level to their
      // steepest.
      stage.scene.restart();
      for (var i = 0; i < 11 * place; i++) {
        stage.scene.afterStep(openState(), const []);
      }
      final camera = start + part * length;
      FakeState state() => openState(
        world: world,
        room: room,
        start: start,
        depth: length,
        into: camera - start,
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
          // The limits of glass and ball are for open worlds. In the walled
          // well, whose glass has limits of its own in well_scene_test.dart,
          // the edge of flat glass has only 0.197 at 7 m.
          final free = isWalled && (what[0] == 'e' || what[0] == 'b');
          final key = '${free ? '($what)' : what} at ${depth.round()} m';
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
  if (!hasLimits) return found;
  for (final MapEntry(:key, :value) in found.entries) {
    if (key.startsWith('(')) continue;
    final least = key.startsWith('edge')
        ? 0.25
        : key.startsWith('ball')
        ? 0.22
        : 0.14;
    expect(value, greaterThanOrEqualTo(least), reason: 'world $world, $key');
  }
  return found;
}
