import 'package:flame_3d/core.dart' show Vector3;
import 'package:smashwell/render/flame3d/flame3d_scene_renderer.dart';
import 'package:smashwell/render/flame3d/scene_part.dart';
import 'package:smashwell/render/scene_renderer.dart';

/// The real renderer, but a test can see what is placed where.
class WatchedRenderer extends Flame3dSceneRenderer {
  final List<SlotPart> slots = [];
  final List<PlacedPart> batched = [];
  final Map<PlacedPart, SceneLook> batchedLooks = {};

  double cameraDepth = 0;
  double tiltX = 0;
  double tiltZ = 0;

  /// The tilt that the camera was last placed with. Only this one is drawn.
  double drawnTiltX = 0;
  double drawnTiltZ = 0;

  @override
  List<SceneSlot> addSlots(int count, SceneModel model, SceneLook look) {
    final added = super.addSlots(count, model, look);
    slots.addAll(added.cast());
    return added;
  }

  @override
  List<ScenePart> addBatched(
    SceneModel model,
    SceneLook look, {
    int copies = 1,
  }) {
    final added = super.addBatched(model, look, copies: copies);
    batched.addAll(added.cast());
    for (final part in added) {
      batchedLooks[part as PlacedPart] = look;
    }
    return added;
  }

  @override
  void placeCamera({required double depth, double fieldOfView = 60}) {
    cameraDepth = depth;
    drawnTiltX = tiltX;
    drawnTiltZ = tiltZ;
    super.placeCamera(depth: depth, fieldOfView: fieldOfView);
  }

  @override
  void tiltCamera({required double x, required double z}) {
    tiltX = x;
    tiltZ = z;
    super.tiltCamera(x: x, z: z);
  }

  /// Slots on screen that show [model].
  List<SlotPart> showing(SceneModel model, {SceneLook? look}) => [
    for (final slot in slots)
      if (slot.visible &&
          (model as LoadedModel).shapes.contains(slot.shape) &&
          (look == null || slot.look == look))
        slot,
  ];

  List<PlacedPart> get inPlace => [
    for (final part in batched)
      if (part.visible) part,
  ];
}

/// Where a part's own origin is: x, metres below the scene's origin, and z.
Vector3 placeOf(PlacedPart part) {
  final at = part.matrix.getTranslation();
  return Vector3(at.x, -at.y, at.z);
}
