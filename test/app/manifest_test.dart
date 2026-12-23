import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final manifest = File('android/app/src/main/AndroidManifest.xml')
      .readAsStringSync();

  test('Android does not bring back old counts after a reinstall', () {
    expect(manifest, contains('android:allowBackup="false"'));
  });

  test('the app may vibrate', () {
    expect(manifest, contains('"android.permission.VIBRATE"'));
  });
}
