import 'dart:io';

import 'package:smashwell_core/smashwell_core.dart';

import 'balance_file.dart';
import 'shard_geometry.dart';

/// A number that depends on every bit of a run made of things from worlds 1 and
/// 2 (flat and gap panes, all gems and Feathers) and thick panes: each event,
/// and the whole state after each step. The rooms, the throws and the use of
/// power-ups follow from [seed].
///
/// It uses only what the package has had since before the obstacles of worlds 3
/// to 6, so it can also run against an old copy.
int digestOfOldRun(
  Balance balance,
  List<ShardLayout> glass,
  int seed, {
  int steps = 2400,
}) {
  final random = SeededRandom(seed, stream: 5);
  double between(double from, double to) =>
      from + (to - from) * random.nextDouble();
  final gap = balance.gapDistance * balance.physics.shaftRadius;
  RoomPlan room(int index) {
    final world = index % 2 + 1;
    final depth = balance.roomDepth(world);
    final panes = <PanePlacement>[];
    final gems = <GemPlacement>[];
    final powerUps = <PowerUpPlacement>[];
    for (var y = 6.0; y < depth - 1; y += between(0.4, 14)) {
      switch (random.nextInt(8)) {
        case 0 || 1:
          panes.add(PanePlacement(type: PaneType.flat, depth: y));
        case 2 || 3:
          // Places from a list, so that no other maths is needed.
          final (x, z) = const [
            (1.0, 0.0),
            (0.6, 0.8),
            (-0.8, 0.6),
            (0.0, -1.0),
            (-0.6, -0.8),
          ][random.nextInt(5)];
          panes.add(PanePlacement.gap(depth: y, gapX: x * gap, gapZ: z * gap));
        case 4:
          panes.add(PanePlacement(type: PaneType.thick, depth: y));
        case 5:
          powerUps.add(
            PowerUpPlacement(
              kind: PowerUpKind.feather,
              x: between(-1.5, 1.5),
              depth: y,
              z: between(-1.5, 1.5),
            ),
          );
        default:
          gems.add(
            GemPlacement(
              kind: GemKind.values[random.nextInt(3)],
              x: between(-1.5, 1.5),
              depth: y,
              z: between(-1.5, 1.5),
            ),
          );
      }
    }
    return RoomPlan(
      world: world,
      depth: depth,
      speed: balance.worldSpeed(world) * (1 + index % 3),
      panes: panes,
      gems: gems,
      powerUps: powerUps,
    );
  }

  final sim = WellGameSim(balance, seed: seed, glass: glass, rooms: room);
  final input = SeededRandom(seed, stream: 6);
  var hash = 17;
  void add(Object? value) {
    for (final unit in '$value;'.codeUnits) {
      hash = (hash * 31 + unit) & 0xffffffffffff;
    }
  }

  for (var i = 0; i < steps; i++) {
    if (input.nextInt(14) == 0) {
      final state = sim.state;
      // Half of the throws go at the next thing with a place, the others
      // anywhere.
      final gem = state.gems.isEmpty ? null : state.gems.first;
      final below = gem == null ? 0.0 : gem.depth - state.cameraDepth;
      sim.throwBall(
        gem != null && below > 1 && input.nextInt(2) == 0
            ? Aim(x: gem.x, depth: below, z: gem.z)
            : Aim(
                x: input.nextDouble() * 0.8 - 0.4,
                depth: 1,
                z: input.nextDouble() * 0.8 - 0.4,
              ),
      );
    }
    if (input.nextInt(200) == 0) sim.usePowerUp();
    sim.step().forEach(add);
    final state = sim.state;
    <Object?>[
      state.step,
      state.phase,
      state.endReason,
      state.cameraDepth,
      state.previousCameraDepth,
      state.fallSpeed,
      state.ballCount,
      state.streak,
      state.streakLevel,
      state.world,
      state.room,
      state.roomStartDepth,
      state.roomEndDepth,
      state.heldPowerUp,
      state.activePowerUp,
      state.activePowerUpStepsLeft,
    ].forEach(add);
    for (final ball in state.balls) {
      if (!ball.active) continue;
      add(ball.id);
      add(ball.x);
      add(ball.depth);
      add(ball.z);
      add(ball.previousX);
      add(ball.previousDepth);
      add(ball.previousZ);
    }
    for (final pane in state.panes) {
      add(pane.id);
      add(pane.type);
      add(pane.depth);
      add(pane.pattern);
      add(pane.angle);
      add(pane.hitsLeft);
      for (var id = 0; id < 24; id++) {
        if (pane.isReleased(id)) add(id);
      }
    }
    for (final gem in state.gems) {
      add(gem.id);
      add(gem.isBroken);
      add(gem.depth);
    }
    for (final item in state.powerUps) {
      add(item.id);
      add(item.isCollected);
      add(item.depth);
    }
    if (state.phase == RunPhase.ended) break;
  }
  add(sim.step().length);
  return hash;
}

/// Glass for [digestOfOldRun]. Thick glass has the shards of flat glass.
List<ShardLayout> oldGlass() => [
  for (final pattern in flatPatterns) ShardLayout.parse(flatShardText(pattern)),
  for (final pattern in gapPatterns) ShardLayout.parse(gapShardText(pattern)),
  for (final pattern in flatPatterns)
    ShardLayout.parse(flatShardText(pattern).replaceAll('flat', 'thick')),
];

/// Prints the numbers of seeds from the first argument up to the second, to
/// compare two versions of the package.
void main(List<String> arguments) {
  final balance = Balance.parse(balanceText());
  final glass = oldGlass();
  final [from, to] = [for (final text in arguments) int.parse(text)];
  for (var seed = from; seed < to; seed++) {
    stdout.writeln(digestOfOldRun(balance, glass, seed));
  }
}
