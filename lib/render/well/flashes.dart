import 'dart:math' as math;
import 'dart:ui' show Color;

import 'package:smashwell/render/scene_renderer.dart';
import 'package:smashwell/render/shard_pool.dart';
import 'package:smashwell_core/smashwell_core.dart';

/// The flash of a ball that explodes during Burst: a flat star that shoots out
/// to where the explosion clears glass, and soft light around it. Both fade.
///
/// How a flash looks follows from the event and its age alone, so it is the
/// same at any frame rate. All stars share one draw call. Only the newest
/// explosion has the light, which costs one more.
///
/// All flashes share the light of [_together]. Players can cause more than
/// three a second, and several bright ones at once would light up a large part
/// of the screen each time.
class Flashes {
  Flashes(SceneRenderer renderer, SceneModel model, {required this.reach})
    : assert(model.partNames.length == capacity, 'one star for each flash'),
      _parts = renderer.addBatched(model, look),
      _light = renderer.addSlots(1, renderer.halo(reach), lightLook).single {
    for (final part in _parts) {
      part.visible = false;
    }
  }

  /// Two throws with the highest streak. The balls of one throw can explode at
  /// different panes, and three such throws fit into [lifeSeconds]. Then the
  /// oldest give way, which are nearly gone.
  static const capacity = 8;
  static const lifeSeconds = 0.3;

  /// White in the middle, with tips in the colour of Burst. The other colour is
  /// see-through only to keep it in the pass for see-through things.
  static const look = SceneLook(
    color: Color(0x80FFFFFF),
    finish: SceneFinish.spark,
    edgeColor: Color(0xFFFF7043),
  );

  static const lightLook = SceneLook(
    color: Color(0xFFFF7043),
    finish: SceneFinish.halo,
  );

  /// All flashes together are at most as bright as this many new ones. Keeps
  /// what lights up under a quarter of any 10 degrees of the view, on a phone
  /// 6.6 cm wide at 30 cm.
  static const _together = 1.5;

  /// Short, because the next explosion takes the light away, and that can be in
  /// the next step.
  static const _lightSeconds = 0.2;
  static const _lightStrength = 0.8;

  // How it looks, chosen by eye. None of this changes the game.
  static const _firstSize = 0.4;

  /// Above the glass, so that what is left of it does not cover the star.
  static const _above = 0.1;

  /// The light is above the star, or it would hide it.
  static const _lightAbove = 0.05;

  /// Closer to the camera a flash would fill the screen, so it is not drawn. It
  /// has its full strength [_nearFade] metres further down.
  static const _nearest = 1.5;
  static const _nearFade = 4.5;

  /// How far an explosion clears glass, in metres.
  final double reach;
  final List<ScenePart> _parts;
  final SceneSlot _light;
  final List<double> _depths = List.filled(capacity, 0);

  late final ShardPool _pool = ShardPool(
    capacity: capacity,
    lifeSeconds: lifeSeconds,
    onFreed: (id) => _parts[id].visible = false,
  );

  int _next = 0;

  /// Of this run, so that two stars at one place are not turned the same.
  int _count = 0;

  int get live => _pool.live;

  void clear() {
    _pool.clear();
    _light.visible = false;
    _next = 0;
    _count = 0;
  }

  /// Starts the flash of one explosion, [now] seconds into the run.
  void start(BallExploded event, {required double now}) {
    // The pool is a ring too, so this place is free or holds the oldest one.
    final id = _next;
    _next = (_next + 1) % capacity;
    _pool.release(id: id, pane: _count, now: now);
    _depths[id] = event.depth - _above;
    _light.moveTo(x: event.x, depth: _depths[id] - _lightAbove, z: event.z);
    _parts[id]
      ..moveTo(x: event.x, depth: _depths[id], z: event.z)
      ..turnTo(x: 0, y: _count++ * 0.618034 * 2 * math.pi, z: 0);
  }

  /// From 0 where a flash is too close to be drawn to 1 where it is at full
  /// strength.
  double _far(int id, double cameraDepth) =>
      ((_depths[id] - cameraDepth - _nearest) / _nearFade).clamp(0, 1);

  /// How much of its light a flash of this [age] in seconds has left.
  static double _left(double age) =>
      1 - (age / lifeSeconds) * (age / lifeSeconds);

  // The picture is up to one step behind the rules.
  static double _age(LiveShard live, double now) =>
      math.max<double>(0, now - live.born);

  /// Shows every flash as it is at [now], seconds into the run.
  void draw({required double now, required double cameraDepth}) {
    _pool.expire(now);
    _light.visible = false;
    var all = 0.0;
    for (var i = 0; i < _pool.live; i++) {
      final live = _pool[i];
      // Counts in full from half its strength on. A near one is dim, but large.
      final far = math.min<double>(1, 2 * _far(live.id, cameraDepth));
      all += far * _left(_age(live, now));
    }
    final share = math.min<double>(1, _together / all);
    for (var i = 0; i < _pool.live; i++) {
      final live = _pool[i];
      final age = _age(live, now);
      final strength = share * _far(live.id, cameraDepth) * _left(age);
      final part = _parts[live.id]..visible = strength > 0;
      if (strength <= 0) continue;
      final used = age / lifeSeconds;
      // Fast at first, then slower.
      final gone = 1 - (1 - used) * (1 - used);
      part
        ..size = reach * (_firstSize + (1 - _firstSize) * gone)
        ..fade = strength;
      if (i < _pool.live - 1 || age >= _lightSeconds) continue;
      final left = 1 - age / _lightSeconds;
      _light
        ..visible = true
        ..fade = _lightStrength * left * left * strength;
    }
  }
}
