import 'package:smashwell_core/src/sim/fixed_step.dart';
import 'package:smashwell_core/src/sim/kinds.dart';

/// Where a pane is. Its [depth] is halfway through the glass, in metres from
/// the top of its room. The rest comes from the shard files and the seed.
class PanePlacement {
  const PanePlacement({required this.type, required this.depth});

  final PaneType type;
  final double depth;
}

/// Where a gem is. Its [depth] is in metres from the top of its room, and its
/// size comes from the balance.
class GemPlacement {
  const GemPlacement({
    required this.kind,
    required this.x,
    required this.depth,
    required this.z,
  });

  final GemKind kind;
  final double x;
  final double depth;
  final double z;
}

/// One room of a run. [panes] and [gems] may be in any order.
///
/// [world] says only how the room looks and what it is called. The fall speed
/// is given apart from it, so a room can look like one world and be as fast as
/// another, and Endless can speed up without changing its world.
class RoomPlan {
  const RoomPlan({
    required this.world,
    required this.depth,
    required this.speed,
    this.panes = const [],
    this.gems = const [],
  });

  /// 1 to 12, or 0 for Endless.
  final int world;

  /// Metres from the top of the room to the top of the next one.
  final double depth;

  /// Metres per second. A room lasts a whole number of steps, so the real speed
  /// can differ very slightly.
  final double speed;
  final List<PanePlacement> panes;
  final List<GemPlacement> gems;

  /// How long the camera takes to fall through it.
  int get steps {
    final steps = stepsIn(depth / speed);
    return steps < 1 ? 1 : steps;
  }

  /// Refuses a room that cannot be played.
  void check() {
    if (world < 0 || world > worldCount) {
      throw ArgumentError('A room has world $world');
    }
    if (!depth.isFinite || depth <= 0 || !speed.isFinite || speed <= 0) {
      throw ArgumentError('A room has depth $depth and speed $speed');
    }
    for (final pane in panes) {
      _checkPlace('pane', pane.depth);
    }
    for (final gem in gems) {
      _checkPlace('gem', gem.depth);
    }
  }

  void _checkPlace(String name, double place) {
    if (!(place > 0 && place < depth)) {
      throw ArgumentError('A $name is at $place m in a room of $depth m');
    }
  }
}

/// Gives the rooms of a run, counted from 0. Every room is asked for once, in
/// order, some time before the camera gets there. There is always a next one.
typedef RoomSource = RoomPlan Function(int index);
