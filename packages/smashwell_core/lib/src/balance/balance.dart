import 'dart:math' as math;

import 'package:smashwell_core/src/balance/level_balance.dart';
import 'package:smashwell_core/src/json/json_fields.dart';
import 'package:smashwell_core/src/sim/fixed_step.dart';
import 'package:smashwell_core/src/sim/iris_blades.dart';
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
      rodHits = root.group('paneHits', (hits) => hits.count('rods')),
      heartPaneHits = root.group('paneHits', (hits) => hits.count('heart')),
      beatsPerMinute = root.number('beatsPerMinute', above: 0),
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
      rotatingDistance = root.group(
        'rotatingPane',
        // The opening moves twice this far away from the axis.
        (pane) => pane.number('distance', above: 0, below: 0.5),
      ),
      rotatingSize = root.group(
        'rotatingPane',
        (pane) => pane.number(
          'size',
          // Else the camera never fits.
          above: root.group(
            'physics',
            (physics) =>
                _insideShaft(physics, 'cameraRadius') / _shaftRadius(physics),
          ),
          below: 1 - pane.number('distance', above: 0, below: 0.5),
        ),
      ),
      rotatingTurnBeats = root.group(
        'rotatingPane',
        (pane) => _beats(root, pane, 'turnBeats'),
      ),
      doorThickness = root.group(
        'door',
        (door) => door.number('thickness', above: 0),
      ),
      buttonRadius = root.group(
        'door',
        (door) => door.number(
          'buttonRadius',
          above: 0,
          below: root.group('physics', _shaftRadius),
        ),
      ),
      rodCount = root.group('rods', (rods) => rods.count('count', most: 12)),
      rodRadius = root.group('rods', (rods) => _rodRadius(root, rods)),
      rodLength = root.group('rods', (rods) => _rodLength(root, rods)),
      rodSwingDegrees = root.group(
        'rods',
        (rods) => rods.number(
          'swingDegrees',
          above: _clearDegrees(root, rods),
          most: 90,
        ),
      ),
      rodSwingBeats = root.group(
        'rods',
        (rods) => _beats(root, rods, 'swingBeats'),
      ),
      irisSize = root.group(
        'irisPane',
        (iris) => iris.number(
          'size',
          // Else the camera never fits.
          above: root.group(
            'physics',
            (physics) =>
                _insideShaft(physics, 'cameraRadius') / _shaftRadius(physics),
          ),
          below: 1,
        ),
      ),
      irisBlades = IrisBlades(
        root.group(
          'irisPane',
          // At least a square, and a shard for each blade.
          (iris) => iris.count('blades', least: 4, most: 24),
        ),
      ),
      irisOpenBeats = root.group(
        'irisPane',
        (iris) => _beats(root, iris, 'openBeats'),
      ),
      irisClosedBeats = root.group(
        'irisPane',
        (iris) => _beats(root, iris, 'closedBeats'),
      ),
      irisMoveBeats = root.group('irisPane', (iris) {
        final beats = _beats(root, iris, 'moveBeats');
        // Else it would turn back before it is fully open or closed.
        final most =
            math.min(
              iris.number('openBeats', above: 0),
              iris.number('closedBeats', above: 0),
            ) /
            2;
        if (beats > most) {
          iris.fail('moveBeats', 'must be $most or less, not $beats');
        }
        return beats;
      }),
      circlingGemTurnBeats = root.group(
        'circlingGem',
        (gem) => _beats(root, gem, 'turnBeats'),
      ),
      windPush = root.group(
        'windZone',
        (wind) => wind.number('push', above: 0),
      ),
      leastLinkedPanes = root.group('linkedPanes', _leastLinked),
      mostLinkedPanes = root.group(
        'linkedPanes',
        (panes) => panes.count('most', least: _leastLinked(panes)),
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

  /// Hits until rods break. Those before it only knock them aside.
  final int rodHits;
  final int heartPaneHits;

  /// Of the music and of everything that moves to it. The rules count steps and
  /// never listen to the music.
  final double beatsPerMinute;

  /// How far the middle of a gap pane's opening is from the axis, as a share of
  /// the shaft radius.
  final double gapDistance;

  /// The radius of that opening, as a share of the shaft radius.
  final double gapSize;

  /// How far the middle of a rotating pane's opening is from the middle of the
  /// pane, as a share of the shaft radius. The middle of the pane is as far
  /// from the axis, so once in each turn the opening is right on the axis.
  final double rotatingDistance;

  /// The radius of that opening, as a share of the shaft radius.
  final double rotatingSize;
  final double rotatingTurnBeats;

  /// Metres.
  final double doorThickness;
  final double buttonRadius;

  /// How many rods hang together, evenly around the shaft.
  final int rodCount;

  /// Metres.
  final double rodRadius;

  /// Metres from the hinge, on the edge of the shaft, to the middle of the
  /// round end.
  final double rodLength;

  /// How far aside a knock swings the rods.
  final double rodSwingDegrees;

  /// How long they are on the way, there and back.
  final double rodSwingBeats;

  /// The widest opening of an iris pane: from its middle to each side, as a
  /// share of the shaft radius.
  final double irisSize;
  final IrisBlades irisBlades;

  /// How long the opening of an iris pane is wide enough for the camera, and
  /// how long it is not.
  final double irisOpenBeats;
  final double irisClosedBeats;

  /// How long its blades take from closed to fully open, or back.
  final double irisMoveBeats;

  /// How long a circling gem takes to go round once.
  final double circlingGemTurnBeats;

  /// How much sideways speed a wind zone gives a ball: metres per second, every
  /// second.
  final double windPush;

  /// How many panes can be linked.
  final int leastLinkedPanes;
  final int mostLinkedPanes;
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

  /// Seconds of a number of beats.
  double beatSeconds(double beats) => beats * 60 / beatsPerMinute;

  /// Whether the opening of a gap pane may have its middle at ([x], [z]), in
  /// metres from the axis. Any direction will do.
  bool isGapPlace(double x, double z) => _isAway(x, z, gapDistance);

  /// The same for a rotating pane, where its opening is at the start of a turn.
  /// That is as far from the axis as it gets.
  bool isRotatingPlace(double x, double z) =>
      _isAway(x, z, 2 * rotatingDistance);

  bool _isAway(double x, double z, double distance) {
    final share = math.sqrt(x * x + z * z) / physics.shaftRadius;
    return (share - distance).abs() <= _gapRounding;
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

double _shaftRadius(JsonFields physics) =>
    physics.number('shaftRadius', above: 0);

/// Beats that last one step or more.
double _beats(JsonFields root, JsonFields group, String key) {
  final beats = group.number(key, above: 0);
  final steps = beats * 60 * stepsPerSecond / root.number('beatsPerMinute');
  if (steps < 1) {
    group.fail(key, 'must last one step (1/$stepsPerSecond s) or more');
  }
  return beats;
}

int _leastLinked(JsonFields panes) => panes.count('least', least: 2);

double _rodRadius(JsonFields root, JsonFields rods) => rods.number(
  'radius',
  above: 0,
  below: root.group(
    'physics',
    (physics) => _insideShaft(physics, 'cameraRadius'),
  ),
);

/// Long enough to be in the way of the camera, but not past the middle.
double _rodLength(JsonFields root, JsonFields rods) =>
    root.group('physics', (physics) {
      final shaft = _shaftRadius(physics);
      final camera = _insideShaft(physics, 'cameraRadius');
      return rods.number(
        'length',
        above: shaft - camera - _rodRadius(root, rods),
        below: shaft,
      );
    });

/// From here on, a rod is out of the way of the camera. Its end is then as far
/// from the axis as the two together are wide.
double _clearDegrees(
  JsonFields root,
  JsonFields rods,
) => root.group('physics', (physics) {
  final shaft = _shaftRadius(physics);
  final length = _rodLength(root, rods);
  final reach = _insideShaft(physics, 'cameraRadius') + _rodRadius(root, rods);
  final cos =
      (shaft * shaft + length * length - reach * reach) / (2 * shaft * length);
  // The end is nearest only while the rod does not reach past the point
  // beside the axis. After that, all of the rod must be far enough away.
  final angle = shaft * cos >= length
      ? math.acos(cos)
      : math.asin(math.min(1, reach / shaft));
  return angle * 180 / math.pi;
});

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
