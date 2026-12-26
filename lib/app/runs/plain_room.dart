import 'dart:math' as math;

import 'package:smashwell_core/smashwell_core.dart';

/// A room without any level file, for when those are missing or broken: the
/// flat panes and still gems that a normal room of [world] has, evenly spread.
/// So a run always goes on, and can still be lost.
///
/// [number] is that of the room in its world, which is 0 for Endless.
LevelRoom plainRoom(int world, int number, Balance balance) {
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
  final items = <SegmentItem>[];
  var gems = 0;
  for (var i = 0; i < count; i++) {
    final place = top + (depth - top) * (i + 0.5) / count;
    // Whether the next gem is due, if they are spread evenly.
    if ((i + 1) * kinds.length ~/ count > gems) {
      // A quarter turn from one to the next.
      final angle = gems * math.pi / 2;
      items.add(
        GemItem(
          kind: kinds[gems],
          x: fromAxis * math.cos(angle),
          y: place,
          z: fromAxis * math.sin(angle),
        ),
      );
      gems++;
    } else {
      items.add(ObstacleItem(type: ObstacleType.flatPane, y: place));
    }
  }
  return LevelRoom(
    world: world,
    purpose: world == 0 ? null : RoomPurpose.values[number - 1],
    speed: speed,
    segments: [
      Segment(
        id: 'plain',
        depth: depth,
        minWorld: 1,
        weight: 1,
        maxPerRoom: 1,
        items: items,
      ),
    ],
  );
}
