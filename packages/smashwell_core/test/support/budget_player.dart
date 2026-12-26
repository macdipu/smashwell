import 'dart:math' as math;

import 'package:smashwell_core/smashwell_core.dart';
import 'package:smashwell_core/src/sim/game_state.dart';

import 'balance_file.dart';
import 'shard_geometry.dart';
import 'well.dart';

/// What the budget table of `docs/levels.md` says a room brings. A room of
/// Endless, world 0, has no [purpose].
double budgetNet(int world, RoomPurpose? purpose, Balance balance) {
  final budget = balance.levels.budget(world);
  final isCalm = purpose == RoomPurpose.calm;
  final panes = budget.panes + budget.thickPanes;
  var gems = 0.0;
  var value = 0.0;
  for (final kind in GemKind.values) {
    gems += budget.gems(kind);
    value += budget.gems(kind) * balance.gemBalls(kind);
  }
  // A calm room has fewer panes, and more gems in the same measure as value.
  final paneShare = isCalm ? balance.levels.calmPaneFactor : 1.0;
  final gemShare = isCalm ? balance.levels.calmGemValueFactor : 1.0;
  final net =
      gemHitShare * value * gemShare - panes * paneShare - gems * gemShare;
  final hasHeart =
      purpose == RoomPurpose.test &&
      balance.levels.firstWorld(ObstacleType.heartPane) == world;
  if (!hasHeart) return net;
  // The Heart pane and the star gem before it are extra.
  return net +
      gemHitShare * balance.gemBalls(GemKind.star) -
      1 -
      balance.heartPaneHits;
}

/// The share of gems that the simulated player hits.
const gemHitShare = 0.7;

/// How the simulated player comes to hit 70% of the gems and all needed panes.
/// The spec does not say, and the balls it ends with depend much on it.
enum Hand {
  /// Every throw goes exactly where it should, but 30% of those at gems go
  /// beside them on purpose. A ball down the axis then clears one pane after
  /// the other, so this one saves the most throws.
  exact,

  /// Every throw is a little off, at gems and at everything else, by just so
  /// much that 70% of the gems are hit. It throws again at what is left of a
  /// pane.
  unsteady,
}

/// What happened in one room.
class RoomTally {
  int throwsMade = 0;

  /// Throws at gems, and at anything else.
  int gemThrows = 0;
  int gems = 0;
  int gemsHit = 0;
  int crashes = 0;
  int ballsAtStart = 0;
  int ballsAtEnd = 0;

  int get net => ballsAtEnd - ballsAtStart;
}

/// The simulated player of `docs/testing.md`. It plays by the real rules, with
/// the real glass.
///
/// It takes what must be done first, throws one ball at it from [lead] metres
/// away, and sees what that did before it throws again. So a ball that breaks
/// several things saves throws, as for a real player.
///
/// - It throws once at each gem that is still whole.
/// - It throws at every pane in its way until the way is clear, also at a
///   rotating one that it might fall through.
/// - It hits the button of a door in time, and knocks rods aside just before
///   it gets there.
/// - It breaks an iris pane too, in the middle while that is closed and beside
///   the opening else. The pane then stops, so one that was open stays open.
///   With [waitsAtIris] it falls through a whole one if that is safe.
/// - It aims at where a circling gem will be, and against the wind by as much
///   as the wind will push the ball.
/// - It does not know what is behind frosted glass before it can see it: the
///   line from the camera must go through no glass that is left.
/// - It breaks a linked group at its first pane, as that clears the rest.
/// - It throws at the Heart pane from [heartLead] metres away, four times a
///   second, until enough balls for all hits are on their way.
/// - It neither aims at power-ups nor uses them, because the budget has none.
class BudgetPlayer {
  BudgetPlayer(
    this._balance, {
    required int seed,
    required List<LevelRoom> rooms,
    double? aimError,
    double? lead,
    this.hand = Hand.exact,
    this.waitsAtIris = false,
    this.hitShare = gemHitShare,
    bool? leads,
  }) : lead = lead ?? math.max(12, leadSeconds * rooms.first.speed),
       aimError =
           aimError ?? (hand == Hand.exact ? 0 : aimErrors[rooms.first.world]!),
       leads = leads ?? (rooms.first.world == 0 || rooms.first.world > 12),
       _random = SeededRandom(seed, stream: 77),
       _count = rooms.length,
       _sim = WellGameSim(
         // So many balls that no run ends early.
         Balance.fromJson(balanceJson()..['startBalls'] = 100000),
         seed: seed,
         glass: _glass,
         rooms: (index) => index < rooms.length
             ? rooms[index].toPlan()
             : RoomPlan(
                 world: rooms.last.world,
                 depth: rooms.last.depth,
                 speed: rooms.last.speed,
               ),
       );

  final Balance _balance;
  final SeededRandom _random;
  final WellGameSim _sim;
  final int _count;

  /// Metres between the camera and a target when the ball is thrown: 12, or
  /// more in the fast worlds, so that there is as much time as in world 6.
  final double lead;

  /// The time that 12 m take in world 6, at 7 m/s. Two throws at thick glass
  /// and one more after a bad one fit in it.
  static const double leadSeconds = 12 / 7;

  final Hand hand;

  /// Whether it saves the throw at an iris pane that will be open when the
  /// camera gets there, with [irisMargin] to spare. The budget counts a throw
  /// for each pane, so normally it does not.
  final bool waitsAtIris;

  /// The share of the gems that an [Hand.exact] player does not miss on
  /// purpose. With 1 it shows what can be reached at all.
  final double hitShare;

  /// Whether it aims at where a thing will be on the screen when the ball gets
  /// there. A ball flies straight as seen from the falling camera, but things
  /// beside the axis move outwards on the screen meanwhile. So a ball thrown
  /// at where a thing is now passes nearer to the axis, at v m/s by about v /
  /// (30 + v) of its distance from there. It must pass within 0.6 m of the
  /// middle of a gem. So thrown from 12 m away it misses those at the wall from
  /// 8.6 m/s on, and at 12 m/s all that are 2.02 m or more from the axis.
  ///
  /// By default it does so from world 13 on and in Endless. Worlds 1 to 12 are
  /// measured without it, which makes little difference there.
  final bool leads;

  /// Seconds from the edges of the open time, as in `docs/levels.md`.
  static const irisMargin = 0.1;

  /// The [lead] for the Heart pane, which needs more hits than others.
  static const heartLead = 20.0;

  /// How far off a throw is, in degrees: the standard deviation along x and z.
  final double aimError;

  /// The [aimError] of an [Hand.unsteady] player, by world. Found by trying:
  /// with them 70% of the gems are hit in the rooms of T022 and T036 to T038,
  /// also counting those that a throw at something else hits. With the segments
  /// of T022b it is 68 to 71% from world 13 on. Other segments may need others.
  static const aimErrors = {
    1: 2.35,
    2: 2.35,
    3: 2.1,
    4: 1.97,
    5: 1.9,
    6: 1.75,
    7: 1.7,
    8: 1.65,
    9: 1.6,
    10: 1.45,
    11: 1.3,
    12: 1.2,
    13: 2.2,
    14: 2.15,
    15: 2.15,
    16: 2.15,
    17: 2.1,
    18: 2.05,
    19: 2.05,
    20: 2.05,
    21: 2.1,
    22: 2.0,
    23: 2.05,
    24: 1.95,
    0: 2.0,
  };

  late final MutableGameState _state = inside(_sim);
  final Set<int> _triedGems = {};

  /// Until this step the last throw has not arrived.
  int _busyUntil = 0;

  /// The steps in which balls on their way to the Heart pane arrive.
  final List<int> _heartHits = [];

  /// Plays all rooms.
  List<RoomTally> play() {
    final tallies = <RoomTally>[];
    var tally = RoomTally();
    while (tallies.length < _count) {
      if (_state.step > 0) _act(tally);
      for (final event in _sim.step()) {
        switch (event) {
          case BallThrown():
            tally.throwsMade++;
          case GemBroken():
            tally
              ..gems += 1
              ..gemsHit += 1;
          case GemMissed():
            tally.gems++;
          case Crashed():
            tally.crashes++;
          case RoomEnded(:final ballsAtStart, :final ballsAtEnd):
            tallies.add(
              tally
                ..ballsAtStart = ballsAtStart
                ..ballsAtEnd = ballsAtEnd,
            );
            tally = RoomTally();
          case _:
            break;
        }
      }
    }
    return tallies;
  }

  void _act(RoomTally tally) {
    if (_state.step < _busyUntil) return;
    final speed = _state.fallSpeed;
    _Target? first;
    void consider(double due, _Target? Function() target, {double? from}) {
      if (due > _state.cameraDepth + (from ?? lead)) return;
      if (first != null && first!.due <= due) return;
      if (target() case final found? when _isInSight(found)) first = found;
    }

    for (final pane in _state.livePanes) {
      if (pane.depth <= _state.cameraDepth + 0.3) continue;
      if (pane.type == PaneType.heart) {
        consider(pane.depth, () => _atHeart(pane), from: heartLead);
      } else {
        consider(pane.depth, () => _atPane(pane));
      }
    }
    for (final gem in _state.liveGems) {
      if (gem.isBroken || _triedGems.contains(gem.id)) continue;
      if (gem.depth <= _state.cameraDepth + 0.3) continue;
      consider(gem.depth, () {
        final (x, z) = gem.isCircling ? _circled(gem) : (gem.x, gem.z);
        return _Target(gem.depth, gem.depth, x, z, gemId: gem.id);
      });
    }
    for (final door in _state.liveDoors) {
      if (door.isButtonBroken || door.buttonDepth <= _state.cameraDepth) {
        continue;
      }
      // The door needs a second to open, and the ball some time to arrive.
      final due = math.min(
        door.buttonDepth,
        door.depth - 1.5 * _balance.levels.doorOpenSeconds * speed,
      );
      consider(
        due,
        () => _Target(due, door.buttonDepth, door.buttonX, door.buttonZ),
      );
    }
    for (final rods in _state.liveRods) {
      if (rods.isBroken || rods.depth <= _state.cameraDepth + 0.3) continue;
      // 1.5 seconds away, so that they are aside when the camera is there.
      if (rods.depth > _state.cameraDepth + 1.5 * speed) continue;
      consider(rods.depth, () => _atRods(rods));
    }
    if (first case final target?) _throwAt(target, tally);
  }

  /// Whether no door above it is in the way of the ball, and no frosted glass
  /// hides it.
  bool _isInSight(_Target target) {
    for (final door in _state.liveDoors) {
      if (door.depth >= target.depth) break;
      final part =
          (door.depth - _state.cameraDepth) /
          (target.depth - _state.cameraDepth);
      if (door.slide < (target.x * part).abs() + 0.3) return false;
    }
    for (final pane in _state.livePanes) {
      if (pane.depth >= target.depth) break;
      if (pane.type != PaneType.frosted) continue;
      if (pane.depth <= _state.cameraDepth) continue;
      final part =
          (pane.depth - _state.cameraDepth) /
          (target.depth - _state.cameraDepth);
      if (pane.blocks(target.x * part, target.z * part, 0.05)) return false;
    }
    return true;
  }

  /// Where a circling gem will be when a ball thrown now gets there.
  (double, double) _circled(MutableGem gem) {
    final turn = _balance.beatSeconds(_balance.circlingGemTurnBeats);
    var (x, z) = (gem.x, gem.z);
    for (var i = 0; i < 4; i++) {
      final angle = 2 * math.pi * _secondsTo(gem.depth, x, z) / turn;
      final (cos, sin) = (math.cos(angle), math.sin(angle));
      (x, z) = (gem.x * cos - gem.z * sin, gem.x * sin + gem.z * cos);
    }
    return (x, z);
  }

  /// The middle of the Heart pane. Null once enough balls are on their way.
  _Target? _atHeart(MutablePane pane) {
    if (!pane.isWhole) return _atPane(pane);
    _heartHits.removeWhere((step) => step <= _state.step);
    if (_heartHits.length >= pane.hitsLeft) return null;
    return _Target(pane.depth, pane.depth, 0, 0, isHeart: true);
  }

  /// How far iris panes are open after [seconds], from the rules in
  /// `docs/gameplay.md`: closed beats first, then open ones, and exactly as
  /// wide as the camera at each change.
  double _irisAfter(double seconds) {
    final open = _balance.beatSeconds(_balance.irisOpenBeats);
    final closed = _balance.beatSeconds(_balance.irisClosedBeats);
    final widest = _balance.irisSize * _balance.physics.shaftRadius;
    final time = (_state.step / stepsPerSecond + seconds) % (open + closed);
    // Seconds inside the open beats. Below 0 outside them.
    final within = time < closed / 2
        ? -time
        : math.min(time - closed, open + closed - time);
    final perSecond = widest / _balance.beatSeconds(_balance.irisMoveBeats);
    return (_balance.physics.cameraRadius + within * perSecond).clamp(
      0,
      widest,
    );
  }

  /// Where to hit a whole iris pane. Null if the camera can fall through and
  /// the player waits for that.
  _Target? _atIris(MutablePane pane) {
    if (waitsAtIris) {
      final arrival = (pane.depth - _state.cameraDepth) / _state.fallSpeed;
      final radius = _balance.physics.cameraRadius;
      if (_irisAfter(arrival - irisMargin) > radius &&
          _irisAfter(arrival + irisMargin) > radius) {
        return null;
      }
    }
    final opening = _irisAfter(_secondsTo(pane.depth, 0, 0));
    // A ball through the opening breaks nothing.
    final aside = opening < 0.1 ? 0.0 : opening + 0.25;
    return _Target(pane.depth, pane.depth, aside, 0);
  }

  /// How far the wind will push a ball that is thrown towards ([x], [z]) and
  /// [down] metres below, by the time it is at [depth].
  (double, double) _windPush(double depth, double x, double down, double z) {
    final physics = _balance.physics;
    final length = math.sqrt(x * x + down * down + z * z);
    var speed =
        physics.ballSpeedRelativeToCamera * down / length + _state.fallSpeed;
    var at = _state.cameraDepth;
    var (speedX, speedZ, pushedX, pushedZ) = (0.0, 0.0, 0.0, 0.0);
    while (at < depth) {
      for (final wind in _state.liveWinds) {
        if (at < wind.depth || at >= wind.bottomDepth) continue;
        speedX += _balance.windPush * wind.directionX / stepsPerSecond;
        speedZ += _balance.windPush * wind.directionZ / stepsPerSecond;
      }
      pushedX += speedX / stepsPerSecond;
      pushedZ += speedZ / stepsPerSecond;
      speed += physics.ballGravity / stepsPerSecond;
      at += speed / stepsPerSecond;
    }
    return (pushedX, pushedZ);
  }

  /// Where to hit glass that is in the way of the camera. Null if none is.
  _Target? _atPane(MutablePane pane) {
    final radius = _balance.physics.cameraRadius;
    if (pane.type == PaneType.iris && pane.isWhole) return _atIris(pane);
    if (pane.type == PaneType.rotating && pane.isWhole) {
      // Beside where its opening will be, on the side away from it.
      final seconds = _secondsTo(pane.depth, 0, 0);
      final turn = _balance.beatSeconds(_balance.rotatingTurnBeats);
      final angle = pane.angle + 2 * math.pi * seconds / turn;
      final distance = _balance.rotatingDistance * _balance.physics.shaftRadius;
      final x = pane.x + distance * math.cos(angle);
      final z = pane.z + distance * math.sin(angle);
      final away = math.sqrt(x * x + z * z);
      final opening = _balance.rotatingSize * _balance.physics.shaftRadius;
      final aside = math.max(0, opening + 0.2 - away);
      // Over the axis, any side will do. This one has the most glass.
      final (dx, dz) = away < 0.05 ? (pane.x, pane.z) : (-x, -z);
      final length = math.sqrt(dx * dx + dz * dz);
      return _Target(
        pane.depth,
        pane.depth,
        dx / length * aside,
        dz / length * aside,
      );
    }
    if (!pane.blocks(0, 0, radius)) return null;
    if (pane.isWhole) return _Target(pane.depth, pane.depth, 0, 0);
    // The nearest glass that is left.
    for (final away in [0.0, 0.2, 0.4, 0.6]) {
      for (var i = 0; i < 12; i++) {
        final x = away * math.cos(i * math.pi / 6);
        final z = away * math.sin(i * math.pi / 6);
        if (pane.blocks(x, z, 0.05)) {
          return _Target(pane.depth, pane.depth, x, z);
        }
      }
    }
    return null;
  }

  /// The middle of a rod where it will be. Null if they will be aside.
  _Target? _atRods(MutableRods rods) {
    final swingSteps =
        _balance.beatSeconds(_balance.rodSwingBeats) * stepsPerSecond;
    final knocked = rods.knockedStep;
    double swingAt(double step) {
      final done = knocked < 0 ? 1.0 : (step - knocked) / swingSteps;
      if (done >= 1) return 0;
      return _balance.rodSwingDegrees *
          math.pi /
          180 *
          math.sin(math.pi * done);
    }

    final camera =
        _state.step +
        (rods.depth - _state.cameraDepth) / _state.fallSpeed * stepsPerSecond;
    // They are clear of the camera from 10.9 degrees on.
    if (swingAt(camera) > 12 * math.pi / 180) return null;
    final hit = _state.step + _secondsTo(rods.depth, 1.5, 0) * stepsPerSecond;
    final direction =
        rods.turn + _random.nextInt(rods.count) * 2 * math.pi / rods.count;
    final along = 0.6 * rods.length;
    final swung = direction + swingAt(hit);
    return _Target(
      rods.depth,
      rods.depth,
      rods.hinge * math.cos(direction) - along * math.cos(swung),
      rods.hinge * math.sin(direction) - along * math.sin(swung),
    );
  }

  /// How long a ball needs to get there, as seen from the camera.
  double _secondsTo(double depth, double x, double z) {
    final below = depth - _state.cameraDepth;
    if (leads) return _secondsToMeet(below, x, z);
    var seconds = 0.0;
    for (var i = 0; i < 4; i++) {
      final down = below - _fallenIn(seconds);
      seconds =
          math.sqrt(down * down + x * x + z * z) /
          _balance.physics.ballSpeedRelativeToCamera;
    }
    return seconds;
  }

  /// The same for a player who leads: the time after which a ball at its speed
  /// is as far from the camera as the thing [below] is by then.
  double _secondsToMeet(double below, double x, double z) {
    final speed = _balance.physics.ballSpeedRelativeToCamera;
    var (early, late) = (0.0, below / _state.fallSpeed);
    for (var i = 0; i < 30; i++) {
      final seconds = (early + late) / 2;
      final down = below - _fallenIn(seconds);
      final isEarly =
          down > 0 &&
          down * down + x * x + z * z > speed * speed * seconds * seconds;
      isEarly ? early = seconds : late = seconds;
    }
    return early;
  }

  /// How much nearer to the camera a thing is after these seconds, as far as
  /// the player thinks of it, and how much its gravity helps the ball.
  double _fallenIn(double seconds) =>
      _balance.physics.ballGravity * seconds * seconds / 2 +
      (leads ? _state.fallSpeed * seconds : 0);

  void _throwAt(_Target target, RoomTally tally) {
    var (x, z) = (target.x, target.z);
    if (target.gemId case final id?) {
      _triedGems.add(id);
      tally.gemThrows++;
      if (hand == Hand.exact && _random.nextDouble() >= hitShare) {
        // A clear miss, but still inside the shaft.
        do {
          final angle = _random.nextDouble() * 2 * math.pi;
          x = target.x + 1.1 * math.cos(angle);
          z = target.z + 1.1 * math.sin(angle);
        } while (x * x + z * z > 2.8 * 2.8);
      }
    }
    final seconds = _secondsTo(target.depth, x, z);
    final down = target.depth - _state.cameraDepth - _fallenIn(seconds);
    if (_state.liveWinds.isNotEmpty) {
      final (wantedX, wantedZ) = (x, z);
      for (var i = 0; i < 3; i++) {
        final (pushedX, pushedZ) = _windPush(target.depth, x, down, z);
        (x, z) = (wantedX - pushedX, wantedZ - pushedZ);
      }
    }
    // Too near to be hit any more.
    if (down <= 0) return;
    final error = aimError * math.pi / 180 * down;
    _sim.throwBall(
      Aim(x: x + error * _normal(), depth: down, z: z + error * _normal()),
    );
    if (target.isHeart) {
      _heartHits.add(_state.step + (seconds * stepsPerSecond).ceil() + 1);
      _busyUntil = _state.step + stepsPerSecond ~/ 4;
      return;
    }
    // The time it flies, and a moment to see what it did.
    _busyUntil = _state.step + ((seconds + 0.1) * stepsPerSecond).ceil();
  }

  double _normal() =>
      math.sqrt(-2 * math.log(1 - _random.nextDouble())) *
      math.cos(2 * math.pi * _random.nextDouble());
}

class _Target {
  const _Target(
    this.due,
    this.depth,
    this.x,
    this.z, {
    this.gemId,
    this.isHeart = false,
  });

  /// The camera depth by which it must be hit.
  final double due;
  final double depth;
  final double x;
  final double z;
  final int? gemId;
  final bool isHeart;
}

/// The real glass of all worlds.
final List<ShardLayout> _glass = [
  for (final type in [
    'flat',
    'gap',
    'rotating',
    'thick',
    'frosted',
    'iris',
    'linked',
    'heart',
  ])
    for (var pattern = 1; pattern <= 4; pattern++)
      ShardLayout.parse(shardTextOf(type, pattern)),
];
