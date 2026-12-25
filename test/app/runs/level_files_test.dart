import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smashwell/app/runs/level_files.dart';
import 'package:smashwell_core/smashwell_core.dart';

import 'game_levels.dart';

/// The files of the app, of which some cannot be read.
class _Bundle extends CachingAssetBundle {
  _Bundle({this.missing = const {}});

  final Set<String> missing;

  @override
  Future<ByteData> load(String key) {
    for (final name in missing) {
      if (key.contains(name)) throw StateError('$name is not there');
    }
    return rootBundle.load(key);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final balance = gameBalance();

  test('every level file is in the app and good', () async {
    final levels = await loadLevels(_Bundle(), balance);
    expect(levels.problems, isEmpty);
    expect(levels.segments, hasLength(segmentTexts.length));
    expect(levels.safeRooms, hasLength(safeTexts.length));
    // Every room has a safe one, and Endless has one for all of its rooms.
    expect(safeTexts, hasLength(balance.worldCount * roomsPerWorld + 1));
    expect(File('assets/levels/w01_room.json').existsSync(), isTrue);
  });

  test('a missing file is left out, and a safe room that needs it', () async {
    final levels = await loadLevels(
      _Bundle(missing: {'w01_flat_alone.json'}),
      balance,
    );
    expect(levels.segments, hasLength(segmentTexts.length - 1));
    expect(levels.problems.first, contains('w01_flat_alone.json'));
    expect(
      levels.problems.length - 1,
      safeTexts.length - levels.safeRooms.length,
    );
    expect(levels.safeRooms, isNotEmpty);
  });

  test('without the list of files there are no levels, and no error', () async {
    final levels = await loadLevels(
      _Bundle(missing: {'AssetManifest'}),
      balance,
    );
    expect(levels.segments, isEmpty);
    expect(levels.safeRooms, isEmpty);
    expect(levels.problems.single, contains('the list of files'));
  });

  group('leaves out', () {
    Levels read(Map<String, String> changed, [Map<String, String>? safe]) =>
        readLevels({...segmentTexts, ...changed}, safe ?? const {}, balance);

    for (final (name, text) in [
      ('a file that is no JSON', '{'),
      ('an empty file', ''),
      ('a file with other content', '[]'),
      (
        'an unknown type',
        segmentTexts['w01_flat_alone.json']!.replaceAll('flatPane', 'x'),
      ),
    ]) {
      test(name, () {
        final levels = read({'w01_flat_alone.json': text});
        expect(levels.segments, hasLength(segmentTexts.length - 1));
        expect(levels.problems.single, contains('w01_flat_alone.json'));
      });
    }

    test('a second segment with the same ID', () {
      final levels = read({'x.json': segmentTexts['w01_flat_alone.json']!});
      expect(levels.segments, hasLength(segmentTexts.length));
      expect(levels.problems.single, startsWith('x.json: id'));
    });

    test('a broken safe room and a second one for the same room', () {
      final levels = read(const {}, {
        ...safeTexts,
        'w02_r1_meet.json': '{}',
        'x.json': safeTexts['w01_r1_meet.json']!,
      });
      expect(levels.segments, hasLength(segmentTexts.length));
      expect(levels.safeRooms, hasLength(safeTexts.length - 1));
      expect(levels.problems, hasLength(2));
    });
  });
}
