import 'package:smashwell_core/smashwell_core.dart';

/// Where the world of a run begins and ends.
typedef WorldSpan = ({int world, double start, double end});

/// How the depths of a run are divided into worlds.
abstract final class WorldSpans {
  static const roomsInWorld = 6;

  /// The world that the camera is in. The rooms of Endless, world 0, have no
  /// world in common, so each is one of its own.
  static WorldSpan of(GameState state) {
    final (start, end) = (state.roomStartDepth, state.roomEndDepth);
    if (state.world == 0) return (world: 0, start: start, end: end);
    final room = (state.room - 1) % roomsInWorld;
    final length = end - start;
    return (
      world: state.world,
      start: start - room * length,
      end: start + (roomsInWorld - room) * length,
    );
  }

  /// The number of the world below, or null in Endless, where nothing tells it.
  /// If the run [repeats] its world, that is the same one again.
  static int? after(GameState state, {required bool repeats}) {
    if (state.world == 0) return null;
    return repeats || state.world == worldCount ? state.world : state.world + 1;
  }

  /// The number of the world above, or null at the beginning of a run.
  static int? before(WorldSpan here, {required bool repeats}) {
    if (here.world == 0 || here.start <= 0) return null;
    return repeats || here.world == 1 ? here.world : here.world - 1;
  }
}
