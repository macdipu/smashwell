import 'dart:io';
import 'dart:math' as math;

import 'package:smashwell/render/well/well_models.dart';
import 'package:smashwell_core/smashwell_core.dart';

/// Runs through rooms with the obstacles of worlds 3 to 12, with the real rules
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
      ('frosted', WellModels.latePatterns),
      ('iris', WellModels.latePatterns),
      ('linked', WellModels.latePatterns),
      ('heart', WellModels.latePatterns),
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

  static PanePlacement flat(double depth) =>
      PanePlacement(type: PaneType.flat, depth: depth);

  static PanePlacement iris(double depth) =>
      PanePlacement(type: PaneType.iris, depth: depth);

  static PanePlacement frosted(double depth) =>
      PanePlacement(type: PaneType.frosted, depth: depth);

  static PanePlacement heart(double depth) =>
      PanePlacement(type: PaneType.heart, depth: depth);

  static List<PanePlacement> linked(
    double depth, {
    int count = 3,
    double gap = 2,
    int group = 0,
  }) => [
    for (var i = 0; i < count; i++)
      PanePlacement.linked(depth: depth + i * gap, group: group),
  ];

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

  /// The same for worlds 7 to 12: frosted glass that hides linked panes, iris
  /// panes, wind with gems that circle in it, and the Heart pane at the end.
  RoomPlan lateRoom({int world = 12}) => RoomPlan(
    world: world,
    depth: 130,
    speed: 7.8,
    panes: [
      frosted(24),
      ...linked(37),
      iris(50),
      iris(58),
      frosted(64),
      iris(77),
      ...linked(84, count: 4, gap: 1.2, group: 1),
      heart(114),
    ],
    gems: const [
      GemPlacement.circling(kind: GemKind.jade, x: 1.6, depth: 45, z: 0),
      GemPlacement.circling(kind: GemKind.amber, x: -1, depth: 95, z: 1.2),
      GemPlacement.circling(kind: GemKind.jade, x: 0, depth: 100, z: -2),
      GemPlacement(kind: GemKind.star, x: 0.8, depth: 110, z: 0.8),
    ],
    winds: const [
      WindPlacement(depth: 42, height: 14, turn: 0.6),
      WindPlacement(depth: 90, height: 16, turn: 3.6),
    ],
  );

  /// Burst, then panes so close that one explosion clears several, thick glass
  /// and a linked group among them. Then Rain with panes and gems below it.
  RoomPlan powerUpRoom({int world = 6}) => RoomPlan(
    world: world,
    depth: 130,
    speed: 5.8,
    panes: [
      for (var i = 0; i < 3; i++) flat(26 + 0.7 * i),
      flat(34),
      thick(35),
      flat(36),
      ...linked(43, gap: 0.9),
      flat(84),
      flat(94),
    ],
    gems: const [
      GemPlacement(kind: GemKind.jade, x: 1, depth: 80, z: 0.5),
      GemPlacement(kind: GemKind.amber, x: -1, depth: 90, z: -0.8),
    ],
    powerUps: const [
      PowerUpPlacement(kind: PowerUpKind.burst, x: 0.8, depth: 14, z: 0.6),
      PowerUpPlacement(kind: PowerUpKind.rain, x: -0.8, depth: 66, z: 0.6),
    ],
  );

  /// More than a built room of worlds 7 to 24 can have in view: 12 obstacles in
  /// 64 m, of which 5 are groups of four linked panes, and wind everywhere.
  RoomPlan fullLateRoom() => RoomPlan(
    world: 12,
    depth: 120,
    speed: 9.4,
    panes: [
      for (var i = 0; i < 5; i++)
        ...linked(4 + 11.5 * i, count: 4, gap: 1.2, group: i),
      for (var i = 0; i < 5; i++) iris(9.5 + 11.5 * i),
      thick(13),
      heart(62),
    ],
    gems: [
      for (var i = 0; i < 9; i++)
        GemPlacement.circling(
          kind: GemKind.values[i % 3],
          x: 1.8 * math.cos(i * 2),
          depth: 11 + 5.75 * i,
          z: 1.8 * math.sin(i * 2),
        ),
    ],
    winds: [
      for (var i = 0; i < 7; i++)
        WindPlacement(depth: 1 + 16.0 * i, height: 16, turn: i * 1.0),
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
