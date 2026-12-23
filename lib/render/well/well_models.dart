import 'package:smashwell/render/scene_renderer.dart';
import 'package:smashwell_core/smashwell_core.dart';

/// The shapes the well is drawn with, loaded once.
///
/// Every stand-in for a model that is not made yet is chosen here.
class WellModels {
  WellModels._({
    required this.wall,
    required this.ball,
    required this._pane,
    required this._brokenPane,
    required this._gem,
    required this._ring,
  });

  static Future<WellModels> load(SceneRenderer renderer) async {
    Future<SceneModel> model(String name) =>
        renderer.loadModel('assets/models/$name.glb');
    return WellModels._(
      wall: await model('test_wall'),
      ball: await model('item_ball_01'),
      pane: await model('glass_flat_whole'),
      brokenPane: await model('glass_flat_break_01'),
      gem: await model('gem_amber_whole'),
      ring: await model('test_ring'),
    );
  }

  /// One 6 m section, with its middle at its origin.
  final SceneModel wall;
  final SceneModel ball;
  final SceneModel _pane;
  final SceneModel _brokenPane;
  final SceneModel _gem;
  final SceneModel _ring;

  /// Thick glass uses the flat pane until it has its own.
  SceneModel pane(PaneType type) => _pane;

  /// One part for each shard, in the order of their IDs. Every type and
  /// pattern uses the first flat pattern until it has its own.
  SceneModel brokenPane(PaneType type, int pattern) => _brokenPane;

  /// Every gem uses the amber shape until it has its own.
  SceneModel gem(GemKind kind) => _gem;

  /// Power-ups are rings until they have their own shapes.
  SceneModel powerUp(PowerUpKind kind) => _ring;
}
