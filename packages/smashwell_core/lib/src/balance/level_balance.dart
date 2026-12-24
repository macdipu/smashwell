import 'package:smashwell_core/src/json/json_fields.dart';
import 'package:smashwell_core/src/sim/kinds.dart';

/// The numbers behind the rooms: what a segment may be, what makes a room fair
/// and how many panes and gems it has. Explained in `docs/levels.md`.
class LevelBalance {
  LevelBalance.read(JsonFields levels)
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
      clearView = levels.number('clearView', above: 0),
      narrowestScreen = levels.number('narrowestScreen', above: 0, most: 1),
      visibleSeconds = levels.number('visibleSeconds'),
      startSeconds = levels.number('startSeconds'),
      aloneSeconds = levels.number('aloneSeconds'),
      doorGapSeconds = levels.number('doorGapSeconds'),
      doorOpenSeconds = levels.number('doorOpenSeconds'),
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
      _budgets = levels.groups('budgets', BallBudget._, length: worldCount);

  static double _leastDepth(JsonFields depth) =>
      depth.number('least', above: 0);

  /// Metres, both included.
  final double leastSegmentDepth;
  final double mostSegmentDepth;
  final List<int> _firstWorlds;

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

  /// How long before the camera arrives a door must be open.
  final double doorOpenSeconds;

  /// How far a frosted pane is from the obstacle that it may hide.
  final double frostedGapSeconds;

  /// How far a room may be from its budget, in panes and in balls.
  final int paneTolerance;
  final int gemValueTolerance;

  /// What a calm room has of the panes and gem value of a normal room.
  final double calmPaneFactor;
  final double calmGemValueFactor;
  final List<BallBudget> _budgets;

  /// The world, from 1 to 12, that introduces a type of obstacle.
  int firstWorld(ObstacleType type) => _firstWorlds[type.index];

  /// What a normal room holds in a [world] from 1 to 12, or 0 for Endless,
  /// which has the budget of the last world.
  BallBudget budget(int world) {
    RangeError.checkValueInInterval(world, 0, worldCount, 'world');
    return _budgets[(world == 0 ? worldCount : world) - 1];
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
