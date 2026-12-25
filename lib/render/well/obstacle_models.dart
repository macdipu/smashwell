import 'package:flutter/services.dart' show rootBundle;
import 'package:smashwell/render/scene_renderer.dart';
import 'package:smashwell_core/smashwell_core.dart';

/// The shapes of a door, its button and rods, and the lines on panes.
/// `docs/assets.md` says where the origin of each part of a file is.
class ObstacleModels {
  ObstacleModels._({
    required this.door,
    required this.button,
    required this.rods,
    required this.openingRing,
    required this.thickLine,
  });

  /// `gapRingWidth` in `tools/assets/style.json`.
  static const _ringWidth = 0.05;

  // How the second line of thick glass looks, chosen by eye: far enough from
  // the bright rim to be seen apart from it 30 m away.
  static const _thickLineInside = 0.45;
  static const _thickLineWidth = 0.07;

  static Future<ObstacleModels> load(SceneRenderer renderer) async {
    Future<SceneModel> model(String name) =>
        renderer.loadModel('assets/models/$name.glb');
    // The lines are as large as the glass that the rules play with.
    final balance = Balance.parse(
      await rootBundle.loadString(
        'assets/config/balance.json',
        // So that a retry after a failed load can work.
        cache: false,
      ),
    );
    final shaft = balance.physics.shaftRadius;
    return ObstacleModels._(
      door: await model('mech_door_01'),
      button: await model('mech_button_01'),
      rods: await model('mech_rods_01'),
      openingRing: renderer.ring(
        radius: balance.rotatingSize * shaft,
        width: _ringWidth,
      ),
      thickLine: renderer.ring(
        radius: shaft - _thickLineInside,
        width: _thickLineWidth,
      ),
    );
  }

  /// Its half towards -x, then the one towards +x.
  final SceneModel door;

  /// Its glass, then the sign in it.
  final SceneModel button;

  /// Every rod is the same shape, so the first serves for all. In the file it
  /// has its hinge on +x and runs towards -x.
  final SceneModel rods;

  /// The ring at the opening of a rotating pane.
  final SceneModel openingRing;

  /// The second line inside the rim of thick glass.
  final SceneModel thickLine;
}
