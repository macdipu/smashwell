import 'dart:convert';

import 'package:smashwell_core/src/json/repeated_field.dart';
import 'package:smashwell_core/src/sim/fixed_step.dart';

/// Makes the error for a bad field from its full path, such as `gems.amber`,
/// and what is wrong with it. The path is empty for the whole file.
typedef JsonError = Exception Function(String field, String problem);

/// Reads the fields of one JSON object and remembers which were asked for.
class JsonFields {
  JsonFields(this._json, this._error, [this._path = '']);

  /// Reads the text of a file, which must hold one object without repeated
  /// fields.
  factory JsonFields.parse(String text, JsonError error) {
    final Object? json;
    try {
      json = jsonDecode(text);
    } on FormatException catch (e) {
      throw error('', 'is not valid JSON: ${e.message}');
    }
    if (json is! Map<String, Object?>) throw error('', 'must be an object');
    if (repeatedField(text) case final field?) {
      throw error(field, 'repeated field');
    }
    return JsonFields(json, error);
  }

  final Map<String, Object?> _json;
  final JsonError _error;

  /// What comes before the name of a field in its full path.
  final String _path;
  final Set<String> _read = {};
  final Map<String, JsonFields> _groups = {};

  T readAll<T>(T Function(JsonFields fields) read) {
    final result = read(this);
    _refuseUnknown();
    return result;
  }

  void _refuseUnknown() {
    for (final key in _json.keys) {
      if (!_read.contains(key)) fail(key, 'unknown field');
    }
    for (final group in _groups.values) {
      group._refuseUnknown();
    }
  }

  /// Refuses the file because of the field [key].
  Never fail(String key, String problem) => throw _error('$_path$key', problem);

  Object? _value(String key) {
    _read.add(key);
    if (!_json.containsKey(key)) fail(key, 'missing');
    return _json[key];
  }

  T group<T>(String key, T Function(JsonFields fields) read) =>
      read(_group(key, _value(key)));

  JsonFields _group(String key, Object? value) {
    if (value is! Map<String, Object?>) fail(key, 'must be an object');
    return _groups[key] ??= JsonFields(value, _error, '$_path$key.');
  }

  /// Every object in a list, of any [length] unless one is given.
  List<T> groups<T>(
    String key,
    T Function(JsonFields fields) read, {
    int? length,
  }) => List.unmodifiable([
    for (final (i, value) in _list(key, length).indexed)
      read(_group('$key[$i]', value)),
  ]);

  /// Text that is not empty.
  String text(String key) => _checkText(key, _value(key));

  String _checkText(String key, Object? value) {
    if (value is! String || value.isEmpty) {
      fail(key, 'must be text, not ${value == '' ? 'empty' : value}');
    }
    return value;
  }

  /// The one of [choices] with this name.
  T choice<T>(String key, Map<String, T> choices) {
    final name = text(key);
    return choices[name] ?? fail(key, 'unknown $key $name');
  }

  /// A whole number, of at least 1 unless another limit is given.
  int count(String key, {int least = 1, int? most}) =>
      _checkCount(key, _value(key), least: least, most: most);

  /// Like [count], but null if the field is not there. The value null is not a
  /// way to leave it out.
  int? countIfAny(String key, {int least = 1, int? most}) =>
      _json.containsKey(key) ? count(key, least: least, most: most) : null;

  int _checkCount(String key, Object? value, {int least = 1, int? most}) {
    if (value is! int) fail(key, 'must be a whole number, not $value');
    if (value < least) fail(key, 'must be $least or more, not $value');
    if (most != null && value > most) {
      fail(key, 'must be $most or less, not $value');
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
      fail(key, 'must be a number, not $value');
    }
    if (above != null && value <= above) {
      fail(key, 'must be above $above, not $value');
    }
    if (value < least) fail(key, 'must be $least or more, not $value');
    if (most != null && value > most) {
      fail(key, 'must be $most or less, not $value');
    }
    if (below != null && value >= below) {
      fail(key, 'must be below $below, not $value');
    }
    return value.toDouble();
  }

  /// A duration of at least one step, because a shorter one could round to
  /// nothing. With [orNone] it may also be 0.
  double seconds(String key, {bool orNone = false}) {
    final value = number(key);
    if (value * stepsPerSecond < 1 && !(orNone && value == 0)) {
      fail(key, 'must last one step (1/$stepsPerSecond s) or more, not $value');
    }
    return value;
  }

  List<Object?> _list(String key, [int? length]) {
    final value = _value(key);
    if (value is! List<Object?>) fail(key, 'must be a list');
    if (length != null && value.length != length) {
      fail(key, 'must have $length entries, not ${value.length}');
    }
    return value;
  }

  /// A list of texts that are not empty.
  List<String> texts(String key) => List.unmodifiable([
    for (final (i, value) in _list(key).indexed) _checkText('$key[$i]', value),
  ]);

  List<int> risingCounts(String key) {
    final values = _list(key);
    if (values.isEmpty) fail(key, 'must not be empty');
    final counts = <int>[];
    for (final (i, value) in values.indexed) {
      final count = _checkCount('$key[$i]', value);
      if (i > 0 && count <= counts.last) {
        fail('$key[$i]', 'must be above ${counts.last}, not $count');
      }
      counts.add(count);
    }
    return List.unmodifiable(counts);
  }

  List<double> positives(String key) {
    final values = _list(key);
    if (values.isEmpty) fail(key, 'must not be empty');
    return List.unmodifiable([
      for (final (i, value) in values.indexed)
        _checkNumber('$key[$i]', value, above: 0),
    ]);
  }
}
