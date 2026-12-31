import 'package:smashwell_core/smashwell_core.dart';
import 'package:test/test.dart';

/// What a whole run came to: everything that is not a decimal number as one
/// number that must be equal, and the sum of all decimal numbers.
typedef RunResult = (int exact, double sum);

/// Adds up a run, to compare it with one written down earlier, maybe on
/// another computer.
///
/// Sine, cosine and arctangent come from the system, and their last digit
/// differs from one computer to the next. So decimal numbers may differ a
/// little, but every event, ID, count and step must be the same.
class RunRecord {
  static final _decimal = RegExp(r'-?\d+(\.\d+(e[+-]?\d+)?|e[+-]?\d+)');

  int _exact = 17;
  double _sum = 0;
  int _decimals = 0;

  RunResult get result => (_exact, _sum);

  void add(Object? value) {
    if (value is double) {
      _addText(_addDecimal(value));
    } else if (value is GameEvent) {
      // An event shows its data only as text.
      _addText(
        '$value'.replaceAllMapped(
          _decimal,
          (match) => _addDecimal(double.parse(match[0]!)),
        ),
      );
    } else {
      _addText('$value');
    }
    _addText(';');
  }

  /// Returns what stands for the number in the text.
  String _addDecimal(double value) {
    // Neighbours count differently, so that swapped ones are noticed.
    _sum += value * (1 + _decimals++ % 7);
    return '#';
  }

  void _addText(String text) {
    for (var i = 0; i < text.length; i++) {
      _exact = (_exact * 31 + text.codeUnitAt(i)) & 0xffffffffffff;
    }
  }
}

/// The most that two sums of the same run may differ.
const _tolerance = 1e-5;

/// Matches the result of the same run on any computer.
Matcher sameRunAs(RunResult recorded) => isA<RunResult>()
    .having((run) => run.$1, 'events and whole numbers', recorded.$1)
    .having(
      (run) => run.$2,
      'sum of decimals',
      closeTo(recorded.$2, _tolerance),
    );
