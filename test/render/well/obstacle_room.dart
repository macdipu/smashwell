import 'dart:io';
import 'dart:math' as math;

import 'package:smashwell/render/well/well_models.dart';
import 'package:smashwell_core/smashwell_core.dart';

/// Runs through rooms with the obstacles of worlds 3 to 6, with the real rules
/// and the real glass. Only for tests. The game never plays these rooms.
class ObstacleRooms {
  ObstacleRooms(this.balance);

  final Balance balance;

  late final List<ShardLayout> glass = [
    for (final (type, patterns) in const [
      ('flat', WellModels.flatPatterns),
      ('gap', WellModels.gapPatterns),
      ('rotating', WellModels.rotatingPatterns),
      ('thick', WellModels.thickPatterns),
    ])
      for (final pattern in patterns)
        ShardLayout.parse(
          File('assets/models/glass_${type}_break_0$pattern.json')
              .readAsStringSync(),
        ),
  ];

  /// A run whose first room is [room]. Every room after it is empty.
  GameSim start(RoomPlan room, {int seed = 1}) => WellGameSim(
    balance,
    seed: seed,
    glass: glass,
    rooms: (index) => index == 0
        ? room
        : RoomPlan(world: room.world, depth: 120, speed: room.speed),
  );

  /// The opening is at [direction] at the start of a turn, in radians.
  PanePlacement rotating(double depth, {double direction = 0}) {
    final reach = 2 * balance.rotatingDistance * balance.physics.shaftRadius;
    return PanePlacement.rotating(
      depth: depth,
      gapX: reach * math.cos(direction),
      gapZ: reach * math.sin(direction),
    );
  }

  static PanePlacement thick(double depth) =>
      PanePlacement(type: PaneType.thick, depth: depth);

  /// With its button 8 m above it.
  static DoorPlacement door(double depth, {double x = 1, double z = 1.5}) =>
      DoorPlacement(
        depth: depth,
        buttonX: x,
        buttonDepth: depth - 8,
        buttonZ: z,
      );

  /// The test room: everything twice, 10 to 13 m apart, as in world [world].
  RoomPlan testRoom({int world = 6}) => RoomPlan(
    world: world,
    depth: 120,
    speed: 5.8,
    panes: [rotating(20), thick(32), rotating(68, direction: 2), thick(80)],
    doors: [door(46), door(106, x: -1.2, z: -1)],
    rods: const [
      RodsPlacement(depth: 57, turn: 0.4),
      RodsPlacement(depth: 92, turn: 1.5),
    ],
  );

  /// As much as can be in view at once, and more than any real room has: 16
  /// whole panes with an opening, 3 doors and [rods] sets of rods in 60 m.
  RoomPlan fullRoom({int rods = 4}) => RoomPlan(
    world: 6,
    depth: 120,
    speed: 5.2,
    panes: [for (var i = 0; i < 16; i++) rotating(5 + 3.5 * i)],
    gems: [
      for (var i = 0; i < 9; i++)
        GemPlacement(
          kind: GemKind.values[i % 3],
          x: 1.8 * math.cos(i * 2),
          depth: 6.8 + 5.25 * i,
          z: 1.8 * math.sin(i * 2),
        ),
    ],
    doors: [
      for (final depth in [13.9, 35.0, 56.0]) door(depth),
    ],
    rods: [
      for (var i = 0; i < rods; i++)
        RodsPlacement(depth: 10.2 + 14 * i, turn: 0.5 * i),
    ],
  );
}

/// Throws one ball at a place that stands still.
void throwAt(GameSim sim, double x, double depth, double z) =>
    sim.throwBall(Aim(x: x, depth: depth - sim.state.cameraDepth, z: z));
