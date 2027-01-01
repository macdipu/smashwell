import 'dart:math' as math;

import 'package:smashwell/render/scene_renderer.dart';
import 'package:smashwell/render/turned_world/turned_kit.dart';
import 'package:smashwell/render/turned_world/turned_style.dart';
import 'package:smashwell/render/well/picture_gravity.dart';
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
    this.kit, {
    required this.fogEnd,
    required this.tooMany,
  }) {
    SceneSlot slot(SceneModel model, SceneLook look, {required double slope}) =>
        _renderer.addSlots(1, model, look).single..slope = slope;
    List<SceneGroup> groups(
      List<SceneModel> models,
      SceneLook Function(int kind) lookOf, {
      required double slope,
    }) => [
      for (final (kind, model) in models.indexed)
        _renderer.addGroup(model, lookOf(kind), copies: kit.copiesOf(model))
          ..parts.forEach((part) => part.slope = slope),
    ];
    final plan = kit.plan;
    // The horizon of the sky is worked out for each pixel, so its face can stay
    // square to the view.
    _sky = slot(_renderer.sky(), kit.skyLook, slope: 0);
    _backdrops = [
      for (final (i, far) in plan.backdrops.indexed)
        slot(
          kit.backdrops[i],
          kit.lookOf(far.model, leastHaze: far.leastHaze),
          slope: style.slope,
        ),
    ];
    _groundLook = kit.lookOf('ground');
    _grounds = [
      for (var i = 0; i < groundsInView; i++)
        slot(kit.grounds.first, _groundLook, slope: 0),
    ];
    _pieces = groups(
      kit.pieces,
      (kind) => kit.lookOf(plan.pieces[kind].model),
      slope: style.slope,
    );
    _sites = [
      for (final kind in plan.pieces)
        List.generate(kind.copies, (_) => _Site()),
    ];
    _gates = groups(kit.gates, (_) => kit.lookOf('hold'), slope: 0);
    hide();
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
  TurnedStyle get style => kit.style;

  /// Called with what there is too much of, and how much can be drawn.
  final void Function(String what, int most) tooMany;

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

  /// The kind of holder of each pane that the state has, by its number.
  final Map<int, int> _gateKinds = {};
  int _nextGate = 0;
  late final List<int> _gatesUsed = List.filled(kit.gates.length, 0);

  /// Forgets the panes of the last run, so that the same run has the same
  /// holders again.
  void restart() {
    _gateKinds.clear();
    _nextGate = 0;
  }

  Iterable<ScenePart> get _parts => [
    _sky,
    ..._backdrops,
    ..._grounds,
    for (final group in _pieces) ...group.parts,
    for (final group in _gates) ...group.parts,
  ];

  bool _isHidden = false;

  /// Draws nothing until the next [draw]. Costs nothing if it is hidden.
  void hide() {
    if (_isHidden) return;
    _isHidden = true;
    for (final part in _parts) {
      part.visible = false;
    }
  }

  /// Takes everything out of the scene.
  void remove() => _renderer.remove(_parts);

  void _show() {
    if (!_isHidden) return;
    _isHidden = false;
    _sky.visible = true;
    for (final part in [..._backdrops, ..._grounds]) {
      part.visible = true;
    }
    for (final (kind, group) in _pieces.indexed) {
      for (final (i, part) in group.parts.indexed) {
        final site = _sites[kind][i];
        part.visible = site.number >= 0 && site.isFree;
      }
    }
  }

  /// Places everything for a camera at depth [camera].
  void draw(GameState state, double camera) {
    _show();
    _sky.moveTo(x: 0, depth: camera, z: 0);
    final sway = math.sin(camera * 2 * math.pi / _swayMetres);
    for (var i = 0; i < _backdrops.length; i++) {
      _backdrops[i]
        ..moveTo(x: 0, depth: camera, z: 0)
        ..turnTo(x: 0, y: kit.plan.backdrops[i].sway * sway, z: 0);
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

  /// Where the ground is in the scene, towards the bottom of the picture.
  double groundZ(double x, double depth) =>
      style.metresAbove - groundHeight(x, depth);

  /// The way to the ground, 1 m long.
  late final PictureGravity down = PictureGravity.inLand(1, style.slope);

  void _drawPieces(int kind, double camera) {
    final piece = kit.plan.pieces[kind];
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
      final room = kit.plan.pieces[other].room;
      if (room == 0) continue;
      final near = site.depth ~/ kit.plan.pieces[other].metresApart;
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
    final piece = kit.plan.pieces[kind];
    final random = SeededRandom(number, stream: _pieceStream + kind);
    final size =
        piece.smallest + (piece.largest - piece.smallest) * random.nextDouble();
    final depth =
        (number + 0.1 + 0.8 * random.nextDouble()) * piece.metresApart;
    final side = random.nextInt(2) == 0 ? -1 : 1;
    var away = piece.from + (piece.to - piece.from) * random.nextDouble();
    final turn = random.nextDouble();
    var foot = groundHeight(side * away, depth) - piece.sink;
    final (:height, :radius) = kit.pieces[kind].reach;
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
    _chooseGates(state.panes);
    _gatesUsed.fillRange(0, _gatesUsed.length, 0);
    // A draw call goes up to the last copy that it shows. Few are coming into
    // view, so with those first, their draw call is short.
    _placeGates(state, camera, coming: true);
    _placeGates(state, camera, coming: false);
    for (var kind = 0; kind < _gates.length; kind++) {
      final parts = _gates[kind].parts;
      for (var i = _gatesUsed[kind]; i < parts.length; i++) {
        parts[i].visible = false;
      }
    }
  }

  /// Whether [pane] hangs from a holder of its own. Its link is the number of
  /// the first of its group, which the rules drop before the others.
  static bool _hasGate(PaneState pane) =>
      pane.link == null || pane.link == pane.id;

  /// Gives each new pane the next kind. The panes of a room come all at once
  /// and in order, long before they are in view.
  void _chooseGates(List<PaneState> panes) {
    var count = 0;
    for (var i = 0; i < panes.length; i++) {
      final pane = panes[i];
      if (!_hasGate(pane)) continue;
      count++;
      if (_gateKinds.containsKey(pane.id)) continue;
      _gateKinds[pane.id] = _nextGate;
      _nextGate = (_nextGate + 1) % kit.gates.length;
    }
    if (_gateKinds.length == count) return;
    _gateKinds.removeWhere((id, _) => !panes.any((pane) => pane.id == id));
  }

  void _placeGates(GameState state, double camera, {required bool coming}) {
    final panes = state.panes;
    for (var i = 0; i < panes.length; i++) {
      final pane = panes[i];
      if (!_hasGate(pane)) continue;
      _placeGate(_gateKinds[pane.id]!, pane.depth, camera, coming: coming);
    }
    // These need a post on both sides, which is the first gate.
    final doors = state.doors;
    for (var i = 0; i < doors.length; i++) {
      _placeGate(0, doors[i].depth, camera, coming: coming);
    }
    final rods = state.rods;
    for (var i = 0; i < rods.length; i++) {
      _placeGate(0, rods[i].depth, camera, coming: coming);
    }
  }

  void _placeGate(
    int kind,
    double depth,
    double camera, {
    required bool coming,
  }) {
    final down = depth - camera;
    if (down < 0 || down >= fogEnd) return;
    final fade = math.min<double>(1, (fogEnd - down) / _gateFade);
    if ((fade < 1) != coming) return;
    final used = _gatesUsed[kind];
    if (used == TurnedKit.gatesTogether) {
      tooMany('holders of one kind', used);
      return;
    }
    _gatesUsed[kind]++;
    _gates[kind].parts[used]
      ..visible = true
      ..fade = fade
      ..moveTo(x: 0, depth: depth, z: 0);
  }
}
