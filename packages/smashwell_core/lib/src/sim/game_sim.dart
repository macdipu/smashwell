import 'package:smashwell_core/src/sim/aim.dart';
import 'package:smashwell_core/src/sim/game_event.dart';
import 'package:smashwell_core/src/sim/game_state.dart';

/// The rules of one run. Drawing and the app talk to the game only through
/// this.
///
/// It has no clock. To pause, stop calling [step].
abstract interface class GameSim {
  /// The same object for the whole run. Its values change with every [step].
  GameState get state;

  /// Asks for a throw. It happens in the next [step], or is ignored if the
  /// rules do not allow it. The event says how it went.
  void throwBall(Aim aim);

  /// Asks to use the held power-up in the next [step]. Ignored if none is held.
  /// One that is still active ends, and the new one has its full time.
  void usePowerUp();

  /// Goes on after [RunEnded], when the player has watched an ad.
  void continueRun();

  /// Moves on by exactly 1/60 s and returns what happened, in order.
  ///
  /// The list cannot be changed and is safe to keep. After [RunEnded] nothing
  /// moves and the list is empty, until [continueRun].
  ///
  /// Every pane, gem or power-up named by an event is still in [state] when
  /// this returns, already marked as broken or collected. It leaves in a later
  /// step at the earliest, so look it up before the next [step].
  List<GameEvent> step();
}
