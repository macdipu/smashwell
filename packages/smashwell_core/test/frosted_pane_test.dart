import 'package:smashwell_core/smashwell_core.dart';
import 'package:test/test.dart';

import 'support/balance_file.dart';
import 'support/obstacles.dart';
import 'support/shard_geometry.dart';
import 'support/well.dart';

void main() {
  final balance = Balance.parse(balanceText());
  const frosted = PanePlacement(type: PaneType.frosted, depth: 20);

  test('frosted glass breaks at the first hit, like flat glass, and the ball '
      'keeps 60% of its speed', () {
    final sim = courseOf(
      balanceWith(physics: {'ballGravity': 0}),
      panes: const [frosted],
    );
    final ball = ballAt(sim, 0.2, 19.6, 0);
    final event = run(sim, 1).single as PaneBroken;
    expect(event.type, PaneType.frosted);
    expect(event.obstacle, ObstacleType.frostedPane);
    expect(event.cause, BreakCause.ball);
    expect(event.x, closeTo(0.2, 1e-9));
    expect(event.depth, 20);
    expect(ball.velocityDepth, closeTo(18, 1e-9));
    expect(sim.state.streak, 0);
    expect(sim.state.ballCount, balance.startBalls - 1);
  });

  test('a hit in the middle of frosted glass clears the way', () {
    final sim = courseOf(balance, panes: const [frosted]);
    ballAt(sim, 0, 19.6, 0);
    expect(run(sim, 320).single, isA<PaneBroken>());
    expect(sim.state.cameraDepth, greaterThan(21));
  });

  test('unbroken frosted glass is a crash', () {
    final sim = courseOf(balance, panes: const [frosted]);
    final events = run(sim, 320);
    expect(
      events.first,
      const Crashed(
        paneId: 1,
        type: PaneType.frosted,
        ballsLost: 8,
        ballsLeft: 22,
      ),
    );
    expect((events[1] as PaneBroken).cause, BreakCause.crash);
  });

  test('frosted glass plays exactly like flat glass with the same shards', () {
    // Everything but the names of the types.
    List<Object> play(PaneType type) {
      final sim = WellGameSim(
        balance,
        seed: 4,
        glass: [
          for (final pattern in frostedPatterns)
            ShardLayout.parse(
              frostedShardText(pattern).replaceAll('frosted', type.name),
            ),
        ],
        rooms: (_) => RoomPlan(
          world: 7,
          depth: 60,
          speed: 7.4,
          panes: [
            for (var i = 1; i < 6; i++)
              PanePlacement(type: type, depth: i * 10.0),
          ],
        ),
      );
      final random = SeededRandom(2);
      final seen = <Object>[];
      while (sim.state.phase == RunPhase.playing) {
        if (sim.state.step % 40 == 0) {
          sim.throwBall(
            Aim(
              x: random.nextDouble() * 0.2 - 0.1,
              depth: 1,
              z: random.nextDouble() * 0.2 - 0.1,
            ),
          );
        }
        seen.addAll([
          for (final event in sim.step())
            '$event'.replaceAll('PaneType.${type.name}', ''),
          for (final ball in liveBalls(sim)) (ball.x, ball.depth, ball.z),
          sim.state.ballCount,
        ]);
      }
      return seen;
    }

    expect(play(PaneType.frosted), play(PaneType.flat));
  });
}
