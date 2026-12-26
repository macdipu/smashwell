import 'dart:math' as math;

import 'package:smashwell_core/src/balance/balance.dart';
import 'package:smashwell_core/src/balance/level_balance.dart';
import 'package:smashwell_core/src/levels/level_room.dart';
import 'package:smashwell_core/src/levels/segment.dart';
import 'package:smashwell_core/src/sim/kinds.dart';

/// Everything that keeps a room from doing what its place in the world asks
/// for: see "The six rooms" and "Building a room" in `docs/levels.md`. An
/// empty list means that it fits. Whether it is fair is for `checkRoom`.
List<String> checkPurpose(LevelRoom room, Balance balance) =>
    RoomRecipe(room.world, room.purpose, balance).problemsOf(room);

/// How much of something a room has.
class RoomGoal {
  const RoomGoal(
    this.what,
    this._amountIn, {
    this.least = 0,
    this.most,
    this.lateShare = 0.5,
  });

  final String what;
  final int Function(SegmentItem item) _amountIn;
  final int least;

  /// Null for any amount.
  final int? most;

  /// The share of it that should be in the lower half of the room. Half is an
  /// even spread. Anything else grows or shrinks evenly on the way down.
  final double lateShare;

  /// The share that should be there when [done] of the room is.
  double shareAt(double done) => done - (4 * lateShare - 2) * done * (1 - done);

  int amountIn(Segment segment) =>
      segment.items.fold(0, (sum, item) => sum + _amountIn(item));
}

/// What the rooms of a world with one purpose are made of.
class RoomRecipe {
  RoomRecipe(this.world, RoomPurpose? purpose, this._balance)
    : isMeet = purpose == RoomPurpose.meet,
      isPush = purpose == RoomPurpose.push,
      hasHeart =
          purpose == RoomPurpose.test &&
          _balance.levels.firstWorld(ObstacleType.heartPane) == world,
      hasEndStar =
          purpose == RoomPurpose.test &&
          _balance.levels.budget(world).gems(GemKind.star) > 0 {
    _addBudget(purpose);
    if (isMeet && shown.isNotEmpty && _hasOlderTypes) {
      goals.add(
        RoomGoal(
          'shown obstacles',
          (item) => item is ObstacleItem && shown.contains(item.type) ? 1 : 0,
          // The first of each type, and then the repeats. For a mix, only the
          // budget says how many there can be, as thick panes may be in it.
          least: shown.length + _levels.leastNewRepeats,
          most: _levels.hasMix(world)
              ? null
              : shown.length + _levels.mostNewRepeats,
        ),
      );
    }
    if (purpose == RoomPurpose.practise) _addPractised();
    if (purpose == RoomPurpose.mix) {
      for (final type in shown) {
        goals.add(_countOf(type, least: 1));
      }
    }
    goals.add(
      _countOf(
        ObstacleType.heartPane,
        least: hasHeart ? 1 : 0,
        most: hasHeart ? 1 : 0,
      ),
    );
  }

  /// 0 for Endless.
  final int world;
  final Balance _balance;
  final bool isMeet;

  /// Whether the panes come closer together on the way down.
  final bool isPush;

  /// Whether the room ends with the Heart pane, after a star gem.
  final bool hasHeart;

  /// Whether a star gem is near the end.
  final bool hasEndStar;
  final List<RoomGoal> goals = [];

  LevelBalance get _levels => _balance.levels;

  /// What the first room shows, one by one.
  late final Set<ObstacleType> shown = _levels.shownIn(world);

  /// The world by which segments are chosen: Endless counts as the last one.
  int get segmentWorld => world == 0 ? _balance.worldCount : world;

  /// In the first world all obstacles are new, so there is nothing to put
  /// between them.
  bool get _hasOlderTypes =>
      ObstacleType.values.any((type) => _levels.firstWorld(type) < world);

  /// As rule R7 counts them.
  static bool _isPane(SegmentItem item) =>
      item is ObstacleItem &&
      item.type != ObstacleType.windZone &&
      item.type != ObstacleType.heartPane;

  static RoomGoal _countOf(
    ObstacleType type, {
    int least = 0,
    int? most,
    double lateShare = 0.5,
  }) => RoomGoal(
    type.name,
    (item) => item is ObstacleItem && item.type == type ? 1 : 0,
    least: least,
    most: most,
    lateShare: lateShare,
  );

  /// Rule R7, and which room has the most panes.
  void _addBudget(RoomPurpose? purpose) {
    final budget = _levels.budget(world);
    final isCalm = purpose == RoomPurpose.calm;
    final paneShare = isCalm ? _levels.calmPaneFactor : 1.0;
    final gemShare = isCalm ? _levels.calmGemValueFactor : 1.0;
    final tolerance = _levels.paneTolerance;
    final panes = budget.panes * paneShare;
    final thick = budget.thickPanes * paneShare;
    final lateShare = isPush ? _levels.pushLateShare : 0.5;
    goals
      ..add(
        RoomGoal(
          'panes',
          (item) => _isPane(item) ? 1 : 0,
          lateShare: lateShare,
          // Only the last room is above the budget, so it is the densest.
          least: purpose == RoomPurpose.test
              ? budget.panes + math.min(1, tolerance)
              : _leastWhole(panes - tolerance),
          most: switch (purpose) {
            RoomPurpose.meet ||
            RoomPurpose.practise ||
            RoomPurpose.mix ||
            RoomPurpose.push => budget.panes,
            _ => _mostWhole(panes + tolerance),
          },
        ),
      )
      ..add(
        _countOf(
          ObstacleType.thickPane,
          least: _leastWhole(thick - tolerance),
          most: _mostWhole(thick + tolerance),
          lateShare: lateShare,
        ),
      );

    // Where the panes come closer together, there is less space for gems.
    var value = 0.0;
    for (final kind in GemKind.values) {
      final count = budget.gems(kind);
      final balls = _balance.gemBalls(kind);
      final heartGems = hasHeart && kind == GemKind.star ? 1 : 0;
      value += (count * gemShare + heartGems) * balls;
      goals.add(
        RoomGoal(
          '${kind.name} gems',
          (item) => item is GemItem && item.kind == kind ? 1 : 0,
          lateShare: 1 - lateShare,
          // As many more as the tolerance of the value allows. A kind that the
          // world does not have yet stays away.
          most: count == 0
              ? heartGems
              : _leastWhole(count * gemShare) +
                    _levels.gemValueTolerance ~/ balls +
                    heartGems,
        ),
      );
    }
    goals.add(
      RoomGoal(
        'balls in gems',
        (item) => item is GemItem ? _balance.gemBalls(item.kind) : 0,
        lateShare: 1 - lateShare,
        least: _leastWhole(value - _levels.gemValueTolerance),
        most: _mostWhole(value + _levels.gemValueTolerance),
      ),
    );
  }

  /// The second room has everything new in this and the last worlds, or the
  /// featured mix. Else it has only flat glass, and thick glass, which the
  /// budget asks for. The world of the Heart pane is a mix of everything.
  void _addPractised() {
    final hasMix = _levels.hasMix(world);
    final hasAll = _levels.firstWorld(ObstacleType.heartPane) == world;
    for (final type in ObstacleType.values) {
      if (type == ObstacleType.heartPane) continue;
      final age = world - _levels.firstWorld(type);
      if (hasMix
          ? shown.contains(type)
          : age >= 0 && age <= _levels.mixedWorlds) {
        goals.add(_countOf(type, least: 1));
      } else if (!hasAll &&
          type != ObstacleType.flatPane &&
          type != ObstacleType.thickPane) {
        goals.add(_countOf(type, most: 0));
      }
    }
  }

  /// The [shown] types that are there after more [obstacles], from top to
  /// bottom, if [seen] were there before. Null if another obstacle, or one of
  /// them again, comes before all have been there.
  Set<ObstacleType>? showMore(
    Set<ObstacleType> seen,
    Iterable<ObstacleType> obstacles,
  ) {
    final now = {...seen};
    for (final type in obstacles) {
      if (now.length == shown.length) break;
      if (!shown.contains(type) || !now.add(type)) return null;
    }
    return now;
  }

  /// Whether a room that needs a certain end can end with [segment].
  bool canEnd(Segment segment) {
    double? star;
    var last = 0.0;
    double? heart;
    for (final item in segment.items) {
      last = math.max(last, item.y);
      if (item is GemItem && item.kind == GemKind.star) {
        star = math.max(star ?? 0, item.y);
      } else if (item is ObstacleItem && item.type == ObstacleType.heartPane) {
        heart = item.y;
      }
    }
    if (star == null) return false;
    return !hasHeart || (heart != null && star < heart && heart == last);
  }

  /// Whether a door at [depth] in a room is far enough from its start. The last
  /// door of the room before can be at its very end, so then the two are far
  /// enough apart, whatever that room is.
  bool isDoorLateEnough(double depth, double speed) =>
      depth / speed >= _levels.doorGapSeconds - _rounding;

  List<String> problemsOf(LevelRoom room) {
    final problems = <String>[];
    final used = <String, int>{};
    for (final segment in room.segments) {
      if (segment.isSpacer) continue;
      used[segment.id] = (used[segment.id] ?? 0) + 1;
      if (used[segment.id] == segment.maxPerRoom + 1) {
        problems.add('${segment.id} comes more than ${segment.maxPerRoom}x');
      }
      if (used[segment.id] == 1 && !segment.isIn(segmentWorld)) {
        problems.add(
          segment.minWorld > segmentWorld
              ? '${segment.id} is only for world ${segment.minWorld} on'
              : '${segment.id} is only for worlds up to ${segment.maxWorld}',
        );
      }
    }
    for (final goal in goals) {
      final amount = room.segments.fold(
        0,
        (sum, segment) => sum + goal.amountIn(segment),
      );
      final most = goal.most;
      if (amount < goal.least || (most != null && amount > most)) {
        problems.add(
          '${goal.what}: $amount, not ${goal.least} to ${most ?? 'any'}',
        );
      }
    }
    final items = room.items.toList()..sort((a, b) => a.$1.compareTo(b.$1));
    for (final (depth, item) in items) {
      if (item is DoorItem && !isDoorLateEnough(depth, room.speed)) {
        problems.add(
          'door at ${depth.toStringAsFixed(1)} m: must be '
          '${_levels.doorGapSeconds} s or more from the start of the room',
        );
      }
    }
    if (isMeet) {
      final seen = showMore(const {}, [
        for (final (_, item) in items)
          if (item is ObstacleItem) item.type,
      ]);
      if (seen?.length != shown.length) {
        problems.add(
          'does not begin with ${shown.map((type) => type.name).join(', ')}, '
          'one by one',
        );
      }
    }
    if (isPush) {
      final panes = items.where((entry) => _isPane(entry.$2));
      final half = (_levels.startSeconds * room.speed + room.depth) / 2;
      final late = panes.where((entry) => entry.$1 > half).length;
      if (late < _levels.leastPushLateShare * panes.length - _rounding) {
        problems.add(
          'only $late of ${panes.length} panes are in the lower half',
        );
      }
    }
    if (hasEndStar) {
      final from = room.depth - _levels.endStarSeconds * room.speed;
      if (!items.any(
        (entry) =>
            entry.$1 >= from - _rounding &&
            entry.$2 is GemItem &&
            (entry.$2 as GemItem).kind == GemKind.star,
      )) {
        problems.add('no star gem in the last ${_levels.endStarSeconds} s');
      }
    }
    if (hasHeart) {
      final end = room.segments.lastWhere(
        (segment) => !segment.isSpacer,
        orElse: () => const Segment.spacer(1),
      );
      if (!canEnd(end)) {
        problems.add('the end is not a star gem and then the Heart pane');
      }
    }
    return List.unmodifiable(problems);
  }
}

int _leastWhole(double value) => (value - _rounding).ceil();
int _mostWhole(double value) => (value + _rounding).floor();

const _rounding = 1e-9;
