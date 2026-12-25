import 'dart:collection';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:smashwell_core/src/sim/iris_blades.dart';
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

  /// What lies ahead, nearest first. No two things share an ID.
  ///
  /// A pane, a door or rods stay listed after they break, until the camera
  /// reaches them. A gem or power-up stays until it is hit or missed. Each is
  /// still listed after the step in which that happens, and leaves in a later
  /// one.
  List<PaneState> get panes;
  List<GemState> get gems;
  List<PowerUpState> get powerUps;
  List<DoorState> get doors;
  List<RodsState> get rods;

  /// Unlike the others, a wind zone stays until the camera has passed all of
  /// it, and the radius of a ball more, because balls live that long.
  List<WindState> get winds;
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

  /// The middle of the pane, around which it is turned. Only a rotating pane
  /// has it beside the axis.
  double get x;
  double get depth;
  double get z;

  /// The break pattern, 1 to 4, as in the names of the broken panes.
  int get pattern;

  /// Turn in radians, from +x towards +z. A shard at (x, z) in the shard file
  /// is at (x cos - z sin, x sin + z cos) from the middle of the pane. The
  /// opening of a gap or rotating pane is at +x in the file, so this is also
  /// the direction of the opening from there.
  ///
  /// Only a rotating pane changes it, and only while it is whole.
  double get angle;

  /// The turn before the last step. It can be below 0, so that a mix of the two
  /// never goes the long way round.
  double get previousAngle;

  /// How far an iris pane is open: metres from its middle to each side of its
  /// opening, a regular polygon. 0 while it is closed, and for other panes.
  /// Where each shard is then follows from `Balance.irisBlades`.
  ///
  /// It changes only while the pane is whole.
  double get opening;
  double get previousOpening;

  /// The same number for all panes that are linked, and for no others: the
  /// lowest ID among them. Null for a pane that is not linked.
  int? get link;

  /// Hits needed before shards come loose. Of a Heart pane, also how many of
  /// its layers are not cracked.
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

  /// Whether it circles the axis. Until it is hit, [x] and [z] then change.
  bool get isCircling;
  double get x;
  double get depth;
  double get z;

  /// Where it was a step before.
  double get previousX;
  double get previousZ;
}

abstract interface class PowerUpState {
  int get id;
  PowerUpKind get kind;
  bool get isCollected;
  double get x;
  double get depth;
  double get z;
}

/// A door across the whole shaft, of two halves that meet along z, where x is
/// 0.
abstract interface class DoorState {
  int get id;

  /// Halfway through the door.
  double get depth;

  /// The middle of the button.
  double get buttonX;
  double get buttonDepth;
  double get buttonZ;

  /// Once a ball has broken it, the door opens.
  bool get isButtonBroken;

  /// Metres that each half has moved out from the middle: one towards +x and
  /// the other towards -x. From 0 to the shaft radius, when nothing of it is in
  /// the shaft any more.
  double get slide;
  double get previousSlide;
}

/// Level rods around the shaft. Each hangs on a hinge at the edge of the shaft
/// and points at the axis, until a ball knocks them all aside.
///
/// Rod n has its hinge at the shaft radius, in the direction [turn] plus n even
/// parts of a full turn. From there it runs in the direction of the axis,
/// turned by [swing]. How many there are and their size come from the balance.
abstract interface class RodsState {
  int get id;
  double get depth;

  /// Radians from +x towards +z, like [PaneState.angle].
  double get turn;

  /// Radians, in the same direction. 0 while they hang still.
  double get swing;
  double get previousSwing;

  /// Hits needed to break them.
  int get hitsLeft;
  bool get isBroken;
}

/// A part of the well in which balls are pushed sideways, across the whole
/// shaft. How hard is the same everywhere: `Balance.windPush`.
abstract interface class WindState {
  int get id;

  /// Its top.
  double get depth;
  double get bottomDepth;

  /// The direction in which it blows, in radians from +x towards +z.
  double get turn;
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
  final List<MutableDoor> liveDoors = [];
  final List<MutableRods> liveRods = [];
  final List<MutableWind> liveWinds = [];

  @override
  late final List<PaneState> panes = UnmodifiableListView(livePanes);
  @override
  late final List<GemState> gems = UnmodifiableListView(liveGems);
  @override
  late final List<PowerUpState> powerUps = UnmodifiableListView(livePowerUps);
  @override
  late final List<DoorState> doors = UnmodifiableListView(liveDoors);
  @override
  late final List<RodsState> rods = UnmodifiableListView(liveRods);
  @override
  late final List<WindState> winds = UnmodifiableListView(liveWinds);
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
    required double angle,
    required this.hitsLeft,
    this.glass,
    this.x = 0,
    this.z = 0,
    this.link,
    IrisBlades? blades,
  }) : _angle = angle,
       previousAngle = angle,
       _cos = math.cos(angle),
       _sin = math.sin(angle),
       _blades = blades {
    if (blades == null) return;
    final glass = this.glass!;
    _shiftX = Float64List(glass.count);
    _shiftZ = Float64List(glass.count);
    _bladeOf = [
      for (var id = 0; id < glass.count; id++)
        switch (glass.outlineOf(id).areaCentre) {
          (final x, final z) => blades.bladeAt(x, z),
        },
    ];
  }

  /// The pieces it breaks into. The scripted run has none.
  final ShardLayout? glass;

  /// Only an iris pane has these: its blades, the blade of each shard, and how
  /// far each shard has moved from its place in the shard file.
  final IrisBlades? _blades;
  List<int> _bladeOf = const [];
  Float64List? _shiftX;
  Float64List? _shiftZ;
  double _angle;
  double _cos;
  double _sin;

  @override
  final int id;
  @override
  final PaneType type;
  @override
  final double x;
  @override
  final double depth;
  @override
  final double z;
  @override
  final int pattern;
  @override
  double get angle => _angle;
  @override
  double previousAngle;
  @override
  double opening = 0;
  @override
  double previousOpening = 0;
  @override
  final int? link;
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

  /// Turns the pane by [change] to [angle].
  void turnTo(double angle, double change) {
    _angle = angle;
    previousAngle = angle - change;
    _cos = math.cos(angle);
    _sin = math.sin(angle);
  }

  /// Whether a ball or the camera can get through the whole pane.
  bool get hasOpening =>
      type == PaneType.gap ||
      type == PaneType.rotating ||
      type == PaneType.iris;

  /// Moves the blades of an iris pane.
  void openTo(double opening) {
    previousOpening = this.opening;
    this.opening = opening;
    final blades = _blades!;
    final shiftX = _shiftX!;
    final shiftZ = _shiftZ!;
    for (var id = 0; id < _bladeOf.length; id++) {
      shiftX[id] = blades.shiftX(_bladeOf[id], opening);
      shiftZ[id] = blades.shiftZ(_bladeOf[id], opening);
    }
  }

  /// Moves a place on the glass by as much as a blade has moved away, so that
  /// the outline of a shard in the shard file is right for it.
  double shardX(int id, double x) => _shiftX == null ? x : x - _shiftX![id];
  double shardZ(int id, double z) => _shiftZ == null ? z : z - _shiftZ![id];

  /// Turns a movement in the shaft to the axes of the shard file, the opposite
  /// of [angle].
  double alongX(double x, double z) => x * _cos + z * _sin;
  double alongZ(double x, double z) => z * _cos - x * _sin;

  /// The same for a place.
  double glassX(double x, double z) => alongX(x - this.x, z - this.z);
  double glassZ(double x, double z) => alongZ(x - this.x, z - this.z);

  /// Turns a place back, as [angle] says.
  double shaftX(double x, double z) => _from(this.x, x * _cos - z * _sin);
  double shaftZ(double x, double z) => _from(this.z, x * _sin + z * _cos);

  /// Adding 0 would change -0.0, and with it the events of stored runs.
  static double _from(double middle, double value) =>
      middle == 0 ? value : middle + value;

  /// Whether glass is left that touches the circle of [radius] around
  /// ([x], [z]) in the shaft, edge included. For the camera, that is a crash.
  bool blocks(double x, double z, double radius) =>
      glass!.touching(
        _released,
        x: glassX(x, z),
        z: glassZ(x, z),
        radius: radius,
        shiftX: _shiftX,
        shiftZ: _shiftZ,
      ) !=
      0;

  /// The shards that fall after a hit at ([x], [z]) on the glass, before the
  /// pane was turned.
  int releasedBy(double x, double z, double radius) => glass!.releasedBy(
    _released,
    x: x,
    z: z,
    radius: radius,
    shiftX: _shiftX,
    shiftZ: _shiftZ,
  );
}

class MutableDoor implements DoorState {
  MutableDoor({
    required this.id,
    required this.depth,
    required this.buttonX,
    required this.buttonDepth,
    required this.buttonZ,
  });

  @override
  final int id;
  @override
  final double depth;
  @override
  final double buttonX;
  @override
  final double buttonDepth;
  @override
  final double buttonZ;
  @override
  bool isButtonBroken = false;
  @override
  double slide = 0;
  @override
  double previousSlide = 0;

  /// The step in which it began to open. -1 for a closed door.
  int openedStep = -1;

  /// Whether the camera has gone by the button, so that nothing can hit it.
  bool isButtonPassed = false;
}

class MutableRods implements RodsState {
  MutableRods({
    required this.id,
    required this.depth,
    required this.turn,
    required this.hitsLeft,
    required this.hinge,
    required this.length,
    required int count,
  }) : _hingeX = Float64List(count),
       _hingeZ = Float64List(count),
       _endX = Float64List(count),
       _endZ = Float64List(count) {
    for (var i = 0; i < count; i++) {
      _hingeX[i] = hinge * math.cos(_direction(i));
      _hingeZ[i] = hinge * math.sin(_direction(i));
    }
    swingTo(0);
  }

  @override
  final int id;
  @override
  final double depth;
  @override
  final double turn;
  @override
  int hitsLeft;
  @override
  bool get isBroken => hitsLeft == 0;
  @override
  double swing = 0;
  @override
  double previousSwing = 0;

  /// The step of the knock that they swing from, or -1 while they hang still.
  int knockedStep = -1;

  /// Metres from the axis to the hinges, and from there to the other ends.
  final double hinge;
  final double length;
  final Float64List _hingeX;
  final Float64List _hingeZ;
  final Float64List _endX;
  final Float64List _endZ;

  int get count => _hingeX.length;
  double hingeX(int rod) => _hingeX[rod];
  double hingeZ(int rod) => _hingeZ[rod];
  double endX(int rod) => _endX[rod];
  double endZ(int rod) => _endZ[rod];
  double _direction(int rod) => turn + rod * 2 * math.pi / count;

  void swingTo(double angle) {
    previousSwing = swing;
    swing = angle;
    for (var i = 0; i < count; i++) {
      final direction = _direction(i) + angle;
      _endX[i] = _hingeX[i] - length * math.cos(direction);
      _endZ[i] = _hingeZ[i] - length * math.sin(direction);
    }
  }

  /// How far along a rod the point nearest to ([x], [z]) is, from 0 at the
  /// hinge to 1.
  double _along(int rod, double x, double z) {
    final dx = _endX[rod] - _hingeX[rod];
    final dz = _endZ[rod] - _hingeZ[rod];
    final along =
        ((x - _hingeX[rod]) * dx + (z - _hingeZ[rod]) * dz) / (length * length);
    return along.clamp(0.0, 1.0);
  }

  /// The point of the middle line of a rod that is nearest to ([x], [z]).
  double nearestX(int rod, double x, double z) =>
      _hingeX[rod] + (_endX[rod] - _hingeX[rod]) * _along(rod, x, z);
  double nearestZ(int rod, double x, double z) =>
      _hingeZ[rod] + (_endZ[rod] - _hingeZ[rod]) * _along(rod, x, z);

  /// Metres from the axis to the nearest middle line. It is the same for all.
  double get fromAxis {
    final x = nearestX(0, 0, 0);
    final z = nearestZ(0, 0, 0);
    return math.sqrt(x * x + z * z);
  }
}

class MutableGem implements GemState {
  MutableGem({
    required this.id,
    required this.kind,
    required this.x,
    required this.depth,
    required this.z,
    this.isCircling = false,
  }) : previousX = x,
       previousZ = z,
       _startX = x,
       _startZ = z;

  /// Where a circling gem is at the start of each turn.
  final double _startX;
  final double _startZ;

  @override
  final int id;
  @override
  final GemKind kind;
  @override
  bool isBroken = false;
  @override
  final bool isCircling;
  @override
  double x;
  @override
  final double depth;
  @override
  double z;
  @override
  double previousX;
  @override
  double previousZ;

  /// Moves it to where it is after [angle] of a turn, from +x towards +z.
  void circleTo(double angle) {
    keepPlace();
    final cos = math.cos(angle);
    final sin = math.sin(angle);
    x = _startX * cos - _startZ * sin;
    z = _startX * sin + _startZ * cos;
  }

  /// Takes back this [part] of its last step, which it did not finish.
  void goBack(double part) {
    x -= (x - previousX) * part;
    z -= (z - previousZ) * part;
  }

  void keepPlace() {
    previousX = x;
    previousZ = z;
  }
}

class MutableWind implements WindState {
  MutableWind({
    required this.id,
    required this.depth,
    required this.bottomDepth,
    required this.turn,
  }) : directionX = math.cos(turn),
       directionZ = math.sin(turn);

  @override
  final int id;
  @override
  final double depth;
  @override
  final double bottomDepth;
  @override
  final double turn;
  final double directionX;
  final double directionZ;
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
