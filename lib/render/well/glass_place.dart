import 'dart:math' as math;

import 'package:smashwell/render/scene_renderer.dart';
import 'package:smashwell_core/smashwell_core.dart';

/// Metres from the middle of the glass up to the origin of its file. The bevel
/// of every pane begins at that origin, and only thin glass has its middle
/// there. Thick glass runs from 0.12 m below it to 0.03 m above it, and Heart
/// glass from 0.18 to 0.06 m.
double _liftOf(PaneType type) => switch (type) {
  PaneType.thick => 0.045,
  PaneType.heart => 0.06,
  _ => 0,
};

/// Where the origin of a pane's file goes, so that its glass is where the rules
/// have it. The same for a whole pane, its remains and its flying shards.
double glassOriginDepth(PaneState pane) => pane.depth - _liftOf(pane.type);

/// Where the origin of a [shard] of [model] is in the shaft: turned with its
/// pane, and on an iris pane as far out as its blade was when the pane broke.
({double x, double z}) shardPlace(
  PaneState pane,
  SceneModel model,
  int shard,
  IrisBlades blades,
) {
  var (:x, up: _, :z) = model.originOf(shard);
  if (pane.type == PaneType.iris) {
    final blade = blades.bladeAt(x, z);
    x += blades.shiftX(blade, pane.opening);
    z += blades.shiftZ(blade, pane.opening);
  }
  final cos = math.cos(pane.angle);
  final sin = math.sin(pane.angle);
  return (x: pane.x + x * cos - z * sin, z: pane.z + x * sin + z * cos);
}
