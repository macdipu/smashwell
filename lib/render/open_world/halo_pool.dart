import 'dart:math' as math;
import 'dart:ui' show Color;

import 'package:smashwell/render/scene_renderer.dart';

/// Chooses which soft lights are drawn and how strong they are, so that they
/// stay inside the limits of docs/style.md. Every one of them is a see-through
/// draw call that may cover a large part of the picture.
///
/// Call [begin], then [offer] every light near the camera, the nearest first or
/// not, and then [end].
class HaloPool {
  HaloPool(SceneRenderer renderer, SceneModel any)
    : _slots = renderer.addSlots(most, any, _looks.first);

  /// `openWorlds.limits` in style.json, as shares of the picture.
  static const most = 8;
  static const shareEach = 0.12;
  static const shareOfFrame = 0.2;
  static const shareTogether = 0.4;

  /// The light of the thing in the middle, added at its strongest.
  static const peak = 0.6;

  static const _near = 4.0;
  static const _far = 64.0;

  /// A light comes or goes over this many metres of falling.
  static const _changeMetres = 6.0;

  /// After a jump of the camera, everything is in place at once.
  static const _jumpMetres = 5.0;

  static const _room = 96;

  static final List<SceneLook> _looks = [
    for (final light in SceneLight.values)
      SceneLook(
        color: const Color(0x99FFFFFF),
        finish: SceneFinish.halo,
        light: light,
      ),
  ];

  final List<SceneSlot> _slots;

  /// What each slot shows, or -1, and how much of it has come into view.
  final List<int> _shown = List.filled(most, -1);
  final List<double> _gates = List.filled(most, 0);

  final List<_Halo> _offers = [for (var i = 0; i < _room; i++) _Halo()];
  final List<_Halo> _nearFirst = [];

  double _camera = double.nan;
  double _halfHeight = 1;
  double _halfWidth = 1;
  int _allowed = most;

  /// The share of the picture that the last frame's lights cover, for tests.
  double get share => _share;
  double _share = 0;

  int get inView => _shown.where((key) => key >= 0).length;

  /// [slopeX] and [slopeZ] are how far the picture reaches sideways and up for
  /// every metre of depth.
  void begin({
    required double camera,
    required double slopeX,
    required double slopeZ,
    required int allowed,
  }) {
    final moved = (camera - _camera).abs();
    _step = moved <= _jumpMetres ? moved / _changeMetres : 1;
    _camera = camera;
    _halfWidth = slopeX;
    _halfHeight = slopeZ;
    _allowed = math.min(allowed, most);
    _nearFirst.clear();
  }

  double _step = 1;

  /// A light at [x], [depth] and [z]. The same [key] must name it in every
  /// frame. [strength] is the light of its room. The light around a frame is a
  /// band that begins at [hole] metres from its middle.
  void offer({
    required int key,
    required SceneModel model,
    required SceneLight light,
    required double x,
    required double depth,
    required double z,
    required double radius,
    required double strength,
    double hole = 0,
  }) {
    final away = depth - _camera;
    if (away <= _near || away >= _far || _nearFirst.length == _room) return;
    final (wide, high) = (_halfWidth * away, _halfHeight * away);
    if (x.abs() >= wide + radius || z.abs() >= high + radius) return;
    final share = math.pi * (radius * radius - hole * hole) / (4 * wide * high);
    final limit = hole > 0 ? shareOfFrame : shareEach;
    // Gone when it reaches its share.
    var own = strength * ((limit - share) / (0.5 * limit)).clamp(0.0, 1.0);
    // Only far panes have light around them, because it would hide gems.
    if (hole > 0) own *= ((away - 12) / 4).clamp(0.0, 1.0);
    if (own <= 0) return;
    _nearFirst.add(
      _offers[_nearFirst.length]
        ..key = key
        ..model = model
        ..light = light
        ..x = x
        ..depth = depth
        ..z = z
        ..away = away
        // In the picture, as a slope.
        ..radius = radius / away
        ..hole = hole / away
        ..share = share
        ..strength = own
        ..wanted = false,
    );
  }

  void end() {
    // Few, and nearly in order.
    _nearFirst.sort(_byDistance);
    var (count, together) = (0, 0.0);
    for (var i = 0; i < _nearFirst.length && count < _allowed; i++) {
      final halo = _nearFirst[i];
      if (together + halo.share > shareTogether) continue;
      var free = true;
      for (var k = 0; k < i && free; k++) {
        free = !_nearFirst[k].wanted || !_nearFirst[k].overlaps(halo);
      }
      if (!free) continue;
      halo.wanted = true;
      count++;
      together += halo.share;
    }

    // Those that are shown come and go slowly. One that is no longer offered is
    // already dark.
    for (var i = 0; i < most; i++) {
      if (_shown[i] < 0) continue;
      final halo = _find(_shown[i]);
      final gate = halo == null
          ? 0.0
          : (_gates[i] + (halo.wanted ? _step : -_step)).clamp(0.0, 1.0);
      _gates[i] = gate;
      if (gate == 0) {
        _shown[i] = -1;
      } else {
        halo!.isShown = true;
      }
    }
    for (final halo in _nearFirst) {
      if (!halo.wanted || halo.isShown || _step == 0) continue;
      final slot = _shown.indexOf(-1);
      if (slot < 0) break;
      _shown[slot] = halo.key;
      _gates[slot] = _step.clamp(0.0, 1.0);
    }

    var sum = 0.0;
    for (var i = 0; i < most; i++) {
      if (_shown[i] < 0) continue;
      final halo = _find(_shown[i])!;
      // A light that is nearly dark counts less and less, or all others would
      // jump when it is gone.
      sum += halo.share * math.min(1, 4 * _gates[i] * halo.strength);
    }
    // Only while one goes and another comes.
    final dim = sum > shareTogether ? shareTogether / sum : 1.0;
    _share = sum * dim;
    for (var i = 0; i < most; i++) {
      final slot = _slots[i]..visible = _shown[i] >= 0;
      if (!slot.visible) continue;
      final halo = _find(_shown[i])!..isShown = false;
      slot
        ..show(halo.model, _looks[halo.light.index])
        ..fade = _gates[i] * halo.strength * dim
        ..moveTo(x: halo.x, depth: halo.depth, z: halo.z);
    }
  }

  void clear() {
    _camera = double.nan;
    _shown.fillRange(0, most, -1);
    _gates.fillRange(0, most, 0);
    for (final slot in _slots) {
      slot.visible = false;
    }
  }

  _Halo? _find(int key) {
    for (final halo in _nearFirst) {
      if (halo.key == key) return halo;
    }
    return null;
  }

  static int _byDistance(_Halo a, _Halo b) => a.away.compareTo(b.away);
}

class _Halo {
  int key = -1;
  late SceneModel model;
  SceneLight light = SceneLight.first;
  double x = 0;
  double depth = 0;
  double z = 0;
  double away = 1;
  double radius = 0;
  double hole = 0;
  double share = 0;
  double strength = 0;
  bool wanted = false;
  bool isShown = false;

  /// Whether the inner halves of both lie over each other in the picture. That
  /// of a band is the part of it around its middle line.
  bool overlaps(_Halo other) {
    final dx = x / away - other.x / other.away;
    final dz = z / away - other.z / other.away;
    final apart = math.sqrt(dx * dx + dz * dz);
    final (from, to) = _bright;
    final (otherFrom, otherTo) = other._bright;
    return apart < to + otherTo &&
        apart + otherTo > from &&
        apart + to > otherFrom;
  }

  (double, double) get _bright {
    if (hole == 0) return (0, radius / 2);
    final edge = (radius - hole) / 4;
    return (hole + edge, radius - edge);
  }
}
