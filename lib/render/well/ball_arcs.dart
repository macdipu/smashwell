import 'dart:math' as math;
import 'dart:typed_data';

import 'package:smashwell/render/turned_world/turned_place.dart';
import 'package:smashwell/render/turned_world/turned_style.dart';
import 'package:smashwell/render/well/ball_forecast.dart';

import 'package:smashwell_core/smashwell_core.dart';

/// Makes balls fall to the ground of turned land, in the picture only.
///
/// By the rules a ball flies straight on. It is drawn beside that path by an
/// offset, which is worked out once for each step, so it is the same at any
/// frame rate:
///
/// - A ball that will hit something rises and comes down in an arc, and is on
///   its real path again in the step in which it hits.
/// - One that bounces off the wall of the shaft on its way, which nobody can
///   see here, flies in one high arc instead, if that bends down.
/// - One that hits nothing in view falls until it reaches the ground.
///
/// A way is chosen only where the ball is on its real path, and it comes back
/// to it just before the next hit. So nothing has to change when others break
/// things: a hole that the real ball flies through is a hole for the drawn one
/// too. Each way is tested against all glass, gems and the rest, and if none is
/// clear the ball stays on its real path. Only glass that stops to turn or
/// open, rods that begin to swing and doors that open can change a way in the
/// middle.
///
/// A way ends as it began, also if the camera leaves the land. Only new ones
/// need land.
class BallArcs {
  BallArcs(Balance balance, List<ShardLayout> glass, {required this._viewEnd})
    : _radius = balance.physics.ballRadius,
      _ballGravity = balance.physics.ballGravity,
      _windPush = balance.windPush,
      _ahead = BallForecast(balance, glass),
      _spare = _Arc(BallForecast(balance, const [])),
      _arcs = [
        for (var i = 0; i < maxLiveBalls; i++)
          _Arc(BallForecast(balance, glass)),
      ];

  /// What is hit further away than this is not drawn.
  final double _viewEnd;
  final double _radius;

  /// That of the rules, along the flight.
  final double _ballGravity;
  final double _windPush;

  /// A second look ahead, for when something broke. It changes places with that
  /// of a ball if it finds another end.
  BallForecast _ahead;
  final List<_Arc> _arcs;

  /// Keeps a way while another one is tried.
  final _Arc _spare;
  int _step = -1;

  /// How deep rods are that were hit in the last step, and in the one before.
  final List<double> _hitRods = [];
  final List<double> _swinging = [];

  /// Steps over which the speed of the way before is made up for. The first
  /// that leads past everything is taken. What is left at a hit is no more.
  static const _blends = [24, 12, 6, 3, 1];

  /// The same for one that is far beside its path. It may also take longer.
  static const _farBlends = [24, 36, 48, 72, 12];

  /// Steps on the real path before a fall is tried again that was not clear.
  static const _staySteps = 12;

  /// Steps over which a ball fades that ends before it reaches the ground.
  static const _fadeSteps = 12;

  /// A ball is not thrown higher in the picture than this, as metres up for
  /// each metre ahead. The edge is at 0.77.
  static const _highest = 0.6;

  void clear() {
    _step = -1;
    _hitRods.clear();
    for (final arc in _arcs) {
      arc.id = -1;
    }
  }

  /// Where the ball in this place is drawn, measured from its path. [mix] goes
  /// from 0 at the last step but one to 1 at the last.
  double x(int place, double mix) => _arcs[place].mixed(0, mix);
  double depth(int place, double mix) => _arcs[place].mixed(1, mix);
  double z(int place, double mix) => _arcs[place].mixed(2, mix);

  /// 0 once it has reached the ground.
  double fade(int place, double mix) {
    final arc = _arcs[place];
    return arc.fadeBefore + (arc.fade - arc.fadeBefore) * mix;
  }

  /// Call after every step. [land] is that of the camera, or null if it is in
  /// another world.
  void afterStep(GameState state, List<GameEvent> events, TurnedPlace? land) {
    if (state.step == _step) return;
    _step = state.step;
    // Rods begin to swing in the step after they were hit.
    _looks = 0;
    _swinging
      ..clear()
      ..addAll(_hitRods);
    _hitRods.clear();
    var moved = _swinging.isNotEmpty;
    for (var i = 0; i < events.length; i++) {
      final event = events[i];
      if (_movesGlass(event)) moved = true;
      if (event is PaneCracked && event.type == null) {
        _hitRods.add(event.depth);
      }
    }
    for (var i = 0; i < maxLiveBalls; i++) {
      final ball = state.balls[i];
      final arc = _arcs[i];
      if (!ball.active) {
        arc.id = -1;
      } else if (ball.id != arc.id) {
        arc.begin(ball, _step);
      } else {
        _follow(state, ball, arc, land, events, moved: moved);
        arc.note(ball);
      }
    }
    _keepTogether(state);
  }

  /// Whether something will not be where it was expected, since this happened.
  static bool _movesGlass(GameEvent event) => switch (event) {
    PaneBroken(:final type) =>
      type == null || type == PaneType.rotating || type == PaneType.iris,
    _ => false,
  };

  /// Whether something happened to what has this number.
  static bool _isHit(List<GameEvent> events, int id) {
    for (var i = 0; i < events.length; i++) {
      final hit = switch (events[i]) {
        PaneBroken(:final paneId) || PaneCracked(:final paneId) => paneId,
        GemBroken(:final gemId) => gemId,
        PowerUpCollected(:final powerUpId) => powerUpId,
        _ => -1,
      };
      if (hit == id) return true;
    }
    return false;
  }

  /// Balls of one throw can have different ends, if one of them goes through a
  /// hole. They all begin with the lowest rise of them, or they would fly apart
  /// and not look like one throw.
  void _keepTogether(GameState state) {
    for (final arc in _arcs) {
      if (!_hasNewArc(arc)) continue;
      var least = arc.strength * arc.rising;
      for (final other in _arcs) {
        if (_hasNewArc(other) && other.born == arc.born) {
          least = math.min(least, other.strength * other.rising);
        }
      }
      if (arc.strength * arc.rising > least * 1.001) {
        _bend(state, arc, least / arc.rising);
      }
    }
  }

  /// Whether it was thrown in the step before this one, and will hit something.
  bool _hasNewArc(_Arc arc) =>
      arc.id >= 0 &&
      arc.born == _step - 1 &&
      arc.start == _step &&
      !arc.falls &&
      !arc.endsAtWall &&
      !arc.isStraight &&
      arc.strength * arc.rising > 0;

  void _follow(
    GameState state,
    BallState ball,
    _Arc arc,
    TurnedPlace? land,
    List<GameEvent> events, {
    required bool moved,
  }) {
    final path = arc.path;
    final n = _step - arc.start;
    arc.keep();
    if (arc.isGone) return;
    if (arc.isWaiting) {
      // On its path nothing can be in its way, so it can stay there longer.
      final canStay = arc.isOnPath && _step > arc.born + 1 && _isBusy;
      if (arc.knowsSpeed(ball, _ballGravity, _windPush) && !canStay) {
        arc.isWaiting = false;
        _plan(state, ball, arc, land, isNew: arc.isOnPath);
      } else {
        arc.isOnPath ? arc.setTo(0, 0, 0) : arc.flyOn(ball);
      }
      return;
    }
    if (arc.falls && n >= arc.end) {
      // The rules end it now, or it hits something too far away to be seen.
      arc.leave();
      return;
    }
    final isAsForecast =
        n <= path.steps &&
        (ball.x - path.x(n)).abs() < _same &&
        (ball.depth - path.depth(n)).abs() < _same &&
        (ball.z - path.z(n)).abs() < _same;
    final isAtEnd = n == arc.end + 1;
    // A hit late in a step changes the place only in the next one.
    final isHit =
        !isAsForecast ||
        isAtEnd && n == path.contactStep && _isHit(events, path.contactId);
    // What the real one does is mostly no matter any more if it falls.
    if (isHit && !arc.falls) {
      // Not expected if it is not at the end. Then it flies on as it did.
      isAtEnd || arc.isOnPath ? arc.setTo(0, 0, 0) : arc.flyOn(ball);
      arc.wait(ball);
      return;
    }
    if (isAtEnd) {
      _lookAgain(state, ball, arc, n);
      // At a wall it leaves its path another way than it came.
      _plan(state, ball, arc, land, isNew: arc.endsAtWall, looked: true);
      return;
    }
    if (arc.isStraight && !arc.falls && _isHit(events, path.contactId)) {
      // Another ball was there first. The way of the real one is so different
      // that it is better not to wait for the end.
      arc.isTargetHit = arc.mustLook = true;
    }
    final away = moved ? _awayFrom(state, arc, events, n) : double.infinity;
    if (away < double.infinity) arc.mustLook = true;
    if (arc.mustLook && isAsForecast) {
      final isSoon = away < _soonAway || arc.end - n < _soonSteps;
      if (isSoon || !_isBusy) {
        _reconsider(state, ball, arc, land, n);
        return;
      }
    }
    _place(arc, ball, n);
  }

  /// A ball that is in the middle of its way chooses another one, if something
  /// changed and the old one is not as good any more.
  void _reconsider(
    GameState state,
    BallState ball,
    _Arc arc,
    TurnedPlace? land,
    int n,
  ) {
    final path = arc.path;
    final isClear = _isClearAfter(state, arc, path, n);
    _lookAgain(state, ball, arc, n);
    final now = arc.path;
    final isSame = _endsAlike(path, n, now) && !arc.isTargetHit;
    arc.isTargetHit = arc.mustLook = false;
    if (arc.falls || !isClear || !isSame) {
      _spare.takeWay(arc);
      final left = arc.end - n;
      // It would hit something before, or not live so long.
      final isWrong =
          !arc.falls &&
          (now.contactStep > 0 && now.contactStep <= left || left >= now.steps);
      final isBetter = _plan(
        state,
        ball,
        arc,
        land,
        isNew: false,
        looked: true,
      );
      // One that fell far already goes on falling, if there is not enough time
      // for it to come back before a hit.
      final canTake =
          !_spare.falls || (arc.falls ? !isClear : arc.comesBackInTime);
      if (canTake && (isBetter || !isClear) || isWrong) return;
      // The old way is better, and ends where nothing is any more.
      arc.takeWay(_spare);
    }
    _ahead = now;
    arc.path = path;
    _place(arc, ball, n);
  }

  /// Ways that are chosen in one step, but for those that cannot wait. With
  /// many balls in the air, one pane that breaks can change the way of all.
  static const _mostLooks = 2;
  int _looks = 0;
  bool get _isBusy => _looks >= _mostLooks;

  /// What is nearer than this, in metres or steps, cannot wait.
  static const _soonAway = 10.0;
  static const _soonSteps = 12;

  /// Looks ahead from step [n] of the path, on which nothing was hit.
  void _lookAgain(GameState state, BallState ball, _Arc arc, int n) {
    final path = arc.path;
    final left = arc.born + path.most - _step;
    _ahead.look(state, ball, left, before: path, gone: n);
    arc.path = _ahead;
    _ahead = path;
  }

  static const _same = 1e-6;

  /// How far away the next thing is that one of the [events] moved and that is
  /// on the way after step [n]. Infinite if there is none.
  double _awayFrom(GameState state, _Arc arc, List<GameEvent> events, int n) {
    final path = arc.path;
    final now = path.depth(n);
    var end = path.depth(math.min(path.steps, arc.end + 1));
    if (arc.falls) {
      end = math.max(
        end,
        arc.drawnDepth(arc.groundStep > 0 ? arc.groundStep : arc.end),
      );
    }
    final (from, to) = (math.min(now, end) - 2, math.max(now, end) + 2);
    var least = double.infinity;
    void offer(double depth) {
      if (depth > from && depth < to) {
        least = math.min(least, (depth - now).abs());
      }
    }

    _swinging.forEach(offer);
    for (var i = 0; i < events.length; i++) {
      if (events[i] case PaneBroken(:final paneId, :final type, :final depth)
          when _movesGlass(events[i])) {
        offer(depth);
        if (type != null) continue;
        // A door is behind its button.
        for (final door in state.doors) {
          if (door.id == paneId) offer(door.depth);
        }
      }
    }
    return least;
  }

  /// Whether [now] says the same about the rest of a path as what was known
  /// [gone] steps ago.
  static bool _endsAlike(BallForecast before, int gone, BallForecast now) {
    int left(int step) => step <= gone ? -1 : step - gone;
    return left(before.contactStep) == now.contactStep &&
        before.contactId == now.contactId &&
        left(before.wallStep) == now.wallStep;
  }

  /// Chooses the way from here. A ball that [isNew] is on its path and may
  /// leave it in any direction. Any other goes on as it flew. False if that
  /// leads through something.
  bool _plan(
    GameState state,
    BallState ball,
    _Arc arc,
    TurnedPlace? land, {
    required bool isNew,
    bool looked = false,
  }) {
    final path = arc.path;
    _looks++;
    arc.isTargetHit = arc.mustLook = false;
    if (!looked) path.look(state, ball, arc.born + path.most - _step);
    final contact = path.contactStep;
    arc
      ..start = _step
      ..falls = false
      ..endsAtWall = false
      ..end = contact > 0 ? contact - 1 : path.steps
      ..isStraight = false
      ..isOnRules = false
      ..strength = 0
      ..rising = 0
      ..groundStep = -1
      ..startFrom(ball, isNew: isNew);
    if (land == null) {
      arc
        ..isOnRules = isNew
        ..blendOver(math.min(_blends.first, arc.end));
      _place(arc, ball, 0);
      return true;
    }
    arc
      ..downAlong = land.down.along
      ..downAside = land.down.aside
      ..ax = 0
      ..az = 0
      ..aDepth = 0;
    final TurnedStyle(:ballGravity, :mostRise) = land.style;
    final camera =
        state.cameraDepth + state.fallSpeed * contact / stepsPerSecond;
    final isSeen = contact > 0 && path.contactDepth - camera < _viewEnd;
    var isClear = true;
    if (!isSeen) {
      isClear = _planFall(state, arc, land) || _stay(state, arc);
    } else if (!isNew && _planLob(state, arc, ballGravity, mostRise)) {
      // Goes on to there as it flew.
    } else if (!isNew && !arc.isNear) {
      // Too far beside its path to follow every bounce of it.
      isClear = _planArc(state, arc, contact, 0, 0);
    } else if (path.wallStep < 0) {
      isClear = _planArc(state, arc, contact, ballGravity, mostRise);
    } else if (!isNew || !_planLob(state, arc, ballGravity, mostRise)) {
      arc.endsAtWall = true;
      isClear = _planArc(state, arc, path.wallStep, ballGravity, mostRise);
    }
    _place(arc, ball, 0);
    return isClear;
  }

  /// For a few steps on its real path, where nothing can be in its way.
  bool _stay(GameState state, _Arc arc) {
    final path = arc.path;
    arc
      ..isStraight = false
      ..falls = false
      ..rising = 0
      ..end = math.min(
        arc.isNear ? _staySteps : _blends.first,
        path.contactStep > 0 ? path.contactStep - 1 : path.steps,
      );
    if (arc.isNear && path.wallStep > 0 && path.wallStep <= arc.end) {
      arc
        ..end = path.wallStep - 1
        ..endsAtWall = true;
    }
    return _bend(state, arc, 0);
  }

  /// How strongly it falls in an arc of so many steps: with [gravity], or less
  /// if it would be thrown too high. See [TurnedPlace.style].
  double _strength(
    GameState state,
    _Arc arc,
    int steps,
    double gravity,
    double mostRise,
  ) {
    if (steps <= 0) return gravity;
    final seconds = steps / stepsPerSecond;
    final ahead = math.max(1, arc.path.vDepth - state.fallSpeed);
    final up = -arc.path.vz / ahead;
    final rise = math.min(mostRise, math.max(0, _highest - up));
    return math.min(gravity, 2 * rise * ahead / seconds);
  }

  static const _shares = [1.0, 0.75, 0.5, 0.25, 0.0];

  /// An arc to the last step before a hit in step [hit].
  bool _planArc(
    GameState state,
    _Arc arc,
    int hit,
    double gravity,
    double mostRise,
  ) {
    arc
      ..isStraight = false
      ..end = hit - 1
      ..rising = hit - 1;
    return _bend(state, arc, _strength(state, arc, arc.end, gravity, mostRise));
  }

  /// Gives an arc the strength [most], or less if it would touch something. At
  /// its end it is always on its path, and with nothing left over from the way
  /// before it can also be there all the time. False if nothing is clear.
  bool _bend(GameState state, _Arc arc, double most) {
    // No curve is softer in so few steps than one bend.
    if (arc.end < 6 && arc.isNear) arc.dropRest();
    var longest = 0;
    final blends = arc.isNear ? _blends : _farBlends;
    for (var i = 0; i < blends.length; i++) {
      final least = math.max(blends[i], arc.isNear ? 0 : arc.stepsToComeBack);
      final steps = math.min(least, arc.end);
      if (i > 0 && steps == longest) continue;
      longest = math.max(longest, steps);
      for (final share in _shares) {
        arc
          ..strength = most * share
          ..blendOver(steps);
        if (arc.isNew && share == 0 || _isClear(state, arc, arc.end)) {
          return true;
        }
        if (most == 0) break;
      }
    }
    // Nothing is clear. If it is beside its path by no more than it flies in a
    // step, it is better to be on it at once than to be in glass.
    if (arc.canComeBackIn(3)) {
      arc
        ..dropRest()
        ..strength = 0;
      return true;
    }
    // Then at least it does not jump.
    arc
      ..strength = 0
      ..blendOver(longest);
    return false;
  }

  /// One even curve to the next hit, also if the real ball bounces off the wall
  /// on its way there. It goes on from a way before without a bend. False if
  /// there is none that bends down.
  bool _planLob(GameState state, _Arc arc, double gravity, double mostRise) {
    final path = arc.path;
    final end = path.contactStep - 1;
    final seconds = end / stepsPerSecond;
    if (end < 2) return false;
    arc
      ..isStraight = true
      ..end = end
      ..rising = end
      ..goOn();
    double bend(int axis, double to) =>
        2 *
        (to - arc.startAt(axis) - arc.startSpeed(axis) * seconds) /
        (seconds * seconds);
    arc
      ..ax = bend(0, path.x(end))
      ..aDepth = bend(1, path.depth(end))
      ..az = bend(2, path.z(end));
    // Thrown at the sky it bends down enough by itself. So it begins exactly at
    // the place that was tapped.
    final pull = arc.az * arc.downAside;
    final most = arc.isNew
        ? math.min(
            _strength(state, arc, end, gravity, mostRise),
            math.max<double>(0, gravity - pull),
          )
        : 0.0;
    for (final share in _shares) {
      arc.strength = most * share;
      if (pull + arc.strength < 0) break;
      if (_isClear(state, arc, end)) return true;
      if (most == 0) break;
    }
    arc
      ..isStraight = false
      ..strength = 0
      ..ax = 0
      ..aDepth = 0
      ..az = 0;
    return false;
  }

  /// Nothing more to hit: down to the ground. If there is a hole in glass on
  /// the way, it flies through that first. False if something is in the way.
  bool _planFall(GameState state, _Arc arc, TurnedPlace land) {
    final path = arc.path;
    final gravity = land.style.ballGravity;
    arc
      ..falls = true
      ..isStraight = path.wallStep >= 0
      ..aDepth = _ballGravity
      ..end = path.steps;
    final passes = path.passes;
    var last = 0;
    var found = false;
    for (var i = 1; i <= _holesTried + 1 && !found; i++) {
      final isLast = i > passes.length || i > _holesTried || !arc.isNear;
      if (isLast) i = _holesTried + 1;
      final rising = isLast ? 0 : passes[passes.length - i];
      arc
        ..rising = rising
        ..strength = _strength(
          state,
          arc,
          rising,
          gravity,
          land.style.mostRise,
        );
      rising == 0 ? arc.goOn() : arc.blendOver(math.min(_blends.first, rising));
      // One that is thrown at the top of the picture could not rise first.
      if (arc.strength <= gravity / 2) continue;
      final most = arc.strength;
      for (final share in isLast ? _falls : _asItIs) {
        arc.strength = most * share;
        last = 1;
        while (last < arc.end && arc.drawnZ(last) < land.style.metresAbove) {
          last++;
        }
        found = _isClear(state, arc, last);
        if (found) break;
      }
    }
    if (found) _findGround(arc, land);
    return found;
  }

  /// If something is in the way of a fall, it can fall a little slower or
  /// faster past it.
  static const _falls = [1.0, 0.7, 1.4];
  static const _asItIs = [1.0];

  /// A ball that falls flies through one of this many last holes first.
  static const _holesTried = 3;

  void _findGround(_Arc arc, TurnedPlace land) {
    // Most of the ground is as high as this. From there to where it really is,
    // because asking for its height is slow.
    var n = 1;
    while (n < arc.end && arc.drawnZ(n) + _radius < land.style.metresAbove) {
      n++;
    }
    while (n > 1 && !_isOver(arc, land, n - 1, 1)) {
      n--;
    }
    while (n <= arc.end && _isOver(arc, land, n, 1)) {
      n++;
    }
    arc.groundStep = -1;
    if (n > arc.end) return;
    var (over, under) = (0.0, 1.0);
    for (var i = 0; i < 8; i++) {
      final middle = (over + under) / 2;
      _isOver(arc, land, n, middle) ? over = middle : under = middle;
    }
    arc
      ..groundStep = n
      ..groundShare = over;
  }

  /// Whether a ball is over the ground when this [share] of step [n] is done.
  bool _isOver(_Arc arc, TurnedPlace land, int n, double share) {
    final depth = arc.between(arc.drawnDepth, n, share);
    final ground = land.groundZ(
      arc.between(arc.drawnX, n, share),
      math.max<double>(0, depth),
    );
    return arc.between(arc.drawnZ, n, share) + _radius < ground;
  }

  /// Whether the ball touches nothing in the picture up to step [last].
  bool _isClear(GameState state, _Arc arc, int last) {
    for (var n = 1; n <= last; n++) {
      if (_touches(state, arc, n, n)) return false;
    }
    return true;
  }

  /// The same for the steps of its way after [gone], which began on [path].
  bool _isClearAfter(GameState state, _Arc arc, BallForecast path, int gone) {
    final now = arc.path;
    arc.path = path;
    var isClear = true;
    for (var n = gone + 1; n <= arc.end && isClear; n++) {
      isClear = !_touches(state, arc, n, n - gone);
    }
    arc.path = now;
    return isClear;
  }

  /// Whether it touches something in step [n] of its way, [ahead] steps from
  /// now.
  bool _touches(GameState state, _Arc arc, int n, int ahead) =>
      arc.path.meets(
        state,
        ahead,
        x: arc.drawnX(n - 1),
        depth: arc.drawnDepth(n - 1),
        z: arc.drawnZ(n - 1),
        toX: arc.drawnX(n),
        toDepth: arc.drawnDepth(n),
        toZ: arc.drawnZ(n),
      ) >=
      0;

  void _place(_Arc arc, BallState ball, int n) {
    if (arc.isOnRules) {
      arc
        ..setTo(0, 0, 0)
        ..fade = 1;
      return;
    }
    final falls = arc.falls;
    final ground = arc.groundStep;
    if (falls && ground >= 0 && n > ground) {
      arc.leave();
      return;
    }
    if (falls && n == ground) {
      final share = arc.groundShare;
      arc.setTo(
        arc.between(arc.drawnX, n, share) - ball.x,
        arc.between(arc.drawnDepth, n, share) - ball.depth,
        arc.between(arc.drawnZ, n, share) - ball.z,
      );
    } else {
      arc.setTo(
        arc.drawnX(n) - ball.x,
        arc.drawnDepth(n) - ball.depth,
        arc.drawnZ(n) - ball.z,
      );
    }
    arc.fade = falls && ground < 0
        ? ((arc.end - n) / _fadeSteps).clamp(0.0, 1.0)
        : 1;
  }
}

/// How one ball is drawn. Steps are counted from [start].
class _Arc {
  _Arc(this.path);

  BallForecast path;
  int id = -1;

  /// The steps in which it was thrown and in which this way was chosen.
  int born = 0;
  int start = 0;

  /// Its speed is not known, because it was just thrown or hit something.
  bool isWaiting = false;

  /// It has reached the ground or the end of its life, and is not seen again.
  bool isGone = false;

  /// It is drawn just where the rules have it.
  bool isOnRules = false;

  /// The last step of this way. In the one after it, it is on its path, and
  /// either hits something, or the wall, or chooses a new way.
  int end = 0;
  bool endsAtWall = false;

  /// It flies from its start with an even pull, and not along its path.
  bool isStraight = false;
  double ax = 0;
  double aDepth = 0;
  double az = 0;

  /// Something changed on its way, so it must look again soon. Or another ball
  /// has hit what it was on its way to.
  bool mustLook = false;
  bool isTargetHit = false;

  /// It goes down to the ground and does not come back to its path.
  bool falls = false;

  /// It is not drawn any more.
  void leave() {
    isGone = true;
    fade = fadeBefore = 0;
  }

  /// It falls by this, in m/s², and is back at its own height after [rising]
  /// steps.
  double strength = 0;
  int rising = 0;
  double downAlong = 0;
  double downAside = 1;

  /// The step in which it reaches the ground, or -1, and how much of it is
  /// done then.
  int groundStep = -1;
  double groundShare = 1;

  double fade = 1;
  double fadeBefore = 1;

  /// The offset now and a step before: x, depth and z.
  final Float64List _now = Float64List(3);
  final Float64List _before = Float64List(3);

  /// What is left over from the way before: how far it is beside this one, and
  /// by how much that changes in a step.
  final Float64List _rest = Float64List(3);
  final Float64List _restMoves = Float64List(3);
  int _blend = 0;

  double mixed(int axis, double mix) =>
      _before[axis] + (_now[axis] - _before[axis]) * mix;

  /// Or so near to it that nobody sees the difference.
  bool get isOnPath => _length(_now) < 0.01;

  static double _length(Float64List of) =>
      math.sqrt(of[0] * of[0] + of[1] * of[1] + of[2] * of[2]);

  /// Where it was drawn after the last step, and how far that was from the
  /// step before.
  final Float64List _drawn = Float64List(3);
  final Float64List _flown = Float64List(3);

  /// Takes the way of [other], but not its path.
  void takeWay(_Arc other) {
    this
      ..start = other.start
      ..end = other.end
      ..endsAtWall = other.endsAtWall
      ..isStraight = other.isStraight
      ..isOnRules = other.isOnRules
      ..falls = other.falls
      ..ax = other.ax
      ..aDepth = other.aDepth
      ..az = other.az
      ..strength = other.strength
      ..rising = other.rising
      ..groundStep = other.groundStep
      ..groundShare = other.groundShare
      ..isNew = other.isNew
      .._isPut = false
      .._blend = other._blend;
    _rest.setAll(0, other._rest);
    _restMoves.setAll(0, other._restMoves);
  }

  void begin(BallState ball, int step) {
    this
      ..id = ball.id
      ..born = step
      ..isWaiting = true
      ..mustLook = false
      ..isTargetHit = false
      .._knowsMove = false
      .._isThrown = true
      ..isGone = false
      ..fade = 1
      ..setTo(0, 0, 0)
      ..keep()
      ..note(ball);
  }

  /// Its last move in a step, while its speed is not known.
  final Float64List _move = Float64List(3);
  bool _knowsMove = false;
  bool _isThrown = false;

  /// Waits until the speed of [ball] is known, which hit something.
  void wait(BallState ball) {
    isWaiting = true;
    _knowsMove = _isThrown = false;
  }

  /// Whether the last move of [ball] says how fast it is now. It does if it was
  /// the same in the step before, but for gravity and wind. A thrown ball has
  /// only one.
  bool knowsSpeed(BallState ball, double gravity, double wind) {
    final x = ball.x - ball.previousX;
    final depth = ball.depth - ball.previousDepth;
    final z = ball.z - ball.previousZ;
    final most = wind * _seconds * _seconds + 1e-7;
    final isSame =
        _knowsMove &&
        (x - _move[0]).abs() <= most &&
        (z - _move[2]).abs() <= most &&
        (depth - _move[1] - gravity * _seconds * _seconds).abs() <= 1e-7;
    _move[0] = x;
    _move[1] = depth;
    _move[2] = z;
    final isKnown = isSame || _isThrown;
    _knowsMove = true;
    _isThrown = false;
    return isKnown;
  }

  void keep() {
    _before.setAll(0, _now);
    fadeBefore = fade;
  }

  void setTo(double x, double depth, double z) {
    _now[0] = x;
    _now[1] = depth;
    _now[2] = z;
  }

  static double _of(BallState ball, int axis) => switch (axis) {
    0 => ball.x,
    1 => ball.depth,
    _ => ball.z,
  };

  /// Call at the end of each step.
  void note(BallState ball) {
    // One that has no more steps of its way is put on its path too.
    final isPut = _isPut || !isNew && !falls && end == 0;
    _isPut = false;
    for (var axis = 0; axis < 3; axis++) {
      final at = _of(ball, axis) + _now[axis];
      _flown[axis] = isPut ? _pathMove(axis) : at - _drawn[axis];
      _drawn[axis] = at;
    }
  }

  /// Draws it as far on as in the step before, wherever [ball] is.
  void flyOn(BallState ball) {
    for (var axis = 0; axis < 3; axis++) {
      _now[axis] = _drawn[axis] + _flown[axis] - _of(ball, axis);
    }
  }

  /// Begins a way at the step that now comes, one after that of the offset.
  void startFrom(BallState ball, {required bool isNew}) {
    for (var axis = 0; axis < 3; axis++) {
      _rest[axis] = isNew ? 0 : _drawn[axis] + _flown[axis] - _of(ball, axis);
    }
    this.isNew = isNew;
    _blend = 0;
  }

  /// Nothing is left over from a way before.
  bool isNew = true;

  /// Begins on the path whatever is left over. That step is not one that it
  /// goes on with.
  void dropRest() {
    isNew = true;
    _isPut = true;
  }

  bool _isPut = false;

  double get _seconds => 1 / stepsPerSecond;

  /// How far it flies by the rules in one step.
  double _pathMove(int axis) =>
      _seconds *
      switch (axis) {
        0 => path.vx,
        1 => path.vDepth,
        _ => path.vz,
      };

  /// The part of the offset in one step that comes from the arc itself.
  double _ownMove(int axis) {
    final up = strength / 2 * rising * _seconds * _seconds;
    return switch (axis) {
      1 => -up * downAlong,
      2 => -up * downAside,
      _ => 0,
    };
  }

  /// Comes from the way before to this one within [steps].
  void blendOver(int steps) {
    if (isNew) return;
    for (var axis = 0; axis < 3; axis++) {
      _restMoves[axis] = _flown[axis] - _pathMove(axis) - _ownMove(axis);
    }
    _blend = steps;
  }

  /// Flies on from the way before, and never comes to this one.
  void goOn() {
    if (isNew) return;
    for (var axis = 0; axis < 3; axis++) {
      _restMoves[axis] = _flown[axis] - _pathMove(axis);
    }
    _blend = -1;
  }

  /// Where this way begins, and how fast it goes on from the way before.
  double startAt(int axis) => _pathAt(axis) + (isNew ? 0 : _rest[axis]);
  double startSpeed(int axis) =>
      (_pathMove(axis) + (isNew ? 0 : _restMoves[axis])) * stepsPerSecond;

  double _pathAt(int axis) => switch (axis) {
    0 => path.x(0),
    1 => path.depth(0),
    _ => path.z(0),
  };

  /// Whether it can be on its path at the end of this way with no more than
  /// twice the usual haste.
  bool get comesBackInTime => isStraight || isNear || canComeBackIn(2 * _blend);

  /// Whether it can be on its path again in so few steps without a jump: by no
  /// more than a quarter of a metre a step, half of what a ball flies.
  bool canComeBackIn(int steps) => stepsToComeBack <= steps;
  int get stepsToComeBack => (1.5 * _length(_rest) / 0.25).ceil();

  /// Whether it begins on the path, but for what nobody sees.
  bool get isNear => isNew || _length(_rest) < 0.01;

  double _left(int axis, int n) {
    if (isNew) return 0;
    if (_blend < 0) return _rest[axis] + _restMoves[axis] * n;
    if (n >= _blend) return 0;
    final s = n / _blend;
    final back = 1 - s;
    return _rest[axis] * back * back * (1 + 2 * s) +
        _restMoves[axis] * _blend * s * back * back;
  }

  double _up(int n) => strength / 2 * n * (rising - n) * _seconds * _seconds;

  double _along(double from, double speed, double pull, int n) {
    final t = n * _seconds;
    return from + speed * t + pull / 2 * t * t;
  }

  /// Of a place that [at] gives for each step, when this [share] of step [n] is
  /// done.
  double between(double Function(int n) at, int n, double share) {
    final from = at(n - 1);
    return from + (at(n) - from) * share;
  }

  double drawnX(int n) =>
      (isStraight ? _along(path.x(0), path.vx, ax, n) : path.x(n)) +
      _left(0, n);
  double drawnDepth(int n) =>
      (isStraight
          ? _along(path.depth(0), path.vDepth, aDepth, n)
          : path.depth(n)) -
      _up(n) * downAlong +
      _left(1, n);
  double drawnZ(int n) =>
      (isStraight ? _along(path.z(0), path.vz, az, n) : path.z(n)) -
      _up(n) * downAside +
      _left(2, n);
}
