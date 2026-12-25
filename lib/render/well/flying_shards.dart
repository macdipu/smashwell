import 'dart:math' as math;

import 'package:smashwell/render/scene_renderer.dart';
import 'package:smashwell/render/shard_pool.dart';
import 'package:smashwell/render/well/glass_place.dart';
import 'package:smashwell_core/smashwell_core.dart';

/// Where one shard started and how it moves. Reused, never replaced.
class _Flight {
  double x = 0;
  double depth = 0;
  double z = 0;
  double speedX = 0;
  double speedDown = 0;
  double speedZ = 0;
  double turn = 0;
  double spinX = 0;
  double spinY = 0;
  double spinZ = 0;

  /// The shard's own origin in its file, which the renderer adds.
  double fileX = 0;
  double fileZ = 0;
}

/// Shards that have come loose. They fall, spin and fade, and touch nothing.
///
/// Where a shard is follows from its age alone, so its motion is smooth at any
/// frame rate.
class FlyingShards {
  FlyingShards(this._slots, {required this.gravity});

  // From docs/architecture.md.
  static const capacity = 60;
  static const lifeSeconds = 1.5;

  // How it looks, chosen by eye. None of this changes the game.
  static const _outward = 1.0;
  static const _inward = 0.5;
  static const _ballPush = 3.0;
  static const _crashPush = 8.0;

  /// Shards closer to the camera than this are not drawn, because one would
  /// fill the screen. They come into view over the next [_nearFade] metres.
  static const _nearest = 0.08;
  static const _nearFade = 0.3;

  final List<SceneSlot> _slots;
  final double gravity;
  final List<_Flight> _flights = List.generate(capacity, (_) => _Flight());

  late final ShardPool _pool = ShardPool(
    capacity: capacity,
    lifeSeconds: lifeSeconds,
    onFreed: (id) => _slots[id].visible = false,
  );

  int _next = 0;

  int get live => _pool.live;

  void clear() => _pool.clear();

  /// Lets go of one shard of [pane], [now] seconds into the run.
  void release({
    required PaneState pane,
    required int shard,
    required SceneModel model,
    required SceneLook look,
    required double hitX,
    required double hitZ,
    required bool crash,
    required double fallSpeed,
    required double now,
  }) {
    // The pool is a ring too, so this place is free or holds the oldest shard.
    final id = _next;
    _next = (_next + 1) % capacity;
    _pool.release(id: id, pane: pane.id, now: now);
    _slots[id].show(model, look, part: shard);

    final origin = model.originOf(shard);
    final cos = math.cos(pane.angle);
    final sin = math.sin(pane.angle);
    final x = pane.x + origin.x * cos - origin.z * sin;
    final z = pane.z + origin.x * sin + origin.z * cos;
    final awayX = x - hitX;
    final awayZ = z - hitZ;
    final away = math.sqrt(awayX * awayX + awayZ * awayZ);
    // Different for every shard, but the same in every run.
    final mix = (pane.id * 31 + shard) * 0.618034 % 1;
    final spin = 2 + mix * 3;
    _flights[id]
      ..fileX = origin.x
      ..fileZ = origin.z
      ..x = x
      ..z = z
      ..depth = glassOriginDepth(pane)
      // Away from the hit, but near the wall inwards, or a turning shard would
      // go through the wall.
      ..speedX = _outward * awayX / (away + 0.3) - _inward * x
      ..speedZ = _outward * awayZ / (away + 0.3) - _inward * z
      // After a crash the shards must stay ahead of the falling camera.
      ..speedDown = crash
          ? fallSpeed + _crashPush / (1 + away / 2)
          : _ballPush / (1 + away)
      ..turn = -pane.angle
      ..spinX = shard.isEven ? spin : -spin
      ..spinY = 1 - 2 * mix
      ..spinZ = spin - 3.5;
  }

  /// Places every shard for a time [now], seconds into the run.
  void draw({required double now, required double cameraDepth}) {
    _pool.expire(now);
    for (var i = 0; i < _pool.live; i++) {
      final live = _pool[i];
      final slot = _slots[live.id];
      final flight = _flights[live.id];
      // The picture is up to one step behind the rules.
      final age = math.max<double>(0, now - live.born);
      final depth =
          flight.depth + flight.speedDown * age + gravity * age * age / 2;
      final near = (depth - cameraDepth - _nearest) / _nearFade;
      if (near <= 0) {
        slot.visible = false;
        continue;
      }
      final used = age / lifeSeconds;
      slot
        ..visible = true
        ..fade = (1 - used * used) * math.min(1, near)
        ..moveTo(
          x: flight.x + flight.speedX * age - flight.fileX,
          depth: depth,
          z: flight.z + flight.speedZ * age - flight.fileZ,
        )
        ..turnTo(
          x: flight.spinX * age,
          y: flight.turn + flight.spinY * age,
          z: flight.spinZ * age,
        );
    }
  }
}
