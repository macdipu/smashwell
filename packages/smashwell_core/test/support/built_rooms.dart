import 'package:smashwell_core/smashwell_core.dart';
import 'package:test/test.dart';

import 'more_worlds.dart';
import 'segments.dart';

/// Rooms of each world, also of made-up ones after world 12, as
/// `docs/testing.md` asks.
const _rooms = 10000;

/// Tests the rooms of worlds [from] to [to]. In two files, so that they run
/// side by side.
void testBuiltRooms({required int from, required int to}) {
  final balance = moreWorlds();
  final builder = RoomBuilder(balance, segments: testSegments(balance));

  for (var world = from; world <= to; world++) {
    test('$_rooms rooms of world $world are fair, and exactly as deep as they '
        'should be', () {
      var tries = 0;
      var failed = 0;
      var most = 0;
      for (var i = 0; i < _rooms; i++) {
        // Endless rooms differ only in speed, up to room 13.
        final kinds = world == 0 ? 13 : roomsPerWorld;
        final number = i % kinds + 1;
        final BuiltRoom built;
        try {
          built = builder.build(seed: i ~/ kinds, world: world, room: number);
        } on RoomBuildException {
          // The game would use its safe room.
          failed++;
          continue;
        }
        tries += built.tries;
        if (built.tries > most) most = built.tries;
        final room = built.room;
        final depth = world == 0
            ? balance.endlessSpeed(number) * balance.roomSeconds
            : balance.roomDepth(world);
        if (room.depth != depth) fail('$built is ${room.depth} m deep');
        final problems = checkRoom(room, balance);
        if (problems.isNotEmpty) fail('$built: $problems');
        final others = checkPurpose(room, balance);
        if (others.isNotEmpty) fail('$built: $others');
      }
      expect(tries / (_rooms - failed), lessThan(5), reason: 'at most $most');
      // The limit of docs/testing.md.
      expect(failed / _rooms, lessThan(0.01));
    });
  }
}
