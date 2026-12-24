import 'package:smashwell_core/smashwell_core.dart';
import 'package:smashwell_core/src/sim/game_state.dart';

import 'balance_file.dart';
import 'glass.dart';
import 'shard_geometry.dart';

final straightDown = Aim(x: 0, depth: 1, z: 0);

/// The game's balance with some values replaced.
Balance balanceWith({
  Map<String, Object> top = const {},
  Map<String, Object> physics = const {},
}) {
  final json = balanceJson()..addAll(top);
  (json['physics'] as Map<String, dynamic>).addAll(physics);
  return Balance.fromJson(json);
}

/// A pane that only cracks, however often it is hit. See [newWell].
PanePlacement paneAt(double depth) =>
    PanePlacement(type: PaneType.thick, depth: depth);

/// A first room of world 1 with these things in it, and empty ones after it at
/// the same speed.
RoomSource oneRoom(
  Balance balance, {
  Iterable<PanePlacement> panes = const [],
  Iterable<GemPlacement> gems = const [],
  Iterable<PowerUpPlacement> powerUps = const [],
}) =>
    (index) => RoomPlan(
      world: 1,
      depth: balance.roomDepth(1),
      speed: balance.worldSpeed(1),
      panes: index == 0 ? panes.toList() : const [],
      gems: index == 0 ? gems.toList() : const [],
      powerUps: index == 0 ? powerUps.toList() : const [],
    );

/// A run with the real rules. Panes from [paneAt] never break in it, so that a
/// test can follow a ball that only bounces. They are almost without thickness,
/// unless [thickness] is given.
WellGameSim newWell(
  Balance balance, {
  int seed = 1,
  Iterable<PanePlacement> panes = const [],
  Iterable<GemPlacement> gems = const [],
  double thickness = 1e-10,
}) {
  final sim = WellGameSim(
    balance,
    seed: seed,
    glass: [
      ShardLayout.parse(flatShardText(1)),
      cross(type: 'thick', thickness: thickness),
    ],
    rooms: oneRoom(balance, panes: panes, gems: gems),
  );
  for (final pane in inside(sim).livePanes) {
    if (pane.type == PaneType.thick) pane.hitsLeft = 1 << 30;
  }
  return sim;
}

/// The rules' own view of the state, so a test can set what later tasks will.
MutableGameState inside(WellGameSim sim) => sim.state as MutableGameState;

List<BallState> liveBalls(GameSim sim) => [
  for (final ball in sim.state.balls)
    if (ball.active) ball,
];

/// Throws and takes the step in which the balls appear.
List<GameEvent> throwNow(GameSim sim, Aim aim) => (sim..throwBall(aim)).step();
