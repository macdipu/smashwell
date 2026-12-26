import 'dart:math' as math;
import 'dart:ui' show Color;

import 'package:smashwell/render/scene_renderer.dart';
import 'package:smashwell/render/shard_pool.dart';
import 'package:smashwell_core/smashwell_core.dart';

/// Where one glint starts and how far it gets. Reused, never replaced.
class _Path {
  double x = 0;
  double depth = 0;
  double z = 0;
  double reachX = 0;
  double reachDown = 0;
  double reachZ = 0;

  /// Metres down a second, to stay ahead of a camera that is falling past.
  double speedDown = 0;
  double turn = 0;
}

/// Small bright sparks that burst from the point where glass is hit. They
/// touch nothing.
///
/// Where a glint is follows from the event and its age alone, so it is the same
/// at any frame rate. All of them share one draw call.
class Glints {
  Glints(SceneRenderer renderer, SceneModel model, {required this.shaftRadius})
    : assert(model.partNames.length == capacity, 'one shape for each glint'),
      _parts = renderer.addBatched(model, look) {
    for (final part in _parts) {
      part.visible = false;
    }
  }

  static const capacity = 24;
  static const lifeSeconds = 0.3;

  /// A warm glow, to tell a glint from the white edges of shards. The other
  /// colour is see-through only to keep all glints in the pass for see-through
  /// things.
  static const look = SceneLook(
    color: Color(0x80FFFFFF),
    finish: SceneFinish.spark,
    edgeColor: Color(0xFFFFF0C8),
  );

  // How it looks, chosen by eye. None of this changes the game.
  static const _forBall = 12;
  static const _forCrash = 24;

  /// How many panes that break in one step can have all their glints.
  static int panesAtOnce(BreakCause cause) =>
      capacity ~/ (cause == BreakCause.crash ? _forCrash : _forBall);

  /// Length of each spark in metres.
  static final List<double> lengths = [
    for (var i = 0; i < capacity; i++) 0.25 + 0.3 * _mix(i, 0.618034),
  ];

  /// Glints closer to the camera than this are not drawn, like balls. They
  /// come into view over the next [_nearFade] metres.
  static const _nearest = 1.5;
  static const _nearFade = 1.5;

  /// How far from the wall they stop.
  static const _wallGap = 0.15;

  final double shaftRadius;
  final List<ScenePart> _parts;
  final List<_Path> _paths = List.generate(capacity, (_) => _Path());

  late final ShardPool _pool = ShardPool(
    capacity: capacity,
    lifeSeconds: lifeSeconds,
    onFreed: (id) => _parts[id].visible = false,
  );

  int _next = 0;

  int get live => _pool.live;

  void clear() {
    _pool.clear();
    _next = 0;
  }

  /// Spread evenly from 0 to 1, and the same in every run.
  static double _mix(int number, double step) => (number + 1) * step % 1;

  /// Starts the glints of one hit, [now] seconds into the run.
  void burst(
    PaneBroken event, {
    required double fallSpeed,
    required double now,
  }) => _start(
    event.paneId,
    x: event.x,
    depth: event.depth,
    z: event.z,
    crash: event.cause == BreakCause.crash,
    fallSpeed: fallSpeed,
    now: now,
  );

  /// Starts the glints of a power-up that was hit, so that it does not just
  /// vanish.
  void collect(PowerUpCollected event, {required double now}) => _start(
    event.powerUpId,
    x: event.x,
    depth: event.depth,
    z: event.z,
    crash: false,
    fallSpeed: 0,
    now: now,
  );

  void _start(
    int source, {
    required double x,
    required double depth,
    required double z,
    required bool crash,
    required double fallSpeed,
    required double now,
  }) {
    final count = crash ? _forCrash : _forBall;
    final first = _mix(source, 0.7548777);
    for (var i = 0; i < count; i++) {
      // The pool is a ring too, so this place is free or holds the oldest one.
      final id = _next;
      _next = (_next + 1) % capacity;
      _pool.release(id: id, pane: source, now: now);

      final angle =
          (first + (i + 0.6 * _mix(i, 0.618034)) / count) * 2 * math.pi;
      final far = _mix(i + source, 0.5698403);
      final reach = crash ? 1.0 + 1.9 * far : 0.7 + 1.6 * far;
      var endX = x + reach * math.cos(angle);
      var endZ = z + reach * math.sin(angle);
      // Beside the wall they slide along it, and do not go into it.
      final end = math.sqrt(endX * endX + endZ * endZ);
      final most = shaftRadius - _wallGap;
      if (end > most) {
        endX *= most / end;
        endZ *= most / end;
      }
      final path = _paths[id]
        ..x = x
        ..z = z
        ..depth = depth
        ..reachX = endX - x
        ..reachZ = endZ - z
        // Back towards the camera, in front of the glass that is still there.
        // In a crash the camera is at the glass, so they must fly ahead of it.
        ..reachDown = crash ? 6 + 7 * _mix(i, 0.7548777) : -0.3 - 1.2 * far
        ..speedDown = crash ? fallSpeed : 0;
      // It lies flat and points the way it flies, which the camera sees best.
      path.turn = -math.atan2(path.reachZ, path.reachX);
    }
  }

  /// Places every glint for a time [now], seconds into the run.
  void draw({required double now, required double cameraDepth}) {
    _pool.expire(now);
    for (var i = 0; i < _pool.live; i++) {
      final live = _pool[i];
      final part = _parts[live.id];
      final path = _paths[live.id];
      // The picture is up to one step behind the rules.
      final age = math.max<double>(0, now - live.born);
      final used = age / lifeSeconds;
      // Fast at first, then slower.
      final gone = used * (2 - used);
      final depth = path.depth + path.reachDown * gone + path.speedDown * age;
      final near = (depth - cameraDepth - _nearest) / _nearFade;
      if (near <= 0) {
        part.visible = false;
        continue;
      }
      part
        ..visible = true
        ..fade = (1 - used * used) * math.min(1, near)
        ..moveTo(
          x: path.x + path.reachX * gone,
          depth: depth,
          z: path.z + path.reachZ * gone,
        )
        ..turnTo(x: 0, y: path.turn, z: 0);
    }
  }
}
