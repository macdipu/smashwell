import 'package:smashwell_core/smashwell_core.dart';
import 'package:smashwell_core/src/sim/game_state.dart';
import 'package:smashwell_core/src/sim/well_game_sim.dart';

import 'balance_file.dart';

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

/// The thinnest glass there can be, unless a test says otherwise.
PanePlacement paneAt(double depth, {double thickness = 0}) =>
    PanePlacement(type: PaneType.flat, depth: depth, thickness: thickness);

/// The rules' own view of the state, so a test can set what later tasks will.
MutableGameState inside(WellGameSim sim) => sim.state as MutableGameState;

List<BallState> liveBalls(GameSim sim) => [
  for (final ball in sim.state.balls)
    if (ball.active) ball,
];

/// Throws and takes the step in which the balls appear.
List<GameEvent> throwNow(GameSim sim, Aim aim) => (sim..throwBall(aim)).step();
