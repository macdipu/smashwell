import 'package:smashwell/render/open_world/endless_world.dart';
import 'package:smashwell/render/open_world/open_colours.dart';
import 'package:smashwell_core/smashwell_core.dart';

/// A room by its world and its number there. World 0 is Endless.
typedef RoomPlace = ({int world, int room});

extension RoomPlaceLook on RoomPlace {
  RoomLight get light =>
      world == 0 ? RoomLight.ofEndless(room) : RoomLight.of(room);

  /// The world as it is drawn, in the run with this [seed]. Each room of
  /// Endless is one of its own: see [EndlessWorld.id].
  int idIn(int seed) => world == 0 ? EndlessWorld.idOf(seed, room) : world;
}

/// Which room lies at which depth, as far as the camera sees.
///
/// The state holds only the room that the camera is in. The rooms before and
/// after it follow from the order of the game: six in each world, then the next
/// world, and Endless after the last.
class Route {
  Route(this._worlds);

  /// How many worlds there are before Endless.
  final int _worlds;

  /// The seed of the run, from which the worlds of Endless follow.
  int seed = 0;

  RoomPlace here = (world: 1, room: 1);

  /// Null in the first room of a run.
  RoomPlace? before;
  RoomPlace after = (world: 1, room: 2);
  double _start = 0;
  double _end = 0;

  void follow(GameState state) {
    if (here.world != state.world ||
        here.room != state.room ||
        _start != state.roomStartDepth) {
      here = (world: state.world, room: state.room);
      after = _after(here);
      before = state.roomStartDepth > 0 ? _before(here) : null;
    }
    _start = state.roomStartDepth;
    _end = state.roomEndDepth;
  }

  /// The room at [depth], if that is no further than one room away.
  RoomPlace at(double depth) =>
      depth >= _end ? after : (depth < _start ? before ?? here : here);

  /// The same as [RoomPlaceLook.idIn], for the room at [depth].
  int idAt(double depth) => at(depth).idIn(seed);

  RoomPlace _after(RoomPlace room) => switch (room) {
    // More rooms than a world has: this run stays in one world.
    (:final world, room: final number)
        when world == 0 || number != roomsPerWorld =>
      (world: world, room: number + 1),
    (:final world, room: _) => nextWorldAfter(world),
  };

  /// The first room of the world after the designed one with this number.
  RoomPlace nextWorldAfter(int world) =>
      (world: world < _worlds ? world + 1 : 0, room: 1);

  RoomPlace? _before(RoomPlace room) => switch (room) {
    (:final world, room: 1) => switch (world) {
      0 => (world: _worlds, room: roomsPerWorld),
      1 => null,
      _ => (world: world - 1, room: roomsPerWorld),
    },
    (:final world, room: final number) => (world: world, room: number - 1),
  };
}
