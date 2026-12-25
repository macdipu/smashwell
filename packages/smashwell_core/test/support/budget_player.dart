import 'dart:math' as math;

import 'package:smashwell_core/smashwell_core.dart';
import 'package:smashwell_core/src/sim/game_state.dart';

import 'balance_file.dart';
import 'shard_geometry.dart';
import 'well.dart';

/// What the budget table of `docs/levels.md` says a room brings.
double budgetNet(int world, RoomPurpose purpose, Balance balance) {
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
  return gemHitShare * value * gemShare - panes * paneShare - gems * gemShare;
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
/// - It neither aims at power-ups nor uses them, because the budget has none.
class BudgetPlayer {
  BudgetPlayer(
    this._balance, {
    required int seed,
    required List<LevelRoom> rooms,
    this.lead = 12,
    this.hand = Hand.exact,
  }) : aimError = hand == Hand.exact ? 0 : aimErrors[rooms.first.world]!,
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

  /// Metres between the camera and a target when the ball is thrown.
  final double lead;

  final Hand hand;

  /// How far off a throw is, in degrees: the standard deviation along x and z.
  final double aimError;

  /// The [aimError] of an [Hand.unsteady] player, by world. Found by trying:
  /// with them 70% of the gems are hit in the rooms of T036, also counting
  /// those that a throw at something else hits. Other segments may need others.
  static const aimErrors = {3: 1.95, 4: 1.85, 5: 1.7, 6: 1.6};

  late final MutableGameState _state = inside(_sim);
  final Set<int> _triedGems = {};

  /// Until this step the last throw has not arrived.
  int _busyUntil = 0;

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
    void consider(double due, _Target? Function() target) {
      if (due > _state.cameraDepth + lead) return;
      if (first != null && first!.due <= due) return;
      if (target() case final found? when _isInSight(found)) first = found;
    }

    for (final pane in _state.livePanes) {
      if (pane.depth <= _state.cameraDepth + 0.3) continue;
      consider(pane.depth, () => _atPane(pane));
    }
    for (final gem in _state.liveGems) {
      if (gem.isBroken || _triedGems.contains(gem.id)) continue;
      if (gem.depth <= _state.cameraDepth + 0.3) continue;
      consider(
        gem.depth,
        () => _Target(gem.depth, gem.depth, gem.x, gem.z, gemId: gem.id),
      );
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

  /// Whether no door above it is in the way of the ball.
  bool _isInSight(_Target target) {
    for (final door in _state.liveDoors) {
      if (door.depth >= target.depth) break;
      final part =
          (door.depth - _state.cameraDepth) /
          (target.depth - _state.cameraDepth);
      if (door.slide < (target.x * part).abs() + 0.3) return false;
    }
    return true;
  }

  /// Where to hit glass that is in the way of the camera. Null if none is.
  _Target? _atPane(MutablePane pane) {
    final radius = _balance.physics.cameraRadius;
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
    var seconds = 0.0;
    for (var i = 0; i < 4; i++) {
      final down = below - _balance.physics.ballGravity * seconds * seconds / 2;
      seconds =
          math.sqrt(down * down + x * x + z * z) /
          _balance.physics.ballSpeedRelativeToCamera;
    }
    return seconds;
  }

  void _throwAt(_Target target, RoomTally tally) {
    var (x, z) = (target.x, target.z);
    if (target.gemId case final id?) {
      _triedGems.add(id);
      tally.gemThrows++;
      if (hand == Hand.exact && _random.nextDouble() >= gemHitShare) {
        // A clear miss, but still inside the shaft.
        do {
          final angle = _random.nextDouble() * 2 * math.pi;
          x = target.x + 1.1 * math.cos(angle);
          z = target.z + 1.1 * math.sin(angle);
        } while (x * x + z * z > 2.8 * 2.8);
      }
    }
    final seconds = _secondsTo(target.depth, x, z);
    final down =
        target.depth -
        _state.cameraDepth -
        _balance.physics.ballGravity * seconds * seconds / 2;
    final error = aimError * math.pi / 180 * down;
    _sim.throwBall(
      Aim(x: x + error * _normal(), depth: down, z: z + error * _normal()),
    );
    // The time it flies, and a moment to see what it did.
    _busyUntil = _state.step + ((seconds + 0.1) * stepsPerSecond).ceil();
  }

  double _normal() =>
      math.sqrt(-2 * math.log(1 - _random.nextDouble())) *
      math.cos(2 * math.pi * _random.nextDouble());
}

class _Target {
  const _Target(this.due, this.depth, this.x, this.z, {this.gemId});

  /// The camera depth by which it must be hit.
  final double due;
  final double depth;
  final double x;
  final double z;
  final int? gemId;
}

/// The real glass of worlds 1 to 6.
final List<ShardLayout> _glass = [
  for (final type in ['flat', 'gap', 'rotating', 'thick'])
    for (var pattern = 1; pattern <= 4; pattern++)
      ShardLayout.parse(shardTextOf(type, pattern)),
];
