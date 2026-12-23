import 'dart:math' as math;

import 'package:smashwell_core/src/balance/balance.dart';
import 'package:smashwell_core/src/random/seeded_random.dart';
import 'package:smashwell_core/src/sim/aim.dart';
import 'package:smashwell_core/src/sim/fixed_step.dart';
import 'package:smashwell_core/src/sim/game_event.dart';
import 'package:smashwell_core/src/sim/game_sim.dart';
import 'package:smashwell_core/src/sim/game_state.dart';
import 'package:smashwell_core/src/sim/kinds.dart';
import 'package:smashwell_core/src/sim/shard_layout.dart';
import 'package:smashwell_core/src/sim/sweep.dart';
import 'package:smashwell_core/src/sim/throw_limit.dart';

/// Where a pane is. Its [depth] is halfway through the glass. The rest comes
/// from the shard files and the seed.
class PanePlacement {
  const PanePlacement({required this.type, required this.depth});

  final PaneType type;
  final double depth;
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
/// So far: falling, throwing and moving balls (T011), and breaking glass
/// (T012). Balls bounce off gems, gems pay nothing and the camera falls through
/// everything. T013 changes [_hitGem], and adds what the camera meets after the
/// balls have moved in [step]. [MutablePane.blocks] tells it whether a pane is
/// in the way.
class WellGameSim implements GameSim {
  /// The same [seed], placements and input always give the same run. [glass]
  /// has the break patterns of every type of pane used.
  WellGameSim(
    this._balance, {
    required int seed,
    Iterable<ShardLayout> glass = const [],
    Iterable<PanePlacement> panes = const [],
    Iterable<GemPlacement> gems = const [],
  }) : _limit = ThrowLimit(_balance.maxThrowsPerSecond),
       _taps = List.filled(_balance.maxThrowsPerSecond, null) {
    _state
      ..ballCount = _balance.startBalls
      ..fallSpeed = _balance.worldSpeed(_state.world)
      ..roomEndDepth = _balance.roomDepth(_state.world);
    _placePanes(panes, glass, SeededRandom(seed, stream: _glassStream));
    _placeGems(gems);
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

  /// Panes and gems never share an ID.
  int _nextThingId = 1;

  /// The shard found by the last [_timeToPane], or -1 for a whole pane.
  int _shardFound = -1;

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

  /// Gives every pane a pattern and a turn. Panes are taken from the top down,
  /// so the order they are given in does not matter.
  void _placePanes(
    Iterable<PanePlacement> panes,
    Iterable<ShardLayout> glass,
    SeededRandom random,
  ) {
    for (final layout in glass) {
      if (layout.radius != _physics.shaftRadius) {
        throw ArgumentError(
          'The ${layout.type.name} glass has radius ${layout.radius}, but the '
          'shaft has ${_physics.shaftRadius}',
        );
      }
    }
    final patterns = {
      for (final type in PaneType.values)
        type: [
          for (final layout in glass)
            if (layout.type == type) layout,
        ]..sort((a, b) => a.pattern.compareTo(b.pattern)),
    };
    for (final MapEntry(key: type, value: layouts) in patterns.entries) {
      for (var i = 1; i < layouts.length; i++) {
        if (layouts[i].pattern == layouts[i - 1].pattern) {
          throw ArgumentError(
            'Two shard files for ${type.name} glass, pattern '
            '${layouts[i].pattern}',
          );
        }
      }
    }
    final ordered = panes.toList()..sort((a, b) => a.depth.compareTo(b.depth));
    for (final pane in ordered) {
      final choices = patterns[pane.type]!;
      if (choices.isEmpty) {
        throw ArgumentError('No shard file for ${pane.type.name} glass');
      }
      final layout = choices[random.nextInt(choices.length)];
      _state.livePanes.add(
        MutablePane(
          id: _nextThingId++,
          type: pane.type,
          depth: pane.depth,
          pattern: layout.pattern,
          angle: random.nextDouble() * 2 * math.pi,
          hitsLeft: switch (pane.type) {
            PaneType.flat => 1,
            PaneType.thick => _balance.thickPaneHits,
          },
          glass: layout,
        ),
      );
    }
  }

  void _placeGems(Iterable<GemPlacement> gems) {
    for (final gem in gems) {
      _state.liveGems.add(
        MutableGem(
          id: _nextThingId++,
          kind: gem.kind,
          x: gem.x,
          depth: gem.depth,
          z: gem.z,
          radius: gem.radius,
        ),
      );
    }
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
    var hitShard = -1;
    MutableGem? hitGem;
    final panes = _state.livePanes;
    for (var i = 0; i < panes.length; i++) {
      final pane = panes[i];
      final time = _timeToPane(ball, pane, seconds);
      if (time < first) {
        first = time;
        hitPane = pane;
        hitShard = _shardFound;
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
      _hitPane(ball, hitPane, hitShard);
    } else {
      _hitWall(ball);
    }
    return used;
  }

  /// Time until a ball meets what is left of a pane. Contacts after [seconds]
  /// may be left out.
  double _timeToPane(MutableBall ball, MutablePane pane, double seconds) {
    final glass = pane.glass!;
    final half = glass.thickness / 2;
    final reach = half + _physics.ballRadius;
    _shardFound = -1;
    if (pane.isWhole) {
      // It fills the shaft, so only its faces can be met.
      return timeToFaces(
        depth: ball.depth,
        speed: ball.velocityDepth,
        top: pane.depth - reach,
        bottom: pane.depth + reach,
      );
    }
    final depth = ball.depth - pane.depth;
    final end = depth + ball.velocityDepth * seconds;
    if (math.min(depth, end) > reach || math.max(depth, end) < -reach) {
      return noContact;
    }
    final x = pane.glassX(ball.x, ball.z);
    final z = pane.glassZ(ball.x, ball.z);
    final vx = pane.glassX(ball.velocityX, ball.velocityZ);
    final vz = pane.glassZ(ball.velocityX, ball.velocityZ);
    var first = noContact;
    for (var id = 0; id < glass.count; id++) {
      if (pane.isReleased(id)) continue;
      final time = timeToShard(
        outline: glass.outlineOf(id),
        x: x,
        depth: depth,
        z: z,
        vx: vx,
        vDepth: ball.velocityDepth,
        vz: vz,
        halfThickness: half,
        reach: _physics.ballRadius,
        seconds: seconds,
      );
      if (time < first) {
        first = time;
        _shardFound = id;
      }
    }
    return first;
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

  /// Cracks or breaks a pane. [shard] is the one that was met, or -1 if the
  /// pane was whole.
  void _hitPane(MutableBall ball, MutablePane pane, int shard) {
    if (pane.hitsLeft > 0) pane.hitsLeft--;
    if (pane.hitsLeft > 0) {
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
      // The face that is hit always faces the ball, from above or below. Only
      // the sign is used, because the square of a very small speed is 0.
      _bounce(ball, 0, -ball.velocityDepth.sign, 0);
      return;
    }
    final glass = pane.glass!;
    var x = pane.glassX(ball.x, ball.z);
    var z = pane.glassZ(ball.x, ball.z);
    if (shard >= 0) {
      // The ball can touch the edge of a shard while its middle is beside it.
      final outline = glass.outlineOf(shard);
      final edge = outline.nearestEdge(x, z);
      if (edge >= 0) {
        (x, z) = (outline.nearestX(edge, x, z), outline.nearestZ(edge, x, z));
      }
    }
    final fallen = glass.releasedBy(
      pane.released,
      x: x,
      z: z,
      radius: _physics.breakRadius,
    );
    _release(pane, fallen, BreakCause.ball, x, z);
    final kept = _physics.ballSpeedKept;
    ball
      ..velocityX *= kept
      ..velocityDepth *= kept
      ..velocityZ *= kept;
  }

  /// Drops the shards of a bit mask. ([x], [z]) is the hit point on the glass,
  /// before the pane was turned.
  void _release(
    MutablePane pane,
    int shards,
    BreakCause cause,
    double x,
    double z,
  ) {
    pane.releaseAll(shards);
    _events.add(
      PaneBroken(
        paneId: pane.id,
        type: pane.type,
        cause: cause,
        releasedShards: List.unmodifiable([
          for (var id = 0; id < pane.glass!.count; id++)
            if (shards & (1 << id) != 0) id,
        ]),
        x: pane.shaftX(x, z),
        depth: pane.depth,
        z: pane.shaftZ(x, z),
      ),
    );
  }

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

/// Keeps the look of the glass apart from other uses of the seed.
const _glassStream = 1;
