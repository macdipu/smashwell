import 'dart:isolate';

import 'package:flutter/services.dart';
import 'package:smashwell_core/smashwell_core.dart';

/// What rooms are built from, and the files that were left out.
typedef Levels = ({
  List<Segment> segments,
  List<SafeRoom> safeRooms,
  List<String> problems,
});

const _folder = 'assets/levels/';
const _safeFolder = '${_folder}safe/';

/// A whole room for tests, and no segment.
const _testRoom = '${_folder}w01_room.json';

/// Reads all level files of the app. It never fails: a file that is missing or
/// broken is left out and named in the problems.
///
/// The texts are read beside the frames and understood in an isolate, because
/// that takes far longer than a frame.
Future<Levels> loadLevels(AssetBundle bundle, Balance balance) async {
  final unread = <String>[];
  final segments = <String, String>{};
  final safeRooms = <String, String>{};
  Future<void> read(String path) async {
    try {
      // Not kept as text, because it is needed only once.
      final text = await bundle.loadString(path, cache: false);
      final files = path.startsWith(_safeFolder) ? safeRooms : segments;
      files[path.split('/').last] = text;
    } on Object catch (error) {
      unread.add('$path: $error');
    }
  }

  try {
    final manifest = await AssetManifest.loadFromAssetBundle(bundle);
    await Future.wait([
      for (final path in manifest.listAssets())
        if (path.startsWith(_folder) &&
            path.endsWith('.json') &&
            path != _testRoom)
          read(path),
    ]);
  } on Object catch (error) {
    unread.add('the list of files: $error');
  }
  final levels = await _readBeside(segments, safeRooms, balance);
  return (
    segments: levels.segments,
    safeRooms: levels.safeRooms,
    problems: [...unread, ...levels.problems],
  );
}

/// On its own, so that nothing else is sent to the isolate.
Future<Levels> _readBeside(
  Map<String, String> segments,
  Map<String, String> safeRooms,
  Balance balance,
) => Isolate.run(() => readLevels(segments, safeRooms, balance));

/// Reads the texts of the files, given by file name. Leaves out each one that
/// is broken, and with a segment also the safe rooms that name it.
Levels readLevels(
  Map<String, String> segmentFiles,
  Map<String, String> safeFiles,
  Balance balance,
) {
  final problems = <String>[];
  final segments = <String, Segment>{};
  final safeRooms = <(int, int), SafeRoom>{};
  void readEach(Map<String, String> files, void Function(String file) read) {
    for (final file in files.keys.toList()..sort()) {
      try {
        read(file);
      } on Object catch (error) {
        problems.add(error is LevelException ? '$error' : '$file: $error');
      }
    }
  }

  readEach(segmentFiles, (file) {
    final segment = Segment.parse(
      segmentFiles[file]!,
      file: file,
      balance: balance,
    );
    if (segments.containsKey(segment.id)) {
      throw LevelException(file, 'id', 'there is another ${segment.id}');
    }
    segments[segment.id] = segment;
  });
  readEach(safeFiles, (file) {
    final room = loadSafeRooms(
      {file: safeFiles[file]!},
      segments.values,
      balance,
    ).single;
    final place = (room.world, room.number);
    if (safeRooms.containsKey(place)) {
      throw LevelException(file, '', 'there is another for the same room');
    }
    safeRooms[place] = room;
  });
  return (
    segments: segments.values.toList(),
    safeRooms: safeRooms.values.toList(),
    problems: problems,
  );
}
