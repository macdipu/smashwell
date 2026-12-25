import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:smashwell_core/src/json/repeated_field.dart';
import 'package:smashwell_core/src/sim/convex_outline.dart';
import 'package:smashwell_core/src/sim/iris_blades.dart';
import 'package:smashwell_core/src/sim/kinds.dart';

/// A shard file has a bad [field].
class ShardDataException implements Exception {
  const ShardDataException(this.field, this.problem);

  /// The full path, such as `shards[3].outline[1]`. Empty for the whole file.
  final String field;
  final String problem;

  @override
  String toString() => 'shard file: ${field.isEmpty ? '' : '$field: '}$problem';
}

/// How one pane breaks: the shards of a broken pane, from its JSON file.
///
/// Places are metres from the middle of the pane, before it is turned. Sets of
/// shards are bit masks, where bit 3 is shard 3.
///
/// Loading refuses a field that is missing, unknown, repeated, of the wrong
/// type or impossible. A measurement must be written as 3.0, never as 3.
class ShardLayout {
  /// Reads the text of the file. The caller loads it, because this package has
  /// no file access.
  factory ShardLayout.parse(String text) {
    final Object? json;
    try {
      json = jsonDecode(text);
    } on FormatException catch (error) {
      throw ShardDataException('', 'is not valid JSON: ${error.message}');
    }
    if (json is! Map<String, Object?>) {
      throw const ShardDataException('', 'must be an object');
    }
    if (repeatedField(text) case final field?) {
      throw ShardDataException(field, 'repeated field');
    }
    return _read(json);
  }

  ShardLayout._({
    required this.type,
    required this.pattern,
    required this.radius,
    required this.thickness,
    required List<_Shard> shards,
  }) : _shards = shards,
       _all = (1 << shards.length) - 1;

  final PaneType type;

  /// 1 to 4.
  final int pattern;
  final double radius;
  final double thickness;
  final List<_Shard> _shards;
  final int _all;

  int get count => _shards.length;

  ConvexOutline outlineOf(int id) => _shards[id].outline;

  /// A shard that reaches over an edge between two of [blades] equal parts of
  /// a turn, the first of which starts at +x. Null if there is none.
  int? shardAcross(IrisBlades blades) {
    final part = 2 * math.pi / blades.count;
    for (final (id, shard) in _shards.indexed) {
      final (x, z) = shard.outline.areaCentre;
      final from = blades.bladeAt(x, z) * part;
      final to = from + part;
      if (!shard.outline.isBeside(
            math.cos(from),
            math.sin(from),
            _fileRounding,
          ) ||
          !shard.outline.isBeside(
            -math.cos(to),
            -math.sin(to),
            _fileRounding,
          )) {
        return id;
      }
    }
    return null;
  }

  /// The shards that have not fallen.
  int remaining(int released) => _all & ~released;

  /// The shards not in [released] that touch the circle around ([x], [z]), edge
  /// included. If the shards have moved, [shiftX] and [shiftZ] say how far, by
  /// their ID.
  int touching(
    int released, {
    required double x,
    required double z,
    required double radius,
    Float64List? shiftX,
    Float64List? shiftZ,
  }) {
    var found = 0;
    for (var id = 0; id < _shards.length; id++) {
      if (released & (1 << id) != 0) continue;
      final distance = _shards[id].outline.distance(
        shiftX == null ? x : x - shiftX[id],
        shiftZ == null ? z : z - shiftZ[id],
      );
      if (distance <= radius + _rounding) {
        found |= 1 << id;
      }
    }
    return found;
  }

  /// What falls after a hit at ([x], [z]), when [released] fell before: the
  /// shards that touch the circle, and those left without a path to the rim.
  int releasedBy(
    int released, {
    required double x,
    required double z,
    required double radius,
    Float64List? shiftX,
    Float64List? shiftZ,
  }) {
    final hit = touching(
      released,
      x: x,
      z: z,
      radius: radius,
      shiftX: shiftX,
      shiftZ: shiftZ,
    );
    final left = remaining(released) & ~hit;
    return hit | (left & ~_held(left));
  }

  /// Those of [standing] with a path to the rim through each other.
  int _held(int standing) {
    var held = 0;
    for (var id = 0; id < _shards.length; id++) {
      if (_shards[id].touchesRim) held |= 1 << id;
    }
    held &= standing;
    while (true) {
      var next = held;
      for (var id = 0; id < _shards.length; id++) {
        if (held & (1 << id) != 0) next |= _shards[id].neighbours;
      }
      next &= standing;
      if (next == held) return held;
      held = next;
    }
  }
}

class _Shard {
  const _Shard(this.outline, this.neighbours, {required this.touchesRim});

  final ConvexOutline outline;

  /// Shards that share an edge with it, as a bit mask.
  final int neighbours;
  final bool touchesRim;
}

/// Metres. Turning a pane moves a shard by less than this, so one that exactly
/// touches a circle always counts.
const _rounding = 1e-9;

/// Metres by which a corner in the file may be off, because it is rounded.
const _fileRounding = 1e-4;

/// The most shards a pane may have, as in the limits for assets.
const _maxShards = 24;

const _version = 1;
const _patternCount = 4;

Never _fail(String field, String problem) =>
    throw ShardDataException(field, problem);

ShardLayout _read(Map<String, Object?> json) {
  _checkFields(json, '', const [
    'version',
    'name',
    'type',
    'pattern',
    'seed',
    'radius',
    'thickness',
    'shards',
  ]);
  final version = _typed<int>(json['version'], 'version');
  if (version != _version) _fail('version', 'must be $_version, not $version');
  final name = _typed<String>(json['name'], 'name');
  final typeName = _typed<String>(json['type'], 'type');
  final type = PaneType.values.asNameMap()[typeName];
  if (type == null) _fail('type', 'unknown pane type $typeName');
  final pattern = _typed<int>(json['pattern'], 'pattern');
  if (pattern < 1 || pattern > _patternCount) {
    _fail('pattern', 'must be 1 to $_patternCount, not $pattern');
  }
  final rightName = 'glass_${typeName}_break_${'$pattern'.padLeft(2, '0')}';
  if (name != rightName) _fail('name', 'must be $rightName, not $name');
  _typed<int>(json['seed'], 'seed');
  final radius = _size(json['radius'], 'radius');
  final entries = _typed<List<Object?>>(json['shards'], 'shards');
  if (entries.isEmpty || entries.length > _maxShards) {
    _fail('shards', 'must have 1 to $_maxShards entries');
  }
  final shards = [
    for (final (id, entry) in entries.indexed)
      _readShard(entry, id, entries.length, radius),
  ];
  for (final (id, shard) in shards.indexed) {
    for (final (other, neighbour) in shards.indexed) {
      if (shard.neighbours & (1 << other) != 0 &&
          neighbour.neighbours & (1 << id) == 0) {
        _fail('shards[$id].neighbours', '$other does not list $id in return');
      }
    }
  }
  final layout = ShardLayout._(
    type: type,
    pattern: pattern,
    radius: radius,
    thickness: _size(json['thickness'], 'thickness'),
    shards: List.unmodifiable(shards),
  );
  final held = layout._held(layout._all);
  for (var id = 0; id < shards.length; id++) {
    if (held & (1 << id) == 0) _fail('shards[$id]', 'has no path to the rim');
  }
  return layout;
}

_Shard _readShard(Object? entry, int id, int count, double radius) {
  final path = 'shards[$id]';
  final json = _typed<Map<String, Object?>>(entry, path);
  _checkFields(json, '$path.', const [
    'id',
    'centre',
    'outline',
    'neighbours',
    'touchesRim',
  ]);
  if (_typed<int>(json['id'], '$path.id') != id) {
    _fail('$path.id', 'must be $id, its place in the list');
  }
  final (x, z) = _point(json['centre'], '$path.centre');

  final field = '$path.outline';
  final points = _typed<List<Object?>>(json['outline'], field);
  if (points.length < 3) _fail(field, 'must have 3 corners or more');
  final corners = [
    for (final (i, point) in points.indexed) _point(point, '$field[$i]'),
  ];
  final reach = radius + _fileRounding;
  for (final (i, (x, z)) in corners.indexed) {
    if (x * x + z * z > reach * reach) {
      _fail('$field[$i]', 'is outside the pane');
    }
  }
  final outline = ConvexOutline(corners);
  if (!outline.isConvex(_fileRounding)) {
    _fail(field, 'must be convex, with its corners in the agreed order');
  }
  final (rightX, rightZ) = outline.areaCentre;
  if ((x - rightX).abs() > _fileRounding ||
      (z - rightZ).abs() > _fileRounding) {
    _fail('$path.centre', 'must be the area centre, $rightX $rightZ');
  }

  return _Shard(
    outline,
    _neighbours(json['neighbours'], '$path.neighbours', id, count),
    touchesRim: _typed<bool>(json['touchesRim'], '$path.touchesRim'),
  );
}

int _neighbours(Object? value, String field, int id, int count) {
  var mask = 0;
  var last = -1;
  for (final other in _typed<List<Object?>>(value, field)) {
    if (other is! int || other < 0 || other >= count || other == id) {
      _fail(field, '$other is not the id of another shard');
    }
    if (other <= last) _fail(field, 'must rise, without repeats');
    last = other;
    mask |= 1 << other;
  }
  return mask;
}

void _checkFields(Map<String, Object?> json, String path, List<String> names) {
  for (final name in names) {
    if (!json.containsKey(name)) _fail('$path$name', 'missing');
  }
  for (final key in json.keys) {
    if (!names.contains(key)) _fail('$path$key', 'unknown field');
  }
}

T _typed<T>(Object? value, String field) =>
    value is T ? value : _fail(field, 'has the wrong type: $value');

double _measure(Object? value, String field) {
  if (value is! double || !value.isFinite) {
    _fail(field, 'must be a number like 3.0, not $value');
  }
  return value;
}

double _size(Object? value, String field) {
  final size = _measure(value, field);
  if (size <= 0) _fail(field, 'must be above 0, not $size');
  return size;
}

(double, double) _point(Object? value, String field) {
  final pair = _typed<List<Object?>>(value, field);
  if (pair.length != 2) _fail(field, 'must have an x and a z');
  return (_measure(pair[0], '$field[0]'), _measure(pair[1], '$field[1]'));
}
