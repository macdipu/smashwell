import 'package:flame_3d/camera.dart';
import 'package:flame_3d/core.dart';
import 'package:smashwell/render/scene_space.dart';

/// Looks straight down the well. The game and the pixel tests both use it.
class WellCamera extends CameraComponent3D {
  // Up on screen is -z, so x goes right and z goes down.
  WellCamera(this._space) : super(up: Vector3(0, 0, -1));

  final SceneSpace _space;

  /// Metres sideways for each metre down.
  double tiltX = 0;
  double tiltZ = 0;

  void placeAt({required double depth, required double fieldOfView}) {
    final y = _space.yFromDepth(depth);
    fovY = fieldOfView;
    position.setValues(0, y, 0);
    target.setValues(tiltX, y - 1, tiltZ);
  }
}
