import 'package:smashwell_core/src/levels/segment.dart';
import 'package:smashwell_core/src/sim/kinds.dart';
import 'package:smashwell_core/src/sim/room_plan.dart';

/// A room put together from segments, before the rules play it.
class LevelRoom {
  /// Only a room of Endless, world 0, has no [purpose].
  LevelRoom({
    required this.world,
    required this.purpose,
    required this.speed,
    required Iterable<Segment> segments,
  }) : segments = List.unmodifiable(segments) {
    if (world < 0) {
      throw ArgumentError('room: world must be 0 or more, not $world');
    }
    if ((purpose == null) != (world == 0)) {
      throw ArgumentError('room: world $world cannot have purpose $purpose');
    }
    if (!(speed > 0 && speed.isFinite)) {
      throw ArgumentError('room: speed must be above 0, not $speed');
    }
  }

  final int world;
  final RoomPurpose? purpose;

  /// Metres per second.
  final double speed;

  /// From top to bottom, with spacers.
  final List<Segment> segments;

  /// Metres.
  double get depth =>
      segments.fold(0, (depth, segment) => depth + segment.depth);

  /// Every item with its depth in metres from the top of the room.
  Iterable<(double, SegmentItem)> get items sync* {
    var top = 0.0;
    for (final segment in segments) {
      for (final item in segment.items) {
        yield (top + item.y, item);
      }
      top += segment.depth;
    }
  }

  /// This room for the simulation. Throws an [UnsupportedError] for anything
  /// that has no rules there yet.
  RoomPlan toPlan() {
    final panes = <PanePlacement>[];
    final gems = <GemPlacement>[];
    final powerUps = <PowerUpPlacement>[];
    final doors = <DoorPlacement>[];
    final rods = <RodsPlacement>[];
    for (final (depth, item) in items) {
      Never refuse(String what) => throw UnsupportedError(
        'world $world, $what at ${depth.toStringAsFixed(1)} m: the simulation '
        'has no rules for it yet',
      );
      switch (item) {
        case ObstacleItem(type: ObstacleType.flatPane):
          panes.add(PanePlacement(type: PaneType.flat, depth: depth));
        case ObstacleItem(type: ObstacleType.thickPane):
          panes.add(PanePlacement(type: PaneType.thick, depth: depth));
        case GapPaneItem(type: ObstacleType.gapPane, :final gapX, :final gapZ):
          panes.add(PanePlacement.gap(depth: depth, gapX: gapX, gapZ: gapZ));
        case GapPaneItem(
          type: ObstacleType.rotatingPane,
          :final gapX,
          :final gapZ,
        ):
          panes.add(
            PanePlacement.rotating(depth: depth, gapX: gapX, gapZ: gapZ),
          );
        case DoorItem(:final y, :final buttonX, :final buttonY, :final buttonZ):
          doors.add(
            DoorPlacement(
              depth: depth,
              buttonX: buttonX,
              buttonDepth: depth - y + buttonY,
              buttonZ: buttonZ,
            ),
          );
        case RodsItem(:final turn):
          rods.add(RodsPlacement(depth: depth, turn: turn));
        case ObstacleItem(:final type):
          refuse(type.name);
        case GemItem(:final kind, :final x, :final z):
          gems.add(GemPlacement(kind: kind, x: x, depth: depth, z: z));
        case PowerUpItem(kind: PowerUpKind.feather, :final x, :final z):
          powerUps.add(
            PowerUpPlacement(
              kind: PowerUpKind.feather,
              x: x,
              depth: depth,
              z: z,
            ),
          );
        case PowerUpItem(:final kind):
          refuse(kind.name);
      }
    }
    return RoomPlan(
      world: world,
      depth: depth,
      speed: speed,
      panes: panes,
      gems: gems,
      powerUps: powerUps,
      doors: doors,
      rods: rods,
    );
  }
}
