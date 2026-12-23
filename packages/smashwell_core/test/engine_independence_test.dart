import 'dart:io';

import 'package:test/test.dart';

/// Packages that may not appear in core, directly or through a dependency.
/// Matches flutter, flutter_*, sky_engine, dart:ui, flame and flame_*.
final _bannedPackage = RegExp(r'^(flutter|flame|sky_engine)(_\w+)?$');
final _bannedImport = RegExp(
  r'''^\s*(import|export)\s+['"](dart:ui|package:(flutter|flame|sky_engine)(_\w+)?/)''',
  multiLine: true,
);

/// Package names listed at two-space indent, as in pubspec files.
Iterable<String> _packageNames(String yaml) => RegExp(
  r'^  "?(\w+)"?:',
  multiLine: true,
).allMatches(yaml).map((match) => match.group(1)!);

void main() {
  test('no core Dart file imports Flutter, Flame or flame_3d', () {
    final sources = [
      for (final folder in ['lib', 'test'])
        ...Directory(folder)
            .listSync(recursive: true)
            .whereType<File>()
            .where((file) => file.path.endsWith('.dart')),
    ];
    expect(sources, isNotEmpty);

    final offenders = [
      for (final file in sources)
        if (_bannedImport.hasMatch(file.readAsStringSync())) file.path,
    ];
    expect(offenders, isEmpty);
  });

  // The lock file also covers packages pulled in by other packages.
  for (final path in ['pubspec.yaml', 'pubspec.lock']) {
    test('$path has no Flutter, Flame or flame_3d dependency', () {
      final names = _packageNames(File(path).readAsStringSync()).toList();
      expect(names, contains('test'));
      expect(names.where(_bannedPackage.hasMatch), isEmpty);
    });
  }
}
