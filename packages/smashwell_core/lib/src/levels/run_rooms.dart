import 'package:smashwell_core/src/levels/room_builder.dart';
import 'package:smashwell_core/src/sim/room_plan.dart';

/// All rooms of one run, from the first world to Endless and on without an end.
///
/// Give [planOf] to the simulation:
///
/// ```dart
/// final rooms = RunRooms(builder, seed: 7, onSafeRoom: log);
/// final sim = WellGameSim(
///   balance,
///   seed: rooms.seed,
///   glass: glass,
///   rooms: rooms.planOf,
/// );
/// ```
///
/// The same seed gives the same rooms, whenever they are built. To build one
/// can take many tries, too long for one frame on a slow phone. So call
/// [prepare] once in each frame, and before the run too: then the rooms are
/// ready long before the simulation asks for them.
class RunRooms {
  /// The run begins in room 1 of [firstWorld], which is 0 for Endless.
  ///
  /// `onSafeRoom` is told of each room that could not be built, so that the app
  /// can log it. The player then gets the safe room.
  RunRooms(
    this._builder, {
    required this.seed,
    int firstWorld = 1,
    this._onSafeRoom,
  }) : _start = _builder.firstRoomOf(firstWorld);

  final RoomBuilder _builder;

  /// The look of a world of Endless follows from this and the number of its
  /// room too, but that is not for the rules.
  final int seed;

  /// The place of the first room in a run through all worlds.
  final int _start;
  final void Function(BuiltRoom room)? _onSafeRoom;

  /// The room asked for last, or the first one before that.
  int _index = 0;

  /// Rooms from [_index] on that are ready, by their number in the run.
  final Map<int, RoomPlan> _ready = {};

  /// The room that [prepare] has begun, and its number in the run.
  RoomWork? _work;
  int _workIndex = 0;

  /// The room of the run with this number, from 0 on. If [prepare] has not
  /// finished it, all that is left to do is done now.
  ///
  /// Ask for them in order. Asking for the same one again is fine. Throws a
  /// [RoomBuildException] if it cannot be built and has no safe room.
  RoomPlan planOf(int index) {
    if (index != _index) {
      _index = index;
      _ready.removeWhere((ready, _) => ready < index);
    }
    while (true) {
      if (_ready[index] case final plan?) return plan;
      _tryOnce(index);
    }
  }

  /// Gets the rooms ready that will be asked for next. Makes at most one try to
  /// build one, and gives true once there is nothing left to do.
  ///
  /// These are the last one asked for and the one after it. The simulation asks
  /// for the first two at once, and then for one more as each room begins.
  ///
  /// Throws a [RoomBuildException] in the last try for a room that cannot be
  /// built and has no safe room, and again if it is called after that.
  bool prepare() {
    for (var index = _index; index < _index + _ahead; index++) {
      if (_ready.containsKey(index)) continue;
      _tryOnce(index);
      return false;
    }
    return true;
  }

  static const _ahead = 2;

  void _tryOnce(int index) {
    var work = _work;
    if (work == null || _workIndex != index) {
      final (world, room) = _builder.roomOfRun(_start + index);
      work = _work = _builder.begin(seed: seed, world: world, room: room);
      _workIndex = index;
    }
    final built = work.tryOnce();
    if (built == null) return;
    _work = null;
    if (built.isSafe) _onSafeRoom?.call(built);
    _ready[index] = built.room.toPlan();
  }
}
