import 'dart:convert';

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
  factory Balance.parse(String text) {
    final Object? json;
    try {
      json = jsonDecode(text);
    } on FormatException catch (error) {
      throw BalanceException('', 'is not valid JSON: ${error.message}');
    }
    if (json is! Map<String, dynamic>) {
      throw const BalanceException('', 'must be an object');
    }
    _refuseRepeats(text);
    return Balance.fromJson(json);
  }

  /// Reads a decoded file. Repeated fields are already lost by then, so only
  /// [Balance.parse] can refuse them.
  factory Balance.fromJson(Map<String, Object?> json) =>
      _Fields(json).readAll(Balance._);

  Balance._(_Fields root)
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
      maxThrowsPerSecond = root.count(
        'maxThrowsPerSecond',
        most: stepsPerSecond,
      ),
      continueBalls = root.count('continueBalls'),
      continueWaitSeconds = root.seconds('continueWaitSeconds', orNone: true),
      continueClearSeconds = root.seconds('continueClearSeconds', orNone: true),
      roomSeconds = root.seconds('roomSeconds'),
      _worldRoomDepths = root.positives('worldRoomDepths', worldCount),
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
  final PhysicsBalance physics;

  /// Balls won with a gem.
  int gemBalls(GemKind kind) => _gemBalls[kind.index];

  double powerUpSeconds(PowerUpKind kind) => _powerUpSeconds[kind.index];

  /// The level for a streak, from 0. A throw has one ball more than this.
  int streakLevel(int streak) {
    var level = 0;
    while (level < streakLevels.length && streak >= streakLevels[level]) {
      level++;
    }
    return level;
  }

  /// Metres in each room of a [world] from 1 to 12.
  double roomDepth(int world) =>
      _worldRoomDepths[RangeError.checkValueInInterval(
            world,
            1,
            worldCount,
            'world',
          ) -
          1];

  /// Metres per second in a [world] from 1 to 12.
  double worldSpeed(int world) => roomDepth(world) / roomSeconds;
}

/// Sizes in metres and speeds in metres per second.
class PhysicsBalance {
  PhysicsBalance._(_Fields physics)
    : shaftRadius = physics.number('shaftRadius', above: 0),
      ballRadius = physics.insideShaft('ballRadius'),
      ballSpeedRelativeToCamera = physics.number(
        'ballSpeedRelativeToCamera',
        above: 0,
      ),
      ballGravity = physics.number('ballGravity'),
      ballBounce = physics.number('ballBounce', most: 1),
      ballSpeedKept = physics.number('ballSpeedKept', above: 0, most: 1),
      ballLifeSeconds = physics.seconds('ballLifeSeconds'),
      extraBallSpread = physics.insideShaft('extraBallSpread'),
      cameraRadius = physics.insideShaft('cameraRadius'),
      breakRadius = physics.number(
        'breakRadius',
        above: 0,
        most: physics.number('shaftRadius', above: 0),
      ),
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
  final double verticalFovDegrees;
}

/// Reads the fields of one JSON object and remembers which were asked for.
class _Fields {
  _Fields(this._json, [this._path = '']);

  final Map<String, Object?> _json;
  final String _path;
  final Set<String> _read = {};
  final Map<String, _Fields> _groups = {};

  T readAll<T>(T Function(_Fields fields) read) {
    final result = read(this);
    _refuseUnknown();
    return result;
  }

  void _refuseUnknown() {
    for (final key in _json.keys) {
      if (!_read.contains(key)) _fail(key, 'unknown field');
    }
    for (final group in _groups.values) {
      group._refuseUnknown();
    }
  }

  Never _fail(String key, String problem) =>
      throw BalanceException('$_path$key', problem);

  Object? _value(String key) {
    _read.add(key);
    if (!_json.containsKey(key)) _fail(key, 'missing');
    return _json[key];
  }

  T group<T>(String key, T Function(_Fields fields) read) {
    final value = _value(key);
    if (value is! Map<String, Object?>) _fail(key, 'must be an object');
    return read(_groups[key] ??= _Fields(value, '$_path$key.'));
  }

  /// A whole number of at least 1.
  int count(String key, {int? most}) =>
      _checkCount(key, _value(key), most: most);

  int _checkCount(String key, Object? value, {int? most}) {
    if (value is! int) _fail(key, 'must be a whole number, not $value');
    if (value < 1) _fail(key, 'must be 1 or more, not $value');
    if (most != null && value > most) {
      _fail(key, 'must be $most or less, not $value');
    }
    return value;
  }

  /// A finite number, of at least 0 unless another limit is given.
  double number(
    String key, {
    double least = 0,
    double? above,
    double? most,
    double? below,
  }) => _checkNumber(
    key,
    _value(key),
    least: least,
    above: above,
    most: most,
    below: below,
  );

  double _checkNumber(
    String key,
    Object? value, {
    double least = 0,
    double? above,
    double? most,
    double? below,
  }) {
    if (value is! num || !value.isFinite) {
      _fail(key, 'must be a number, not $value');
    }
    if (above != null && value <= above) {
      _fail(key, 'must be above $above, not $value');
    }
    if (value < least) _fail(key, 'must be $least or more, not $value');
    if (most != null && value > most) {
      _fail(key, 'must be $most or less, not $value');
    }
    if (below != null && value >= below) {
      _fail(key, 'must be below $below, not $value');
    }
    return value.toDouble();
  }

  /// A duration of at least one step, because a shorter one could round to
  /// nothing. With [orNone] it may also be 0.
  double seconds(String key, {bool orNone = false}) {
    final value = number(key);
    if (value * stepsPerSecond < 1 && !(orNone && value == 0)) {
      _fail(
        key,
        'must last one step (1/$stepsPerSecond s) or more, not $value',
      );
    }
    return value;
  }

  /// A size that must be smaller than the shaft.
  double insideShaft(String key) =>
      number(key, above: 0, below: number('shaftRadius', above: 0));

  List<Object?> _list(String key) {
    final value = _value(key);
    if (value is! List<Object?>) _fail(key, 'must be a list');
    return value;
  }

  List<int> risingCounts(String key) {
    final values = _list(key);
    if (values.isEmpty) _fail(key, 'must not be empty');
    final counts = <int>[];
    for (final (i, value) in values.indexed) {
      final count = _checkCount('$key[$i]', value);
      if (i > 0 && count <= counts.last) {
        _fail('$key[$i]', 'must be above ${counts.last}, not $count');
      }
      counts.add(count);
    }
    return List.unmodifiable(counts);
  }

  List<double> positives(String key, int length) {
    final values = _list(key);
    if (values.length != length) {
      _fail(key, 'must have $length entries, not ${values.length}');
    }
    return List.unmodifiable([
      for (final (i, value) in values.indexed)
        _checkNumber('$key[$i]', value, above: 0),
    ]);
  }
}

/// Refuses an object that has the same field twice. `jsonDecode` would silently
/// keep the last one. [text] must already be known to be valid JSON.
void _refuseRepeats(String text) {
  final open = <_Container>[];
  for (final match in _jsonToken.allMatches(text)) {
    final token = match[0]!;
    switch (token) {
      case '{' || '[':
        open.add(
          _Container(open.isEmpty ? '' : open.last.path, isList: token == '['),
        );
      case '}' || ']':
        open.removeLast();
      case ',':
        open.last.next();
      default:
        final object = open.lastOrNull;
        if (object == null || object.isList || object.key != null) continue;
        final key = jsonDecode(token) as String;
        object.key = key;
        if (!object.seen.add(key)) {
          throw BalanceException(object.path, 'repeated field');
        }
    }
  }
}

/// Text, or a mark that changes where we are. Text comes first, so that marks
/// inside it do not count.
final _jsonToken = RegExp(r'"(?:[^"\\]|\\.)*"|[{}\[\],]');

/// An object or list being read by [_refuseRepeats].
class _Container {
  _Container(this._parent, {required this.isList});

  final String _parent;
  final bool isList;
  final Set<String> seen = {};
  int _index = 0;

  /// The field being read, or null when the next text is a field name.
  String? key;

  /// The path of the current entry.
  String get path => isList
      ? '$_parent[$_index]'
      : _parent.isEmpty
      ? key!
      : '$_parent.$key';

  void next() {
    _index++;
    key = null;
  }
}
