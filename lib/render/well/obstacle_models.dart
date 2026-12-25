import 'package:smashwell/render/scene_renderer.dart';

/// The shapes of a door, its button and rods. `docs/assets.md` says where the
/// origin of each part is.
class ObstacleModels {
  ObstacleModels._({
    required this.door,
    required this.button,
    required this.rods,
  });

  static Future<ObstacleModels> load(SceneRenderer renderer) async {
    Future<SceneModel> model(String name) =>
        renderer.loadModel('assets/models/$name.glb');
    return ObstacleModels._(
      door: await model('mech_door_01'),
      button: await model('mech_button_01'),
      rods: await model('mech_rods_01'),
    );
  }

  /// Its half towards -x, then the one towards +x.
  final SceneModel door;

  /// Its glass, then the sign in it.
  final SceneModel button;

  /// Every rod is the same shape, so the first serves for all. In the file it
  /// has its hinge on +x and runs towards -x.
  final SceneModel rods;
}
