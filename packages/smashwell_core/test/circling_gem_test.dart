import 'dart:math' as math;

import 'package:smashwell_core/smashwell_core.dart';
import 'package:test/test.dart';

import 'support/balance_file.dart';
import 'support/obstacles.dart';
import 'support/well.dart';

void main() {
  final balance = Balance.parse(balanceText());
  const gem = GemPlacement.circling(
    kind: GemKind.jade,
    x: 1.2,
    depth: 100,
    z: 0.9,
  );

  test('a circling gem goes round the axis once in 8 beats (300 steps), from '
      '+x towards +z, from its place at the start of the run', () {
    expect(balance.beatSeconds(balance.circlingGemTurnBeats), 5);
    final sim = courseOf(balance, gems: const [gem]);
    final state = sim.state.gems.single;
    expect(state.isCircling, isTrue);
    final start = math.atan2(0.9, 1.2);
    for (var step = 0; step <= 700; step++) {
      final angle = start + step * 2 * math.pi / 300;
      expect(state.x, closeTo(1.5 * math.cos(angle), 1e-9));
      expect(state.z, closeTo(1.5 * math.sin(angle), 1e-9));
      expect(state.depth, 100);
      final before = (state.x, state.z);
      sim.step();
      expect((state.previousX, state.previousZ), before);
    }
  });

  test('all circling gems keep the time of the run, also in later rooms and '
      'during Feather', () {
    final sim = WellGameSim(
      balance,
      seed: 1,
      glass: allGlass,
      rooms: (_) => const RoomPlan(
        world: 9,
        depth: 20,
        speed: 12,
        gems: [
          GemPlacement.circling(kind: GemKind.amber, x: 2, depth: 19, z: 0),
        ],
      ),
    );
    inside(sim).heldPowerUp = PowerUpKind.feather;
    sim.usePowerUp();
    for (var i = 0; i < 500; i++) {
      for (final gem in sim.state.gems) {
        final angle = sim.state.step * 2 * math.pi / 300;
        expect(gem.x, closeTo(2 * math.cos(angle), 1e-9));
        expect(gem.z, closeTo(2 * math.sin(angle), 1e-9));
      }
      sim.step();
    }
  });

  test('other gems stay where they are', () {
    final sim = courseOf(
      balance,
      gems: const [GemPlacement(kind: GemKind.jade, x: 1, depth: 90, z: 0.5)],
    );
    run(sim, 100);
    final state = sim.state.gems.single;
    expect(state.isCircling, isFalse);
    expect((state.x, state.z), (1, 0.5));
    expect((state.previousX, state.previousZ), (1, 0.5));
  });

  test('a hit circling gem pays, counts for the streak and stops', () {
    final sim = courseOf(balance, gems: const [gem]);
    run(sim, 74);
    // A quarter of a turn after the start, in the step of the hit.
    ballAt(sim, -0.9, 99.2, 1.2);
    final event = run(sim, 1).single as GemBroken;
    final state = sim.state.gems.single;
    expect(event.kind, GemKind.jade);
    expect(event.ballsGained, 6);
    expect(sim.state.streak, 1);
    expect((event.x, event.z), (state.x, state.z));
    expect(event.x, closeTo(-0.9, 0.05));
    expect(event.z, closeTo(1.2, 0.05));
    expect(state.isBroken, isTrue);
    expect(run(sim, 1), isEmpty);
    expect(sim.state.gems, isEmpty);
  });

  test('a ball aimed at where the gem was can miss it', () {
    final sim = courseOf(balance, gems: const [gem]);
    run(sim, 74);
    ballAt(sim, 1.2, 99.2, 0.9);
    expect(run(sim, 3), isEmpty);
  });

  test('a missed circling gem ends the streak like any other', () {
    final sim = courseOf(
      balance,
      gems: const [
        GemPlacement.circling(kind: GemKind.star, x: 1, depth: 10, z: 0),
      ],
    );
    inside(sim).streak = 5;
    expect(run(sim, 151), [const GemMissed(gemId: 1, kind: GemKind.star)]);
    expect(sim.state.streak, 0);
  });

  test('a throw that aims ahead of the gem hits it, at the speed of every '
      'world from 9 on and Endless, near the axis and near the wall', () {
    final speeds = [
      for (var world = 9; world <= balance.worldCount; world++)
        balance.worldSpeed(world),
      balance.endlessMaxSpeed,
    ];
    for (final speed in speeds) {
      for (final radius in [0.6, 1.5, 2.55]) {
        for (final below in [6.0, 14.0, 25.0]) {
          final sim = WellGameSim(
            balance,
            seed: 1,
            glass: allGlass,
            rooms: (_) => RoomPlan(
              world: 9,
              depth: 300,
              speed: speed,
              gems: [
                GemPlacement.circling(
                  kind: GemKind.amber,
                  x: radius,
                  depth: 30,
                  z: 0,
                ),
              ],
            ),
          );
          while (sim.state.cameraDepth < 30 - below) {
            sim.step();
          }
          final state = sim.state.gems.first;
          final ahead = below / (30 + speed) * 2 * math.pi / 5;
          final angle = math.atan2(state.z, state.x) + ahead;
          sim.throwBall(
            Aim(
              x: radius * math.cos(angle),
              depth: below * 30 / (30 + speed),
              z: radius * math.sin(angle),
            ),
          );
          expect(
            run(sim, 70).whereType<GemBroken>(),
            hasLength(1),
            reason: '$speed m/s, $radius m, $below m',
          );
        }
      }
    }
  });

  test('a circling gem is refused if its way is not inside the shaft', () {
    WellGameSim at(double x) => courseOf(
      balance,
      gems: [GemPlacement.circling(kind: GemKind.jade, x: x, depth: 9, z: 0)],
    );
    at(2.55);
    expect(() => at(2.56), throwsArgumentError);
  });
}
