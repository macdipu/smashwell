import 'dart:math' as math;

import 'package:smashwell_core/src/balance/balance.dart';
import 'package:smashwell_core/src/sim/aim.dart';
import 'package:smashwell_core/src/sim/fixed_step.dart';
import 'package:smashwell_core/src/sim/game_event.dart';
import 'package:smashwell_core/src/sim/game_sim.dart';
import 'package:smashwell_core/src/sim/game_state.dart';
import 'package:smashwell_core/src/sim/kinds.dart';
import 'package:smashwell_core/src/sim/sweep.dart';
import 'package:smashwell_core/src/sim/throw_limit.dart';

/// Where a pane is, and its size. Its [depth] is halfway through the glass.
class PanePlacement {
  const PanePlacement({
    required this.type,
    required this.depth,
    required this.thickness,
    this.pattern = 1,
    this.angle = 0,
  });

  final PaneType type;
  final double depth;
  final double thickness;
  final int pattern;
  final double angle;
}

/// Where a gem is, and its size.
class GemPlacement {
  const GemPlacement({
    required this.kind,
    required this.x,
    required this.depth,
    required this.z,
    required this.radius,
  });

  final GemKind kind;
  final double x;
  final double depth;
  final double z;
  final double radius;
}

/// The real rules.
///
/// So far: falling, throwing and moving balls (T011). Every ball bounces off
/// all it meets. Glass does not break, gems pay nothing and the camera falls
/// through everything. T012 changes [_hitPane], T013 changes [_hitGem], and
/// both add what the camera meets after the balls have moved in [step].
class WellGameSim implements GameSim {
  WellGameSim(
    this._balance, {
    Iterable<PanePlacement> panes = const [],
    Iterable<GemPlacement> gems = const [],
  }) : _limit = ThrowLimit(_balance.maxThrowsPerSecond),
       _taps = List.filled(_balance.maxThrowsPerSecond, null) {
    _state
      ..ballCount = _balance.startBalls
      ..fallSpeed = _balance.worldSpeed(_state.world)
      ..roomEndDepth = _balance.roomDepth(_state.world);
    _place(panes, gems);
  }

  final Balance _balance;
  final ThrowLimit _limit;
  final _state = MutableGameState();
  final List<GameEvent> _events = [];

  /// Throws asked for since the last step. More than this many could never be
  /// allowed in one step.
  final List<Aim?> _taps;
  int _tapCount = 0;
  int _nextBallId = 0;

  PhysicsBalance get _physics => _balance.physics;

  /// How far from the middle of the shaft the middle of a ball can be.
  double get _reach => _physics.shaftRadius - _physics.ballRadius;

  @override
  GameState get state => _state;

  @override
  void throwBall(Aim aim) {
    if (_tapCount < _taps.length) _taps[_tapCount++] = aim;
  }

  @override
  void usePowerUp() {}

  @override
  void continueRun() {}

  @override
  List<GameEvent> step() {
    _removePassed();
    _state.step++;
    if (_state.step == 1) {
      _events
        ..add(WorldEntered(world: _state.world))
        ..add(RoomEntered(world: _state.world, room: _state.room));
    }
    _state
      ..previousCameraDepth = _state.cameraDepth
      ..cameraDepth = _cameraDepthAt(_state.step);
    for (var i = 0; i < maxLiveBalls; i++) {
      final ball = _state.balls[i];
      if (ball.active) _moveBall(ball);
    }
    _throwBalls();
    if (_events.isEmpty) return const [];
    final happened = List<GameEvent>.unmodifiable(_events);
    _events.clear();
    return happened;
  }

  void _place(Iterable<PanePlacement> panes, Iterable<GemPlacement> gems) {
    var id = 1;
    for (final pane in panes) {
      _state.livePanes.add(
        MutablePane(
          id: id++,
          type: pane.type,
          depth: pane.depth,
          thickness: pane.thickness,
          pattern: pane.pattern,
          angle: pane.angle,
          hitsLeft: switch (pane.type) {
            PaneType.flat => 1,
            PaneType.thick => _balance.thickPaneHits,
          },
        ),
      );
    }
    for (final gem in gems) {
      _state.liveGems.add(
        MutableGem(
          id: id++,
          kind: gem.kind,
          x: gem.x,
          depth: gem.depth,
          z: gem.z,
          radius: gem.radius,
        ),
      );
    }
    _state.livePanes.sort((a, b) => a.depth.compareTo(b.depth));
    _state.liveGems.sort((a, b) => a.depth.compareTo(b.depth));
  }

  /// Drops what the camera reached in an earlier step. It had to stay listed
  /// until the caller had seen its events.
  void _removePassed() {
    final panes = _state.livePanes;
    while (panes.isNotEmpty && panes.first.depth <= _state.cameraDepth) {
      panes.removeAt(0);
    }
    final gems = _state.liveGems;
    while (gems.isNotEmpty && gems.first.depth <= _state.cameraDepth) {
      gems.removeAt(0);
    }
  }

  /// Worked out from the step count, because adding up steps would drift.
  double _cameraDepthAt(int step) =>
      step *
      _balance.roomDepth(_state.world) /
      (_balance.roomSeconds * stepsPerSecond);

  /// Makes the throws asked for, as far as the rules allow. The rest are
  /// forgotten.
  void _throwBalls() {
    for (var i = 0; i < _tapCount; i++) {
      final aim = _taps[i]!;
      _taps[i] = null;
      if (_state.ballCount >= _balance.throwCost &&
          _limit.allows(_state.step)) {
        _limit.add(_state.step);
        _throw(aim);
      }
    }
    _tapCount = 0;
  }

  void _throw(Aim aim) {
    final count = _state.ballsPerThrow;
    // The circle is level, so no ball starts above the camera or below a pane,
    // and the balls land the full spread apart on a pane.
    final spread = count > 1 ? math.min(_physics.extraBallSpread, _reach) : 0.0;
    final speed = _physics.ballSpeedRelativeToCamera;
    for (var i = 0; i < count; i++) {
      final angle = i * 2 * math.pi / count;
      _freeBall()
        ..start(
          id: _nextBallId++,
          x: math.cos(angle) * spread,
          depth: _state.cameraDepth,
          z: math.sin(angle) * spread,
        )
        ..velocityX = aim.x * speed
        ..velocityDepth = aim.depth * speed + _state.fallSpeed
        ..velocityZ = aim.z * speed
        ..lastStep = _state.step + stepsIn(_physics.ballLifeSeconds);
    }
    _state.ballCount -= _balance.throwCost;
    _events.add(
      BallThrown(
        ballsInThrow: count,
        cost: _balance.throwCost,
        ballsLeft: _state.ballCount,
      ),
    );
  }

  /// An unused place in the pool, or the oldest ball.
  MutableBall _freeBall() {
    final balls = _state.balls;
    var oldest = balls[0];
    for (var i = 0; i < maxLiveBalls; i++) {
      final ball = balls[i];
      if (!ball.active) return ball;
      if (ball.id < oldest.id) oldest = ball;
    }
    return oldest;
  }

  /// Moves a ball through one step, from contact to contact.
  void _moveBall(MutableBall ball) {
    ball.keepPosition();
    // Half before and half after moving gives the exact curve.
    final halfGravity = _physics.ballGravity / (2 * stepsPerSecond);
    ball.velocityDepth += halfGravity;
    var left = 1 / stepsPerSecond;
    for (var i = 0; i < _maxContacts; i++) {
      final used = _moveToContact(ball, left);
      left -= used;
      if (left <= 0) break;
    }
    ball.velocityDepth += halfGravity;
    if (_state.step >= ball.lastStep ||
        ball.depth + _physics.ballRadius < _state.cameraDepth) {
      ball.active = false;
    }
  }

  /// Moves a ball for [seconds], or up to the first thing it meets, and lets it
  /// hit that. Returns the time used.
  double _moveToContact(MutableBall ball, double seconds) {
    final radius = _physics.ballRadius;
    var first = timeToWall(
      x: ball.x,
      z: ball.z,
      vx: ball.velocityX,
      vz: ball.velocityZ,
      reach: _reach,
    );
    MutablePane? hitPane;
    MutableGem? hitGem;
    final panes = _state.livePanes;
    for (var i = 0; i < panes.length; i++) {
      final pane = panes[i];
      final time = timeToFaces(
        depth: ball.depth,
        speed: ball.velocityDepth,
        top: pane.depth - pane.thickness / 2 - radius,
        bottom: pane.depth + pane.thickness / 2 + radius,
      );
      if (time < first) {
        first = time;
        hitPane = pane;
      }
    }
    final gems = _state.liveGems;
    for (var i = 0; i < gems.length; i++) {
      final gem = gems[i];
      if (gem.isBroken) continue;
      final time = timeToSphere(
        dx: ball.x - gem.x,
        dDepth: ball.depth - gem.depth,
        dz: ball.z - gem.z,
        vx: ball.velocityX,
        vDepth: ball.velocityDepth,
        vz: ball.velocityZ,
        reach: gem.radius + radius,
      );
      if (time < first) {
        first = time;
        hitGem = gem;
      }
    }
    final isHit = first <= seconds;
    final used = isHit ? first : seconds;
    ball
      ..x += ball.velocityX * used
      ..depth += ball.velocityDepth * used
      ..z += ball.velocityZ * used;
    _keepInShaft(ball);
    if (!isHit) return seconds;
    // Gems are tested last, so a gem found is nearer than any pane found.
    if (hitGem != null) {
      _hitGem(ball, hitGem);
    } else if (hitPane != null) {
      _hitPane(ball, hitPane);
    } else {
      _hitWall(ball);
    }
    return used;
  }

  /// Takes back what rounding, or sliding exactly along the wall, moved a ball
  /// into it.
  void _keepInShaft(MutableBall ball) {
    final square = ball.x * ball.x + ball.z * ball.z;
    if (square <= _reach * _reach) return;
    final scale = _reach / math.sqrt(square);
    ball
      ..x *= scale
      ..z *= scale;
  }

  void _hitWall(MutableBall ball) => _bounce(ball, -ball.x, 0, -ball.z);

  /// The face that is hit always faces the ball, from above or below. Only the
  /// sign is used, because the square of a very small speed is 0.
  void _hitPane(MutableBall ball, MutablePane pane) =>
      _bounce(ball, 0, -ball.velocityDepth.sign, 0);

  void _hitGem(MutableBall ball, MutableGem gem) =>
      _bounce(ball, ball.x - gem.x, ball.depth - gem.depth, ball.z - gem.z);

  /// Mirrors the movement at a surface that faces ([nx], [nDepth], [nz]), of
  /// any length but 0, and slows it.
  void _bounce(MutableBall ball, double nx, double nDepth, double nz) {
    final square = nx * nx + nDepth * nDepth + nz * nz;
    final into =
        ball.velocityX * nx + ball.velocityDepth * nDepth + ball.velocityZ * nz;
    final turn = 2 * into / square;
    final kept = _physics.ballBounce;
    ball
      ..velocityX = (ball.velocityX - turn * nx) * kept
      ..velocityDepth = (ball.velocityDepth - turn * nDepth) * kept
      ..velocityZ = (ball.velocityZ - turn * nz) * kept;
  }
}

/// Contacts handled for one ball in one step. A ball that is wedged in tighter
/// than this waits at its last contact until the next step.
const _maxContacts = 8;
