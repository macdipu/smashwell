// The fairness checker and the drawing must agree on how far one can see.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:smashwell/render/well/surroundings.dart';
import 'package:smashwell_core/smashwell_core.dart';

void main() {
  test('the clear view of the fairness rules ends where the fog starts', () {
    final balance = Balance.parse(
      File('assets/config/balance.json').readAsStringSync(),
    );
    expect(balance.levels.clearView, Surroundings.fogStart);
  });
}
