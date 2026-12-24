import 'package:smashwell_core/src/balance/balance.dart';
import 'package:smashwell_core/src/json/json_fields.dart';
import 'package:smashwell_core/src/levels/level_room.dart';
import 'package:smashwell_core/src/levels/room_check.dart';
import 'package:smashwell_core/src/levels/room_recipe.dart';
import 'package:smashwell_core/src/levels/segment.dart';
import 'package:smashwell_core/src/sim/kinds.dart';

/// A hand-listed room for when none can be built. Made by [loadSafeRooms],
/// which checks it.
class SafeRoom {
  SafeRoom._(this.world, this.number, List<Segment> segments)
    : segments = List.unmodifiable(segments);

  /// From 1, or 0 for Endless.
  final int world;

  /// From 1 to [roomsPerWorld]. The one of Endless is number 1 and serves all
  /// its rooms.
  final int number;

  /// From top to bottom, without spacers.
  final List<Segment> segments;
}

/// The purpose of a room by its [number] in its [world]. Null in Endless.
RoomPurpose? purposeOf(int world, int number) =>
    world == 0 ? null : RoomPurpose.values[number - 1];

/// Metres per second in room [number] of a [world].
double speedOf(int world, int number, Balance balance) =>
    world == 0 ? balance.endlessSpeed(number) : balance.worldSpeed(world);

/// How deep room [number] of a [world] must be, in metres.
double depthOf(int world, int number, Balance balance) => world == 0
    ? balance.endlessSpeed(number) * balance.roomSeconds
    : balance.roomDepth(world);

/// The empty stretch at the top of a room, for rule R2.
Segment startSpacer(double speed, Balance balance) =>
    Segment.spacer(balance.levels.startSeconds * speed);

/// Puts a spacer above and below [segments], so that the depth is exact. They
/// must fit.
LevelRoom fillRoom(
  int world,
  int number,
  List<Segment> segments,
  Balance balance,
) {
  final speed = speedOf(world, number, balance);
  final start = startSpacer(speed, balance);
  // Added up in the same order as in LevelRoom.depth. What is left is less than
  // half of the room, so this difference is exact, and so is the depth.
  final used = segments.fold(start.depth, (sum, next) => sum + next.depth);
  final left = depthOf(world, number, balance) - used;
  return LevelRoom(
    world: world,
    purpose: purposeOf(world, number),
    speed: speed,
    segments: [start, ...segments, if (left > 0) Segment.spacer(left)],
  );
}

/// Reads all files of `assets/levels/safe/`, given as text by file name. They
/// name their segments by ID, from the [segments] of the game.
///
/// Refuses a room that is not fair or does not do what its place in the world
/// asks for, like the room builder.
List<SafeRoom> loadSafeRooms(
  Map<String, String> files,
  Iterable<Segment> segments,
  Balance balance,
) {
  final byId = {for (final segment in segments) segment.id: segment};
  final rooms = <SafeRoom>[];
  final fileOf = <(int, int), String>{};
  for (final file in files.keys.toList()..sort()) {
    final room = JsonFields.parse(
      files[file]!,
      (field, problem) => LevelException(file, field, problem),
    ).readAll((fields) => _read(fields, byId, balance));
    final key = (room.world, room.number);
    if (fileOf[key] case final other?) {
      throw LevelException(file, '', 'is for the same room as $other');
    }
    fileOf[key] = file;
    rooms.add(room);
  }
  return List.unmodifiable(rooms);
}

SafeRoom _read(JsonFields fields, Map<String, Segment> byId, Balance balance) {
  final world = fields.count('world', least: 0, most: balance.worldCount);
  final number = fields.count('room', most: world == 0 ? 1 : roomsPerWorld);
  final segments = <Segment>[];
  for (final (i, id) in fields.texts('segments').indexed) {
    segments.add(
      byId[id] ?? fields.fail('segments[$i]', 'there is no segment $id'),
    );
  }
  final least = balance.levels.leastSegmentDepth;
  // In Endless it must be fair at every speed.
  for (var n = number; ; n++) {
    final speed = speedOf(world, n, balance);
    final used = segments.fold(
      startSpacer(speed, balance).depth,
      (sum, next) => sum + next.depth,
    );
    final depth = depthOf(world, n, balance);
    // Deeper Endless rooms have more left over.
    if (used > depth || (n == number && depth - used >= least)) {
      fields.fail(
        'segments',
        'with the start they are $used m deep, but must be at most $depth m '
            'and leave less than $least m',
      );
    }
    final room = fillRoom(world, n, segments, balance);
    final problems = [
      ...checkRoom(room, balance),
      ...checkPurpose(room, balance),
    ];
    if (problems.isNotEmpty) {
      fields.fail('segments', 'at $speed m/s: ${problems.join('; ')}');
    }
    if (world != 0 || speedOf(world, n + 1, balance) == speed) break;
  }
  return SafeRoom._(world, number, segments);
}
