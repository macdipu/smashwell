import 'dart:math' as math;

import 'package:smashwell_core/smashwell_core.dart';

/// A room without any level file, for when those are missing or broken: the
/// flat panes and still gems that a normal room of [world] has, evenly spread.
/// So a run always goes on, and can still be lost.
///
/// [number] is that of the room in its world, which is 0 for Endless.
RoomPlan plainRoom(int world, int number, Balance balance) {
  final speed = world == 0
      ? balance.endlessSpeed(number)
      : balance.worldSpeed(world);
  final depth = world == 0
      ? speed * balance.roomSeconds
      : balance.roomDepth(world);
  final budget = balance.levels.budget(world);
  final kinds = [
    for (final kind in GemKind.values)
      for (var i = 0; i < budget.gems(kind); i++) kind,
  ];
  final count = budget.panes + kinds.length;
  final top = balance.levels.startSeconds * speed;
  final physics = balance.physics;
  final fromAxis = (physics.shaftRadius - physics.gemRadius) / 2;
  final panes = <PanePlacement>[];
  final gems = <GemPlacement>[];
  for (var i = 0; i < count; i++) {
    final place = top + (depth - top) * (i + 0.5) / count;
    // Whether the next gem is due, if they are spread evenly.
    if ((i + 1) * kinds.length ~/ count > gems.length) {
      // A quarter turn from one to the next.
      final angle = gems.length * math.pi / 2;
      gems.add(
        GemPlacement(
          kind: kinds[gems.length],
          x: fromAxis * math.cos(angle),
          depth: place,
          z: fromAxis * math.sin(angle),
        ),
      );
    } else {
      panes.add(PanePlacement(type: PaneType.flat, depth: place));
    }
  }
  return RoomPlan(
    world: world,
    depth: depth,
    speed: speed,
    panes: panes,
    gems: gems,
  );
}
