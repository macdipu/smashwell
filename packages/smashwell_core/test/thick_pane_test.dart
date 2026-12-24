import 'package:smashwell_core/smashwell_core.dart';
import 'package:test/test.dart';

import 'support/balance_file.dart';
import 'support/obstacles.dart';
import 'support/well.dart';

// How thick glass cracks and breaks is also tested in glass_breaking_test.
void main() {
  final balance = Balance.parse(balanceText());
  const thick = PanePlacement(type: PaneType.thick, depth: 20);

  WellGameSim cracked() {
    final sim = courseOf(balance, panes: const [thick]);
    ballAt(sim, 0, 19.6, 0);
    expect((run(sim, 1).single as PaneCracked).hitsLeft, 1);
    return sim;
  }

  test('thick glass that is only cracked is still a crash', () {
    final sim = cracked();
    inside(sim).streak = 4;
    final events = run(sim, 320);
    expect(
      events.first,
      const Crashed(
        paneId: 1,
        type: PaneType.thick,
        ballsLost: 8,
        ballsLeft: 21,
      ),
    );
    expect((events[1] as PaneBroken).cause, BreakCause.crash);
    expect(events, hasLength(2));
    expect(sim.state.streak, 0);
  });

  test('thick glass hit twice in the middle lets the camera through', () {
    final sim = cracked();
    ballAt(sim, 0, 19.6, 0);
    expect((run(sim, 1).single as PaneBroken).type, PaneType.thick);
    expect(run(sim, 320), isEmpty);
    expect(sim.state.ballCount, balance.startBalls - 2);
  });

  test('a crack stays a crack, however long the second hit takes', () {
    final sim = cracked();
    run(sim, 200);
    expect(sim.state.panes.single.hitsLeft, 1);
    expect(sim.state.panes.single.isWhole, isTrue);
  });

  test('a crack pays nothing and is nothing for the streak', () {
    final sim = courseOf(balance, panes: const [thick]);
    inside(sim).streak = 4;
    ballAt(sim, 0, 19.6, 0);
    run(sim, 1);
    expect(sim.state.streak, 4);
    expect(sim.state.ballCount, balance.startBalls - 1);
  });

  test('a crack names thick glass as the obstacle', () {
    for (final (type, obstacle) in [
      (PaneType.flat, ObstacleType.flatPane),
      (PaneType.thick, ObstacleType.thickPane),
      (PaneType.gap, ObstacleType.gapPane),
      (PaneType.rotating, ObstacleType.rotatingPane),
    ]) {
      final crack = PaneCracked(
        paneId: 1,
        type: type,
        hitsLeft: 1,
        x: 0,
        depth: 1,
        z: 0,
      );
      expect(crack.obstacle, obstacle);
      expect(
        Crashed(paneId: 1, type: type, ballsLost: 1, ballsLeft: 1).obstacle,
        obstacle,
      );
    }
  });
}
