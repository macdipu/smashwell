import 'package:smashwell_core/smashwell_core.dart';

/// The same state in another world, and room if given, for its looks. The
/// script knows only world 1.
class InWorld implements GameState {
  InWorld(this.world, this._state, {this._room});

  final GameState _state;
  final int? _room;

  @override
  final int world;
  @override
  int get step => _state.step;
  @override
  RunPhase get phase => _state.phase;
  @override
  RunEndReason? get endReason => _state.endReason;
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
  int get room => _room ?? _state.room;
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
  @override
  List<DoorState> get doors => _state.doors;
  @override
  List<RodsState> get rods => _state.rods;
  @override
  List<WindState> get winds => _state.winds;
}
