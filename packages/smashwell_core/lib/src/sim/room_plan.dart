import 'package:smashwell_core/src/sim/fixed_step.dart';
import 'package:smashwell_core/src/sim/kinds.dart';

/// Where a pane is. Its [depth] is halfway through the glass, in metres from
/// the top of its room. The rest comes from the shard files and the seed.
class PanePlacement {
  /// For a gap pane use [PanePlacement.gap].
  const PanePlacement({required this.type, required this.depth})
    : gapX = 0,
      gapZ = 0;

  /// A gap pane, turned so that the middle of its opening is at ([gapX],
  /// [gapZ]). The distance from the axis must be that of the balance.
  const PanePlacement.gap({
    required this.depth,
    required this.gapX,
    required this.gapZ,
  }) : type = PaneType.gap;

  /// A pane that turns around its own middle, once in some beats. At the start
  /// of each turn, counted from the start of the run, the middle of its opening
  /// is at ([gapX], [gapZ]), as far from the axis as it gets. Half a turn later
  /// it is on the axis. The distance must be twice that of the balance.
  const PanePlacement.rotating({
    required this.depth,
    required this.gapX,
    required this.gapZ,
  }) : type = PaneType.rotating;

  final PaneType type;
  final double depth;

  /// Metres from the axis. 0 without an opening.
  final double gapX;
  final double gapZ;
}

/// A closed door, halfway through it at [depth], and the middle of the button
/// that opens it. Metres, as in [GemPlacement].
class DoorPlacement {
  const DoorPlacement({
    required this.depth,
    required this.buttonX,
    required this.buttonDepth,
    required this.buttonZ,
  });

  final double depth;
  final double buttonX;

  /// Above the door, in the same room.
  final double buttonDepth;
  final double buttonZ;
}

/// Rods that hang level around the shaft. Their middle is at [depth], in metres
/// from the top of the room.
class RodsPlacement {
  const RodsPlacement({required this.depth, required this.turn});

  final double depth;

  /// The direction of the first rod in radians, from +x towards +z. The others
  /// follow evenly.
  final double turn;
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

/// Where a power-up is, as in [GemPlacement].
class PowerUpPlacement {
  const PowerUpPlacement({
    required this.kind,
    required this.x,
    required this.depth,
    required this.z,
  });

  final PowerUpKind kind;
  final double x;
  final double depth;
  final double z;
}

/// One room of a run. Each of its lists may be in any order.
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
    this.powerUps = const [],
    this.doors = const [],
    this.rods = const [],
  });

  /// From 1 to the number of worlds in the balance, or 0 for Endless.
  final int world;

  /// Metres from the top of the room to the top of the next one, from 1 to
  /// 10,000.
  final double depth;

  /// Metres per second. The room must last from 1 second to 1 hour. That is a
  /// whole number of steps, so the real speed can differ slightly: by under
  /// 0.1% in a room of 30 seconds, and by under 1% in the shortest.
  final double speed;
  final List<PanePlacement> panes;
  final List<GemPlacement> gems;
  final List<PowerUpPlacement> powerUps;
  final List<DoorPlacement> doors;
  final List<RodsPlacement> rods;

  /// How long the camera takes to fall through it at normal speed.
  int get steps => stepsIn(depth / speed);

  /// Refuses a room that cannot be played in any well. The run also checks what
  /// depends on its balance and its glass.
  void check() {
    if (world < 0) {
      throw ArgumentError('room: world must be 0 or more, not $world');
    }
    // Written so that a value that is not a number fails too.
    if (!(depth >= _minDepth && depth <= _maxDepth)) {
      throw ArgumentError(
        'room: depth must be $_minDepth to $_maxDepth m, not $depth',
      );
    }
    if (!(speed > 0 && speed.isFinite)) {
      throw ArgumentError('room: speed must be above 0, not $speed');
    }
    final seconds = depth / speed;
    if (seconds > _maxSeconds || steps < _minSteps) {
      throw ArgumentError(
        'room: $depth m at $speed m/s lasts $seconds seconds, but it must be '
        '1 to $_maxSeconds',
      );
    }
    for (final (i, pane) in panes.indexed) {
      _checkDepth('pane $i', pane.depth);
    }
    for (final (i, gem) in gems.indexed) {
      _checkDepth('gem $i', gem.depth);
      _checkFinite('gem $i: x', gem.x);
      _checkFinite('gem $i: z', gem.z);
    }
    for (final (i, item) in powerUps.indexed) {
      _checkDepth('power-up $i', item.depth);
      _checkFinite('power-up $i: x', item.x);
      _checkFinite('power-up $i: z', item.z);
    }
    for (final (i, door) in doors.indexed) {
      _checkDepth('door $i', door.depth);
      _checkFinite('door $i: buttonX', door.buttonX);
      _checkFinite('door $i: buttonZ', door.buttonZ);
      if (!(door.buttonDepth > 0 && door.buttonDepth < door.depth)) {
        throw ArgumentError(
          'door $i: buttonDepth must be above 0 and below ${door.depth}, not '
          '${door.buttonDepth}',
        );
      }
    }
    for (final (i, item) in rods.indexed) {
      _checkDepth('rods $i', item.depth);
      _checkFinite('rods $i: turn', item.turn);
    }
  }

  void _checkDepth(String item, double place) {
    if (!(place > 0 && place < depth)) {
      throw ArgumentError(
        '$item: depth must be above 0 and below $depth, not $place',
      );
    }
  }

  void _checkFinite(String field, double value) {
    if (!value.isFinite) {
      throw ArgumentError('$field must be a finite number, not $value');
    }
  }
}

/// Limits far outside any real room. They keep the number of rooms ahead small
/// and the arithmetic exact.
const _minDepth = 1.0;
const _maxDepth = 10000.0;
const int _minSteps = stepsPerSecond;
const _maxSeconds = 3600;

/// Gives the rooms of a run, counted from 0. They are asked for in order, some
/// time before the camera gets there. There is always a next one.
///
/// Each is asked for once. Only if this throws, or the room is refused, does
/// the next step ask for the same one again. That error comes out of the step,
/// in which then nothing has moved.
typedef RoomSource = RoomPlan Function(int index);
