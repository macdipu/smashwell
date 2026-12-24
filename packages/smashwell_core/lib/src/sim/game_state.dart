import 'dart:collection';
import 'dart:math' as math;

import 'package:smashwell_core/src/sim/kinds.dart';
import 'package:smashwell_core/src/sim/shard_layout.dart';

/// Size of the ball pool.
const maxLiveBalls = 24;

enum RunPhase { playing, ended }

/// What took the last balls.
enum RunEndReason {
  /// A crash, also if a ball was still in the air and brought
  /// nothing back.
  crash,

  /// The last ball was thrown and brought nothing back. A crash after that
  /// throw changes nothing, because there was no ball left to lose.
  outOfBalls,
}

/// What the game looks like after the last step. Read only: only the rules
/// change it.
///
/// Depths are metres from the top of the well. To draw smoothly, mix each
/// `previous` value with its current one.
abstract interface class GameState {
  /// Steps since the start of the run. There is no other clock.
  int get step;
  RunPhase get phase;

  /// Null until the run has ended.
  RunEndReason? get endReason;

  /// The camera's depth, which is also the score.
  double get cameraDepth;
  double get previousCameraDepth;

  /// Metres per second, with any Feather effect.
  double get fallSpeed;

  int get ballCount;

  /// Gems broken in a row.
  int get streak;

  /// 0 without a bonus.
  int get streakLevel;
  int get ballsPerThrow;

  /// From 1, or 0 for Endless.
  int get world;

  /// Counts from 1 in each world.
  int get room;
  double get roomStartDepth;
  double get roomEndDepth;

  /// The one that the button would use.
  PowerUpKind? get heldPowerUp;
  PowerUpKind? get activePowerUp;

  /// Steps that the active power-up still works, this one included. 0 without
  /// one. It starts at `Balance.powerUpSeconds`.
  int get activePowerUpStepsLeft;

  /// Always [maxLiveBalls] places. Skip those that are not active.
  List<BallState> get balls;

  /// What lies ahead, nearest first. Panes, gems and power-ups never share an
  /// ID.
  ///
  /// A pane stays listed after it breaks, until the camera reaches it. A gem or
  /// power-up stays until it is hit or missed. Each is still listed after the
  /// step in which that happens, and leaves in a later one.
  List<PaneState> get panes;
  List<GemState> get gems;
  List<PowerUpState> get powerUps;
}

/// One place in the ball pool.
abstract interface class BallState {
  bool get active;

  /// New for every ball, so a reused place can be noticed.
  int get id;
  double get x;
  double get depth;
  double get z;

  /// In a ball's first step these equal the current position.
  double get previousX;
  double get previousDepth;
  double get previousZ;
}

abstract interface class PaneState {
  int get id;
  PaneType get type;
  double get depth;

  /// The break pattern, 1 to 4, as in the names of the broken panes.
  int get pattern;

  /// Turn in radians, from +x towards +z. A shard at (x, z) in the shard file
  /// is at (x cos - z sin, x sin + z cos) in the shaft. The opening of a gap
  /// pane is at +x in the file, so this is also the direction of the opening.
  double get angle;

  /// Hits needed before shards come loose.
  int get hitsLeft;

  /// Whether no shard has been released yet. A whole gap pane has its opening.
  bool get isWhole;
  bool isReleased(int shardId);
}

abstract interface class GemState {
  int get id;
  GemKind get kind;

  /// True once hit. A missed gem stays unbroken.
  bool get isBroken;
  double get x;
  double get depth;
  double get z;
}

abstract interface class PowerUpState {
  int get id;
  PowerUpKind get kind;
  bool get isCollected;
  double get x;
  double get depth;
  double get z;
}

/// The state as the rules see it. Not exported from the package.
class MutableGameState implements GameState {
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
  double fallSpeed = 0;
  @override
  int ballCount = 0;
  @override
  int streak = 0;
  @override
  int streakLevel = 0;
  @override
  int get ballsPerThrow => streakLevel + 1;
  @override
  int world = 1;
  @override
  int room = 1;
  @override
  double roomStartDepth = 0;
  @override
  double roomEndDepth = 0;
  @override
  PowerUpKind? heldPowerUp;
  @override
  PowerUpKind? activePowerUp;
  @override
  int activePowerUpStepsLeft = 0;

  @override
  final List<MutableBall> balls = List.unmodifiable([
    for (var i = 0; i < maxLiveBalls; i++) MutableBall(),
  ]);

  final List<MutablePane> livePanes = [];
  final List<MutableGem> liveGems = [];
  final List<MutablePowerUp> livePowerUps = [];

  @override
  late final List<PaneState> panes = UnmodifiableListView(livePanes);
  @override
  late final List<GemState> gems = UnmodifiableListView(liveGems);
  @override
  late final List<PowerUpState> powerUps = UnmodifiableListView(livePowerUps);
}

class MutableBall implements BallState {
  @override
  bool active = false;
  @override
  int id = -1;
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

  /// Metres per second in the well, not as seen from the falling camera.
  double velocityX = 0;
  double velocityDepth = 0;
  double velocityZ = 0;

  /// The step in which the ball's life ends.
  int lastStep = 0;

  /// Puts a new ball here.
  void start({
    required int id,
    required double x,
    required double depth,
    required double z,
  }) {
    active = true;
    this.id = id;
    this
      ..x = x
      ..depth = depth
      ..z = z
      ..keepPosition();
  }

  /// Makes the current position the previous one, before moving on.
  void keepPosition() {
    previousX = x;
    previousDepth = depth;
    previousZ = z;
  }
}

class MutablePane implements PaneState {
  MutablePane({
    required this.id,
    required this.type,
    required this.depth,
    required this.pattern,
    required this.angle,
    required this.hitsLeft,
    this.glass,
  }) : _cos = math.cos(angle),
       _sin = math.sin(angle);

  /// The pieces it breaks into. The scripted run has none.
  final ShardLayout? glass;
  final double _cos;
  final double _sin;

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
  int hitsLeft;

  /// One bit per shard. A pane has at most 24.
  int _released = 0;
  int get released => _released;

  @override
  bool get isWhole => _released == 0;

  @override
  bool isReleased(int shardId) => _released & (1 << shardId) != 0;

  void release(int shardId) => _released |= 1 << shardId;

  /// Releases every shard of a bit mask.
  void releaseAll(int shards) => _released |= shards;

  /// Turns a place or a movement in the shaft to the axes of the shard file,
  /// the opposite of [angle].
  double glassX(double x, double z) => x * _cos + z * _sin;
  double glassZ(double x, double z) => z * _cos - x * _sin;

  /// Turns it back, as [angle] says.
  double shaftX(double x, double z) => x * _cos - z * _sin;
  double shaftZ(double x, double z) => x * _sin + z * _cos;

  /// Whether glass is left that touches the circle of [radius] around
  /// ([x], [z]) in the shaft, edge included. For the camera, that is a crash.
  bool blocks(double x, double z, double radius) =>
      glass!.touching(
        _released,
        x: glassX(x, z),
        z: glassZ(x, z),
        radius: radius,
      ) !=
      0;
}

class MutableGem implements GemState {
  MutableGem({
    required this.id,
    required this.kind,
    required this.x,
    required this.depth,
    required this.z,
  });

  @override
  final int id;
  @override
  final GemKind kind;
  @override
  bool isBroken = false;
  @override
  final double x;
  @override
  final double depth;
  @override
  final double z;
}

class MutablePowerUp implements PowerUpState {
  MutablePowerUp({
    required this.id,
    required this.kind,
    required this.x,
    required this.depth,
    required this.z,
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
