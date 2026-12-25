import 'dart:math' as math;

import 'package:smashwell_core/smashwell_core.dart';
import 'package:smashwell_core/src/sim/game_state.dart';
import 'package:test/test.dart';

import 'support/balance_file.dart';
import 'support/obstacles.dart';
import 'support/well.dart';

void main() {
  final balance = Balance.parse(balanceText());
  const heart = PanePlacement(type: PaneType.heart, depth: 20);

  MutableBall ballOnHeart(WellGameSim sim) => ballAt(sim, 0.1, 19.6, 0);

  void burst(WellGameSim sim) {
    inside(sim).heldPowerUp = PowerUpKind.burst;
    sim.usePowerUp();
  }

  test('the Heart pane cracks three times and breaks at the fourth hit', () {
    final sim = courseOf(balance, panes: const [heart]);
    final pane = sim.state.panes.single;
    expect(pane.hitsLeft, 4);
    inside(sim).streak = 5;
    for (final left in [3, 2, 1]) {
      final ball = ballOnHeart(sim);
      final event = run(sim, 1).single as PaneCracked;
      expect(event.type, PaneType.heart);
      expect(event.obstacle, ObstacleType.heartPane);
      expect(event.hitsLeft, left);
      expect(pane.hitsLeft, left);
      expect(pane.isWhole, isTrue);
      // It bounces off, as off thick glass.
      expect(ball.velocityDepth, lessThan(0));
      ball.active = false;
    }
    ballOnHeart(sim);
    final event = run(sim, 1).single as PaneBroken;
    expect(event.type, PaneType.heart);
    expect(event.cause, BreakCause.ball);
    expect(pane.isWhole, isFalse);
    expect(sim.state.streak, 5);
    expect(sim.state.ballCount, balance.startBalls - 4);
    expect(run(sim, 400), isEmpty);
    expect(sim.state.cameraDepth, greaterThan(21));
  });

  test('at the speed of world 12, four taps in the last 2 s are enough', () {
    final sim = WellGameSim(
      balance,
      seed: 1,
      glass: allGlass,
      rooms: (_) => RoomPlan(
        world: 12,
        depth: 282,
        speed: balance.worldSpeed(12),
        panes: const [PanePlacement(type: PaneType.heart, depth: 94)],
      ),
    );
    // It is 94 m down, so the camera is there after 10 s.
    run(sim, 480);
    final events = <GameEvent>[];
    for (var i = 0; i < 4; i++) {
      sim.throwBall(straightDown);
      events.addAll(run(sim, 15));
    }
    events.addAll(run(sim, 120));
    expect(events.whereType<PaneCracked>(), hasLength(3));
    expect(events.whereType<PaneBroken>(), hasLength(1));
    expect(events.whereType<Crashed>(), isEmpty);
    expect(sim.state.cameraDepth, greaterThan(94));
  });

  test('every ball of one throw is a hit on the Heart pane', () {
    final sim = courseOf(balance, panes: const [heart]);
    inside(sim)
      ..streak = 24
      ..streakLevel = 3;
    throwNow(sim, straightDown);
    expect(liveBalls(sim), hasLength(4));
    final events = run(sim, 60);
    expect(events.whereType<PaneCracked>(), hasLength(3));
    expect(events.whereType<PaneBroken>(), hasLength(1));
    expect(sim.state.ballCount, balance.startBalls - 1);
  });

  test('a Heart pane with one hit left is still a crash, which costs as much '
      'as any and breaks it', () {
    final sim = courseOf(balance, panes: const [heart]);
    for (var i = 0; i < 3; i++) {
      ballOnHeart(sim);
      run(sim, 1);
    }
    inside(sim).streak = 5;
    final events = run(sim, 320);
    expect(
      events.first,
      const Crashed(
        paneId: 1,
        type: PaneType.heart,
        ballsLost: 8,
        ballsLeft: 19,
      ),
    );
    final broken = events[1] as PaneBroken;
    expect(broken.cause, BreakCause.crash);
    expect(broken.releasedShards, hasLength(5));
    expect(events, hasLength(2));
    expect(sim.state.streak, 0);
  });

  group('during Burst', () {
    test('the Heart pane still needs four hits: each explosion on it is '
        'one', () {
      final sim = courseOf(balance, panes: const [heart]);
      burst(sim);
      final pane = sim.state.panes.single;
      for (final left in [3, 2, 1]) {
        final ball = ballOnHeart(sim);
        final events = run(sim, 1);
        expect(events, hasLength(2));
        final exploded = events[0] as BallExploded;
        final cracked = events[1] as PaneCracked;
        expect(cracked.type, PaneType.heart);
        expect(cracked.hitsLeft, left);
        expect((cracked.x, cracked.z), (exploded.x, exploded.z));
        expect(cracked.depth, 20);
        expect(pane.hitsLeft, left);
        expect(pane.isWhole, isTrue);
        expect(ball.active, isFalse);
      }
      ballOnHeart(sim);
      final events = run(sim, 1);
      expect(events[0], isA<BallExploded>());
      expect((events[1] as PaneBroken).type, PaneType.heart);
      expect(run(sim, 400).whereType<Crashed>(), isEmpty);
    });

    test('an explosion on other glass in reach is one hit too, and one '
        'further away is none', () {
      for (final (depth, left) in [(18.6, 3), (18.4, 4)]) {
        final sim = courseOf(
          balance,
          panes: [
            PanePlacement(type: PaneType.thick, depth: depth),
            heart,
          ],
        );
        burst(sim);
        ballAt(sim, 0, depth - 0.4, 0);
        final events = run(sim, 1);
        expect((events[1] as PaneBroken).type, PaneType.thick);
        expect(events.whereType<PaneCracked>(), hasLength(4 - left));
        expect(sim.state.panes[1].hitsLeft, left);
        expect(sim.state.panes[1].isWhole, isTrue);
      }
    });

    test('hits before it count', () {
      final sim = courseOf(balance, panes: const [heart]);
      for (var i = 0; i < 3; i++) {
        ballOnHeart(sim).lastStep = 0;
        run(sim, 1);
      }
      burst(sim);
      ballOnHeart(sim);
      expect(run(sim, 1)[1], isA<PaneBroken>());
    });

    test('what is left of a broken Heart pane clears like other glass', () {
      final sim = courseOf(balance, panes: const [heart]);
      final pane = sim.state.panes.single;
      // Towards the middle of shard 2, on the other side from shard 4.
      final (x, z) = (math.cos(pane.angle), math.sin(pane.angle));
      for (var i = 0; i < 4; i++) {
        ballAt(sim, 1.8 * x, 19.6, 1.8 * z).lastStep = 0;
        run(sim, 1);
      }
      expect(pane.isWhole, isFalse);
      expect(pane.isReleased(4), isFalse);
      burst(sim);
      ballAt(sim, -1.5 * x, 19.6, -1.5 * z);
      final events = run(sim, 1);
      expect(events[1], isA<PaneBroken>());
      expect(pane.isReleased(4), isTrue);
    });
  });

  test('during Rain, four free throws break the Heart pane', () {
    final sim = courseOf(balance, panes: const [heart]);
    inside(sim)
      ..ballCount = 1
      ..heldPowerUp = PowerUpKind.rain;
    sim.usePowerUp();
    final events = <GameEvent>[];
    for (var i = 0; i < 4; i++) {
      sim.throwBall(straightDown);
      events.addAll(run(sim, 10));
    }
    events.addAll(run(sim, 60));
    expect(events.whereType<PaneCracked>(), hasLength(3));
    expect(events.whereType<PaneBroken>(), hasLength(1));
    expect(sim.state.ballCount, 1);
  });
}
