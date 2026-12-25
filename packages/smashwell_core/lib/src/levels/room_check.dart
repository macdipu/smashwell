import 'dart:math' as math;

import 'package:smashwell_core/src/balance/balance.dart';
import 'package:smashwell_core/src/balance/level_balance.dart';
import 'package:smashwell_core/src/levels/level_room.dart';
import 'package:smashwell_core/src/levels/segment.dart';
import 'package:smashwell_core/src/sim/fixed_step.dart';
import 'package:smashwell_core/src/sim/kinds.dart';

/// The fairness rules of `docs/levels.md`.
enum FairnessRule {
  /// Every obstacle is visible for long enough.
  r1,

  /// No obstacle at the start of a room.
  r2,

  /// A new obstacle first appears alone.
  r3,

  /// No segment twice in a row.
  r4,

  /// Doors are far enough apart.
  r5,

  /// The button of a door is visible for long enough and can be hit.
  r6,

  /// Panes and gems match the ball budget.
  r7,
}

/// Why a room is not fair.
class FairnessProblem {
  const FairnessProblem(this.rule, this.problem);

  final FairnessRule rule;
  final String problem;

  @override
  String toString() => '${rule.name.toUpperCase()}: $problem';
}

/// Everything that makes a room unfair, in the order of the rules. A fair room
/// gives an empty list.
///
/// A room is judged on its own. Nothing counts as visible before it starts.
List<FairnessProblem> checkRoom(LevelRoom room, Balance balance) {
  final check = _RoomCheck(balance, room.world, room.purpose, room.speed);
  room.segments.forEach(check.add);
  return check.problems;
}

/// The beginning of a room that is still being built, for the room builder.
///
/// What is added below never mends what is wrong above. So a beginning that
/// breaks a rule can never become a fair room. Rule R7 is about whole rooms.
class FairBeginning {
  FairBeginning(
    Balance balance, {
    required int world,
    required RoomPurpose? purpose,
    required double speed,
  }) : _check = _RoomCheck(balance, world, purpose, speed);

  final _RoomCheck _check;

  /// Adds a segment, unless a rule would be broken.
  bool add(Segment segment) {
    _check.add(segment);
    if (_check.isLastFair) return true;
    _check.takeBack();
    return false;
  }
}

/// An item and the second in which the camera reaches it.
class _Timed<T extends SegmentItem> {
  const _Timed(this.item, this.depth, this.time, [double? end])
    : end = end ?? time;

  final T item;

  /// Metres from the top of the room.
  final double depth;
  final double time;

  /// The second in which the camera has passed all of it. Only a wind zone and
  /// a linked group take longer than a moment.
  final double end;

  String get place => 'at ${depth.toStringAsFixed(1)} m';
}

class _RoomCheck {
  _RoomCheck(this._balance, this._world, this._purpose, this._speed);

  final Balance _balance;
  final int _world;
  final RoomPurpose? _purpose;
  final double _speed;
  final List<Segment> _segments = [];

  /// Metres from the top of the room to the top of each segment.
  final List<double> _tops = [];

  /// In the order of the segments.
  final List<_Timed<SegmentItem>> _items = [];

  /// From top to bottom.
  final List<_Timed<ObstacleItem>> _obstacles = [];
  final List<_Timed<DoorItem>> _doors = [];
  final List<FairnessProblem> _problems = [];

  LevelBalance get _levels => _balance.levels;

  /// Puts [segment] below the others.
  void add(Segment segment) {
    final top = _segments.isEmpty ? 0.0 : _tops.last + _segments.last.depth;
    _segments.add(segment);
    _tops.add(top);
    for (final item in segment.items) {
      final depth = top + item.y;
      final time = depth / _speed;
      switch (item) {
        case DoorItem():
          final door = _Timed<DoorItem>(item, depth, time);
          _items.add(door);
          _insert(_obstacles, door);
          _insert(_doors, door);
        case ObstacleItem():
          final end = (top + item.endY) / _speed;
          final obstacle = _Timed<ObstacleItem>(item, depth, time, end);
          _items.add(obstacle);
          _insert(_obstacles, obstacle);
        case _:
          _items.add(_Timed(item, depth, time));
      }
    }
  }

  /// Keeps [list] in order, though a segment may have its items in any.
  static void _insert<T extends SegmentItem>(
    List<_Timed<T>> list,
    _Timed<T> item,
  ) {
    var i = list.length;
    while (i > 0 && list[i - 1].time > item.time) {
      i--;
    }
    list.insert(i, item);
  }

  /// Takes back the last segment.
  void takeBack() {
    final segment = _segments.removeLast();
    _tops.removeLast();
    _items.length -= segment.items.length;
    for (final item in segment.items) {
      if (item is ObstacleItem) _obstacles.removeLast();
      if (item is DoorItem) _doors.removeLast();
    }
  }

  /// Whether the last segment breaks no rule, if those above do not either.
  bool get isLastFair {
    var obstacles = 0;
    var doors = 0;
    for (final item in _segments.last.items) {
      if (item is ObstacleItem) obstacles++;
      if (item is DoorItem) doors++;
    }
    _problems.clear();
    _checkVisible(from: _obstacles.length - obstacles);
    _checkStart();
    _checkNew();
    _checkRepeats();
    _checkDoorGaps(from: _doors.length - doors);
    _checkButtons(from: _doors.length - doors);
    return _problems.isEmpty;
  }

  /// Everything wrong with the whole room.
  List<FairnessProblem> get problems {
    _problems.clear();
    _checkVisible();
    _checkStart();
    _checkNew();
    _checkRepeats();
    _checkDoorGaps();
    _checkButtons();
    _checkBudget();
    return List.unmodifiable(_problems);
  }

  void _refuse(FairnessRule rule, String problem) =>
      _problems.add(FairnessProblem(rule, problem));

  /// The second from which something that is reached at [time] can be seen.
  ///
  /// Clear glass hides nothing. A door is solid until it opens, at the latest
  /// just in time, and a frosted pane hides everything until it is passed.
  double _seenFrom(double time) {
    var from = math.max(0, time - _levels.clearView / _speed).toDouble();
    for (final cover in _obstacles) {
      if (!_isLess(cover.time, time)) break;
      switch (cover.item.type) {
        case ObstacleType.door:
          from = math.max(from, cover.time - _levels.doorOpenSeconds);
        case ObstacleType.frostedPane:
          from = math.max(from, cover.time);
        case _:
      }
    }
    return from;
  }

  void _checkVisible({int from = 0}) {
    for (var i = from; i < _obstacles.length; i++) {
      final obstacle = _obstacles[i];
      final seconds = obstacle.time - _seenFrom(obstacle.time);
      if (!_isLess(seconds, _levels.visibleSeconds)) continue;
      if (_isHiddenOnPurpose(i)) continue;
      _refuse(
        FairnessRule.r1,
        '${obstacle.item.type.name} ${obstacle.place} is visible for only '
        '${_text(seconds)} s',
      );
    }
  }

  /// Whether a frosted pane is there to hide obstacle [i]: it is at the next
  /// depth above with any obstacle, and far enough away. What else is at either
  /// depth makes no difference.
  bool _isHiddenOnPurpose(int i) {
    final time = _obstacles[i].time;
    double? above;
    for (final cover in _obstacles.take(i).toList().reversed) {
      if (!_isLess(cover.time, time)) continue;
      if (_isLess(cover.time, above ??= cover.time)) return false;
      if (cover.item.type == ObstacleType.frostedPane) {
        return !_isLess(time - cover.time, _levels.frostedGapSeconds);
      }
    }
    return false;
  }

  void _checkStart() {
    for (final obstacle in _obstacles) {
      if (!_isLess(obstacle.time, _levels.startSeconds)) return;
      _refuse(
        FairnessRule.r2,
        '${obstacle.item.type.name} ${obstacle.place} comes after only '
        '${_text(obstacle.time)} s',
      );
    }
  }

  void _checkNew() {
    if (_purpose != RoomPurpose.meet) return;
    final shown = _levels.shownIn(_world);
    final met = <ObstacleType>{};
    for (final obstacle in _obstacles) {
      final type = obstacle.item.type;
      if (!shown.contains(type) || !met.add(type)) continue;
      for (final other in _items) {
        if (identical(other, obstacle)) continue;
        // From the end of one to the start of the other, if they do not
        // overlap.
        final seconds = math.max(
          0,
          math.max(other.time - obstacle.end, obstacle.time - other.end),
        );
        if (_isLess(seconds, _levels.aloneSeconds)) {
          _refuse(
            FairnessRule.r3,
            'the first ${type.name}, ${obstacle.place}, has something else '
            '${other.place}, ${_text(seconds)} s away',
          );
        }
      }
    }
  }

  void _checkRepeats() {
    String? last;
    for (final segment in _segments) {
      // Between two of the same, a spacer changes nothing.
      if (segment.isSpacer) continue;
      if (segment.id == last) {
        _refuse(FairnessRule.r4, 'segment $last comes twice in a row');
      }
      last = segment.id;
    }
  }

  void _checkDoorGaps({int from = 0}) {
    for (var i = math.max(1, from); i < _doors.length; i++) {
      final seconds = _doors[i].time - _doors[i - 1].time;
      if (_isLess(seconds, _levels.doorGapSeconds)) {
        _refuse(
          FairnessRule.r5,
          'the door ${_doors[i].place} comes only ${_text(seconds)} s after '
          'the one before',
        );
      }
    }
  }

  void _checkButtons({int from = 0}) {
    final physics = _balance.physics;
    final speed = _speed;
    // Metres that the narrowest screen shows for each metre down, from its
    // middle to its top or bottom, along z, and to its sides, along x.
    final viewZ = math.tan(physics.verticalFovDegrees * math.pi / 360);
    final viewX = viewZ * _levels.narrowestScreen;
    for (final door in _doors.skip(from)) {
      final item = door.item;
      final time = (door.depth - item.y + item.buttonY) / speed;
      final side = math.sqrt(
        item.buttonX * item.buttonX + item.buttonZ * item.buttonZ,
      );
      final seen = _seenFrom(time);
      final leavesView =
          time -
          math.max(item.buttonX.abs() / viewX, item.buttonZ.abs() / viewZ) /
              speed;
      final lastHit = math.min(time, door.time - _levels.doorOpenSeconds);

      final seconds = math.max(0, math.min(leavesView, lastHit) - seen);
      if (_isLess(seconds, _levels.visibleSeconds)) {
        _refuse(
          FairnessRule.r6,
          'the button of the door ${door.place} is visible for only '
          '${_text(seconds)} s',
        );
      }

      // The first throw at it that gets that far. As seen from the camera, a
      // ball flies straight. Its gravity only makes it quicker. One that cannot
      // even reach the side is only thrown once the button has left the view.
      final ballSpeed = physics.ballSpeedRelativeToCamera;
      final range = ballSpeed * physics.ballLifeSeconds;
      final down = math.sqrt(math.max(0, range * range - side * side));
      final thrown = math.max(seen, time - down / speed);
      final below = (time - thrown) * speed;
      final hit = thrown + math.sqrt(below * below + side * side) / ballSpeed;
      final isWindy = _obstacles.any(
        (other) =>
            other.item is WindZoneItem && other.end > seen && other.time < time,
      );
      final isHit = isWindy
          ? _isHitInWind(time, side, seen, leavesView, lastHit)
          : thrown <= leavesView && hit <= lastHit;
      if (!isHit) {
        _refuse(
          FairnessRule.r6,
          'no throw reaches the button of the door ${door.place} in time',
        );
      }
    }
  }

  /// Whether some throw hits a button through wind, if it blows all the way
  /// and straight away from the button. The camera is at the button at [time],
  /// and the button is [side] metres from the axis. The throw must be made
  /// between [from] and [to] and hit by [lastHit].
  bool _isHitInWind(
    double time,
    double side,
    double from,
    double to,
    double lastHit,
  ) {
    final physics = _balance.physics;
    final ballSpeed = physics.ballSpeedRelativeToCamera;
    final reach = physics.shaftRadius - physics.ballRadius;
    final steps = stepsIn(physics.ballLifeSeconds);
    for (var step = 1; step <= steps; step++) {
      final seconds = step / stepsPerSecond;
      final pushed = _balance.windPush * seconds * seconds / 2;
      final sideSpeed = (side + pushed) / seconds;
      if (sideSpeed >= ballSpeed) continue;
      // How far out it gets. With a strong push it goes too far and comes back.
      final widest = pushed > side
          ? (side + pushed) * (side + pushed) / (4 * pushed)
          : side;
      if (widest > reach) continue;
      final below =
          math.sqrt(ballSpeed * ballSpeed - sideSpeed * sideSpeed) * seconds;
      final thrown = time - below / _speed;
      if (thrown >= from && thrown <= to && thrown + seconds <= lastHit) {
        return true;
      }
    }
    return false;
  }

  void _checkBudget() {
    final budget = _levels.budget(_world);
    final isCalm = _purpose == RoomPurpose.calm;
    final paneFactor = isCalm ? _levels.calmPaneFactor : 1;
    final gemFactor = isCalm ? _levels.calmGemValueFactor : 1;
    var panes = 0;
    var thick = 0;
    var gemValue = 0;
    var rightGemValue = 0.0;
    for (final kind in GemKind.values) {
      rightGemValue += budget.gems(kind) * _balance.gemBalls(kind) * gemFactor;
    }
    for (final timed in _items) {
      switch (timed.item) {
        case GemItem(:final kind):
          gemValue += _balance.gemBalls(kind);
        case ObstacleItem(type: ObstacleType.windZone) || PowerUpItem():
          break;
        case ObstacleItem(type: ObstacleType.heartPane):
          // Not in the budget, and neither is the star gem that comes with it.
          rightGemValue += _balance.gemBalls(GemKind.star);
        case ObstacleItem(:final type):
          panes++;
          if (type == ObstacleType.thickPane) thick++;
      }
    }
    void compare(String what, int count, double right, int tolerance) {
      if (_isLess(tolerance, (count - right).abs())) {
        _refuse(FairnessRule.r7, '$what $count, but the budget is $right');
      }
    }

    compare(
      'panes:',
      panes,
      budget.panes * paneFactor.toDouble(),
      _levels.paneTolerance,
    );
    compare(
      'thick panes:',
      thick,
      budget.thickPanes * paneFactor.toDouble(),
      _levels.paneTolerance,
    );
    compare(
      'balls in gems:',
      gemValue,
      rightGemValue,
      _levels.gemValueTolerance,
    );
  }
}

/// Whether [a] is below [b] by more than rounding can explain.
bool _isLess(num a, num b) => a < b - _rounding;

const _rounding = 1e-9;

String _text(num seconds) => seconds.toStringAsFixed(2);
