import 'package:smashwell_core/src/levels/segment.dart';
import 'package:smashwell_core/src/sim/kinds.dart';

/// A room put together from segments, before the rules play it.
class LevelRoom {
  /// Only a room of Endless, world 0, has no [purpose].
  LevelRoom({
    required this.world,
    required this.purpose,
    required this.speed,
    required Iterable<Segment> segments,
  }) : segments = List.unmodifiable(segments) {
    if (world < 0 || world > worldCount) {
      throw ArgumentError('room: world must be 0 to $worldCount, not $world');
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
}
