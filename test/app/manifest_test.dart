import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Android does not bring back old counts after a reinstall', () {
    final manifest = File('android/app/src/main/AndroidManifest.xml')
        .readAsStringSync();
    expect(manifest, contains('android:allowBackup="false"'));
  });
}
