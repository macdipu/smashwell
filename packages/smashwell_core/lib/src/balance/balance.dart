import 'dart:math' as math;

import 'package:smashwell_core/src/balance/level_balance.dart';
import 'package:smashwell_core/src/json/json_fields.dart';
import 'package:smashwell_core/src/sim/fixed_step.dart';
import 'package:smashwell_core/src/sim/kinds.dart';

/// `balance.json` has a bad [field].
class BalanceException implements Exception {
  const BalanceException(this.field, this.problem);

  /// The full path, such as `physics.ballRadius`. Empty for the whole file.
  final String field;
  final String problem;

  @override
  String toString() =>
      'balance.json: ${field.isEmpty ? '' : '$field: '}$problem';
}

/// Every number that tunes the game, from `assets/config/balance.json`.
///
/// Loading refuses a field that is missing, unknown, repeated, of the wrong
/// type or out of range.
class Balance {
  /// Reads the text of the file. The caller loads it, because this package has
  /// no file access.
  factory Balance.parse(String text) =>
      JsonFields.parse(text, BalanceException.new).readAll(Balance._);

  /// Reads a decoded file. Repeated fields are already lost by then, so only
  /// [Balance.parse] can refuse them.
  factory Balance.fromJson(Map<String, Object?> json) =>
      JsonFields(json, BalanceException.new).readAll(Balance._);

  Balance._(JsonFields root)
    : startBalls = root.count('startBalls'),
      lowBalls = root.count('lowBalls'),
      throwCost = root.count('throwCost'),
      crashCost = root.count('crashCost'),
      crashGraceSeconds = root.seconds('crashGraceSeconds', orNone: true),
      _gemBalls = root.group(
        'gems',
        (gems) => [for (final kind in GemKind.values) gems.count(kind.name)],
      ),
      streakLevels = root.risingCounts('streakLevels'),
      thickPaneHits = root.group('paneHits', (hits) => hits.count('thick')),
      heartPaneHits = root.group('paneHits', (hits) => hits.count('heart')),
      gapDistance = root.group(
        'gapPane',
        (gap) => gap.number('distance', above: 0, below: 1),
      ),
      gapSize = root.group(
        'gapPane',
        (gap) => gap.number(
          'size',
          above: 0,
          below: 1 - gap.number('distance', above: 0, below: 1),
        ),
      ),
      maxThrowsPerSecond = root.count(
        'maxThrowsPerSecond',
        most: stepsPerSecond,
      ),
      continueBalls = root.count('continueBalls'),
      continueWaitSeconds = root.seconds('continueWaitSeconds', orNone: true),
      continueClearSeconds = root.seconds('continueClearSeconds', orNone: true),
      roomSeconds = root.seconds('roomSeconds'),
      _worldRoomDepths = root.positives('worldRoomDepths'),
      endlessStartSpeed = root.number('endlessStartSpeed', above: 0),
      endlessSpeedStep = root.number('endlessSpeedStep'),
      endlessMaxSpeed = root.number(
        'endlessMaxSpeed',
        least: root.number('endlessStartSpeed', above: 0),
      ),
      _powerUpSeconds = root.group(
        'powerUps',
        (powerUps) => [
          for (final kind in PowerUpKind.values)
            powerUps.group(kind.name, (p) => p.seconds('seconds')),
        ],
      ),
      featherSpeedFactor = root.group(
        'powerUps',
        (powerUps) => powerUps.group(
          'feather',
          (feather) => feather.number('speedFactor', above: 0, most: 1),
        ),
      ),
      burstRadius = root.group(
        'powerUps',
        (powerUps) => powerUps.group(
          'burst',
          (burst) => burst.number('radius', above: 0),
        ),
      ),
      levels = root.group(
        'levels',
        (levels) =>
            LevelBalance.read(levels, root.positives('worldRoomDepths').length),
      ),
      physics = root.group('physics', PhysicsBalance._);

  final int startBalls;

  /// At this count or fewer, the player is warned.
  final int lowBalls;

  /// Balls paid for one throw, however many balls it throws.
  final int throwCost;
  final int crashCost;
  final double crashGraceSeconds;
  final List<int> _gemBalls;

  /// Gems in a row needed for each streak level, lowest first.
  final List<int> streakLevels;
  final int thickPaneHits;
  final int heartPaneHits;

  /// How far the middle of a gap pane's opening is from the axis, as a share of
  /// the shaft radius.
  final double gapDistance;

  /// The radius of that opening, as a share of the shaft radius.
  final double gapSize;
  final int maxThrowsPerSecond;
  final int continueBalls;
  final double continueWaitSeconds;
  final double continueClearSeconds;
  final double roomSeconds;
  final List<double> _worldRoomDepths;
  final double endlessStartSpeed;
  final double endlessSpeedStep;
  final double endlessMaxSpeed;
  final List<double> _powerUpSeconds;
  final double featherSpeedFactor;
  final double burstRadius;
  final LevelBalance levels;
  final PhysicsBalance physics;

  /// Balls won with a gem.
  int gemBalls(GemKind kind) => _gemBalls[kind.index];

  double powerUpSeconds(PowerUpKind kind) => _powerUpSeconds[kind.index];

  /// Whether the opening of a gap pane may have its middle at ([x], [z]), in
  /// metres from the axis. Any direction will do.
  bool isGapPlace(double x, double z) {
    final share = math.sqrt(x * x + z * z) / physics.shaftRadius;
    return (share - gapDistance).abs() <= _gapRounding;
  }

  /// The level for a streak, from 0. A throw has one ball more than this.
  int streakLevel(int streak) {
    var level = 0;
    while (level < streakLevels.length && streak >= streakLevels[level]) {
      level++;
    }
    return level;
  }

  /// How many worlds were designed. They are numbered from 1, and world 0 is
  /// Endless, which comes after them.
  int get worldCount => _worldRoomDepths.length;

  /// Metres in each room of a [world] from 1 to [worldCount].
  double roomDepth(int world) =>
      _worldRoomDepths[RangeError.checkValueInInterval(
            world,
            1,
            worldCount,
            'world',
          ) -
          1];

  /// Metres per second in a [world] from 1 to [worldCount].
  double worldSpeed(int world) => roomDepth(world) / roomSeconds;

  /// Metres per second in a [room] of Endless, counted from 1.
  double endlessSpeed(int room) {
    if (room < 1) throw RangeError.range(room, 1, null, 'room');
    return math.min(
      endlessStartSpeed + (room - 1) * endlessSpeedStep,
      endlessMaxSpeed,
    );
  }
}

/// The share of the shaft radius by which a level file may round the distance
/// of an opening. The extra bit is for rounding in the sums.
const double _gapRounding = 0.01 + 1e-9;

/// Sizes in metres and speeds in metres per second.
class PhysicsBalance {
  PhysicsBalance._(JsonFields physics)
    : shaftRadius = physics.number('shaftRadius', above: 0),
      ballRadius = _insideShaft(physics, 'ballRadius'),
      ballSpeedRelativeToCamera = physics.number(
        'ballSpeedRelativeToCamera',
        above: 0,
      ),
      ballGravity = physics.number('ballGravity'),
      ballBounce = physics.number('ballBounce', most: 1),
      ballSpeedKept = physics.number('ballSpeedKept', above: 0, most: 1),
      ballLifeSeconds = physics.seconds('ballLifeSeconds'),
      extraBallSpread = _insideShaft(physics, 'extraBallSpread'),
      cameraRadius = _insideShaft(physics, 'cameraRadius'),
      breakRadius = physics.number(
        'breakRadius',
        above: 0,
        most: physics.number('shaftRadius', above: 0),
      ),
      gemRadius = _insideShaft(physics, 'gemRadius'),
      powerUpRadius = _insideShaft(physics, 'powerUpRadius'),
      verticalFovDegrees = physics.number(
        'verticalFovDegrees',
        above: 0,
        below: 180,
      );

  final double shaftRadius;
  final double ballRadius;
  final double ballSpeedRelativeToCamera;

  /// Metres per second, gained every second.
  final double ballGravity;

  /// Share of the speed kept after bouncing.
  final double ballBounce;

  /// Share of the speed kept after breaking glass.
  final double ballSpeedKept;
  final double ballLifeSeconds;

  /// Radius of the circle of balls when a throw has more than one.
  final double extraBallSpread;
  final double cameraRadius;
  final double breakRadius;
  final double gemRadius;
  final double powerUpRadius;
  final double verticalFovDegrees;
}

/// A size that must be smaller than the shaft.
double _insideShaft(JsonFields physics, String key) => physics.number(
  key,
  above: 0,
  below: physics.number('shaftRadius', above: 0),
);
