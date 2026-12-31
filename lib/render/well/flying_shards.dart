import 'dart:math' as math;

import 'package:smashwell/render/scene_renderer.dart';
import 'package:smashwell/render/shard_pool.dart';
import 'package:smashwell/render/well/glass_place.dart';
import 'package:smashwell/render/well/picture_gravity.dart';
import 'package:smashwell_core/smashwell_core.dart';

/// Where one shard started and how it moves. Reused, never replaced.
class _Flight {
  late PictureGravity gravity;

  /// Where the shard's own origin was.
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
  double fileUp = 0;
  double fileZ = 0;

  /// It is not drawn closer to the camera than this, and comes into view over
  /// the next [nearFade] metres.
  double nearest = 0;
  double nearFade = 1;
}

/// Shards of glass and pieces of gems that have come loose, all from one pool.
/// They fall, spin and fade, and touch nothing.
///
/// Where a shard is follows from its age alone, so its motion is smooth at any
/// frame rate.
class FlyingShards {
  FlyingShards(this._slots, this._blades, {required this.gravity});

  // From docs/architecture.md.
  static const capacity = 60;
  static const lifeSeconds = 1.5;

  // How it looks, chosen by eye. None of this changes the game.
  static const _outward = 1.0;
  static const _inward = 0.5;
  static const _ballPush = 3.0;
  static const _crashPush = 8.0;

  // The same for the pieces of a gem. Gravity soon adds to [_gemPush].
  static const _gemOutward = 1.7;
  static const _gemInward = 0.7;
  static const _gemUpward = 4.0;
  static const _gemPush = 1.0;

  /// Closer to the camera than this, a shard would fill the screen. A piece of
  /// a gem hides more, because it is not clear.
  static const _nearest = 0.08;
  static const _nearFade = 0.3;
  static const nearestGem = 0.4;
  static const nearGemFade = 0.8;

  final List<SceneSlot> _slots;
  final IrisBlades _blades;

  /// Where things that come loose now fall to. Each keeps its own.
  PictureGravity gravity;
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
    final (:x, :z) = shardPlace(pane, model, shard, _blades);
    final awayX = x - hitX;
    final awayZ = z - hitZ;
    final away = math.sqrt(awayX * awayX + awayZ * awayZ);
    // Different for every shard, but the same in every run.
    final mix = (pane.id * 31 + shard) * 0.618034 % 1;
    final spin = 2 + mix * 3;
    final flight = _take(model, look, part: shard, owner: pane.id, now: now);
    flight
      ..x = x
      ..z = z
      ..depth = glassOriginDepth(pane) - flight.fileUp
      ..nearest = _nearest
      ..nearFade = _nearFade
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

  /// Lets go of one [piece] of a gem that broke in this step, turned by [turn]
  /// around +y. All of its pieces start where they were in the whole gem.
  void releaseGem(
    GemBroken gem, {
    required int piece,
    required SceneModel model,
    required SceneLook look,
    required double turn,
    required double now,
  }) {
    final flight = _take(model, look, part: piece, owner: gem.gemId, now: now);
    final cos = math.cos(turn);
    final sin = math.sin(turn);
    // From the middle of the gem.
    final besideX = flight.fileX * cos + flight.fileZ * sin;
    final besideZ = flight.fileZ * cos - flight.fileX * sin;
    final beside = math.sqrt(besideX * besideX + besideZ * besideZ);
    final mix = (gem.gemId * 31 + piece) * 0.618034 % 1;
    final spin = 2 + mix * 3;
    flight
      ..x = gem.x + besideX
      ..z = gem.z + besideZ
      ..depth = gem.depth - flight.fileUp
      ..nearest = nearestGem
      ..nearFade = nearGemFade
      // Away from the middle, but near the wall inwards, like glass.
      ..speedX = _gemOutward * besideX / (beside + 0.01) - _gemInward * gem.x
      ..speedZ = _gemOutward * besideZ / (beside + 0.01) - _gemInward * gem.z
      ..speedDown = _gemPush - _gemUpward * flight.fileUp
      ..turn = turn
      ..spinX = piece.isEven ? spin : -spin
      ..spinY = 1 - 2 * mix
      ..spinZ = spin - 3.5;
  }

  /// A place for one shard, which shows [part] of [model] from now on.
  _Flight _take(
    SceneModel model,
    SceneLook look, {
    required int part,
    required int owner,
    required double now,
  }) {
    // The pool is a ring too, so this place is free or holds the oldest shard.
    final id = _next;
    _next = (_next + 1) % capacity;
    _pool.release(id: id, pane: owner, now: now);
    _slots[id].show(model, look, part: part);
    final origin = model.originOf(part);
    return _flights[id]
      ..gravity = gravity
      ..fileX = origin.x
      ..fileUp = origin.up
      ..fileZ = origin.z;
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
          flight.depth +
          flight.speedDown * age +
          flight.gravity.along * age * age / 2;
      final near = (depth - cameraDepth - flight.nearest) / flight.nearFade;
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
          depth: depth + flight.fileUp,
          z:
              flight.z +
              flight.speedZ * age +
              flight.gravity.aside * age * age / 2 -
              flight.fileZ,
        )
        ..turnTo(
          x: flight.spinX * age,
          y: flight.turn + flight.spinY * age,
          z: flight.spinZ * age,
        );
    }
  }
}
