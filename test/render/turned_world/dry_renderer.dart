import 'package:flutter/widgets.dart' show Color;
import 'package:smashwell/render/flame3d/scene_part.dart';
import 'package:smashwell/render/scene_renderer.dart';

import '../well/watched_renderer.dart';

/// Real models and real places, without a GPU: nothing is sent there.
class DryRenderer extends WatchedRenderer {
  @override
  void upload(SceneModel model, {int copies = 1}) {}

  @override
  SceneGroup addGroup(SceneModel model, SceneLook look, {required int copies}) {
    final parts = addBatched(model, look, copies: copies);
    final group = _DryGroup(parts.cast(), look);
    groups.add(group);
    return group;
  }

  @override
  void setFog({
    required Color color,
    required double start,
    required double end,
  }) {}
}

class _DryGroup implements SceneGroup {
  _DryGroup(this.parts, this.look);

  @override
  final List<PlacedPart> parts;
  @override
  SceneLook look;
}
