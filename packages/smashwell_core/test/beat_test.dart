import 'dart:convert';
import 'dart:math' as math;

import 'package:smashwell_core/smashwell_core.dart';
import 'package:test/test.dart';

import 'support/balance_file.dart';
import 'support/obstacles.dart';
import 'support/well.dart';

void main() {
  test('for 10 minutes, through rooms, worlds, crashes and Feather, '
      'everything that moves by itself is exactly on the beat', () {
    // So many that crashes do not end the run.
    final balance = Balance.parse(
      jsonEncode({...balanceJson(), 'startBalls': 1000000}),
    );
    final sim = WellGameSim(
      balance,
      seed: 1,
      glass: allGlass,
      rooms: (index) => RoomPlan(
        world: 8 + index ~/ 5 % 5,
        // Of about 17 s, so they do not begin on a beat.
        depth: 130.7,
        speed: 7.7,
        panes: const [
          PanePlacement.rotating(depth: 40, gapX: 0.9, gapZ: 0),
          PanePlacement(type: PaneType.iris, depth: 80),
        ],
        gems: const [
          GemPlacement.circling(kind: GemKind.jade, x: 1.5, depth: 60, z: 0),
        ],
      ),
    );
    var checked = 0;
    final worlds = <int>{};
    while (sim.state.step < 10 * 60 * stepsPerSecond) {
      if (sim.state.step % 5000 == 0) {
        inside(sim).heldPowerUp = PowerUpKind.feather;
        sim.usePowerUp();
      }
      sim.step();
      worlds.add(sim.state.world);
      // A beat is 37.5 steps. Whole numbers first, so that nothing is rounded.
      final turn = sim.state.step % 150 / 150;
      final circle = sim.state.step % 300 / 300;
      // Closed for the first two beats, open for the last two.
      final toOpen = math.min((turn - 0.75).abs(), 1 - (turn - 0.75).abs());
      final opening = (0.6 + (0.25 - toOpen) * 8 * 0.9).clamp(0.0, 0.9);
      for (final pane in sim.state.panes) {
        if (!pane.isWhole) continue;
        if (pane.type == PaneType.rotating) {
          expect(pane.angle, closeTo(turn * 2 * math.pi, 1e-7));
        } else {
          expect(pane.opening, closeTo(opening, 1e-7));
        }
        checked++;
      }
      for (final gem in sim.state.gems) {
        expect(gem.x, closeTo(1.5 * math.cos(circle * 2 * math.pi), 1e-7));
        expect(gem.z, closeTo(1.5 * math.sin(circle * 2 * math.pi), 1e-7));
        checked++;
      }
    }
    expect(checked, greaterThan(100000));
    expect(worlds, {8, 9, 10, 11, 12});
    expect(sim.state.cameraDepth, greaterThan(3000));
  });
}
