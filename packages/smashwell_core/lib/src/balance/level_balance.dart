import 'dart:math' as math;

import 'package:smashwell_core/src/json/json_fields.dart';
import 'package:smashwell_core/src/sim/kinds.dart';

/// The numbers behind the rooms: what a segment may be, what makes a room fair
/// and how many panes and gems it has. Explained in `docs/levels.md`.
class LevelBalance {
  /// Reads the numbers of [worldCount] worlds.
  LevelBalance.read(JsonFields levels, int worldCount)
    : leastSegmentDepth = levels.group('segmentDepth', _leastDepth),
      mostSegmentDepth = levels.group(
        'segmentDepth',
        (depth) => depth.number('most', least: _leastDepth(depth)),
      ),
      _firstWorlds = levels.group(
        'firstWorlds',
        (worlds) => [
          for (final type in ObstacleType.values)
            worlds.count(type.name, most: worldCount),
        ],
      ),
      circlingGemWorld = levels.group(
        'firstWorlds',
        (worlds) => worlds.count('circlingGem', most: worldCount),
      ),
      clearView = levels.number('clearView', above: 0),
      narrowestScreen = levels.number('narrowestScreen', above: 0, most: 1),
      visibleSeconds = levels.number('visibleSeconds'),
      startSeconds = levels.number('startSeconds'),
      aloneSeconds = levels.number('aloneSeconds'),
      doorGapSeconds = levels.number('doorGapSeconds'),
      doorOpenSeconds = levels.seconds('doorOpenSeconds'),
      frostedGapSeconds = levels.number('frostedGapSeconds'),
      paneTolerance = levels.count('paneTolerance', least: 0),
      gemValueTolerance = levels.count('gemValueTolerance', least: 0),
      calmPaneFactor = levels.group(
        'calmRoom',
        (calm) => calm.number('paneFactor', above: 0),
      ),
      calmGemValueFactor = levels.group(
        'calmRoom',
        (calm) => calm.number('gemValueFactor', above: 0),
      ),
      roomTries = levels.count('roomTries'),
      paceSlack = levels.number('paceSlack'),
      leastNewRepeats = levels.group('newRepeats', _leastRepeats),
      mostNewRepeats = levels.group(
        'newRepeats',
        (repeats) => repeats.count('most', least: _leastRepeats(repeats)),
      ),
      mixedWorlds = levels.count('mixedWorlds', least: 0),
      leastPushLateShare = levels.group('pushRoom', _leastLateShare),
      pushLateShare = levels.group(
        'pushRoom',
        (push) => push.number(
          'lateShare',
          least: _leastLateShare(push),
          most: _mostLateShare,
        ),
      ),
      endStarSeconds = levels.number('endStarSeconds', above: 0),
      _budgets = levels.groups('budgets', BallBudget._, length: worldCount) {
    _readMixes(levels, worldCount);
  }

  /// A world without a new obstacle can have a mix of earlier ones in its
  /// place. After the last new obstacle, each world must have one.
  void _readMixes(JsonFields levels, int worldCount) {
    levels.groups('featuredMixes', (mix) {
      final world = mix.count('world', most: worldCount);
      if (_mixes.containsKey(world)) {
        mix.fail('world', 'world $world has a mix already');
      }
      for (final type in ObstacleType.values) {
        if (firstWorld(type) == world) {
          mix.fail('world', 'world $world introduces ${type.name}');
        }
      }
      final names = mix.texts('types');
      if (names.length < 2 || names.length > 3) {
        mix.fail('types', 'must be 2 or 3 types, not ${names.length}');
      }
      final types = <ObstacleType>{};
      for (final (i, name) in names.indexed) {
        final type = ObstacleType.values.asNameMap()[name];
        if (type == null) mix.fail('types[$i]', 'unknown type $name');
        if (type == ObstacleType.heartPane || firstWorld(type) > world) {
          mix.fail('types[$i]', '$name cannot be in world $world');
        }
        if (!types.add(type)) mix.fail('types[$i]', '$name comes twice');
      }
      _mixes[world] = Set.unmodifiable(types);
    });
    final lastNew = _firstWorlds.reduce(math.max);
    for (var world = lastNew + 1; world <= worldCount; world++) {
      if (!_mixes.containsKey(world)) {
        levels.fail('featuredMixes', 'there is none for world $world');
      }
    }
  }

  static double _leastDepth(JsonFields depth) =>
      depth.number('least', above: 0);

  static double _leastLateShare(JsonFields push) =>
      push.number('leastLateShare', least: 0.5, most: _mostLateShare);

  /// With more in the lower half, an even growth would have to begin below 0.
  static const _mostLateShare = 0.75;

  static int _leastRepeats(JsonFields repeats) =>
      repeats.count('least', least: 0);

  /// Metres, both included.
  final double leastSegmentDepth;
  final double mostSegmentDepth;
  final List<int> _firstWorlds;

  /// The first world with circling gems, which are no obstacle.
  final int circlingGemWorld;

  /// Metres below the camera that no fog hides.
  final double clearView;

  /// Width divided by height of the narrowest screen.
  final double narrowestScreen;

  /// How long obstacles and buttons must be visible.
  final double visibleSeconds;

  /// How long a room has no obstacles at first.
  final double startSeconds;

  /// How far a new obstacle is from everything else at first.
  final double aloneSeconds;

  /// The least time between two doors.
  final double doorGapSeconds;

  /// How long a door takes to open wide enough for the camera. So its button
  /// must be hit at least this long before the camera arrives.
  final double doorOpenSeconds;

  /// How far a frosted pane is from the obstacle that it may hide.
  final double frostedGapSeconds;

  /// How far a room may be from its budget, in panes and in balls.
  final int paneTolerance;
  final int gemValueTolerance;

  /// What a calm room has of the panes and gem value of a normal room.
  final double calmPaneFactor;
  final double calmGemValueFactor;

  /// How often a room is tried before the safe room is used.
  final int roomTries;

  /// How far panes, gems and so on may be from an even spread over the room
  /// while it is built, as a share of the most that one segment has of them.
  final double paceSlack;

  /// How often a new obstacle comes again in the room that introduces it.
  final int leastNewRepeats;
  final int mostNewRepeats;

  /// How many worlds back the second room of a world takes obstacles from.
  final int mixedWorlds;

  /// The share of the panes of a push room that must be in its lower half, and
  /// the share that the builder aims for.
  final double leastPushLateShare;
  final double pushLateShare;

  /// How near the end of the last room of a world a star gem is.
  final double endStarSeconds;
  final List<BallBudget> _budgets;

  /// By world.
  final Map<int, Set<ObstacleType>> _mixes = {};

  /// The obstacles that room 1 of a [world] shows, each first alone: those that
  /// the world introduces, or else its featured mix. Without the Heart pane,
  /// which comes only once, at the very end.
  Set<ObstacleType> shownIn(int world) =>
      _mixes[world] ??
      {
        for (final type in ObstacleType.values)
          if (type != ObstacleType.heartPane && firstWorld(type) == world) type,
      };

  /// Whether [shownIn] is a mix of earlier obstacles.
  bool hasMix(int world) => _mixes.containsKey(world);

  /// The world that introduces a type of obstacle.
  int firstWorld(ObstacleType type) => _firstWorlds[type.index];

  /// What a normal room holds in a [world] from 1 on, or in 0 for Endless,
  /// which has the budget of the last world.
  BallBudget budget(int world) {
    RangeError.checkValueInInterval(world, 0, _budgets.length, 'world');
    return _budgets[(world == 0 ? _budgets.length : world) - 1];
  }
}

/// The panes and gems of a normal room.
class BallBudget {
  BallBudget._(JsonFields budget)
    : panes = budget.count('panes'),
      thickPanes = budget.count('thick', least: 0, most: budget.count('panes')),
      _gems = [
        for (final kind in GemKind.values) budget.count(kind.name, least: 0),
      ];

  /// All of them, with the thick ones.
  final int panes;
  final int thickPanes;
  final List<int> _gems;

  int gems(GemKind kind) => _gems[kind.index];
}
