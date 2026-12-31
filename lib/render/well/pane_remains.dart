import 'package:smashwell/render/scene_renderer.dart';
import 'package:smashwell/render/well/glass_place.dart';
import 'package:smashwell/render/well/well_models.dart';
import 'package:smashwell/render/well/world_look.dart';
import 'package:smashwell_core/smashwell_core.dart';

/// The shards of one pane that are still in place.
class _Remains {
  _Remains(this.type, this.pattern, this.look, this.model, this.parts);

  final PaneType type;
  final int pattern;
  final SceneLook look;
  final SceneModel model;
  final List<ScenePart> parts;

  /// The pane shown, or null if this set is free.
  int? pane;
  bool seen = false;

  void take(PaneState state, IrisBlades blades) {
    pane = state.id;
    for (var i = 0; i < parts.length; i++) {
      final origin = model.originOf(i);
      final place = shardPlace(state, model, i, blades);
      parts[i]
        ..moveTo(
          x: place.x - origin.x,
          depth: glassOriginDepth(state),
          z: place.z - origin.z,
        )
        // The state turns from +x towards +z, the renderer the other way.
        ..turnTo(x: 0, y: -state.angle, z: 0);
    }
  }

  void free() {
    pane = null;
    for (final part in parts) {
      part.visible = false;
    }
  }
}

/// Draws panes that are cracked or have lost shards.
///
/// Shards in place lie side by side and never overlap, so the shards of one
/// pane can share draw calls.
class PaneRemains {
  PaneRemains(this._renderer, this._models, this._blades) {
    for (final type in PaneType.values) {
      for (final pattern in _models.patterns(type)) {
        for (var i = 0; i < _setsAtStart(type); i++) {
          _add(type, pattern, ItemLooks.glass(type));
        }
      }
    }
  }

  /// How many panes of one type and pattern can be broken at once before
  /// another set is needed in the middle of a run. Nothing is ever left of a
  /// linked pane, and there is only one Heart pane.
  static int _setsAtStart(PaneType type) => switch (type) {
    PaneType.linked => 0,
    PaneType.heart => 1,
    _ => 3,
  };

  final SceneRenderer _renderer;
  final WellModels _models;
  final IrisBlades _blades;
  final List<_Remains> _sets = [];

  _Remains _add(PaneType type, int pattern, SceneLook look) {
    final model = _models.brokenPane(type, pattern);
    final set = _Remains(
      type,
      pattern,
      look,
      model,
      _renderer.addBatched(model, look),
    )..free();
    _sets.add(set);
    return set;
  }

  void clear() {
    for (final set in _sets) {
      set.free();
    }
  }

  /// Call before the [show]s of a frame.
  void begin() {
    for (final set in _sets) {
      set.seen = false;
    }
  }

  /// Its [look] can change while it is shown.
  void show(PaneState pane, SceneLook look) {
    final set = _setFor(pane, look)..seen = true;
    for (var i = 0; i < set.parts.length; i++) {
      set.parts[i].visible = !pane.isReleased(i);
    }
  }

  /// Frees the panes that were not shown in this frame.
  void end() {
    for (final set in _sets) {
      if (!set.seen && set.pane != null) set.free();
    }
  }

  _Remains _setFor(PaneState pane, SceneLook look) {
    _Remains? free;
    for (final set in _sets) {
      if (!identical(set.look, look)) continue;
      if (set.pane == pane.id) return set;
      if (set.pane == null &&
          set.type == pane.type &&
          set.pattern == pane.pattern) {
        free ??= set;
      }
    }
    // Rarely more are needed. Adding one is better than losing glass that the
    // player can crash into, and it is cheap, because sets of the same model
    // share their shape.
    return (free ?? _add(pane.type, pane.pattern, look))..take(pane, _blades);
  }
}
