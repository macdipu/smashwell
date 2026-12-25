import 'dart:math' as math;

import 'package:smashwell/render/scene_renderer.dart';
import 'package:smashwell/render/well/glass_place.dart';
import 'package:smashwell/render/well/world_look.dart';
import 'package:smashwell_core/smashwell_core.dart';

/// The blades of one pane, which share a draw call.
class _Blades {
  _Blades(this.parts);

  /// In the order of their numbers in the rules.
  final List<ScenePart> parts;

  void hide() {
    for (final part in parts) {
      part.visible = false;
    }
  }
}

/// Draws whole iris panes. `PaneRemains` draws what is left of broken ones.
class IrisPanes {
  IrisPanes(this._renderer, this._model, this._blades) {
    for (var i = 0; i < _setsAtStart; i++) {
      _add();
    }
  }

  /// The densest rooms have about as many panes in view.
  static const _setsAtStart = 12;

  final SceneRenderer _renderer;
  final SceneModel _model;
  final IrisBlades _blades;
  final List<_Blades> _sets = [];
  int _used = 0;

  void _add() {
    final parts = _renderer.addBatched(_model, ItemLooks.glass(PaneType.iris));
    final names = _model.partNames;
    _sets.add(
      _Blades([
        for (var blade = 0; blade < _blades.count; blade++)
          parts[names.indexOf('blade_$blade')],
      ])..hide(),
    );
  }

  /// Call before the [show]s of a frame.
  void begin() => _used = 0;

  /// Places the blades between the last two steps, like the rest of the scene.
  void show(PaneState pane, double mix) {
    // Adding a set is cheap, because all of them have the same shape, and
    // better than losing glass that the player can crash into.
    if (_used == _sets.length) _add();
    final parts = _sets[_used++].parts;
    final opening =
        pane.previousOpening + (pane.opening - pane.previousOpening) * mix;
    final cos = math.cos(pane.angle);
    final sin = math.sin(pane.angle);
    for (var blade = 0; blade < parts.length; blade++) {
      final x = _blades.shiftX(blade, opening);
      final z = _blades.shiftZ(blade, opening);
      parts[blade]
        ..visible = true
        ..moveTo(
          x: pane.x + x * cos - z * sin,
          depth: glassOriginDepth(pane),
          z: pane.z + x * sin + z * cos,
        )
        // The state turns from +x towards +z, the renderer the other way.
        ..turnTo(x: 0, y: -pane.angle, z: 0);
    }
  }

  /// Hides the sets that no pane needed in this frame.
  void end() {
    for (var i = _used; i < _sets.length; i++) {
      _sets[i].hide();
    }
  }
}
