import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:smashwell/app/runs/game_runs.dart';
import 'package:smashwell/app/runs/level_files.dart';
import 'package:smashwell_core/smashwell_core.dart';

/// The balance of the game, with [startBalls] if given. With very many, a run
/// goes on without a throw.
Balance gameBalance({int? startBalls}) {
  final text = File('assets/config/balance.json').readAsStringSync();
  if (startBalls == null) return Balance.parse(text);
  final json = jsonDecode(text) as Map<String, dynamic>;
  json['startBalls'] = startBalls;
  return Balance.parse(jsonEncode(json));
}

/// The texts of the level files in [folder], by name.
Map<String, String> textsIn(String folder) => {
  for (final file in Directory(folder).listSync().whereType<File>())
    if (file.path.endsWith('.json') && !file.path.endsWith('w01_room.json'))
      file.uri.pathSegments.last: file.readAsStringSync(),
};

final Map<String, String> segmentTexts = textsIn('assets/levels');
final Map<String, String> safeTexts = textsIn('assets/levels/safe');

final List<ShardLayout> gameGlass = [
  for (final file in Directory('assets/models').listSync().whereType<File>())
    if (RegExp(r'glass_\w+_break_\d+\.json$').hasMatch(file.path))
      ShardLayout.parse(file.readAsStringSync()),
];

RoomBuilder gameBuilder(Balance balance) {
  final levels = readLevels(segmentTexts, safeTexts, balance);
  return RoomBuilder(
    balance,
    segments: levels.segments,
    safeRooms: levels.safeRooms,
  );
}

/// The runs of the game, ready to start, with the seeds [firstSeed] and on.
GameRuns gameRuns(
  Balance balance, {
  RoomBuilder? builder,
  int firstSeed = 1,
  int firstWorld = 1,
  void Function(String line)? log,
}) {
  var seed = firstSeed;
  return GameRuns(
    balance,
    glass: gameGlass,
    newSeed: () => seed++,
    firstWorld: firstWorld,
    log: log ?? (_) {},
  )..use(builder ?? gameBuilder(balance));
}

/// All that a run shows of its things, to compare two of them.
String thingsOf(GameState state) => [
  for (final pane in state.panes)
    '${pane.type.name} ${pane.depth} ${pane.angle} ${pane.pattern}',
  for (final gem in state.gems) '${gem.kind.name} ${gem.x} ${gem.depth}',
  for (final door in state.doors) 'door ${door.depth}',
  for (final rods in state.rods) 'rods ${rods.depth}',
].join('\n');

/// A builder that can build no room, and has only the safe room of this file.
RoomBuilder readSafe(Balance balance, String file) {
  final levels = readLevels(segmentTexts, {file: safeTexts[file]!}, balance);
  return RoomBuilder(balance, segments: const [], safeRooms: levels.safeRooms);
}

/// The files of the app, of which some cannot be read.
class LevelBundle extends CachingAssetBundle {
  LevelBundle({this.missing = const {}});

  final Set<String> missing;

  @override
  Future<ByteData> load(String key) {
    for (final name in missing) {
      if (key.contains(name)) throw StateError('$name is not there');
    }
    return rootBundle.load(key);
  }
}
