import 'dart:math' as math;

import 'package:smashwell/render/scene_renderer.dart';
import 'package:smashwell/render/turned_world/turned_kit.dart';
import 'package:smashwell/render/turned_world/turned_style.dart';
import 'package:smashwell_core/smashwell_core.dart';

/// A piece on the ground. Worked out only when its number is new.
class _Site {
  int number = -1;

  /// False if it would stand in the place of something larger.
  bool isFree = false;
  double x = 0;
  double depth = 0;

  /// The height of its foot over the usual one of the ground.
  double foot = 0;
  double turn = 0;
  double size = 1;
}

/// Draws the land around the flight, with "up" towards the top of the picture:
/// sky, far mountains, ground, what stands on it, and what holds the panes.
///
/// Only this is turned. Glass, gems, balls and the camera stay as they are, so
/// a tap throws as before.
///
/// What stands where follows from the number of a piece, counted from depth 0
/// through all worlds. So nothing moves at a border, and every run looks the
/// same.
class TurnedPlace {
  TurnedPlace(
    this._renderer,
    this.kit,
    this.style, {
    required double fogStart,
    required this.fogEnd,
  }) : assert(
         kit.pieces.every((piece) => piece.reach >= style.hazeEnd),
         'new pieces would appear in front of the haze',
       ) {
    SceneSlot slot(SceneModel model, SceneLook look, {required double slope}) =>
        _renderer.addSlots(1, model, look).single
          ..slope = slope
          ..visible = true;
    // The horizon of the sky is worked out for each pixel, so its face can stay
    // square to the view.
    _sky = slot(_renderer.sky(), style.skyLook, slope: 0);
    _backdrops = [
      for (final far in kit.backdrops)
        slot(
          far.model,
          style.lookOf(far.name, leastHaze: far.leastHaze),
          slope: style.slope,
        ),
    ];
    final ground = style.lookOf('ground');
    _grounds = _renderer.addSlots(groundsInView, kit.grounds.first, ground);
    for (final part in _grounds) {
      part
        ..slope = 0
        ..visible = true;
    }
    _groundLook = ground;
    _pieces = [
      for (final kind in kit.pieces)
        _renderer.addGroup(
          kind.model,
          style.lookOf(kind.name),
          copies: kind.copies,
        ),
    ];
    for (final group in _pieces) {
      for (final part in group.parts) {
        part.slope = style.slope;
      }
    }
    _sites = [
      for (final kind in kit.pieces) List.generate(kind.copies, (_) => _Site()),
    ];
    _gates = [
      for (final gate in kit.gates)
        _renderer.addGroup(
          gate,
          style.lookOf('gate'),
          copies: TurnedKit.gatesTogether,
        ),
    ];
    for (final group in _gates) {
      for (final part in group.parts) {
        part
          ..slope = 0
          ..visible = false;
      }
    }
    _renderer
      ..setFog(color: style.haze, start: fogStart, end: fogEnd)
      ..setDaylight(style.daylight);
  }

  /// Nothing but what holds a pane is nearer to the middle of the flight. The
  /// rim of a rotating pane reaches 3.45 m and the blades of an iris 3.49 m.
  static const freeMetres = 4.0;

  /// With the one that the camera is over, they reach at least 320 m ahead.
  static const groundsInView = 5;

  /// Pieces are drawn until they are this far behind the camera, because wide
  /// ones still show at the edge of the picture.
  static const behind = 10.0;

  /// The holder of a pane comes into view over the last of these metres before
  /// the pane does.
  static const _gateFade = 14.0;

  /// Keeps these choices apart from others with the same seed.
  static const _groundStream = 0x3e11;
  static const _pieceStream = 0x3e20;

  /// The far mountains turn to one side and back within so many metres.
  static const _swayMetres = 5200.0;

  final SceneRenderer _renderer;
  final TurnedKit kit;
  final TurnedStyle style;

  /// Panes, gems and balls are all haze from here on, so nearer than this they
  /// come into view.
  final double fogEnd;

  late final SceneSlot _sky;
  late final List<SceneSlot> _backdrops;
  late final List<SceneSlot> _grounds;
  late final SceneLook _groundLook;
  final List<int> _groundNumbers = List.filled(groundsInView, -1);
  late final List<SceneGroup> _pieces;
  late final List<List<_Site>> _sites;
  late final List<SceneGroup> _gates;
  late final List<int> _gatesUsed = List.filled(kit.gates.length, 0);

  /// Places everything for a camera at depth [camera].
  void draw(GameState state, double camera) {
    _sky.moveTo(x: 0, depth: camera, z: 0);
    final sway = math.sin(camera * 2 * math.pi / _swayMetres);
    for (var i = 0; i < _backdrops.length; i++) {
      _backdrops[i]
        ..moveTo(x: 0, depth: camera, z: 0)
        ..turnTo(x: 0, y: kit.backdrops[i].sway * sway, z: 0);
    }
    _drawGround(camera);
    for (var kind = 0; kind < _pieces.length; kind++) {
      _drawPieces(kind, camera);
    }
    _drawGates(state, camera);
  }

  /// Which ground lies at a [number], and whether it has half a turn. Never the
  /// same one as before or after it.
  static ({int variant, bool turned}) groundAt(int number, int count) {
    SeededRandom random(int number) =>
        SeededRandom(number, stream: _groundStream);
    final own = random(number);
    var variant = own.nextInt(count);
    final turned = own.nextInt(2) == 1;
    if (number.isOdd && count > 2) {
      // Even ones choose freely, and odd ones take what is left.
      final before = random(number - 1).nextInt(count);
      final after = random(number + 1).nextInt(count);
      while (variant == before || variant == after) {
        variant = (variant + 1) % count;
      }
    }
    return (variant: variant, turned: turned);
  }

  void _drawGround(double camera) {
    final first = camera ~/ TurnedKit.groundMetres;
    for (var number = first; number < first + groundsInView; number++) {
      final slot = number % groundsInView;
      if (_groundNumbers[slot] == number) continue;
      _groundNumbers[slot] = number;
      final (:variant, :turned) = groundAt(number, kit.grounds.length);
      _grounds[slot]
        ..show(kit.grounds[variant], _groundLook)
        ..moveTo(
          x: 0,
          depth: (number + 0.5) * TurnedKit.groundMetres,
          z: style.metresAbove,
        )
        ..turnTo(x: 0, y: turned ? math.pi : 0, z: 0);
    }
  }

  /// How high the ground is over its usual height.
  double groundHeight(double x, double depth) {
    final number = depth ~/ TurnedKit.groundMetres;
    final (:variant, :turned) = groundAt(number, kit.grounds.length);
    // Ahead is -z in the file.
    final z = (number + 0.5) * TurnedKit.groundMetres - depth;
    final side = turned ? -1 : 1;
    return kit.grounds[variant].heightAt(side * x, side * z) ?? 0;
  }

  void _drawPieces(int kind, double camera) {
    final piece = kit.pieces[kind];
    final parts = _pieces[kind].parts;
    final first = math.max(0, ((camera - behind) / piece.metresApart).floor());
    for (var number = first; number < first + piece.copies; number++) {
      final at = number % piece.copies;
      final site = _sites[kind][at];
      if (site.number == number) continue;
      _choose(site, kind, number);
      parts[at]
        ..visible = site.isFree
        ..size = site.size
        ..moveTo(x: site.x, depth: site.depth, z: style.metresAbove - site.foot)
        ..turnTo(x: 0, y: site.turn, z: 0);
    }
  }

  void _choose(_Site site, int kind, int number) {
    _place(site, kind, number);
    for (var other = 0; other < kind && site.isFree; other++) {
      final room = kit.pieces[other].room;
      if (room == 0) continue;
      final near = site.depth ~/ kit.pieces[other].metresApart;
      for (var i = math.max(0, near - 2); i <= near + 2; i++) {
        _place(_other, other, i);
        final (x, along) = (_other.x - site.x, _other.depth - site.depth);
        if (x * x + along * along < room * room) site.isFree = false;
      }
    }
  }

  final _Site _other = _Site();

  /// Where a piece would stand if it were the only one.
  void _place(_Site site, int kind, int number) {
    final piece = kit.pieces[kind];
    final random = SeededRandom(number, stream: _pieceStream + kind);
    final size =
        piece.smallest + (piece.largest - piece.smallest) * random.nextDouble();
    final depth =
        (number + 0.1 + 0.8 * random.nextDouble()) * piece.metresApart;
    final side = random.nextInt(2) == 0 ? -1 : 1;
    var away = piece.from + (piece.to - piece.from) * random.nextDouble();
    final turn = random.nextDouble();
    var foot = groundHeight(side * away, depth) - piece.sink;
    final (:height, :radius) = piece.model.reach;
    // It leans towards the camera or away from it by the slope.
    final top =
        foot +
        size *
            (height * math.cos(style.slope) + radius * math.sin(style.slope));
    if (top > style.metresAbove - freeMetres &&
        away < freeMetres + radius * size) {
      away = freeMetres + radius * size;
      foot = groundHeight(side * away, depth) - piece.sink;
    }
    site
      ..number = number
      ..isFree = true
      ..x = side * away
      ..depth = depth
      ..foot = foot
      ..size = size
      ..turn = piece.turns
          ? turn * 2 * math.pi
          // Its front to the way, a little.
          : -side * (0.2 + 0.7 * turn);
  }

  /// One for every pane, door and set of rods, around the axis, so that it is
  /// never inside the play zone. Of linked panes only the first has one.
  void _drawGates(GameState state, double camera) {
    _gatesUsed.fillRange(0, _gatesUsed.length, 0);

    void place(int id, double depth, {int? kind}) {
      final down = depth - camera;
      if (down < 0 || down >= fogEnd) return;
      final own = kind ?? id % kit.gates.length;
      final used = _gatesUsed[own];
      if (used == TurnedKit.gatesTogether) return;
      _gatesUsed[own]++;
      _gates[own].parts[used]
        ..visible = true
        ..fade = math.min(1, (fogEnd - down) / _gateFade)
        ..moveTo(x: 0, depth: depth, z: 0);
    }

    int? link;
    final panes = state.panes;
    for (var i = 0; i < panes.length; i++) {
      final pane = panes[i];
      if (pane.link != null && pane.link == link) continue;
      link = pane.link;
      place(pane.id, pane.depth);
    }
    // These need a post on both sides, which is the first gate.
    final doors = state.doors;
    for (var i = 0; i < doors.length; i++) {
      place(doors[i].id, doors[i].depth, kind: 0);
    }
    final rods = state.rods;
    for (var i = 0; i < rods.length; i++) {
      place(rods[i].id, rods[i].depth, kind: 0);
    }
    for (var kind = 0; kind < _gates.length; kind++) {
      final parts = _gates[kind].parts;
      for (var i = _gatesUsed[kind]; i < parts.length; i++) {
        parts[i].visible = false;
      }
    }
  }
}
