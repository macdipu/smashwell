import 'package:smashwell_core/smashwell_core.dart';

class FakeBall implements BallState {
  @override
  bool active = false;
  @override
  int id = 0;
  @override
  double x = 0;
  @override
  double depth = 0;
  @override
  double z = 0;
  @override
  double previousX = 0;
  @override
  double previousDepth = 0;
  @override
  double previousZ = 0;
}

class FakePane implements PaneState {
  FakePane({
    required this.id,
    required this.depth,
    this.type = PaneType.flat,
    this.angle = 0,
    this.hitsLeft = 1,
    this.pattern = 1,
    this.link,
    this.x = 0,
    this.z = 0,
  });

  final Set<int> released = {};

  @override
  final int id;
  @override
  final PaneType type;
  @override
  final double depth;
  @override
  final int pattern;
  @override
  final double angle;
  @override
  double get previousAngle => angle;
  @override
  double get opening => 0;
  @override
  double get previousOpening => 0;
  @override
  final int? link;
  @override
  final double x;
  @override
  final double z;
  @override
  int hitsLeft;
  @override
  bool get isWhole => released.isEmpty;
  @override
  bool isReleased(int shardId) => released.contains(shardId);
}

class FakeDoor implements DoorState {
  FakeDoor({required this.id, required this.depth});

  @override
  final int id;
  @override
  final double depth;
  @override
  double get buttonX => 0;
  @override
  double get buttonDepth => depth - 8;
  @override
  double get buttonZ => 0;
  @override
  bool get isButtonBroken => false;
  @override
  double get slide => 0;
  @override
  double get previousSlide => 0;
}

class FakeRods implements RodsState {
  FakeRods({required this.id, required this.depth, required this.turn});

  @override
  final int id;
  @override
  final double depth;
  @override
  final double turn;
  @override
  double get swing => 0;
  @override
  double get previousSwing => 0;
  @override
  int get hitsLeft => 1;
  @override
  bool get isBroken => false;
}

class FakeGem implements GemState {
  FakeGem({
    required this.id,
    required this.depth,
    this.kind = GemKind.amber,
    this.x = 0,
    this.z = 0,
  });

  @override
  final int id;
  @override
  final GemKind kind;
  @override
  bool isBroken = false;
  @override
  bool get isCircling => false;
  @override
  double get previousX => x;
  @override
  double get previousZ => z;
  @override
  final double x;
  @override
  final double depth;
  @override
  final double z;
}

class FakePowerUp implements PowerUpState {
  FakePowerUp({
    required this.id,
    required this.depth,
    required this.kind,
    this.x = 0,
    this.z = 0,
  });

  @override
  final int id;
  @override
  final PowerUpKind kind;
  @override
  bool isCollected = false;
  @override
  final double x;
  @override
  final double depth;
  @override
  final double z;
}

/// A state that a test sets by hand.
class FakeState implements GameState {
  @override
  int step = 0;
  @override
  RunPhase phase = RunPhase.playing;
  @override
  RunEndReason? endReason;
  @override
  double cameraDepth = 0;
  @override
  double previousCameraDepth = 0;
  @override
  double fallSpeed = 4;
  @override
  int ballCount = 30;
  @override
  int streak = 0;
  @override
  int streakLevel = 0;
  @override
  int ballsPerThrow = 1;
  @override
  int world = 1;
  @override
  int room = 1;
  @override
  double roomStartDepth = 0;
  @override
  double roomEndDepth = 120;
  @override
  PowerUpKind? heldPowerUp;
  @override
  PowerUpKind? activePowerUp;
  @override
  int activePowerUpStepsLeft = 0;
  @override
  final List<FakeBall> balls = List.generate(maxLiveBalls, (_) => FakeBall());
  @override
  final List<FakePane> panes = [];
  @override
  final List<FakeGem> gems = [];
  @override
  final List<FakePowerUp> powerUps = [];
  @override
  final List<DoorState> doors = [];
  @override
  final List<RodsState> rods = [];
  @override
  final List<WindState> winds = [];
}

/// Counts its steps. [onStep] says what happens in each.
class FakeSim implements GameSim {
  FakeSim([this.onStep]);

  final List<GameEvent> Function(FakeState state)? onStep;

  @override
  final FakeState state = FakeState();

  @override
  List<GameEvent> step() {
    state.step++;
    return onStep?.call(state) ?? const [];
  }

  final List<Aim> aims = [];

  @override
  void throwBall(Aim aim) => aims.add(aim);
  @override
  void usePowerUp() {}
  @override
  void continueRun() {}
}
