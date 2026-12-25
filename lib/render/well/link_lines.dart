import 'package:smashwell/render/scene_renderer.dart';
import 'package:smashwell/render/well/glass_place.dart';
import 'package:smashwell/render/well/obstacle_looks.dart';
import 'package:smashwell/render/well/obstacle_models.dart';
import 'package:smashwell/render/well/world_look.dart';
import 'package:smashwell_core/smashwell_core.dart';

/// Draws the glowing lines that join linked panes, from the first pane of a
/// group to its last.
///
/// They run straight down near the rim, so the camera sees them from above as
/// strokes that point at the middle. A line on the axis would be a dot.
class LinkLines {
  LinkLines(
    SceneRenderer renderer,
    this._models, {
    required this.viewEnd,
    required this.tooMany,
  }) : _slots = renderer.addSlots(
         _piecesPerGroup * _mostGroups,
         _models.linkLines,
         ObstacleLooks.door,
       );

  // Two pieces are enough for any group that fits in a segment.
  static const _piecesPerGroup = 2;
  static const _mostGroups = 12;

  final ObstacleModels _models;
  final double viewEnd;
  final void Function(String what, int most) tooMany;
  final List<SceneSlot> _slots;

  void draw(GameState state, double camera, WorldLook look) {
    var used = 0;
    final panes = state.panes;
    for (var i = 0; i < panes.length; i++) {
      final first = panes[i];
      if (first.depth - camera >= viewEnd) break;
      final link = first.link;
      if (link == null || !first.isWhole || first.depth < camera) continue;
      // Only wind, gems and power-ups can be between linked panes, so the whole
      // group is one run in the list. It breaks as one, too.
      var last = i;
      while (last + 1 < panes.length && panes[last + 1].link == link) {
        last++;
      }
      if (last == i) continue;
      final top = glassOriginDepth(first);
      final height = glassOriginDepth(panes[last]) - top;
      i = last;

      // The longest piece that fits, as often as it takes to reach the end.
      const lengths = ObstacleModels.linkLineLengths;
      var part = 0;
      while (part + 1 < lengths.length && lengths[part + 1] <= height) {
        part++;
      }
      final length = lengths[part];
      final pieces = (height / length).ceil();
      if (used + pieces > _slots.length) {
        tooMany('groups of linked panes', _mostGroups);
        break;
      }
      for (var piece = 0; piece < pieces; piece++) {
        final down = pieces == 1 ? 0 : piece / (pieces - 1);
        _slots[used++]
          ..show(_models.linkLines, ObstacleLooks.linkLine(look), part: part)
          ..visible = true
          ..moveTo(x: 0, depth: top + (height - length) * down, z: 0);
      }
    }
    for (var i = used; i < _slots.length; i++) {
      _slots[i].visible = false;
    }
  }
}
