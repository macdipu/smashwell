import 'package:flame_3d/core.dart' show Vector3;
import 'package:smashwell/render/flame3d/flame3d_scene_renderer.dart';
import 'package:smashwell/render/flame3d/scene_part.dart';
import 'package:smashwell/render/scene_renderer.dart';
import 'package:smashwell/render/well/well_models.dart';

/// The real renderer, but a test can see what is placed where.
class WatchedRenderer extends Flame3dSceneRenderer {
  final List<SlotPart> slots = [];
  final List<PlacedPart> batched = [];
  final Map<PlacedPart, SceneLook> batchedLooks = {};

  final List<SceneGroup> groups = [];

  double cameraDepth = 0;
  double fieldOfView = 0;
  double tiltX = 0;
  double tiltZ = 0;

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
  SceneGroup addGroup(SceneModel model, SceneLook look, {required int copies}) {
    final added = super.addGroup(model, look, copies: copies);
    groups.add(added);
    return added;
  }

  @override
  void remove(Iterable<ScenePart> parts) {
    super.remove(parts);
    final gone = Set<ScenePart>.identity()..addAll(parts);
    slots.removeWhere(gone.contains);
    groups.removeWhere((group) => group.parts.any(gone.contains));
  }

  /// All parts on screen of the open worlds.
  List<PlacedPart> get land => [
    for (final slot in slots)
      if (slot.visible &&
          (slot.look.finish == SceneFinish.land ||
              slot.look.finish == SceneFinish.halo))
        slot,
    for (final group in groups)
      for (final part in group.parts)
        if (part.visible) part as PlacedPart,
  ];

  @override
  void placeCamera({required double depth, double fieldOfView = 60}) {
    cameraDepth = depth;
    this.fieldOfView = fieldOfView;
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

  /// Wall sections on screen.
  List<SlotPart> walls(WellModels models) => [
    for (final wall in models.walls) ...showing(wall.model),
  ];

  /// Props on screen.
  List<SlotPart> props(WellModels models) => [
    for (final prop in models.props) ...showing(prop),
  ];

  /// Glints on screen.
  List<PlacedPart> get glints => [
    for (final part in batched)
      if (part.visible && part.name == 'spark') part,
  ];

  /// Flashes of explosions on screen.
  List<PlacedPart> get flashes => [
    for (final part in batched)
      if (part.visible && part.name == 'star') part,
  ];

  /// Shards on screen that are still in their pane.
  List<PlacedPart> get inPlace => [
    for (final part in batched)
      if (part.visible && part.name != 'spark' && part.name != 'star') part,
  ];
}

/// Where a part's own origin is: x, metres below the scene's origin, and z.
Vector3 placeOf(PlacedPart part) {
  final at = part.matrix.getTranslation();
  return Vector3(at.x, -at.y, at.z);
}
