import 'package:smashwell_core/smashwell_core.dart';

/// The same state in another world, for its colours. The script knows only
/// world 1.
class InWorld implements GameState {
  InWorld(this.world, this._state);

  final GameState _state;

  @override
  final int world;
  @override
  int get step => _state.step;
  @override
  RunPhase get phase => _state.phase;
  @override
  double get cameraDepth => _state.cameraDepth;
  @override
  double get previousCameraDepth => _state.previousCameraDepth;
  @override
  double get fallSpeed => _state.fallSpeed;
  @override
  int get ballCount => _state.ballCount;
  @override
  int get streak => _state.streak;
  @override
  int get streakLevel => _state.streakLevel;
  @override
  int get ballsPerThrow => _state.ballsPerThrow;
  @override
  int get room => _state.room;
  @override
  double get roomStartDepth => _state.roomStartDepth;
  @override
  double get roomEndDepth => _state.roomEndDepth;
  @override
  PowerUpKind? get heldPowerUp => _state.heldPowerUp;
  @override
  PowerUpKind? get activePowerUp => _state.activePowerUp;
  @override
  int get activePowerUpStepsLeft => _state.activePowerUpStepsLeft;
  @override
  List<BallState> get balls => _state.balls;
  @override
  List<PaneState> get panes => _state.panes;
  @override
  List<GemState> get gems => _state.gems;
  @override
  List<PowerUpState> get powerUps => _state.powerUps;
}

/// Plays [_sim] in another world.
class InWorldSim implements GameSim {
  InWorldSim(int world, this._sim) : state = InWorld(world, _sim.state);

  final GameSim _sim;

  @override
  final GameState state;

  @override
  void throwBall(Aim aim) => _sim.throwBall(aim);
  @override
  void usePowerUp() => _sim.usePowerUp();
  @override
  void continueRun() => _sim.continueRun();
  @override
  List<GameEvent> step() => _sim.step();
}
