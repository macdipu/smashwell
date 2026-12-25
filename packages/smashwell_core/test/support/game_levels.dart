import 'dart:io';

import 'package:smashwell_core/smashwell_core.dart';

const _levels = '../../assets/levels';

/// The segments of the game, as it will load them.
List<Segment> gameSegments(Balance balance) =>
    // The hand-made room of gate 2 is not a segment.
    loadSegments(_textsIn(_levels)..remove('w01_room.json'), balance);

/// The safe rooms of the game.
List<SafeRoom> gameSafeRooms(Iterable<Segment> segments, Balance balance) =>
    loadSafeRooms(_textsIn('$_levels/safe'), segments, balance);

/// The JSON files of a folder by name, without those in folders below it.
Map<String, String> _textsIn(String folder) => {
  for (final file in Directory(folder).listSync().whereType<File>())
    if (file.uri.pathSegments.last case final name when name.endsWith('.json'))
      name: file.readAsStringSync(),
};
