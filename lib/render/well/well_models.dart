import 'dart:convert';

import 'package:flutter/services.dart' show AssetBundle, rootBundle;
import 'package:smashwell/render/scene_renderer.dart';
import 'package:smashwell/render/well/glints.dart';
import 'package:smashwell/render/well/obstacle_models.dart';
import 'package:smashwell_core/smashwell_core.dart';

/// A place for a prop in a wall section: where the middle of its base goes, in
/// metres from the middle of the section, and its turn around +y in radians.
typedef PropSpot = ({double x, double up, double z, double turn});

/// One 6 m section, with its middle at its origin.
typedef WallModel = ({SceneModel model, List<PropSpot> propSpots});

/// The shapes the well is drawn with, loaded once.
///
/// Every stand-in for a model that is not made yet is chosen here.
class WellModels {
  WellModels._({
    required this.walls,
    required this.props,
    required this.ball,
    required this.glints,
    required this.obstacles,
    required this._panes,
    required this._brokenPanes,
    required this._gem,
    required this._ring,
  });

  static Future<WellModels> load(SceneRenderer renderer) async {
    Future<SceneModel> model(String name) =>
        renderer.loadModel('assets/models/$name.glb');
    Future<Map<int, SceneModel>> broken(
      PaneType type,
      List<int> patterns,
    ) async => {
      for (final pattern in patterns)
        pattern: await model(_brokenName(type, pattern)),
    };
    final walls = <WallModel>[
      for (final name in _numbered('w01_wall', wallCount))
        (
          // The light on an end would show through as a line where two meet.
          model: await renderer.loadModel(
            'assets/models/$name.glb',
            openEnds: true,
          ),
          propSpots: parsePropSpots(
            await rootBundle.loadString(
              'assets/models/$name.json',
              // So that a retry after a failed load can work.
              cache: false,
            ),
          ),
        ),
    ];
    return WellModels._(
      walls: walls,
      props: [
        for (final name in _numbered('w01_prop', propCount)) await model(name),
      ],
      ball: await model('item_ball_01'),
      glints: renderer.sparks(Glints.lengths),
      obstacles: await ObstacleModels.load(renderer),
      panes: {
        PaneType.flat: await model('glass_flat_whole'),
        PaneType.gap: await model('glass_gap_whole'),
        PaneType.rotating: await model('glass_rotating_whole'),
        PaneType.thick: await model('glass_thick_whole'),
        for (final type in _lateTypes)
          type: await model('glass_${type.name}_whole'),
      },
      brokenPanes: {
        PaneType.flat: await broken(PaneType.flat, flatPatterns),
        PaneType.gap: await broken(PaneType.gap, gapPatterns),
        PaneType.rotating: await broken(PaneType.rotating, rotatingPatterns),
        PaneType.thick: await broken(PaneType.thick, thickPatterns),
        for (final type in _lateTypes) type: await broken(type, latePatterns),
      },
      gem: await model('gem_amber_whole'),
      ring: await model('test_ring'),
    );
  }

  /// The break patterns of flat glass that have a model. To add one, export its
  /// `glass_flat_break_<number>` files and add the number here.
  static const flatPatterns = [1, 2, 3, 4];

  /// The same for gap panes, with their `glass_gap_break_<number>` files.
  static const gapPatterns = [1, 2, 3, 4];

  /// The same for rotating panes and for thick glass.
  static const rotatingPatterns = [1, 2, 3, 4];
  static const thickPatterns = [1, 2, 3, 4];

  /// The same for each kind of glass that is new in worlds 7 to 12.
  static const List<int> latePatterns = [1, 2, 3, 4];
  static const List<PaneType> _lateTypes = [
    PaneType.frosted,
    PaneType.iris,
    PaneType.linked,
    PaneType.heart,
  ];

  /// How many `w01_wall_<number>` and `w01_prop_<number>` files there are.
  static const wallCount = 4;
  static const propCount = 3;

  static List<String> _numbered(String name, int count) => [
    for (var i = 1; i <= count; i++) '${name}_${'$i'.padLeft(2, '0')}',
  ];

  /// The places for props in the JSON file of a wall.
  static List<PropSpot> parsePropSpots(String json) => [
    for (final spot
        in ((jsonDecode(json) as Map<String, dynamic>)['propSpots'] as List)
            .cast<Map<String, dynamic>>())
      (
        x: (spot['x'] as num).toDouble(),
        up: (spot['y'] as num).toDouble(),
        z: (spot['z'] as num).toDouble(),
        turn: (spot['turn'] as num).toDouble(),
      ),
  ];

  /// How each of the patterns above breaks, for the rules.
  static Future<List<ShardLayout>> loadShards(AssetBundle bundle) =>
      Future.wait([
        for (final (type, patterns) in [
          (PaneType.flat, flatPatterns),
          (PaneType.gap, gapPatterns),
          (PaneType.rotating, rotatingPatterns),
          (PaneType.thick, thickPatterns),
          for (final type in _lateTypes) (type, latePatterns),
        ])
          for (final pattern in patterns)
            bundle
                .loadString('assets/models/${_brokenName(type, pattern)}.json')
                .then(ShardLayout.parse),
      ]);

  static String _brokenName(PaneType type, int pattern) =>
      'glass_${type.name}_break_${'$pattern'.padLeft(2, '0')}';

  /// Every world uses the shapes of world 1, in its own colours, until it has
  /// its own.
  final List<WallModel> walls;
  final List<SceneModel> props;
  final SceneModel ball;

  /// One part for each place in the pool of [Glints].
  final SceneModel glints;

  /// Doors, their buttons and rods, lines and dust.
  final ObstacleModels obstacles;
  final Map<PaneType, SceneModel> _panes;
  final Map<PaneType, Map<int, SceneModel>> _brokenPanes;
  final SceneModel _gem;
  final SceneModel _ring;

  /// The whole pane. An iris pane has a part for each blade, and all others
  /// have one.
  SceneModel pane(PaneType type) => _panes[type]!;

  /// The patterns that [brokenPane] has for this type.
  Iterable<int> patterns(PaneType type) => _brokenPanes[type]?.keys ?? const [];

  /// One part for each shard, in the order of their IDs.
  ///
  /// Throws if there is no such model. Another pattern may not stand in for it,
  /// because glass that is still there would then be drawn in the wrong place
  /// or not at all.
  SceneModel brokenPane(PaneType type, int pattern) =>
      _brokenPanes[type]?[pattern] ??
      (throw StateError(
        'No model is loaded for break pattern $pattern of ${type.name} glass. '
        'WellModels lists the patterns.',
      ));

  /// Every gem uses the amber shape until it has its own.
  SceneModel gem(GemKind kind) => _gem;

  /// Power-ups are rings until they have their own shapes.
  SceneModel powerUp(PowerUpKind kind) => _ring;
}
