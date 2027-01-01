import 'dart:math' as math;
import 'dart:typed_data';

import 'package:smashwell/render/turned_world/turned_place.dart';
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
/// If the forecast was wrong, the offset goes back to nothing in a few steps.
/// An arc ends as it began, also if the camera leaves the land. Only new ones
/// need land.
class BallArcs {
  BallArcs(Balance balance, List<ShardLayout> glass, {required this._viewEnd})
    : _radius = balance.physics.ballRadius,
      _ballGravity = balance.physics.ballGravity,
      _ahead = BallForecast(balance, glass),
      _arcs = [
        for (var i = 0; i < maxLiveBalls; i++)
          _Arc(BallForecast(balance, glass)),
      ];

  /// What is hit further away than this is not drawn.
  final double _viewEnd;
  final double _radius;

  /// That of the rules, along the flight.
  final double _ballGravity;

  /// A second look ahead, for when something broke. It changes places with that
  /// of a ball if it finds another end.
  BallForecast _ahead;
  final List<_Arc> _arcs;
  int _step = -1;

  /// The offset moves by no more than this in one step to make up for a wrong
  /// forecast: half of what the ball itself flies.
  static const mostCatchUp = 0.25;

  /// Steps in which it is made up for, if there is time.
  static const _blendSteps = 24;

  /// Steps over which a ball fades that ends before it reaches the ground.
  static const _fadeSteps = 12;

  /// A ball is not thrown higher in the picture than this, as metres up for
  /// each metre ahead. The edge is at 0.77.
  static const _highest = 0.6;

  void clear() {
    _step = -1;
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
    var changed = false;
    for (var i = 0; i < events.length && !changed; i++) {
      changed = switch (events[i]) {
        PaneBroken() || GemBroken() || PowerUpCollected() => true,
        PaneCracked(:final type) => type == null,
        _ => false,
      };
    }
    for (var i = 0; i < maxLiveBalls; i++) {
      final ball = state.balls[i];
      final arc = _arcs[i];
      if (!ball.active) {
        arc.id = -1;
      } else if (ball.id != arc.id) {
        arc.begin(ball, _step);
      } else {
        _follow(state, ball, arc, land, changed: changed);
        arc.note(ball);
      }
    }
    _keepTogether(state);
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
      arc.hits &&
      !arc.isStraight &&
      arc.strength * arc.rising > 0;

  void _follow(
    GameState state,
    BallState ball,
    _Arc arc,
    TurnedPlace? land, {
    required bool changed,
  }) {
    final path = arc.path;
    final n = _step - arc.start;
    arc.keep();
    if (arc.isGone) return;
    if (arc.isWaiting) {
      // It flew freely since the last step, so now its speed is known.
      arc.isWaiting = false;
      _plan(state, ball, arc, land, isNew: arc.isOnPath);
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
    if (arc.hits && n == arc.end + 1) {
      // The step of the hit. Glass may have been touched only in the forecast.
      if (isAsForecast) {
        // At a wall it may leave its path another way than it came.
        final isNew = arc.endsAtWall && arc.isOnPath;
        _ahead.look(
          state,
          ball,
          arc.born + path.most - _step,
          before: path,
          gone: n,
        );
        arc.path = _ahead;
        _ahead = path;
        _plan(state, ball, arc, land, isNew: isNew, looked: true);
      } else {
        // Anything left over from a wrong forecast is made up for after it.
        final isOnPath = arc.isOnPath;
        arc.isWaiting = true;
        isOnPath ? arc.setTo(0, 0, 0) : arc.flyOn(ball);
      }
      return;
    }
    if (!isAsForecast) {
      // Flies on as it did for one step, until its speed is known.
      arc
        ..isWaiting = true
        ..flyOn(ball);
      return;
    }
    if (changed) {
      _ahead.look(
        state,
        ball,
        arc.born + path.most - _step,
        before: path,
        gone: n,
      );
      if (!_endsAlike(path, n, _ahead)) {
        arc.path = _ahead;
        _ahead = path;
        _plan(state, ball, arc, land, isNew: false, looked: true);
        return;
      }
    }
    _place(arc, ball, n);
  }

  static const _same = 1e-6;

  /// Whether [now] says the same about the rest of a path as what was known
  /// [gone] steps ago.
  static bool _endsAlike(BallForecast before, int gone, BallForecast now) {
    if (before.contactId != now.contactId) return false;
    if (now.contactStep >= 0 && before.contactStep != now.contactStep + gone) {
      return false;
    }
    final wall = now.wallStep < 0 ? -1 : now.wallStep + gone;
    if ((before.wallStep <= gone ? -1 : before.wallStep) != wall) return false;
    var left = 0;
    for (var i = 0; i < before.passes.length; i++) {
      if (before.passes[i] > gone) left++;
    }
    return left == now.passes.length;
  }

  /// Chooses the way from here. A ball that [isNew] is on its path and may
  /// leave it in any direction. Any other goes on as it flew.
  void _plan(
    GameState state,
    BallState ball,
    _Arc arc,
    TurnedPlace? land, {
    required bool isNew,
    bool looked = false,
  }) {
    final path = arc.path;
    if (!looked) path.look(state, ball, arc.born + path.most - _step);
    arc
      ..start = _step
      ..hits = false
      ..endsAtWall = false
      ..end = path.steps
      ..isStraight = false
      ..isOnRules = false
      ..strength = 0
      ..rising = 0
      ..groundStep = -1
      ..startFrom(ball, isNew: isNew);
    if (land == null) {
      arc
        ..isOnRules = isNew
        ..blendOver(_blendSteps);
      if (path.contactStep > 0) {
        arc
          ..hits = true
          ..end = path.contactStep - 1;
      }
      _place(arc, ball, 0);
      return;
    }
    arc
      ..downAlong = land.down.along
      ..downAside = land.down.aside
      ..ax = 0
      ..az = 0
      ..aDepth = 0;
    final style = land.style;
    final contact = path.contactStep;
    final camera =
        state.cameraDepth + state.fallSpeed * contact / stepsPerSecond;
    final isSeen = contact > 0 && path.contactDepth - camera < _viewEnd;
    if (!isSeen) {
      _planFall(state, arc, land);
    } else if (path.wallStep < 0) {
      _planArc(state, arc, contact, style.ballGravity, style.mostRise);
    } else if (!_planLob(state, arc, style.ballGravity, style.mostRise)) {
      arc.endsAtWall = true;
      _planArc(state, arc, path.wallStep, style.ballGravity, style.mostRise);
    }
    _place(arc, ball, 0);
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
  void _planArc(
    GameState state,
    _Arc arc,
    int hit,
    double gravity,
    double mostRise,
  ) {
    arc
      ..hits = true
      ..isStraight = false
      ..end = hit - 1
      ..rising = hit - 1;
    _bend(state, arc, _strength(state, arc, arc.end, gravity, mostRise));
  }

  /// Gives an arc the strength [most], or less if it would touch something.
  void _bend(GameState state, _Arc arc, double most) {
    for (final share in _shares) {
      arc
        ..strength = most * share
        ..blendOver(math.min(_blendSteps, arc.end));
      if (_isClear(state, arc, arc.end)) return;
    }
  }

  /// One arc to a hit behind a bounce off the wall. False if there is none that
  /// bends down.
  bool _planLob(GameState state, _Arc arc, double gravity, double mostRise) {
    final path = arc.path;
    final end = path.contactStep - 1;
    final seconds = end / stepsPerSecond;
    if (end < 2) return false;
    double bend(double way, double speed) =>
        2 * (way - speed * seconds) / (seconds * seconds);
    arc
      ..hits = true
      ..isStraight = true
      ..end = end
      ..rising = end
      ..ax = bend(path.x(end) - path.x(0), path.vx)
      ..aDepth = bend(path.depth(end) - path.depth(0), path.vDepth)
      ..az = bend(path.z(end) - path.z(0), path.vz);
    // Thrown at the sky it bends down enough by itself. So it begins exactly at
    // the place that was tapped.
    final pull = arc.az * arc.downAside;
    final most = math.min(
      _strength(state, arc, end, gravity, mostRise),
      math.max<double>(0, gravity - pull),
    );
    for (final share in _shares) {
      arc.strength = most * share;
      if (pull + arc.strength < 0) return false;
      arc.blendOver(math.min(_blendSteps, end));
      if (_isClear(state, arc, end)) return true;
    }
    return false;
  }

  /// Nothing more to hit: down to the ground. If there is a hole in glass on
  /// the way, it flies through that first.
  void _planFall(GameState state, _Arc arc, TurnedPlace land) {
    final path = arc.path;
    final gravity = land.style.ballGravity;
    arc
      ..isStraight = path.wallStep >= 0
      ..aDepth = _ballGravity
      ..end = path.steps;
    final passes = path.passes;
    var last = 0;
    var found = false;
    for (var i = 1; i <= _holesTried + 1 && !found; i++) {
      final isLast = i > passes.length || i > _holesTried;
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
      rising == 0 ? arc.goOn() : arc.blendOver(math.min(_blendSteps, rising));
      last = 1;
      while (last < arc.end && arc.drawnZ(last) < land.style.metresAbove) {
        last++;
      }
      // One that is thrown at the top of the picture could not rise first.
      found = arc.strength > gravity / 2 && _isClear(state, arc, last);
    }
    _findGround(arc, land);
  }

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

  /// Whether the ball touches nothing in the picture up to step [last] that it
  /// does not touch by the rules.
  bool _isClear(GameState state, _Arc arc, int last) {
    final path = arc.path;
    for (var n = 1; n <= last; n++) {
      final met = path.meets(
        state,
        n,
        x: arc.drawnX(n - 1),
        depth: arc.drawnDepth(n - 1),
        z: arc.drawnZ(n - 1),
        toX: arc.drawnX(n),
        toDepth: arc.drawnDepth(n),
        toZ: arc.drawnZ(n),
        except: path.contactId,
      );
      if (met >= 0) return false;
    }
    return true;
  }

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

  /// Whether it ends with a hit, in the step after [end].
  bool hits = false;
  bool endsAtWall = false;
  int end = 0;

  /// It flies from its start with an even pull, and not along its path.
  bool isStraight = false;
  double ax = 0;
  double aDepth = 0;
  double az = 0;

  /// Whether it goes down to the ground.
  bool get falls => !hits && strength > 0;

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

  void begin(BallState ball, int step) {
    this
      ..id = ball.id
      ..born = step
      ..isWaiting = true
      ..isGone = false
      ..fade = 1
      ..setTo(0, 0, 0)
      ..keep()
      ..note(ball);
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
    for (var axis = 0; axis < 3; axis++) {
      final at = _of(ball, axis) + _now[axis];
      _flown[axis] = at - _drawn[axis];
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
    _isNew = isNew;
    _blend = 0;
  }

  bool _isNew = true;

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

  /// Comes from the way before to this one within [steps], or more if it would
  /// have to jump or to turn sharply.
  void blendOver(int steps) {
    if (_isNew) return;
    for (var axis = 0; axis < 3; axis++) {
      _restMoves[axis] = _flown[axis] - _pathMove(axis) - _ownMove(axis);
    }
    // The most that the curve of [_left] can ask for in one step.
    final rest = _length(_rest);
    final most = math.max(1.5 * rest, 4 * _length(_restMoves) + rest);
    _blend = math.max(math.max(1, steps), (most / BallArcs.mostCatchUp).ceil());
  }

  /// Flies on from the way before, and never comes to this one.
  void goOn() {
    if (_isNew) return;
    for (var axis = 0; axis < 3; axis++) {
      _restMoves[axis] = _flown[axis] - _pathMove(axis);
    }
    _blend = -1;
  }

  double _left(int axis, int n) {
    if (_isNew) return 0;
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
