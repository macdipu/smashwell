import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:smashwell/app/runs/plain_room.dart';
import 'package:smashwell_core/smashwell_core.dart';

import 'game_levels.dart';

void main() {
  final balance = gameBalance();
  final physics = balance.physics;

  test('fits its place in every world', () {
    for (var world = 0; world <= balance.worldCount; world++) {
      final plan = plainRoom(world, 1, balance).toPlan()..check();
      final budget = balance.levels.budget(world);
      expect(plan.world, world);
      expect(plan.steps, 30 * stepsPerSecond);
      expect(plan.panes, hasLength(budget.panes));
      for (final kind in GemKind.values) {
        expect(
          plan.gems.where((gem) => gem.kind == kind),
          hasLength(budget.gems(kind)),
        );
      }
      // Halfway to the wall, on all sides.
      final sides = <(int, int)>{};
      for (final gem in plan.gems) {
        expect(
          math.sqrt(gem.x * gem.x + gem.z * gem.z),
          closeTo((physics.shaftRadius - physics.gemRadius) / 2, 1e-9),
        );
        sides.add((gem.x.round(), gem.z.round()));
      }
      expect(sides, {(1, 0), (0, 1), (-1, 0), (0, -1)});
      final depths = [
        for (final pane in plan.panes) pane.depth,
        for (final gem in plan.gems) gem.depth,
      ]..sort();
      expect(
        depths.first,
        greaterThan(balance.levels.startSeconds * plan.speed),
      );
      for (var i = 1; i < depths.length; i++) {
        expect(
          depths[i] - depths[i - 1],
          greaterThan(2 * (physics.gemRadius + physics.ballRadius)),
        );
      }
    }
  });

  test('a run of them can be lost', () {
    final sim = WellGameSim(
      balance,
      seed: 1,
      glass: gameGlass,
      rooms: (index) => plainRoom(1, index + 1, balance).toPlan(),
    );
    while (sim.state.phase == RunPhase.playing) {
      sim.step();
      expect(sim.state.step, lessThan(100000));
    }
    expect(sim.state.endReason, RunEndReason.crash);
  });
}
