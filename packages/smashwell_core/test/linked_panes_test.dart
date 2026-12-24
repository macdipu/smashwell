import 'package:smashwell_core/smashwell_core.dart';
import 'package:test/test.dart';

import 'support/balance_file.dart';
import 'support/obstacles.dart';
import 'support/well.dart';

void main() {
  final balance = Balance.parse(balanceText());
  final floating = balanceWith(physics: {'ballGravity': 0});

  PanePlacement linked(double depth, [int group = 0]) =>
      PanePlacement.linked(depth: depth, group: group);

  test('the numbers give groups of 2 to 4', () {
    expect((balance.leastLinkedPanes, balance.mostLinkedPanes), (2, 4));
  });

  test('the first hit on one linked pane shatters all of its group, the one '
      'that was hit first', () {
    final sim = courseOf(
      floating,
      panes: [linked(60), linked(65), linked(70), linked(75)],
    );
    inside(sim).streak = 3;
    // On the second one.
    final ball = ballAt(sim, 0.5, 64.8, -0.3);
    final events = run(sim, 1).cast<PaneBroken>();
    expect([for (final event in events) event.paneId], [2, 1, 3, 4]);
    expect([for (final event in events) event.depth], [65, 60, 70, 75]);
    for (final event in events) {
      expect(event.type, PaneType.linked);
      expect(event.obstacle, ObstacleType.linkedPanes);
      expect(event.cause, BreakCause.ball);
      // All of it, not only what is near the hit.
      expect(event.releasedShards, [0, 1, 2, 3, 4]);
      expect(event.x, closeTo(0.5, 1e-9));
      expect(event.z, closeTo(-0.3, 1e-9));
    }
    expect(ball.velocityDepth, closeTo(18, 1e-9));
    // Like all glass, it pays nothing and is nothing for the streak.
    expect(sim.state.ballCount, balance.startBalls - 1);
    expect(sim.state.streak, 3);
    // The ball flies on through the others.
    expect(run(sim, 60), isEmpty);
    expect(ball.depth, greaterThan(76));
  });

  test('a hit at the edge clears the way through the whole group', () {
    final sim = courseOf(balance, panes: [linked(20), linked(24)]);
    ballAt(sim, 1.9, 19.8, 0);
    expect(run(sim, 1), hasLength(2));
    expect(run(sim, 400), isEmpty);
    expect(sim.state.cameraDepth, greaterThan(24));
  });

  test('a crash into one linked pane costs once and shatters the whole '
      'group', () {
    final sim = courseOf(balance, panes: [linked(20), linked(30), linked(35)]);
    inside(sim).streak = 9;
    final events = run(sim, 301);
    expect(
      events.first,
      const Crashed(
        paneId: 1,
        type: PaneType.linked,
        ballsLost: 8,
        ballsLeft: 22,
      ),
    );
    final broken = events.skip(1).cast<PaneBroken>().toList();
    expect([for (final event in broken) event.paneId], [1, 2, 3]);
    expect({for (final event in broken) event.cause}, {BreakCause.crash});
    expect(sim.state.streak, 0);
    expect(run(sim, 400), isEmpty);
    expect(sim.state.ballCount, 22);
  });

  test('just after another crash, a linked group shatters for free', () {
    final sim = courseOf(
      balance,
      panes: [
        const PanePlacement(type: PaneType.flat, depth: 20),
        linked(22),
        linked(30),
      ],
    );
    final events = run(sim, 600);
    expect(events.whereType<Crashed>(), hasLength(1));
    expect(events.whereType<PaneBroken>(), hasLength(3));
    expect(sim.state.ballCount, 22);
  });

  test('other groups and other panes stay whole', () {
    final sim = courseOf(
      balance,
      panes: [
        linked(60, 7),
        const PanePlacement(type: PaneType.flat, depth: 62),
        linked(64, 7),
        linked(70, 3),
        linked(72, 3),
      ],
    );
    expect([for (final pane in sim.state.panes) pane.link], [1, null, 1, 4, 4]);
    ballAt(sim, 0, 59.8, 0);
    expect(run(sim, 1), hasLength(2));
    expect(
      [for (final pane in sim.state.panes) pane.isWhole],
      [false, true, false, true, true],
    );
  });

  test('groups with the same number in two rooms are not linked', () {
    final sim = WellGameSim(
      balance,
      seed: 1,
      glass: allGlass,
      rooms: (_) => RoomPlan(
        world: 11,
        depth: 60,
        speed: 9,
        panes: [linked(50), linked(55)],
      ),
    );
    expect(sim.state.panes.length, greaterThanOrEqualTo(4));
    expect([for (final p in sim.state.panes.take(4)) p.link], [1, 1, 3, 3]);
    ballAt(sim, 0, 54.8, 0);
    expect(run(sim, 1), hasLength(2));
    expect(sim.state.panes[2].isWhole, isTrue);
  });

  test('an explosion of Burst that reaches one linked pane shatters its whole '
      'group, right after it', () {
    final sim = courseOf(
      balance,
      panes: [
        const PanePlacement(type: PaneType.flat, depth: 40),
        linked(41),
        const PanePlacement(type: PaneType.flat, depth: 41.2),
        linked(55),
      ],
    );
    inside(sim).heldPowerUp = PowerUpKind.burst;
    sim.usePowerUp();
    ballAt(sim, 0, 39.7, 0);
    final events = run(sim, 1);
    expect(events.first, isA<BallExploded>());
    expect(
      [for (final event in events.skip(1)) (event as PaneBroken).paneId],
      [1, 2, 4, 3],
    );
    expect((events[3] as PaneBroken).releasedShards, hasLength(5));
  });

  test('a linked group of 1 or 5 panes is refused', () {
    void make(int count) => courseOf(
      balance,
      panes: [for (var i = 0; i < count; i++) linked(10.0 + 2 * i)],
    );
    [2, 3, 4].forEach(make);
    expect(() => make(1), throwsArgumentError);
    expect(() => make(5), throwsArgumentError);
  });
}
