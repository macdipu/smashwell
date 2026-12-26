// Burst, Rain and what they do, with the real rules, in real pixels. Pictures
// come with --dart-define=PICTURES=<folder>.
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smashwell/render/well/world_look.dart';
import 'package:smashwell_core/smashwell_core.dart';

import '../well/obstacle_room.dart';
import 'harness.dart';
import 'in_world.dart';
import 'open_stage.dart';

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

  testWidgets('frame times with explosions', (tester) async {
    if (!const bool.fromEnvironment('COST')) {
      markTestSkipped('Measures with --dart-define=COST=true.');
      return;
    }
    final stage = OpenStage(tester, {2});
    await stage.open();
    stage.showLarge();
    // More than any room has, and four explosions that clear three panes.
    for (var round = 0; round < 3; round++) {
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
        final time = await stage.frameTime(state);
        debugPrint(
          'round $round, $what: ${time.toStringAsFixed(2)} ms a frame, '
          '${stage.calls} draw calls, ${stage.triangles} triangles',
        );
      }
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
