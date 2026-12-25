// Every event is const with final fields, so equality is safe. The names are
// only for logs and test failures.
// ignore_for_file: avoid_equals_and_hash_code_on_mutable_classes
// ignore_for_file: no_runtimetype_tostring

import 'package:smashwell_core/src/sim/kinds.dart';

/// Something that happened in a step. Events with the same data are equal, so
/// two runs can be compared.
///
/// Positions are metres: `x` and `z` from the middle of the shaft, `depth`
/// from the top of the well.
///
/// The pane, door, rods, gem or power-up an event names can be looked up by its
/// ID in the game state until the next step.
sealed class GameEvent {
  const GameEvent();

  List<Object?> get _data;

  @override
  bool operator ==(Object other) =>
      other is GameEvent &&
      other.runtimeType == runtimeType &&
      _sameList(_data, other._data);

  @override
  int get hashCode => Object.hash(
    runtimeType,
    Object.hashAll([
      for (final value in _data)
        if (value is List) Object.hashAll(value) else value,
    ]),
  );

  @override
  String toString() => '$runtimeType$_data';
}

bool _sameList(List<Object?> a, List<Object?> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    final (left, right) = (a[i], b[i]);
    final same = left is List<Object?> && right is List<Object?>
        ? _sameList(left, right)
        : left == right;
    if (!same) return false;
  }
  return true;
}

/// One throw, of one or more balls. It is one sound.
final class BallThrown extends GameEvent {
  const BallThrown({
    required this.ballsInThrow,
    required this.cost,
    required this.ballsLeft,
  });

  final int ballsInThrow;

  /// 0 while Rain is active.
  final int cost;
  final int ballsLeft;

  @override
  List<Object?> get _data => [ballsInThrow, cost, ballsLeft];
}

/// A ball hit glass while Burst was active. It is gone, and right after this
/// comes a [PaneBroken] for everything that it cleared: first what the ball
/// hit, then other panes and then buttons of doors, each in the order in which
/// the state lists them. The rest of a linked group comes right after the first
/// of it. A Heart pane that holds sends a [PaneCracked] instead.
final class BallExploded extends GameEvent {
  const BallExploded({required this.x, required this.depth, required this.z});

  /// Where the ball touched the glass.
  final double x;
  final double depth;
  final double z;

  @override
  List<Object?> get _data => [x, depth, z];
}

/// Something was hit but holds: thick glass or a Heart pane cracks, or rods
/// swing aside. No shard is released.
final class PaneCracked extends GameEvent {
  const PaneCracked({
    required this.paneId,
    required PaneType this.type,
    required this.hitsLeft,
    required this.x,
    required this.depth,
    required this.z,
  });

  /// Rods were knocked aside. [paneId] is their ID.
  const PaneCracked.rods({
    required this.paneId,
    required this.hitsLeft,
    required this.x,
    required this.depth,
    required this.z,
  }) : type = null;

  /// The ID of the pane or the rods.
  final int paneId;

  /// Null for rods.
  final PaneType? type;

  ObstacleType get obstacle => type?.obstacle ?? ObstacleType.rods;

  /// Hits still needed to break it.
  final int hitsLeft;
  final double x;
  final double depth;
  final double z;

  @override
  List<Object?> get _data => [paneId, type ?? obstacle, hitsLeft, x, depth, z];
}

/// Something broke: shards of a pane came loose, rods broke, or the button of a
/// door broke. A pane can break more than once, each time losing more. All else
/// breaks as a whole, and so do linked panes: one event for each, first the one
/// that was hit. All of them have the [cause], [x] and [z] of that hit.
final class PaneBroken extends GameEvent {
  const PaneBroken({
    required this.paneId,
    required PaneType this.type,
    required this.cause,
    required this.releasedShards,
    required this.x,
    required this.depth,
    required this.z,
  }) : _other = null;

  /// The door [paneId] begins to open, because a ball broke its glass button at
  /// ([x], [depth], [z]), or because the camera burst through it there.
  const PaneBroken.door({
    required this.paneId,
    required this.cause,
    required this.x,
    required this.depth,
    required this.z,
  }) : type = null,
       releasedShards = const [],
       _other = ObstacleType.door;

  /// All the rods [paneId] are gone.
  const PaneBroken.rods({
    required this.paneId,
    required this.cause,
    required this.x,
    required this.depth,
    required this.z,
  }) : type = null,
       releasedShards = const [],
       _other = ObstacleType.rods;

  /// The ID of the pane, the door or the rods.
  final int paneId;

  /// Null for a door or rods.
  final PaneType? type;
  final ObstacleType? _other;

  ObstacleType get obstacle => _other ?? type!.obstacle;

  /// A crash also releases every remaining shard, right after its [Crashed].
  /// Glass that the camera meets just after a crash shatters in the same way,
  /// but without a [Crashed], because it costs nothing.
  final BreakCause cause;

  /// Only the shards released now, by their ID in the shard file. Empty for a
  /// door or rods.
  final List<int> releasedShards;

  /// The hit point. For what an explosion cleared at a distance, a pane has the
  /// [x] and [z] of the explosion and its own [depth], also if it has no glass
  /// there. The button of a door always has its own middle.
  final double x;
  final double depth;
  final double z;

  @override
  List<Object?> get _data => [
    paneId,
    type ?? _other,
    cause,
    releasedShards,
    x,
    depth,
    z,
  ];
}

final class GemBroken extends GameEvent {
  const GemBroken({
    required this.gemId,
    required this.kind,
    required this.ballsGained,
    required this.ballsLeft,
    required this.streak,
    required this.x,
    required this.depth,
    required this.z,
  });

  final int gemId;
  final GemKind kind;
  final int ballsGained;
  final int ballsLeft;

  /// The streak with this gem counted.
  final int streak;
  final double x;
  final double depth;
  final double z;

  @override
  List<Object?> get _data => [
    gemId,
    kind,
    ballsGained,
    ballsLeft,
    streak,
    x,
    depth,
    z,
  ];
}

/// A gem left the view unbroken. The streak is now 0.
final class GemMissed extends GameEvent {
  const GemMissed({required this.gemId, required this.kind});

  final int gemId;
  final GemKind kind;

  @override
  List<Object?> get _data => [gemId, kind];
}

/// Sent when the level goes up, and when it falls back to 0.
final class StreakLevelChanged extends GameEvent {
  const StreakLevelChanged({required this.level, required this.ballsPerThrow});

  /// 0 without a bonus.
  final int level;
  final int ballsPerThrow;

  @override
  List<Object?> get _data => [level, ballsPerThrow];
}

/// The camera hit glass, a closed door or rods. The streak is now 0.
final class Crashed extends GameEvent {
  const Crashed({
    required this.paneId,
    required PaneType this.type,
    required this.ballsLost,
    required this.ballsLeft,
  }) : _other = null;

  const Crashed.door({
    required this.paneId,
    required this.ballsLost,
    required this.ballsLeft,
  }) : type = null,
       _other = ObstacleType.door;

  const Crashed.rods({
    required this.paneId,
    required this.ballsLost,
    required this.ballsLeft,
  }) : type = null,
       _other = ObstacleType.rods;

  /// The ID of the pane, the door or the rods.
  final int paneId;

  /// Null for a door or rods.
  final PaneType? type;
  final ObstacleType? _other;

  ObstacleType get obstacle => _other ?? type!.obstacle;

  /// Less than the full cost when the count was already low.
  final int ballsLost;
  final int ballsLeft;

  @override
  List<Object?> get _data => [paneId, type ?? _other, ballsLost, ballsLeft];
}

/// A power-up was hit and is now held, in place of any other.
final class PowerUpCollected extends GameEvent {
  const PowerUpCollected({
    required this.powerUpId,
    required this.kind,
    required this.x,
    required this.depth,
    required this.z,
  });

  final int powerUpId;
  final PowerUpKind kind;
  final double x;
  final double depth;
  final double z;

  @override
  List<Object?> get _data => [powerUpId, kind, x, depth, z];
}

final class PowerUpUsed extends GameEvent {
  const PowerUpUsed({required this.kind});

  final PowerUpKind kind;

  @override
  List<Object?> get _data => [kind];
}

/// Its time is up, or another was used. Not sent when the run ends first.
final class PowerUpEnded extends GameEvent {
  const PowerUpEnded({required this.kind});

  final PowerUpKind kind;

  @override
  List<Object?> get _data => [kind];
}

/// Sent for every room, and in the first step for the first one.
final class RoomEntered extends GameEvent {
  const RoomEntered({required this.world, required this.room});

  /// From 1, or 0 for Endless.
  final int world;

  /// Counts from 1 in each world.
  final int room;

  @override
  List<Object?> get _data => [world, room];
}

/// Sent just before the [RoomEntered] of a world's first room.
final class WorldEntered extends GameEvent {
  const WorldEntered({required this.world});

  /// From 1, or 0 for Endless.
  final int world;

  @override
  List<Object?> get _data => [world];
}

/// The camera passed the whole room. Sent in the step that reaches the next
/// one, just before the [WorldEntered] or [RoomEntered] of that one.
///
/// What an event before this one did belongs to this room, and everything
/// after it to the next. So a crash or a gem in this step counts in the next
/// room, and so does a gem hit later by a ball that was in the air.
///
/// The room in which a run ends was not passed and has none. [RunEnded] names
/// that room.
final class RoomEnded extends GameEvent {
  const RoomEnded({
    required this.world,
    required this.room,
    required this.ballsAtStart,
    required this.ballsAtEnd,
  });

  /// From 1, or 0 for Endless.
  final int world;

  /// Counts from 1 in each world.
  final int room;

  /// The same as at the end of the room before.
  final int ballsAtStart;

  /// Balls in the air are not counted.
  final int ballsAtEnd;

  @override
  List<Object?> get _data => [world, room, ballsAtStart, ballsAtEnd];
}

/// No balls are left. Always the last event of its step. The state says why in
/// `endReason`.
final class RunEnded extends GameEvent {
  const RunEnded({
    required this.depth,
    required this.world,
    required this.room,
    required this.steps,
  });

  /// The score, in metres.
  final double depth;
  final int world;
  final int room;

  /// How long the run lasted, in steps of 1/60 s.
  final int steps;

  @override
  List<Object?> get _data => [depth, world, room, steps];
}
