import 'dart:io';

import 'package:smashwell_core/smashwell_core.dart';

import 'balance_file.dart';

const _folder = '../../assets/levels';

/// The hand-made room of the gate 2 build. It is not a segment.
const gateRoomFile = 'w01_room.json';

Map<String, String> _read(String folder) => {
  for (final file in Directory(folder).listSync().whereType<File>())
    if (file.uri.pathSegments.last case final name
        when name.endsWith('.json') && name != gateRoomFile)
      name: file.readAsStringSync(),
};

/// The segment files of the game, by name.
Map<String, String> realSegmentFiles() => _read(_folder);

/// Its safe room files, by name.
Map<String, String> realSafeFiles() => _read('$_folder/safe');

/// The game's own numbers, segments, safe rooms and room builder.
class RealLevels {
  RealLevels() : balance = Balance.parse(balanceText()) {
    segments = loadSegments(realSegmentFiles(), balance);
    safeRooms = loadSafeRooms(realSafeFiles(), segments, balance);
    builder = RoomBuilder(balance, segments: segments, safeRooms: safeRooms);
  }

  final Balance balance;
  late final List<Segment> segments;
  late final List<SafeRoom> safeRooms;
  late final RoomBuilder builder;
}
