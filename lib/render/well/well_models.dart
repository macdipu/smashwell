import 'package:flutter/services.dart' show AssetBundle;
import 'package:smashwell/render/scene_renderer.dart';
import 'package:smashwell/render/well/glints.dart';
import 'package:smashwell_core/smashwell_core.dart';

/// The shapes the well is drawn with, loaded once.
///
/// Every stand-in for a model that is not made yet is chosen here.
class WellModels {
  WellModels._({
    required this.wall,
    required this.ball,
    required this.glints,
    required this._pane,
    required this._brokenPanes,
    required this._gem,
    required this._ring,
  });

  static Future<WellModels> load(SceneRenderer renderer) async {
    Future<SceneModel> model(String name) =>
        renderer.loadModel('assets/models/$name.glb');
    final flat = {
      for (final pattern in flatPatterns)
        pattern: await model(_brokenName(pattern)),
    };
    return WellModels._(
      wall: await model('test_wall'),
      ball: await model('item_ball_01'),
      glints: renderer.sparks(Glints.lengths),
      pane: await model('glass_flat_whole'),
      brokenPanes: {
        PaneType.flat: flat,
        // Thick glass uses the first flat pattern until it has its own.
        PaneType.thick: {1: flat[1]!},
      },
      gem: await model('gem_amber_whole'),
      ring: await model('test_ring'),
    );
  }

  /// The break patterns of flat glass that have a model. To add one, export its
  /// `glass_flat_break_<number>` files and add the number here.
  static const flatPatterns = [1, 2, 3, 4];

  /// How each of [flatPatterns] breaks, for the rules.
  static Future<List<ShardLayout>> loadFlatShards(AssetBundle bundle) =>
      Future.wait([
        for (final pattern in flatPatterns)
          bundle
              .loadString('assets/models/${_brokenName(pattern)}.json')
              .then(ShardLayout.parse),
      ]);

  static String _brokenName(int pattern) =>
      'glass_flat_break_${'$pattern'.padLeft(2, '0')}';

  /// One 6 m section, with its middle at its origin.
  final SceneModel wall;
  final SceneModel ball;

  /// One part for each place in the pool of [Glints].
  final SceneModel glints;
  final SceneModel _pane;
  final Map<PaneType, Map<int, SceneModel>> _brokenPanes;
  final SceneModel _gem;
  final SceneModel _ring;

  /// Thick glass uses the flat pane until it has its own.
  SceneModel pane(PaneType type) => _pane;

  /// The patterns that [brokenPane] has for this type.
  Iterable<int> patterns(PaneType type) => _brokenPanes[type]!.keys;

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
