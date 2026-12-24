import 'dart:math' as math;

import 'package:smashwell_core/src/balance/balance.dart';
import 'package:smashwell_core/src/balance/level_balance.dart';
import 'package:smashwell_core/src/levels/level_room.dart';
import 'package:smashwell_core/src/levels/segment.dart';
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
List<FairnessProblem> checkRoom(LevelRoom room, Balance balance) =>
    _RoomCheck(room, balance).run();

/// An item and the second in which the camera reaches it.
class _Timed<T extends SegmentItem> {
  const _Timed(this.item, this.depth, this.time);

  final T item;

  /// Metres from the top of the room.
  final double depth;
  final double time;

  String get place => 'at ${depth.toStringAsFixed(1)} m';
}

class _RoomCheck {
  _RoomCheck(this._room, this._balance) {
    for (final (depth, item) in _room.items) {
      final time = depth / _room.speed;
      final timed = switch (item) {
        DoorItem() => _Timed<DoorItem>(item, depth, time),
        ObstacleItem() => _Timed<ObstacleItem>(item, depth, time),
        _ => _Timed<SegmentItem>(item, depth, time),
      };
      _items.add(timed);
      if (timed is _Timed<ObstacleItem>) _obstacles.add(timed);
      if (timed is _Timed<DoorItem>) _doors.add(timed);
    }
    _obstacles.sort((a, b) => a.time.compareTo(b.time));
    _doors.sort((a, b) => a.time.compareTo(b.time));
  }

  final LevelRoom _room;
  final Balance _balance;
  final List<_Timed<SegmentItem>> _items = [];

  /// From top to bottom.
  final List<_Timed<ObstacleItem>> _obstacles = [];
  final List<_Timed<DoorItem>> _doors = [];
  final List<FairnessProblem> _problems = [];

  LevelBalance get _levels => _balance.levels;

  List<FairnessProblem> run() {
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
    var from = math.max(0, time - _levels.clearView / _room.speed).toDouble();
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

  void _checkVisible() {
    for (final (i, obstacle) in _obstacles.indexed) {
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
    if (_room.purpose != RoomPurpose.meet) return;
    final met = <ObstacleType>{};
    for (final obstacle in _obstacles) {
      final type = obstacle.item.type;
      if (_levels.firstWorld(type) != _room.world || !met.add(type)) continue;
      for (final other in _items) {
        if (identical(other, obstacle)) continue;
        final seconds = (other.time - obstacle.time).abs();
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
    for (final segment in _room.segments) {
      // Between two of the same, a spacer changes nothing.
      if (segment.isSpacer) continue;
      if (segment.id == last) {
        _refuse(FairnessRule.r4, 'segment $last comes twice in a row');
      }
      last = segment.id;
    }
  }

  void _checkDoorGaps() {
    for (var i = 1; i < _doors.length; i++) {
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

  void _checkButtons() {
    final physics = _balance.physics;
    final speed = _room.speed;
    // Metres that the narrowest screen shows for each metre down, from its
    // middle to its top or bottom, along z, and to its sides, along x.
    final viewZ = math.tan(physics.verticalFovDegrees * math.pi / 360);
    final viewX = viewZ * _levels.narrowestScreen;
    for (final door in _doors) {
      final item = door.item;
      final time = (door.depth - item.y + item.buttonY) / speed;
      final side = math.sqrt(
        item.buttonX * item.buttonX + item.buttonZ * item.buttonZ,
      );
      final from = _seenFrom(time);
      final leavesView =
          time -
          math.max(item.buttonX.abs() / viewX, item.buttonZ.abs() / viewZ) /
              speed;
      final lastHit = math.min(time, door.time - _levels.doorOpenSeconds);

      final seconds = math.max(0, math.min(leavesView, lastHit) - from);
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
      final thrown = math.max(from, time - down / speed);
      final below = (time - thrown) * speed;
      final hit = thrown + math.sqrt(below * below + side * side) / ballSpeed;
      if (thrown > leavesView || hit > lastHit) {
        _refuse(
          FairnessRule.r6,
          'no throw reaches the button of the door ${door.place} in time',
        );
      }
    }
  }

  void _checkBudget() {
    final budget = _levels.budget(_room.world);
    final isCalm = _room.purpose == RoomPurpose.calm;
    final paneFactor = isCalm ? _levels.calmPaneFactor : 1;
    final gemFactor = isCalm ? _levels.calmGemValueFactor : 1;
    var panes = 0;
    var thick = 0;
    var gemValue = 0;
    var rightGemValue = 0.0;
    for (final kind in GemKind.values) {
      rightGemValue += budget.gems(kind) * _balance.gemBalls(kind) * gemFactor;
    }
    for (final (_, item) in _room.items) {
      switch (item) {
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
