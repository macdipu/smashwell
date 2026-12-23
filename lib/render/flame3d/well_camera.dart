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

  /// Metres sideways for each metre down, along the line from the camera
  /// through a point of the picture. ([x], [y]) is measured from its top left
  /// corner, in the units of the viewport.
  ///
  /// Taken from the matrices that the picture is drawn with, tilt included.
  ({double x, double z}) slopeAt(double x, double y) {
    final size = viewport.virtualSize;
    final projection = projectionMatrix;
    // The camera looks along -z of its own axes.
    final ray = Vector3(
      (2 * x / size.x - 1) / projection.entry(0, 0),
      (1 - 2 * y / size.y) / projection.entry(1, 1),
      -1,
    );
    // The view matrix only turns and moves, so its columns turn a direction
    // back.
    final view = viewMatrix;
    double along(int axis) =>
        view.entry(0, axis) * ray.x +
        view.entry(1, axis) * ray.y +
        view.entry(2, axis) * ray.z;
    final down = SceneSpace.downFromY(along(1));
    return (x: along(0) / down, z: along(2) / down);
  }
}
