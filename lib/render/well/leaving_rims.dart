import 'dart:math' as math;

import 'package:smashwell/render/scene_renderer.dart';
import 'package:smashwell/render/well/flying_shards.dart';
import 'package:smashwell/render/well/world_look.dart';
import 'package:smashwell_core/smashwell_core.dart';

/// The white rims of gems that have just broken. Each fades where its gem was
/// while the pieces fly off, so that it does not vanish in the step of the hit.
class LeavingRims {
  LeavingRims(this._slots) : assert(_slots.length == capacity, 'one each');

  /// As many gems as [FlyingShards] has pieces for.
  static const capacity = 8;

  // Chosen by eye: 5 steps. The rim is the back of a larger gem, so when the
  // pieces are further apart it would show between them.
  static const double lifeSeconds = 5 / stepsPerSecond;

  final List<SceneSlot> _slots;

  /// When each came loose, in seconds into the run.
  final List<double> _born = List.filled(capacity, double.negativeInfinity);
  final List<double> _depth = List.filled(capacity, 0);
  int _next = 0;

  void clear() {
    _born.fillRange(0, capacity, double.negativeInfinity);
    for (final slot in _slots) {
      slot.visible = false;
    }
  }

  /// Lets go of the rim of [gem], which looked like [model]. Takes the place of
  /// the oldest.
  void release(
    GemBroken gem,
    SceneModel model, {
    required double turn,
    required double now,
  }) {
    _born[_next] = now;
    _depth[_next] = gem.depth;
    _slots[_next]
      ..show(model, ItemLooks.leavingRim)
      ..moveTo(x: gem.x, depth: gem.depth, z: gem.z)
      ..turnTo(x: 0, y: turn, z: 0);
    _next = (_next + 1) % capacity;
  }

  void draw({required double now, required double cameraDepth}) {
    for (var i = 0; i < capacity; i++) {
      // The picture is up to one step behind the rules.
      final left = 1 - math.max<double>(0, now - _born[i]) / lifeSeconds;
      final near =
          (_depth[i] - cameraDepth - FlyingShards.nearestGem) /
          FlyingShards.nearGemFade;
      _slots[i].visible = left > 0 && near > 0;
      if (left > 0) _slots[i].fade = left * left * math.min(1, near);
    }
  }
}
