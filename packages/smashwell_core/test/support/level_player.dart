import 'dart:math' as math;

import 'package:smashwell_core/smashwell_core.dart';
import 'package:smashwell_core/src/sim/game_state.dart';

import 'shard_geometry.dart';

/// The real glass of the first two worlds. Thick glass has no files yet
/// (T033a), so [withThick] lets flat pieces stand in for it.
List<ShardLayout> realGlass({bool withThick = false}) => [
  if (withThick)
    for (final pattern in flatPatterns)
      ShardLayout.parse(
        flatShardText(pattern)
            .replaceAll('glass_flat', 'glass_thick')
            .replaceFirst(RegExp('"type": *"flat"'), '"type": "thick"'),
      ),
  for (final pattern in flatPatterns) ShardLayout.parse(flatShardText(pattern)),
  for (final pattern in gapPatterns) ShardLayout.parse(gapShardText(pattern)),
];

/// What a player did in one room.
class RoomResult {
  int throws = 0;
  int gems = 0;
  int gemsHit = 0;
  int crashes = 0;
  int ballsAtStart = 0;
  int ballsAtEnd = 0;

  int get net => ballsAtEnd - ballsAtStart;
}

/// Plays rooms with the real rules. It looks only at what a player can see.
///
/// It takes things from top to bottom, one throw for each gem, and leaves what
/// is behind whole glass until that is broken, unless the line to it goes
/// through an opening. It does not throw at glass that is no longer in the way.
///
/// Every tap is a little off, by chance, as with a finger. Panes are missed as
/// well then, and are thrown at again until the way is free.
class LevelPlayer {
  LevelPlayer(
    this._balance,
    this._glass, {
    required this.tapError,
    required int seed,
  }) : _seed = seed,
       _random = SeededRandom(seed, stream: _playerStream);

  final Balance _balance;
  final List<ShardLayout> _glass;

  /// The normal error of a tap to each side, as a share of the distance ahead.
  /// 0 is a perfect aim.
  final double tapError;
  final int _seed;
  final SeededRandom _random;

  /// Until which step each thing is left alone.
  final Map<int, int> _waits = {};
  final Set<int> _triedGems = {};

  double get _radius => _balance.physics.ballRadius;

  /// Plays all [rooms] and gives a result for each.
  List<RoomResult> play(List<RoomPlan> rooms) {
    final sim = WellGameSim(
      _balance,
      seed: _seed,
      glass: _glass,
      rooms: (i) => i < rooms.length
          ? rooms[i]
          : RoomPlan(world: 1, depth: 120, speed: rooms.last.speed),
    );
    final results = <RoomResult>[];
    var nextThrow = 0;
    while (sim.state.phase == RunPhase.playing) {
      final state = sim.state;
      if (state.step >= nextThrow && _throwAtNext(sim)) {
        nextThrow = state.step + _pause;
      }
      for (final event in sim.step()) {
        switch (event) {
          case RoomEntered():
            if (results.isNotEmpty) results.last.ballsAtEnd = state.ballCount;
            if (results.length == rooms.length) return results;
            results.add(RoomResult()..ballsAtStart = state.ballCount);
          case BallThrown():
            results.last.throws++;
          case GemBroken():
            results.last
              ..gems += 1
              ..gemsHit += 1;
          case GemMissed():
            results.last.gems++;
          case Crashed():
            results.last.crashes++;
          case _:
        }
      }
    }
    throw StateError('seed $_seed: out of balls in room ${results.length}');
  }

  bool _throwAtNext(GameSim sim) {
    final state = sim.state;
    final range = _rangeSeconds * state.fallSpeed;
    // From top to bottom, with what is in the way first.
    final targets = <(double, void Function())>[];
    for (final pane in state.panes.cast<MutablePane>()) {
      final ahead = pane.depth - state.cameraDepth;
      if (ahead > range) break;
      if (ahead <= 0 || state.step < (_waits[pane.id] ?? 0)) continue;
      final place = _wayBlock(pane);
      if (place == null) continue;
      final (x, z) = place;
      targets.add((ahead, () => _waits[pane.id] = _throw(sim, x, ahead, z)));
    }
    for (final gem in state.gems) {
      final ahead = gem.depth - state.cameraDepth;
      if (ahead > range) continue;
      if (ahead <= 1 || gem.isBroken || _triedGems.contains(gem.id)) continue;
      if (_isCovered(state, gem, ahead)) continue;
      targets.add((
        ahead,
        () {
          _triedGems.add(gem.id);
          _throw(sim, gem.x, ahead, gem.z);
        },
      ));
    }
    if (targets.isEmpty) return false;
    targets.reduce((a, b) => a.$1 <= b.$1 ? a : b).$2();
    return true;
  }

  /// Where to hit a pane that is in the camera's way, or null if it is not.
  (double, double)? _wayBlock(MutablePane pane) {
    final glass = pane.glass!;
    final reach = _balance.physics.cameraRadius;
    final left = glass.touching(pane.released, x: 0, z: 0, radius: reach);
    if (left == 0) return null;
    (double, double)? nearest;
    var least = double.infinity;
    for (var id = 0; id < glass.count; id++) {
      if (left & (1 << id) == 0) continue;
      final outline = glass.outlineOf(id);
      final edge = outline.nearestEdge(0, 0);
      if (edge < 0) return (0, 0);
      final x = outline.nearestX(edge, 0, 0);
      final z = outline.nearestZ(edge, 0, 0);
      final distance = math.sqrt(x * x + z * z);
      if (distance < least) {
        least = distance;
        nearest = (pane.shaftX(x, z), pane.shaftZ(x, z));
      }
    }
    return nearest;
  }

  /// Whether a pane that is still in the way hides [gem] from a throw.
  bool _isCovered(GameState state, GemState gem, double ahead) {
    for (final pane in state.panes.cast<MutablePane>()) {
      if (pane.depth >= gem.depth) return false;
      final to = pane.depth - state.cameraDepth;
      if (to <= 0 || _wayBlock(pane) == null) continue;
      final share = to / ahead;
      if (pane.blocks(gem.x * share, gem.z * share, _radius * 1.5)) return true;
    }
    return false;
  }

  /// Throws at a place and gives the step in which to look at it again.
  int _throw(GameSim sim, double x, double ahead, double z) {
    final depth = seenDepth(_balance, sim.state.fallSpeed, x, ahead, z);
    // The length of an error that is normal to both sides (Box and Muller).
    final off =
        depth * tapError * math.sqrt(-2 * math.log(1 - _random.nextDouble()));
    final turn = _random.nextDouble() * 2 * math.pi;
    sim.throwBall(
      Aim(
        x: x + off * math.cos(turn),
        depth: depth,
        z: z + off * math.sin(turn),
      ),
    );
    return sim.state.step +
        ((ahead / _balance.physics.ballSpeedRelativeToCamera + _lookAgain) *
                stepsPerSecond)
            .round();
  }
}

/// How far below the camera something is seen when a ball thrown now meets it,
/// if it is [ahead] metres below now and the camera falls at [speed]. An aim at
/// that place is a true one.
double seenDepth(
  Balance balance,
  double speed,
  double x,
  double ahead,
  double z,
) {
  final physics = balance.physics;
  var depth = ahead;
  for (var i = 0; i < 6; i++) {
    final length = math.sqrt(x * x + depth * depth + z * z);
    final seconds = length / physics.ballSpeedRelativeToCamera;
    // Gravity makes the ball quicker than the view of the camera.
    depth =
        ahead - speed * seconds - physics.ballGravity * seconds * seconds / 2;
  }
  return math.max(depth, _nearest);
}

/// How far ahead the player throws, in seconds of falling.
const _rangeSeconds = 3;

/// Steps between two throws.
const _pause = 18;

/// Seconds after a ball lands before the player judges the glass again.
const _lookAgain = 0.2;

const _playerStream = 77;

/// Metres. Nothing nearer can be aimed at.
const _nearest = 0.3;
