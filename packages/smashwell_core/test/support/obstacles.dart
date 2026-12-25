import 'package:smashwell_core/smashwell_core.dart';
import 'package:smashwell_core/src/sim/game_state.dart';

import 'glass.dart';
import 'shard_geometry.dart';
import 'well.dart';

/// Glass of every type. The rotating, iris, linked and Heart glass is made up.
final List<ShardLayout> allGlass = [
  for (final pattern in flatPatterns) ShardLayout.parse(flatShardText(pattern)),
  for (final pattern in gapPatterns) ShardLayout.parse(gapShardText(pattern)),
  cross(type: 'thick', thickness: 0.12),
  rotatingRing(),
  for (final pattern in frostedPatterns)
    ShardLayout.parse(frostedShardText(pattern)),
  irisWedges(),
  cross(type: 'linked'),
  cross(type: 'heart', thickness: 0.24),
];

/// Falls at 4 m/s, so the camera is at a depth of d metres after 15 d steps.
WellGameSim courseOf(
  Balance balance, {
  List<PanePlacement> panes = const [],
  List<GemPlacement> gems = const [],
  List<PowerUpPlacement> powerUps = const [],
  List<DoorPlacement> doors = const [],
  List<RodsPlacement> rods = const [],
  List<WindPlacement> winds = const [],
  int seed = 1,
}) => WellGameSim(
  balance,
  seed: seed,
  glass: allGlass,
  rooms: (index) => index > 0
      ? const RoomPlan(world: 1, depth: 120, speed: 4)
      : RoomPlan(
          world: 1,
          depth: 120,
          speed: 4,
          panes: panes,
          gems: gems,
          powerUps: powerUps,
          doors: doors,
          rods: rods,
          winds: winds,
        ),
);

/// Takes this many steps and gives all events but those of rooms.
List<GameEvent> run(GameSim sim, int steps) => [
  for (var i = 0; i < steps; i++)
    for (final event in sim.step())
      if (event is! RoomEntered && event is! WorldEntered) event,
];

/// Throws a ball and puts it at ([x], [depth], [z]), with this speed down and
/// to the side. It has not moved yet. The throw is not among the events.
MutableBall ballAt(
  WellGameSim sim,
  double x,
  double depth,
  double z, {
  double down = 30,
  double vx = 0,
  double vz = 0,
}) {
  final before = {
    for (final ball in inside(sim).balls)
      if (ball.active) ball.id,
  };
  throwNow(sim, straightDown);
  return inside(sim).balls
      .firstWhere((ball) => ball.active && !before.contains(ball.id))
    ..x = x
    ..depth = depth
    ..z = z
    ..velocityX = vx
    ..velocityDepth = down
    ..velocityZ = vz;
}
