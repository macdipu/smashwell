import 'dart:math' as math;

import 'package:smashwell_core/smashwell_core.dart';
import 'package:test/test.dart';

/// What the renderer draws a limited number of.
enum Drawn {
  /// Each of a linked group counts.
  panes(16),
  rods(8),
  doors(4),
  irises(12),
  linkedGroups(12);

  Drawn(this.limit);

  /// The most that the renderer can show within [InView.metres].
  final int limit;
}

/// Counts what is close together in the rooms of a run, also where one room
/// ends and the next begins.
class InView {
  /// How far the renderer draws.
  static const metres = 64.0;

  final Map<Drawn, List<double>> _depths = {
    for (final thing in Drawn.values) thing: [],
  };

  /// The most of each within [metres] so far.
  final Map<Drawn, int> most = {for (final thing in Drawn.values) thing: 0};

  void startRun() {
    for (final depths in _depths.values) {
      depths.clear();
    }
  }

  /// Adds a room that begins [top] metres down. The rooms come in order.
  void add(LevelRoom room, double top) {
    // What is further up can no longer be in view with this room.
    for (final depths in _depths.values) {
      depths.removeWhere((depth) => depth < top - metres);
    }
    void put(Drawn thing, double depth) => _depths[thing]!.add(top + depth);
    for (final (depth, item) in room.items) {
      switch (item) {
        case DoorItem():
          put(Drawn.doors, depth);
        case RodsItem():
          put(Drawn.rods, depth);
        case LinkedPanesItem(:final count, :final gap):
          put(Drawn.linkedGroups, depth);
          for (var i = 0; i < count; i++) {
            put(Drawn.panes, depth + i * gap);
          }
        case ObstacleItem(:final type) when type != ObstacleType.windZone:
          put(Drawn.panes, depth);
          if (type == ObstacleType.irisPane) put(Drawn.irises, depth);
        case _:
          break;
      }
    }
    for (final MapEntry(key: thing, value: depths) in _depths.entries) {
      most[thing] = math.max(most[thing]!, _closest(depths));
    }
  }

  /// [panes] is another limit for these.
  void expectWithinLimits({int? panes}) {
    for (final MapEntry(key: thing, value: count) in most.entries) {
      final limit = thing == Drawn.panes ? panes ?? thing.limit : thing.limit;
      expect(count, lessThanOrEqualTo(limit), reason: thing.name);
    }
  }

  static int _closest(List<double> depths) {
    depths.sort();
    var most = 0;
    var first = 0;
    for (final (i, depth) in depths.indexed) {
      while (depth - depths[first] > metres) {
        first++;
      }
      most = math.max(most, i - first + 1);
    }
    return most;
  }
}
