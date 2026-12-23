import 'dart:typed_data';

import 'package:smashwell_core/src/sim/fixed_step.dart';

/// Allows a number of throws in any second, however they are spread in it.
class ThrowLimit {
  ThrowLimit(int throwsPerSecond)
    : _steps = Int32List(throwsPerSecond)
        ..fillRange(0, throwsPerSecond, -stepsPerSecond);

  /// The steps of the latest throws. The oldest is at [_oldest].
  final Int32List _steps;
  int _oldest = 0;

  bool allows(int step) => step - _steps[_oldest] >= stepsPerSecond;

  void add(int step) {
    _steps[_oldest] = step;
    _oldest = (_oldest + 1) % _steps.length;
  }
}
