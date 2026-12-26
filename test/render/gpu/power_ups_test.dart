// Burst, Rain and what they do, with the real rules, in real pixels. Pictures
// come with --dart-define=PICTURES=<folder>.
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smashwell/render/well/world_look.dart';
import 'package:smashwell_core/smashwell_core.dart';

import '../well/fake_sim.dart';
import '../well/obstacle_room.dart';
import 'harness.dart';
import 'in_world.dart';
import 'open_stage.dart';

/// See the test that uses it.
const _lowest = [1, 7, 12, 14, 22];

void main() {
  if (!setUpGpuTests('power-ups')) return;

  /// Plays the test room as a player would who hits everything.
  Future<void> play(
    OpenStage stage,
    int world, {
    required Future<void> Function(GameState state, List<GameEvent> events)
    after,
  }) async {
    final sim = stage.rooms.start(stage.rooms.powerUpRoom());
    stage.scene.restart();
    final state = sim.state;
    var next = 0;
    while (state.phase == RunPhase.playing && state.cameraDepth < 100) {
      if (state.heldPowerUp != null) sim.usePowerUp();
      if (state.step >= next) {
        bool near(double depth, double reach) =>
            depth > state.cameraDepth + 3 && depth < state.cameraDepth + reach;
        final item = state.powerUps
            .where((item) => !item.isCollected && near(item.depth, 9))
            .firstOrNull;
        final gem = state.gems
            .where((gem) => !gem.isBroken && near(gem.depth, 9))
            .firstOrNull;
        final pane = state.panes
            .where((pane) => pane.isWhole && near(pane.depth, 9))
            .firstOrNull;
        if ((item ?? gem ?? pane) != null) next = state.step + 40;
        if (item != null) {
          throwAt(sim, item.x, item.depth, item.z);
        } else if (gem != null) {
          throwAt(sim, gem.x, gem.depth, gem.z);
        } else if (pane != null) {
          throwAt(sim, 0.4, pane.depth, 0.3);
        }
      }
      final events = sim.step();
      stage.scene.afterStep(state, events);
      await after(InWorld(world, state, room: 3), events);
    }
  }

  // Nearest, where they have the least. The lowest worlds of all 24,
  // or all of them with --dart-define=ALL_WORLDS=true.
  testWidgets('power-ups and free balls stand out in walled worlds', (
    tester,
  ) async {
    final stage = OpenStage(tester, {});
    await stage.open();
    stage.lookClosely();
    const down = 7.0;
    // Of openState.
    const into = 40.0;
    const all = bool.fromEnvironment('ALL_WORLDS');
    final worlds = all ? [for (var w = 1; w <= 24; w++) w] : _lowest;
    final low = <String>[];
    for (final world in worlds) {
      final found = <String, double>{};
      for (final (where, glass) in [
        ('', null),
        (' on glass', 1.5),
        (' behind glass', -1.5),
      ]) {
        FakeState state() {
          final made = openState(world: world, start: 0);
          if (glass != null) {
            made.panes.add(FakePane(id: 1, depth: into + down + glass));
          }
          return made;
        }

        stage.scene.restart();
        final full = state();
        for (final kind in PowerUpKind.values) {
          full.powerUps.add(
            FakePowerUp(
              id: kind.index,
              depth: into + down,
              x: kind.index - 1,
              z: kind.index.isEven ? 1 : -1,
              kind: kind,
            ),
          );
        }
        full.balls.first
          ..active = true
          ..id = 5
          ..x = -1
          ..previousX = -1
          ..z = -1
          ..previousZ = -1
          ..depth = into + down
          ..previousDepth = into + down;
        stage.scene.afterStep(full, const [
          BallThrown(ballsInThrow: 1, cost: 0, ballsLeft: 9),
        ]);
        final behind = await stage.draw(state());
        final image = await stage.draw(full, 'stand_out_w$world$where');
        void measure(String what, double x, double z) => found['$what$where'] =
            stage.contrast(behind, image, down, x: x, z: z, within: 0.7);
        for (final item in full.powerUps) {
          measure(item.kind.name, item.x, item.z);
        }
        measure('free ball', -1, -1);
      }
      debugPrint(
        'walled $world: ${found.entries.map((e) => '${e.key} '
            '${e.value.toStringAsFixed(3)}').join(', ')}',
      );
      for (final MapEntry(:key, :value) in found.entries) {
        if (value < 0.14) low.add('world $world, $key: $value');
      }
    }
    expect(low, isEmpty);
  }, timeout: const Timeout(Duration(minutes: 20)));

  testWidgets('frame times with explosions', (tester) async {
    if (!const bool.fromEnvironment('COST')) {
      markTestSkipped('Measures with --dart-define=COST=true.');
      return;
    }
    final stage = OpenStage(tester, {2});
    await stage.open();
    stage.showLarge();
    // More than any room has, and four explosions that clear three panes.
    // In turns, because other programs slow the computer down now and then.
    final times = <String, List<double>>{};
    for (var round = 0; round < 12; round++) {
      for (final (what, breaks, exploding) in [
        ('nothing breaks', false, false),
        ('three panes break', true, false),
        ('three panes break by explosions', true, true),
      ]) {
        stage.scene.restart();
        final state = openState(room: 3, start: 996, into: 60);
        fillAll(state);
        if (breaks) stage.breakThree(state, exploding: exploding);
        await stage.draw(state);
        expect(stage.renderer.flashes, hasLength(exploding ? 4 : 0));
        final key =
            '$what, ${stage.calls} draw calls, ${stage.triangles} triangles';
        (times[key] ??= []).add(await stage.frameTime(state));
      }
    }
    for (final MapEntry(:key, :value) in times.entries) {
      value.sort();
      debugPrint(
        '$key: least ${value.first.toStringAsFixed(1)} ms a frame, middle '
        '${value[value.length ~/ 2].toStringAsFixed(1)} ms',
      );
    }
  }, timeout: const Timeout(Duration(minutes: 10)));

  for (final world in [1, 2]) {
    testWidgets('the test room in world $world', (tester) async {
      final stage = OpenStage(tester, {2});
      await stage.open();
      if (OpenStage.large) stage.showLarge();
      var flash = -1;
      var most = 0;
      var cleared = 0;
      final seen = <String>{};
      final tag = 'w0$world';
      await play(
        stage,
        world,
        after: (state, events) async {
          final step = state.step;
          final broken = events.whereType<PaneBroken>().length;
          if (events.any((e) => e is BallExploded)) {
            flash = step;
            cleared = math.max(cleared, broken);
          }
          final age = step - flash;
          final isNew = events.any(
            (e) => e is PowerUpCollected || e is BallThrown,
          );
          final flashing =
              flash > 0 && const {0, 2, 5, 9, 14, 18, 30}.contains(age);
          if (!flashing && !isNew && step % 30 != 0) return;
          await stage.draw(state, '${tag}_${'$step'.padLeft(4, '0')}');
          most = math.max(most, stage.calls);
          if (stage.renderer.flashes.isNotEmpty) seen.add('flash');
          for (final slot in stage.renderer.showing(stage.models.ball)) {
            seen.add(slot.look == ItemLooks.freeBall ? 'free ball' : 'ball');
          }
          for (final kind in PowerUpKind.values) {
            if (stage.renderer.showing(stage.models.powerUp(kind)).isNotEmpty) {
              seen.add(kind.name);
            }
          }
        },
      );
      debugPrint('$tag: $seen, at most $cleared panes at once, $most calls');
      expect(seen, {'burst', 'rain', 'flash', 'ball', 'free ball'});
      expect(cleared, greaterThanOrEqualTo(3));
      expect(most, lessThanOrEqualTo(200));
    });
  }
}
