import 'dart:math' as math;

import 'package:smashwell_core/src/balance/balance.dart';
import 'package:smashwell_core/src/sim/aim.dart';
import 'package:smashwell_core/src/sim/fixed_step.dart';
import 'package:smashwell_core/src/sim/game_event.dart';
import 'package:smashwell_core/src/sim/game_sim.dart';
import 'package:smashwell_core/src/sim/game_state.dart';
import 'package:smashwell_core/src/sim/kinds.dart';

/// Plays the same 30-second run every time, through the same interface as the
/// real rules. Input is ignored. For another run, make a new one.
///
/// The script says when things are thrown, what each throw hits and which
/// shards fall. Costs, gains, speeds and durations come from the [Balance].
/// Nothing is worked out from collisions, and balls fly in straight lines.
/// It has one room, in which it ends, so it never sends a [RoomEnded].
class ScriptedGameSim implements GameSim {
  ScriptedGameSim(this._balance) {
    _state
      ..ballCount = _balance.startBalls
      ..fallSpeed = _balance.worldSpeed(_state.world)
      ..roomEndDepth = _balance.roomDepth(_state.world);
    _placeEverything();
  }

  final Balance _balance;
  final _state = MutableGameState();
  final List<_Flight?> _flights = List.filled(maxLiveBalls, null);
  final List<GameEvent> _events = [];
  int _nextShot = 0;
  int _nextBallId = 0;

  PhysicsBalance get _physics => _balance.physics;

  @override
  GameState get state => _state;

  @override
  void throwBall(Aim aim) {}

  @override
  void usePowerUp() {}

  @override
  void continueRun() {}

  @override
  List<GameEvent> step() {
    if (_state.phase == RunPhase.ended) {
      _state.previousCameraDepth = _state.cameraDepth;
      return const [];
    }
    _removePassed();
    _state.step++;
    if (_state.step == 1) {
      _events
        ..add(WorldEntered(world: _state.world))
        ..add(RoomEntered(world: _state.world, room: _state.room));
    }
    _updatePowerUp();
    _state
      ..previousCameraDepth = _state.cameraDepth
      ..cameraDepth = _cameraDepthAt(_state.step);
    _moveBalls();
    _throwBalls();
    _passThings();
    if (_state.step == _lastStep) _endRun();
    if (_events.isEmpty) return const [];
    final happened = List<GameEvent>.unmodifiable(_events);
    _events.clear();
    return happened;
  }

  /// Drops what was hit, missed or reached in an earlier step. It had to stay
  /// listed until the caller had seen its events.
  void _removePassed() {
    final depth = _state.cameraDepth;
    _state
      ..livePanes.removeWhere((pane) => pane.depth <= depth)
      ..liveGems.removeWhere((gem) => gem.isBroken || gem.depth <= depth)
      ..livePowerUps.removeWhere(
        (item) => item.isCollected || item.depth <= depth,
      );
  }

  /// The camera's depth after [step], with Feather used on time. Worked out
  /// from the step count, because adding up steps would drift.
  double _cameraDepthAt(int step) {
    final feather = stepsIn(_balance.powerUpSeconds(PowerUpKind.feather));
    final slowSteps = (step - _useFeatherStep + 1).clamp(0, feather);
    final slowed = slowSteps * (1 - _balance.featherSpeedFactor);
    return (step - slowed) *
        _balance.roomDepth(_state.world) /
        (_balance.roomSeconds * stepsPerSecond);
  }

  void _placeEverything() {
    var id = 1;
    for (final pane in _panes) {
      _state.livePanes.add(
        MutablePane(
          id: id++,
          type: pane.type,
          depth: _cameraDepthAt(pane.arrives),
          pattern: 1,
          angle: pane.angle,
          hitsLeft: pane.type == PaneType.thick ? _balance.thickPaneHits : 1,
        ),
      );
    }
    for (final gem in _gems) {
      _state.liveGems.add(
        MutableGem(
          id: id++,
          kind: gem.kind,
          x: gem.x,
          depth: _cameraDepthAt(gem.arrives),
          z: gem.z,
        ),
      );
    }
    _state.livePowerUps.add(
      MutablePowerUp(
        id: id,
        kind: PowerUpKind.feather,
        x: _feather.x,
        depth: _cameraDepthAt(_feather.arrives),
        z: _feather.z,
      ),
    );
  }

  void _updatePowerUp() {
    if (_state.activePowerUp case final active?) {
      if (--_state.activePowerUpStepsLeft == 0) {
        _state
          ..activePowerUp = null
          ..fallSpeed = _balance.worldSpeed(_state.world);
        _events.add(PowerUpEnded(kind: active));
      }
    }
    if (_state.step == _useFeatherStep) {
      const kind = PowerUpKind.feather;
      _state
        ..heldPowerUp = null
        ..activePowerUp = kind
        ..activePowerUpStepsLeft = stepsIn(_balance.powerUpSeconds(kind))
        ..fallSpeed =
            _balance.worldSpeed(_state.world) * _balance.featherSpeedFactor;
      _events.add(const PowerUpUsed(kind: kind));
    }
  }

  void _throwBalls() {
    if (_nextShot == _shots.length || _shots[_nextShot].step != _state.step) {
      return;
    }
    final shot = _shots[_nextShot++];
    final count = _state.ballsPerThrow;
    final spread = count > 1 ? _physics.extraBallSpread : 0.0;
    var x = shot.x;
    var z = shot.z;
    final double depth;
    switch (shot.target) {
      case _Target.pane:
        // The ball touches the glass before its middle reaches it.
        depth =
            _state.livePanes.firstWhere((p) => p.id == shot.number).depth -
            _physics.ballRadius;
      case _Target.nextGem:
        final gem = _nextGem;
        (x, depth, z) = (gem.x, gem.depth, gem.z);
      case _Target.powerUp:
        final item = _state.livePowerUps.first;
        (x, depth, z) = (item.x, item.depth, item.z);
      case _Target.wall:
        final reach = _physics.shaftRadius - _physics.ballRadius - spread;
        (x, z) = (x * reach, z * reach);
        depth = _state.cameraDepth + _wallDistance;
    }
    final down = depth - _state.cameraDepth;
    final flightSteps = math.max(1, stepsIn(_flightSeconds(x, down, z)));
    for (var i = 0; i < count; i++) {
      final angle = i * 2 * math.pi / count;
      final dx = math.cos(angle) * spread;
      final dz = math.sin(angle) * spread;
      final place = _freePlace();
      _state.balls[place].start(
        id: _nextBallId++,
        x: dx,
        depth: _state.cameraDepth,
        z: dz,
      );
      _flights[place] = _Flight(
        // Only the first ball of a throw reports the hit.
        shot: i == 0 ? shot : null,
        target: shot.target,
        paneId: shot.target == _Target.pane ? shot.number : null,
        hitStep: _state.step + flightSteps,
        endStep: _state.step + stepsIn(_physics.ballLifeSeconds),
        dx: x / flightSteps,
        dDepth: down / flightSteps,
        dz: z / flightSteps,
      );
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

  /// Time until a ball meets a target [down] metres below, when the ball moves
  /// at its fixed speed as seen from the falling camera.
  double _flightSeconds(double x, double down, double z) {
    // Solves x² + z² + (down - fall t)² = (speed t)² for t.
    final speed = _physics.ballSpeedRelativeToCamera;
    final fall = _state.fallSpeed;
    final a = speed * speed - fall * fall;
    final b = down * fall;
    final c = x * x + z * z + down * down;
    return (math.sqrt(b * b + a * c) - b) / a;
  }

  MutableGem get _nextGem => _state.liveGems.firstWhere((g) => !g.isBroken);

  /// An unused place in the pool, or the one with the oldest ball.
  int _freePlace() {
    final balls = _state.balls;
    var oldest = 0;
    for (var i = 0; i < balls.length; i++) {
      if (!balls[i].active) return i;
      if (balls[i].id < balls[oldest].id) oldest = i;
    }
    return oldest;
  }

  void _moveBalls() {
    for (var i = 0; i < maxLiveBalls; i++) {
      final ball = _state.balls[i];
      if (!ball.active) continue;
      final flight = _flights[i]!;
      ball
        ..keepPosition()
        ..x += flight.dx
        ..depth += flight.dDepth
        ..z += flight.dz;
      if (_state.step == flight.hitStep) {
        final broke = _hit(flight, ball);
        final kept = broke ? _physics.ballSpeedKept : _physics.ballBounce;
        if (flight.target == _Target.wall) {
          flight
            ..dx *= -kept
            ..dz *= -kept;
        } else {
          flight
            ..dx *= kept
            ..dDepth *= broke ? kept : -kept
            ..dz *= kept;
        }
      } else if (_state.step > flight.hitStep && _isDone(ball, flight)) {
        ball.active = false;
      }
    }
  }

  /// After its hit, a ball goes when it would meet something else.
  bool _isDone(MutableBall ball, _Flight flight) {
    final reach = _physics.shaftRadius - _physics.ballRadius;
    if (_state.step >= flight.endStep ||
        ball.depth < _state.cameraDepth ||
        ball.x * ball.x + ball.z * ball.z > reach * reach) {
      return true;
    }
    for (final pane in _state.livePanes) {
      if (pane.id != flight.paneId &&
          pane.depth > ball.previousDepth &&
          pane.depth <= ball.depth) {
        return true;
      }
    }
    return false;
  }

  /// Reports what a ball hit. False if it bounces off.
  bool _hit(_Flight flight, MutableBall ball) {
    final shot = flight.shot;
    switch (flight.target) {
      case _Target.wall:
        return false;
      case _Target.pane:
        if (shot == null) return true;
        final pane = _state.livePanes.firstWhere((p) => p.id == shot.number);
        pane.hitsLeft--;
        if (shot.released.isEmpty) {
          _events.add(
            PaneCracked(
              paneId: pane.id,
              type: pane.type,
              hitsLeft: pane.hitsLeft,
              x: ball.x,
              depth: pane.depth,
              z: ball.z,
            ),
          );
          return false;
        }
        _break(pane, shot.released, BreakCause.ball, ball.x, ball.z);
      case _Target.nextGem:
        if (shot == null) return true;
        final gem = _nextGem..isBroken = true;
        final gained = _balance.gemBalls(gem.kind);
        _state
          ..ballCount += gained
          ..streak += 1;
        _events.add(
          GemBroken(
            gemId: gem.id,
            kind: gem.kind,
            ballsGained: gained,
            ballsLeft: _state.ballCount,
            streak: _state.streak,
            x: gem.x,
            depth: gem.depth,
            z: gem.z,
          ),
        );
        _updateStreakLevel();
      case _Target.powerUp:
        if (shot == null) return true;
        final item = _state.livePowerUps.first..isCollected = true;
        _state.heldPowerUp = item.kind;
        _events.add(
          PowerUpCollected(
            powerUpId: item.id,
            kind: item.kind,
            x: item.x,
            depth: item.depth,
            z: item.z,
          ),
        );
    }
    return true;
  }

  void _break(
    MutablePane pane,
    List<int> shards,
    BreakCause cause,
    double x,
    double z,
  ) {
    shards.forEach(pane.release);
    _events.add(
      PaneBroken(
        paneId: pane.id,
        type: pane.type,
        cause: cause,
        releasedShards: shards,
        x: x,
        depth: pane.depth,
        z: z,
      ),
    );
  }

  /// Handles what the camera reaches in this step.
  void _passThings() {
    for (final gem in _state.liveGems) {
      if (gem.isBroken || gem.depth > _state.cameraDepth) continue;
      _events.add(GemMissed(gemId: gem.id, kind: gem.kind));
      _resetStreak();
    }
    for (final (i, script) in _panes.indexed) {
      if (!script.crash || script.arrives != _state.step) continue;
      final pane = _state.livePanes.firstWhere((p) => p.id == i + 1);
      final before = _state.ballCount;
      _state.ballCount = math.max(0, before - _balance.crashCost);
      _events.add(
        Crashed(
          paneId: pane.id,
          type: pane.type,
          ballsLost: before - _state.ballCount,
          ballsLeft: _state.ballCount,
        ),
      );
      _break(
        pane,
        List.unmodifiable([
          for (var id = 0; id < _shardCount; id++)
            if (!pane.isReleased(id)) id,
        ]),
        BreakCause.crash,
        0,
        0,
      );
      _resetStreak();
    }
  }

  void _resetStreak() {
    _state.streak = 0;
    _updateStreakLevel();
  }

  void _updateStreakLevel() {
    final level = _balance.streakLevel(_state.streak);
    if (level == _state.streakLevel) return;
    _state.streakLevel = level;
    _events.add(
      StreakLevelChanged(level: level, ballsPerThrow: _state.ballsPerThrow),
    );
  }

  void _endRun() {
    // The last pane takes the last balls. See _panes.
    _state
      ..phase = RunPhase.ended
      ..endReason = RunEndReason.crash;
    for (final ball in _state.balls) {
      ball.active = false;
    }
    _events.add(
      RunEnded(
        depth: _state.cameraDepth,
        world: _state.world,
        room: _state.room,
        steps: _state.step,
      ),
    );
  }
}

/// How one ball moves, in metres per step.
class _Flight {
  _Flight({
    required this.shot,
    required this.target,
    required this.paneId,
    required this.hitStep,
    required this.endStep,
    required this.dx,
    required this.dDepth,
    required this.dz,
  });

  final _Shot? shot;
  final _Target target;
  final int? paneId;
  final int hitStep;
  final int endStep;
  double dx;
  double dDepth;
  double dz;
}

enum _Target { pane, nextGem, powerUp, wall }

/// A throw at [step].
class _Shot {
  const _Shot.pane(
    this.step,
    this.number, {
    this.x = 0,
    this.z = 0,
    this.released = const [],
  }) : target = _Target.pane;

  const _Shot.gem(this.step)
    : target = _Target.nextGem,
      number = 0,
      x = 0,
      z = 0,
      released = const [];

  const _Shot.powerUp(this.step)
    : target = _Target.powerUp,
      number = 0,
      x = 0,
      z = 0,
      released = const [];

  /// Hits nothing. ([x], [z]) is the direction, with length 1.
  const _Shot.wall(this.step, this.x, this.z)
    : target = _Target.wall,
      number = 0,
      released = const [];

  final int step;
  final _Target target;

  /// The pane, counted from 1.
  final int number;
  final double x;
  final double z;

  /// What a hit on a pane releases. Empty if the pane only cracks.
  final List<int> released;
}

typedef _PaneScript = ({int arrives, PaneType type, double angle, bool crash});
typedef _GemScript = ({int arrives, GemKind kind, double x, double z});

const _lastStep = 1800;
const _useFeatherStep = 600;

/// Shards in break pattern 1, the only one made so far.
const _shardCount = 22;

/// How far below the camera a missed ball meets the wall, in metres.
const _wallDistance = 4.0;

/// Steps between throws in a burst of tapping.
const _burstGap = 8;

const _panes = <_PaneScript>[
  (arrives: 300, type: PaneType.flat, angle: 0, crash: false),
  (arrives: 420, type: PaneType.flat, angle: 1.2, crash: false),
  (arrives: 600, type: PaneType.flat, angle: 2.5, crash: false),
  (arrives: 780, type: PaneType.thick, angle: 0.7, crash: false),
  (arrives: 960, type: PaneType.flat, angle: 4, crash: false),
  (arrives: 1140, type: PaneType.flat, angle: 5.3, crash: false),
  (arrives: 1320, type: PaneType.flat, angle: 3, crash: true),
  (arrives: 1560, type: PaneType.flat, angle: 1.9, crash: false),
  (arrives: _lastStep, type: PaneType.flat, angle: 0.4, crash: true),
];

const _gems = <_GemScript>[
  (arrives: 240, kind: GemKind.amber, x: 1.1, z: 0.6),
  (arrives: 360, kind: GemKind.amber, x: -1, z: 0.9),
  (arrives: 480, kind: GemKind.jade, x: 0.4, z: -1.3),
  (arrives: 660, kind: GemKind.amber, x: -1.2, z: -0.4),
  (arrives: 840, kind: GemKind.amber, x: 0.8, z: 0.8),
  (arrives: 900, kind: GemKind.amber, x: -0.6, z: 1.1),
  (arrives: 1020, kind: GemKind.amber, x: 1.1, z: -0.7),
  (arrives: 1080, kind: GemKind.star, x: -0.9, z: -1),
  (arrives: 1200, kind: GemKind.amber, x: 1.4, z: 1.2),
  (arrives: 1440, kind: GemKind.amber, x: -0.5, z: -1.2),
];

const ({int arrives, double x, double z}) _feather = (
  arrives: 540,
  x: -1.1,
  z: 0.5,
);

const _centreShards = [0, 1, 2, 3, 4, 5, 6, 7];

final _shots = List<_Shot>.unmodifiable([
  const _Shot.gem(120),
  const _Shot.pane(180, 1, released: _centreShards),
  const _Shot.gem(240),
  const _Shot.pane(
    300,
    2,
    x: 0.3,
    z: -0.2,
    released: [..._centreShards, 8, 11],
  ),
  const _Shot.wall(330, 0.28, 0.96),
  const _Shot.gem(360),
  const _Shot.powerUp(420),
  const _Shot.pane(480, 3, x: -0.2, z: 0.2, released: _centreShards),
  const _Shot.gem(540),
  const _Shot.pane(660, 4, x: 0.2, z: 0.1),
  const _Shot.pane(690, 4, x: 0.1, z: -0.1, released: _centreShards),
  const _Shot.gem(732),
  const _Shot.gem(780),
  const _Shot.pane(828, 5, x: 0.2, z: 0.2, released: [..._centreShards, 9, 14]),
  const _Shot.gem(900),
  const _Shot.gem(960),
  const _Shot.pane(1020, 6, z: -0.2, released: _centreShards),
  const _Shot.wall(1152, -0.28, -0.96),
  const _Shot.pane(1206, 7, x: 0.4, z: -1.9, released: [3, 4, 10, 13, 16]),
  const _Shot.gem(1350),
  const _Shot.pane(1370, 8, x: -0.2, released: _centreShards),
  // Two bursts of fast tapping that spend nearly every ball.
  for (var i = 0; i < 15; i++)
    _Shot.wall(1380 + i * _burstGap, 0.28, i.isEven ? 0.96 : -0.96),
  for (var i = 0; i < 20; i++)
    _Shot.wall(1566 + i * _burstGap, -0.28, i.isEven ? 0.96 : -0.96),
]);
