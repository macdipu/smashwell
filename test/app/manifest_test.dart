import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final manifest = File('android/app/src/main/AndroidManifest.xml')
      .readAsStringSync();

  test('Android does not bring back old counts after a reinstall', () {
    expect(manifest, contains('android:allowBackup="false"'));
  });

  test('nothing is copied to a new phone or a cloud, from Android 12 on', () {
    expect(
      manifest,
      contains('android:dataExtractionRules="@xml/data_extraction_rules"'),
    );
    final rules = File('android/app/src/main/res/xml/data_extraction_rules.xml')
        .readAsStringSync();
    for (final way in ['cloud-backup', 'device-transfer']) {
      final section = rules.split('<$way>').last.split('</$way>').first;
      // Each place is searched on its own, so `root` does not cover the others.
      for (final place in ['root', 'file', 'database', 'sharedpref']) {
        for (final domain in [place, 'device_$place']) {
          expect(section, contains('<exclude domain="$domain" path="."/>'));
        }
      }
      expect(section, contains('<exclude domain="external" path="."/>'));
      expect(section, isNot(contains('<include')));
    }
  });

  test('the app may vibrate', () {
    expect(manifest, contains('"android.permission.VIBRATE"'));
  });
}
