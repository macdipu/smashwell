import 'package:flutter_test/flutter_test.dart';
import 'package:smashwell/render/open_world/route.dart';

import '../well/fake_sim.dart';

void main() {
  FakeState at(int world, int room, {double start = 100}) => FakeState()
    ..world = world
    ..room = room
    ..roomStartDepth = start
    ..roomEndDepth = start + 50;

  test('rooms before and after follow from the order of the game', () {
    for (final (world, room, before, after) in [
      (2, 3, (world: 2, room: 2), (world: 2, room: 4)),
      (2, 1, (world: 1, room: 6), (world: 2, room: 2)),
      (2, 6, (world: 2, room: 5), (world: 3, room: 1)),
      (24, 6, (world: 24, room: 5), (world: 0, room: 1)),
      (0, 1, (world: 24, room: 6), (world: 0, room: 2)),
      (0, 6, (world: 0, room: 5), (world: 0, room: 7)),
      // The rooms of the app until it uses the room builder.
      (1, 7, (world: 1, room: 6), (world: 1, room: 8)),
    ]) {
      final route = Route(24)..follow(at(world, room));
      expect(route.before, before, reason: '$world, $room');
      expect(route.after, after, reason: '$world, $room');
      expect(route.at(99), before);
      expect(route.at(100), (world: world, room: room));
      expect(route.at(149.9), (world: world, room: room));
      expect(route.at(150), after);
    }
  });

  test('nothing is before the first room of a run, whatever it is', () {
    final route = Route(24)..follow(at(5, 1, start: 0));
    expect(route.before, isNull);
    expect(route.at(-1), (world: 5, room: 1));
    route.follow(at(5, 2, start: 50));
    expect(route.before, (world: 5, room: 1));
    // A new run at the same room.
    route.follow(at(5, 2, start: 0));
    expect(route.before, isNull);
  });
}
