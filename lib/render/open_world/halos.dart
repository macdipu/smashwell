import 'dart:math' as math;
import 'dart:ui' show Color;

import 'package:smashwell/render/open_world/open_paint.dart';
import 'package:smashwell/render/scene_renderer.dart';

/// Light that something would like to throw.
class HaloWish {
  double x = 0;
  double depth = 0;
  double z = 0;
  double radius = 1;

  /// Around a frame it is a ring.
  bool isFrame = false;
  late SceneLook look;

  /// From 0 to 1. [Halos] lowers it to what the limits of `docs/style-old.md`
  /// allow.
  double strength = 0;
}

/// Shows the light around things that glow, inside the limits of
/// `docs/style-old.md`: how many, how much of the picture they cover, and that
/// no two add up.
class Halos {
  Halos(this._renderer, {required double fovDegrees, required double aspect})
    : _halfHeight = math.tan(fovDegrees * math.pi / 360),
      _halfWidth = math.tan(fovDegrees * math.pi / 360) * aspect,
      _slots = _renderer.addSlots(most, _renderer.halo(1), _hidden);

  static const _hidden = SceneLook(
    color: Color(0x00000000),
    finish: SceneFinish.halo,
  );

  static const most = 8;

  /// Shares of the picture: of one, of one around a frame, and of all.
  static const _share = 0.12;
  static const _frameShare = 0.2;
  static const _shareTogether = 0.4;

  /// A pane this far away begins to have light around its frame, and one at
  /// [_frameTo] has all of it.
  static const _frameFrom = 12.0;
  static const _frameTo = 16.0;

  /// Any other light is gone here.
  static const _gone = 4.0;

  /// Weaker than this cannot be seen, and would cost a draw call.
  static const _least = 0.02;

  final SceneRenderer _renderer;
  final double _halfHeight;
  final double _halfWidth;
  final List<SceneSlot> _slots;

  final List<HaloWish> _pool = [];
  final List<HaloWish> _wishes = [];

  /// What is shown in this frame.
  final List<HaloWish> shown = [];

  void begin() {
    _wishes.clear();
    shown.clear();
  }

  /// A new wish to fill in.
  HaloWish add() {
    if (_wishes.length == _pool.length) _pool.add(HaloWish());
    final wish = _pool[_wishes.length];
    _wishes.add(wish);
    return wish;
  }

  /// How much of the picture a disc around it covers, at most.
  double shareOf(HaloWish wish, double camera) {
    final down = wish.depth - camera;
    final reach = wish.radius / down;
    double seen(double middle, double half) =>
        math.max(
          0,
          math.min(middle + reach, half) - math.max(middle - reach, -half),
        ) /
        (2 * half);
    return math.pi /
        4 *
        seen(wish.x / down, _halfWidth) *
        seen(wish.z / down, _halfHeight);
  }

  static double _ramp(double value, double from, double to) =>
      ((value - from) / (to - from)).clamp(0.0, 1.0);

  /// Shows at most [count] of them, the nearest first.
  void end(double camera, int count) {
    _wishes.sort((a, b) => a.depth.compareTo(b.depth));
    var left = _shareTogether;
    for (final wish in _wishes) {
      if (shown.length == math.min(count, most)) break;
      final down = wish.depth - camera;
      if (down <= _gone) continue;
      final share = shareOf(wish, camera);
      if (share <= 0) continue;
      final limit = wish.isFrame ? _frameShare : _share;
      var strength = wish.strength * (1 - _ramp(share, 0.7 * limit, limit));
      strength *= wish.isFrame
          ? _ramp(down, _frameFrom, _frameTo)
          : _ramp(down, _gone, 2 * _gone);
      for (final other in shown) {
        strength *= _besides(wish, other, camera);
      }
      if (strength < _least) continue;
      // One that is nearly dark takes little of the share.
      final cost = share * math.min(1, strength / (0.5 * wish.strength));
      if (cost > left) strength *= left / cost;
      if (strength < _least) continue;
      left -= math.min(cost, left);
      wish.strength = strength;
      shown.add(wish);
    }
    for (var i = 0; i < _slots.length; i++) {
      final slot = _slots[i]..visible = i < shown.length;
      if (!slot.visible) continue;
      final wish = shown[i];
      slot
        ..show(_renderer.halo(wish.radius), wish.look)
        ..fade = wish.strength
        ..moveTo(x: wish.x, depth: wish.depth, z: wish.z);
    }
  }

  /// How much is left of [wish] beside a nearer light: nothing where the bright
  /// halves of both lie on each other in the picture, all where they are apart.
  double _besides(HaloWish wish, HaloWish other, double camera) {
    final (near, far) = (other.depth - camera, wish.depth - camera);
    final x = wish.x / far - other.x / near;
    final z = wish.z / far - other.z / near;
    final apart = math.sqrt(x * x + z * z);
    // The bright part of a frame's light is a band.
    const band = OpenPaint.frameRing;
    final double reach;
    final double gap;
    if (wish.isFrame && other.isFrame) {
      reach = 0.6 / near + 0.6 / far;
      gap = (band / near - band / far).abs();
    } else if (wish.isFrame || other.isFrame) {
      final (ring, disc) = wish.isFrame ? (far, near) : (near, far);
      final radius = wish.isFrame ? other.radius : wish.radius;
      reach = 0.6 / ring + 0.5 * radius / disc;
      gap = (apart - band / ring).abs();
    } else {
      reach = 0.5 * wish.radius / far + 0.5 * other.radius / near;
      gap = apart;
    }
    return _ramp(gap, 0.6 * reach, reach);
  }

  /// Lets go of what the slots show.
  void hide() {
    for (final slot in _slots) {
      slot.visible = false;
    }
  }
}
