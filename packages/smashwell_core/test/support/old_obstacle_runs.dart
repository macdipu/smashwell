import 'dart:io';

import 'package:smashwell_core/smashwell_core.dart';

import 'balance_file.dart';
import 'glass.dart';
import 'old_runs.dart';

/// A number that depends on every bit of a run with everything from worlds 1 to
/// 6: each event, and the whole state after each step. The rooms, the throws
/// and the use of power-ups follow from [seed].
///
/// It uses only what the package has had since before the obstacles of worlds 7
/// to 12, so it can also run against an old copy.
int digestOfObstacleRun(
  Balance balance,
  List<ShardLayout> glass,
  int seed, {
  int steps = 2400,
}) {
  final random = SeededRandom(seed, stream: 7);
  double between(double from, double to) =>
      from + (to - from) * random.nextDouble();
  final gap = balance.gapDistance * balance.physics.shaftRadius;
  final turning = 2 * balance.rotatingDistance * balance.physics.shaftRadius;
  // Places from a list, so that no other maths is needed.
  (double, double) direction() => const [
    (1.0, 0.0),
    (0.6, 0.8),
    (-0.8, 0.6),
    (0.0, -1.0),
    (-0.6, -0.8),
  ][random.nextInt(5)];

  RoomPlan room(int index) {
    final world = index % 6 + 1;
    final depth = balance.roomDepth(world);
    final panes = <PanePlacement>[];
    final gems = <GemPlacement>[];
    final powerUps = <PowerUpPlacement>[];
    final doors = <DoorPlacement>[];
    final rods = <RodsPlacement>[];
    for (var y = 6.0; y < depth - 1; y += between(0.4, 12)) {
      switch (random.nextInt(12)) {
        case 0:
          panes.add(PanePlacement(type: PaneType.flat, depth: y));
        case 1:
          final (x, z) = direction();
          panes.add(PanePlacement.gap(depth: y, gapX: x * gap, gapZ: z * gap));
        case 2 || 3:
          final (x, z) = direction();
          panes.add(
            PanePlacement.rotating(
              depth: y,
              gapX: x * turning,
              gapZ: z * turning,
            ),
          );
        case 4:
          panes.add(PanePlacement(type: PaneType.thick, depth: y));
        case 5 || 6:
          rods.add(RodsPlacement(depth: y, turn: between(0, 6)));
        case 7:
          doors.add(
            DoorPlacement(
              depth: y,
              buttonX: between(-1, 1),
              buttonDepth: y - between(1, 5),
              buttonZ: between(-1, 1),
            ),
          );
        case 8 || 9:
          powerUps.add(
            PowerUpPlacement(
              kind: PowerUpKind.values[random.nextInt(3)],
              x: between(-1, 1),
              depth: y,
              z: between(-1, 1),
            ),
          );
        default:
          gems.add(
            GemPlacement(
              kind: GemKind.values[random.nextInt(3)],
              x: between(-1, 1),
              depth: y,
              z: between(-1, 1),
            ),
          );
      }
    }
    return RoomPlan(
      world: world,
      depth: depth,
      speed: balance.worldSpeed(world) * (1 + index % 2),
      panes: panes,
      gems: gems,
      powerUps: powerUps,
      doors: doors,
      rods: rods,
    );
  }

  final sim = WellGameSim(balance, seed: seed, glass: glass, rooms: room);
  final input = SeededRandom(seed, stream: 8);
  var hash = 17;
  void add(Object? value) {
    for (final unit in '$value;'.codeUnits) {
      hash = (hash * 31 + unit) & 0xffffffffffff;
    }
  }

  void addState() {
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
      <Object?>[
        ball.id,
        ball.x,
        ball.depth,
        ball.z,
        ball.previousX,
        ball.previousDepth,
        ball.previousZ,
      ].forEach(add);
    }
    for (final pane in state.panes) {
      <Object?>[
        pane.id,
        pane.type,
        pane.x,
        pane.depth,
        pane.z,
        pane.pattern,
        pane.angle,
        pane.previousAngle,
        pane.hitsLeft,
      ].forEach(add);
      for (var id = 0; id < 24; id++) {
        if (pane.isReleased(id)) add(id);
      }
    }
    for (final gem in state.gems) {
      <Object?>[gem.id, gem.isBroken, gem.x, gem.depth, gem.z].forEach(add);
    }
    for (final item in state.powerUps) {
      <Object?>[item.id, item.isCollected, item.depth].forEach(add);
    }
    for (final door in state.doors) {
      <Object?>[
        door.id,
        door.isButtonBroken,
        door.slide,
        door.previousSlide,
      ].forEach(add);
    }
    for (final rods in state.rods) {
      <Object?>[
        rods.id,
        rods.swing,
        rods.previousSwing,
        rods.hitsLeft,
      ].forEach(add);
    }
  }

  for (var i = 0; i < steps; i++) {
    if (input.nextInt(12) == 0) {
      final state = sim.state;
      // Half of the throws go at the next thing with a place, the others
      // anywhere.
      final target = switch (input.nextInt(4)) {
        0 when state.gems.isNotEmpty => (
          state.gems.first.x,
          state.gems.first.depth,
          state.gems.first.z,
        ),
        1 when state.powerUps.isNotEmpty => (
          state.powerUps.first.x,
          state.powerUps.first.depth,
          state.powerUps.first.z,
        ),
        2 when state.doors.isNotEmpty => (
          state.doors.first.buttonX,
          state.doors.first.buttonDepth,
          state.doors.first.buttonZ,
        ),
        _ => null,
      };
      final below = target == null ? 0.0 : target.$2 - state.cameraDepth;
      sim.throwBall(
        target != null && below > 1
            ? Aim(x: target.$1, depth: below, z: target.$3)
            : Aim(
                x: input.nextDouble() * 0.4 - 0.2,
                depth: 1,
                z: input.nextDouble() * 0.4 - 0.2,
              ),
      );
    }
    if (input.nextInt(40) == 0) sim.usePowerUp();
    sim.step().forEach(add);
    addState();
    if (sim.state.phase == RunPhase.ended) break;
  }
  add(sim.step().length);
  addState();
  return hash;
}

/// Glass for [digestOfObstacleRun]. The rotating glass is made up.
List<ShardLayout> oldObstacleGlass() => [...oldGlass(), rotatingRing()];

/// Prints the numbers of seeds from the first argument up to the second, to
/// compare two versions of the package.
void main(List<String> arguments) {
  final balance = Balance.parse(balanceText());
  final glass = oldObstacleGlass();
  final [from, to] = [for (final text in arguments) int.parse(text)];
  for (var seed = from; seed < to; seed++) {
    stdout.writeln(digestOfObstacleRun(balance, glass, seed));
  }
}
