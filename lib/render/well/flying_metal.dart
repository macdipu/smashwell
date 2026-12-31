import 'dart:math' as math;

import 'package:smashwell/render/scene_renderer.dart';
import 'package:smashwell/render/shard_pool.dart';
import 'package:smashwell/render/well/flying_shards.dart';
import 'package:smashwell/render/well/picture_gravity.dart';

/// Where one piece started and how it moves. Reused, never replaced.
class _Flight {
  late PictureGravity gravity;

  double x = 0;
  double depth = 0;
  double z = 0;
  double speedX = 0;
  double speedDown = 0;

  /// Around +y, as the piece hung.
  double turn = 0;

  /// Radians a second by which one end drops while the other is held. The far
  /// end, [arm] metres along the piece's own x axis, is the one that is held.
  /// An [arm] of 0 holds the origin.
  double tip = 0;
  double arm = 0;

  /// The piece's own origin in its file, which the renderer adds.
  double fileX = 0;
  double fileZ = 0;
}

/// Rods that broke, and the halves of a door that the camera burst through.
/// They fall, tip over and fade like shards, and touch nothing.
///
/// Where a piece is follows from its age alone, so its motion is smooth at any
/// frame rate.
class FlyingMetal {
  FlyingMetal(this._slots, {required this.gravity});

  /// Two sets of rods and a door at once.
  static const capacity = 8;

  // How it looks, chosen by eye. None of this changes the game.
  static const _crashPush = 8.0;
  static const _rodTip = 1.6;
  static const _doorTip = 1.1;
  static const _doorApart = 3.0;

  /// Pieces closer to the camera than this are not drawn. They come into view
  /// over the next [_nearFade] metres.
  static const _nearest = 0.1;
  static const _nearFade = 0.6;

  final List<SceneSlot> _slots;

  /// Where things that come loose now fall to. Each keeps its own.
  PictureGravity gravity;
  final List<_Flight> _flights = List.generate(capacity, (_) => _Flight());

  late final ShardPool _pool = ShardPool(
    capacity: capacity,
    lifeSeconds: FlyingShards.lifeSeconds,
    onFreed: (id) => _slots[id].visible = false,
  );

  int _next = 0;

  void clear() => _pool.clear();

  _Flight _take(
    SceneModel model,
    SceneLook look, {
    required int part,
    required int owner,
    required double now,
  }) {
    // The pool is a ring too, so this place is free or holds the oldest piece.
    final id = _next;
    _next = (_next + 1) % capacity;
    _pool.release(id: id, pane: owner, now: now);
    _slots[id].show(model, look, part: part);
    final origin = model.originOf(part);
    return _flights[id]
      ..gravity = gravity
      ..fileX = origin.x
      ..fileZ = origin.z;
  }

  /// Lets go of a rod. Its hinge is at ([x], [z]), and it is turned by [turn]
  /// in the direction of the state. Its free end drops first.
  void releaseRod(
    SceneModel model,
    SceneLook look, {
    required int owner,
    required int rod,
    required double x,
    required double depth,
    required double z,
    required double turn,
    required bool crash,
    required double fallSpeed,
    required double now,
  }) {
    _take(model, look, part: 0, owner: owner, now: now)
      ..x = x
      ..z = z
      ..depth = depth
      ..speedX = 0
      // After a crash the rods must stay ahead of the falling camera.
      ..speedDown = crash ? fallSpeed + _crashPush / 2 : 0
      ..turn = -turn
      // Not all alike, but the same in every run.
      ..tip = _rodTip * (1 + 0.25 * (rod % 3))
      ..arm = 0;
  }

  /// Lets go of a half of a door that the camera has burst through. [side] is 1
  /// for the half towards +x and -1 for the other. Its straight edge is at [x]
  /// and drops first, so that the way is free at once.
  void releaseHalf(
    SceneModel model,
    SceneLook look, {
    required int part,
    required int owner,
    required int side,
    required double x,
    required double depth,
    required double reach,
    required double fallSpeed,
    required double now,
  }) {
    _take(model, look, part: part, owner: owner, now: now)
      ..x = x
      ..z = 0
      ..depth = depth
      ..speedX = side * _doorApart
      ..speedDown = fallSpeed + _crashPush
      ..turn = 0
      ..tip = side * _doorTip
      ..arm = side * reach;
  }

  /// Places every piece for a time [now], seconds into the run.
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
      final near = (depth - cameraDepth - _nearest) / _nearFade;
      if (near <= 0) {
        slot.visible = false;
        continue;
      }
      final used = age / FlyingShards.lifeSeconds;
      final tipped = flight.tip * age;
      slot
        ..visible = true
        ..fade = (1 - used * used) * math.min(1, near)
        ..moveTo(
          x:
              flight.x +
              flight.speedX * age +
              flight.arm * (1 - math.cos(tipped)) -
              flight.fileX,
          depth: depth + flight.arm * math.sin(tipped),
          z: flight.z + flight.gravity.aside * age * age / 2 - flight.fileZ,
        )
        ..turnTo(x: 0, y: flight.turn, z: tipped);
    }
  }
}
