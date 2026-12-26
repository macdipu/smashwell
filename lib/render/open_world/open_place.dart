import 'dart:math' as math;

import 'package:smashwell/render/open_world/halos.dart';
import 'package:smashwell/render/open_world/kit.dart';
import 'package:smashwell/render/open_world/open_colours.dart';
import 'package:smashwell/render/open_world/open_paint.dart';
import 'package:smashwell/render/open_world/route.dart';
import 'package:smashwell/render/scene_renderer.dart';
import 'package:smashwell_core/smashwell_core.dart';

/// What the surroundings of one frame may still use.
class Allowance {
  /// The limit of `docs/assets.md` for all surroundings together.
  static const mostTriangles = 30000;

  int triangles = mostTriangles;

  bool take(int count) {
    if (count > triangles) return false;
    triangles -= count;
    return true;
  }
}

/// A slot and the piece that it shows now.
class _Spot {
  _Spot(this.slot);

  final SceneSlot slot;
  int number = -1;
  RoomPlace? at;

  /// Null if nothing stands there.
  KitPiece? piece;
  double x = 0;
  double depth = 0;
  double z = 0;
  double turn = 0;
}

/// Where a point is before it sways. Worked out only when its number is new.
class _GrainPlace {
  static const _stream = 0x6f1e;

  int number = -1;
  double x = 0;
  double z = 0;
  double phase = 0;

  void choose(int number) {
    this.number = number;
    final random = SeededRandom(number, stream: _stream);
    final direction = random.nextDouble() * 2 * math.pi;
    final away = 3.8 + 4.5 * random.nextDouble();
    phase = random.nextDouble() * 2 * math.pi;
    x = away * math.cos(direction);
    z = away * math.sin(direction);
  }
}

/// Draws one open world: its far ground, landmarks, props, frames and points.
///
/// What stands where follows from the number of a piece, counted from depth 0
/// through all worlds, and every world has the same places. So nothing jumps at
/// a border between two worlds, and every run looks the same.
class OpenPlace {
  OpenPlace(this._renderer, this.kit, this._balance)
    : _colours = OpenColours.of(kit.world) {
    paint = _paint(1, 1, 0);
    List<_Spot> spots(int count, SceneModel model) => [
      for (final slot in _renderer.addSlots(count, model, paint.near))
        _Spot(slot),
    ];
    _ground = _renderer.addSlots(1, kit.ground, paint.near).single;
    _marks = [
      for (final _ in _Column.values) spots(_perColumn, kit.marks.first.model),
    ];
    _things = spots((reach / _thingMetres).ceil() + 1, kit.things.first.model);
    _frames = [
      for (var i = 0; i < _frameGroups; i++)
        _renderer.addGroup(kit.frame, paint.frame, copies: _framesTogether),
    ];
    final grain = _renderer.grain(0.08);
    _grains = [
      for (final look in paint.grains)
        _renderer.addGroup(grain, look, copies: _grainsTogether),
    ];
    hide();
  }

  /// Nothing around the play zone is drawn further away than this. The haze
  /// hides it from 51 m on.
  static const reach = 48.0;

  /// The height of a landmark that goes on, and from one landmark to the next.
  static const markMetres = 24.0;
  static const _perColumn = 4;

  static const _thingMetres = 2.0;

  /// How far a prop can stand behind the free zone.
  static const _thingSpread = 3.5;

  static const int _framesTogether = OpenKit.framesTogether;
  static const _frameGroups = 3;

  static const _grainsTogether = 32;
  static const double _grainMetres = reach / 64;

  /// Keeps these choices apart from others with the same seed.
  static const _markStream = 0x0a4c;
  static const _thingStream = 0x71a6;

  /// The far ground comes closer from the first to the last metre of a world.
  static const _groundFar = 330.0;
  static const _groundNear = 150.0;

  /// The haze over it.
  static const _groundHaze = 0.3;

  // How strong halos are, as a share of the colour of small lights.
  static const _haloPeak = 0.6;
  static const _frameHaloPeak = 0.5;

  final SceneRenderer _renderer;
  final OpenKit kit;
  final Balance _balance;
  final OpenColours _colours;

  late OpenPaint paint;
  late final SceneSlot _ground;
  late final List<List<_Spot>> _marks;
  late final List<_Spot> _things;
  late final List<SceneGroup> _frames;
  late final List<SceneGroup> _grains;
  final List<_GrainPlace> _grainPlaces = List.generate(
    2 * _grainsTogether,
    (_) => _GrainPlace(),
  );
  double _hazeShown = -1;

  int get world => kit.world;

  OpenPaint _paint(double glow, double second, double lead) => OpenPaint(
    _colours,
    glow: glow,
    second: second,
    lead: lead,
    own: OpenColours.kits[world],
  );

  void hide() {
    _ground.visible = false;
    for (final spot in [..._marks.expand((column) => column), ..._things]) {
      spot.slot.visible = false;
    }
    for (final group in [..._frames, ..._grains]) {
      for (final part in group.parts) {
        part.visible = false;
      }
    }
  }

  /// Takes everything out of the scene.
  void remove() => _renderer.remove([
    _ground,
    for (final spot in [..._marks.expand((column) => column), ..._things])
      spot.slot,
    for (final group in [..._frames, ..._grains]) ...group.parts,
  ]);

  /// Sets how strong the two lights are now, and how far the second one leads.
  void light(double glow, double second, double lead) {
    if (glow == paint.glow && second == paint.second && lead == paint.lead) {
      return;
    }
    paint = _paint(glow, second, lead);
    for (final group in _frames) {
      group.look = paint.frame;
    }
    for (final (i, group) in _grains.indexed) {
      group.look = paint.grains[i];
    }
    _hazeShown = -1;
  }

  /// Shows the far ground under this much more haze than usual, from 0 to 1, or
  /// hides it if that is all. [progress] is the share of the world that the
  /// camera has fallen through.
  void drawGround(
    double camera,
    Allowance allowance, {
    required double progress,
    required double extraHaze,
  }) {
    _ground.visible = extraHaze < 1 && allowance.take(kit.ground.triangleCount);
    if (!_ground.visible) return;
    final haze = _groundHaze + (1 - _groundHaze) * extraHaze;
    if (haze != _hazeShown) {
      _hazeShown = haze;
      _ground.show(kit.ground, paint.ground(haze));
    }
    _ground.moveTo(
      x: 0,
      depth: camera + _groundFar + (_groundNear - _groundFar) * progress,
      z: 0,
    );
  }

  /// Places everything but the ground. What the player needs comes first, and
  /// props last, because they give way if there is too much.
  void draw(
    GameState state,
    Route route,
    double camera,
    Allowance allowance,
    Halos halos, {
    required double now,
  }) {
    _drawFrames(state, route, camera, allowance, halos);
    _drawGrains(route, camera, allowance, now);
    for (final column in _Column.values) {
      _drawMarks(column, route, camera, allowance, halos);
    }
    _drawThings(state, route, camera, allowance, halos);
  }

  bool _isHere(Route route, double depth) => route.idAt(depth) == world;

  /// Every pane, door and set of rods has one, around the axis and never around
  /// the pane, so that it is never inside the play zone. What swings, slides or
  /// opens moves over it. Of linked panes only the first has one: they are too
  /// close together, and rims behind each other would look like a tube.
  void _drawFrames(
    GameState state,
    Route route,
    double camera,
    Allowance allowance,
    Halos halos,
  ) {
    var used = 0;

    /// [open] is the direction of the side without a frame.
    void place(double depth, double lower, double open) {
      final down = depth - camera;
      if (down < 0 || down > reach || !_isHere(route, depth)) return;
      if (used == _frameGroups * _framesTogether) return;
      if (used % _framesTogether == 0 &&
          !allowance.take(_framesTogether * kit.frame.triangleCount)) {
        return;
      }
      _frames[used ~/ _framesTogether].parts[used % _framesTogether]
        ..visible = true
        ..moveTo(x: 0, depth: depth + lower, z: 0)
        // The state turns from +x towards +z, the renderer the other way.
        ..turnTo(x: 0, y: -open, z: 0);
      used++;
      halos.add()
        ..x = 0
        ..z = 0
        ..depth = depth + lower + 0.4
        ..radius = OpenPaint.frameHaloRadius
        ..isFrame = true
        ..look = paint.frameHalo
        ..strength = _frameHaloPeak * paint.strength * _clear(down);
    }

    int? link;
    final panes = state.panes;
    for (var i = 0; i < panes.length; i++) {
      final pane = panes[i];
      if (pane.link != null && pane.link == link) continue;
      link = pane.link;
      place(
        pane.depth,
        // The frame hangs 0.12 m below the middle of thin glass.
        switch (pane.type) {
          PaneType.thick => 0.05,
          PaneType.heart => 0.095,
          _ => 0,
        },
        // A rotating pane leaves a strip free on the side opposite to its
        // middle.
        pane.type == PaneType.rotating
            ? math.atan2(-pane.z, -pane.x)
            : _turnOf(pane.id),
      );
    }
    final doors = state.doors;
    for (var i = 0; i < doors.length; i++) {
      // Under the door, with a part on both sides to which it opens.
      place(
        doors[i].depth,
        _balance.doorThickness / 2,
        (doors[i].id.isEven ? 1 : -1) * math.pi / 2,
      );
    }
    final rods = state.rods;
    for (var i = 0; i < rods.length; i++) {
      // At their height, with a part behind each hinge.
      place(rods[i].depth, -0.25, rods[i].turn + math.pi / _balance.rodCount);
    }
    for (var i = used; i < _frameGroups * _framesTogether; i++) {
      _frames[i ~/ _framesTogether].parts[i % _framesTogether].visible = false;
    }
  }

  static double _turnOf(int id) => id * 2.4 % (2 * math.pi);

  /// How much of a light shows through the haze.
  static double _clear(double down) {
    final way = (down / reach).clamp(0, 1);
    return 1.0 - way * way;
  }

  /// The points of the main light, then those of the second. They sway.
  void _drawGrains(
    Route route,
    double camera,
    Allowance allowance,
    double now,
  ) {
    final first = (camera / _grainMetres).ceil();
    final seen = [false, false];
    for (var number = first; number < first + 2 * _grainsTogether; number++) {
      // Both lights in turn, and the numbers of each through its own places.
      final own = number % 2;
      final part = _grains[own].parts[number ~/ 2 % _grainsTogether];
      final depth = number * _grainMetres;
      final at = route.at(depth);
      // Of 16 in a row, the same ones stay when there are fewer.
      final order = (number ~/ 2 * 3 % 8) * 2 + own;
      part.visible =
          at.idIn(route.seed) == world && order < at.light.points * 16 ~/ 64;
      if (!part.visible) continue;
      seen[own] = true;
      final place = _grainPlaces[number % (2 * _grainsTogether)];
      if (place.number != number) place.choose(number);
      final phase = place.phase;
      part.moveTo(
        x: place.x + 0.3 * math.sin(0.7 * now + phase),
        depth: depth + 0.25 * math.sin(0.9 * now + 2 * phase),
        z: place.z + 0.3 * math.cos(0.6 * now + phase),
      );
    }
    for (final any in seen) {
      if (any) allowance.take(_grainsTogether * 8);
    }
  }

  void _drawMarks(
    _Column column,
    Route route,
    double camera,
    Allowance allowance,
    Halos halos,
  ) {
    final first = ((camera - column.offset) / markMetres).floor();
    for (var i = 0; i < _perColumn; i++) {
      final number = first + i;
      final spot = _marks[column.index][number % _perColumn];
      final top = number * markMetres + column.offset;
      if (!_show(
        spot,
        number,
        route,
        route.at(top + markMetres / 2),
        () => _chooseMark(spot, column, number),
        top: top - camera,
        camera: camera,
        allowance: allowance,
      )) {
        continue;
      }
      _wishHalos(spot, camera, halos);
    }
  }

  /// Puts what stands there into [spot].
  void _chooseMark(_Spot spot, _Column column, int number) {
    final random = SeededRandom(
      number & 0xffffffff,
      stream: _markStream + column.index,
    );
    final goesOn = kit.plan.goesOn;
    final KitPiece piece;
    final double direction;
    final double turn;
    if (column != _Column.between && goesOn.isNotEmpty) {
      // Its pieces must fit on each other, so nothing about it may change.
      piece = kit.marks[goesOn[column.index % goesOn.length] - 1];
      direction = column.direction;
      turn = column.turn;
    } else {
      final numbers = [
        for (final number in spot.at!.light.landmarks)
          if (number <= kit.marks.length && !goesOn.contains(number)) number,
      ];
      if (numbers.isEmpty) {
        spot.piece = null;
        return;
      }
      piece = kit.marks[numbers[random.nextInt(numbers.length)] - 1];
      direction = column == _Column.between
          // On both sides in turn.
          ? (number.isEven ? 0 : math.pi) + 0.9 * (random.nextDouble() - 0.5)
          : column.direction;
      turn = random.nextInt(8) * math.pi / 4;
    }
    _stand(
      spot,
      piece,
      direction: direction,
      turn: turn,
      extra: 0,
      depth: (number + 1) * markMetres + column.offset,
    );
  }

  void _drawThings(
    GameState state,
    Route route,
    double camera,
    Allowance allowance,
    Halos halos,
  ) {
    final first = (camera / _thingMetres).floor();
    for (var number = first; number < first + _things.length; number++) {
      final spot = _things[number % _things.length];
      final depth = (number + 1) * _thingMetres;
      if (!_show(
        spot,
        number,
        route,
        route.at(depth),
        () => _chooseThing(spot, number, depth),
        // The highest is 3.1 m.
        top: depth - 3 - camera,
        camera: camera,
        allowance: allowance,
        hidden: () => _isInDoorway(spot, state),
      )) {
        continue;
      }
      _wishHalos(spot, camera, halos);
    }
  }

  void _chooseThing(_Spot spot, int number, double depth) {
    final random = SeededRandom(number, stream: _thingStream);
    if (random.nextDouble() >= spot.at!.light.props) {
      spot.piece = null;
      return;
    }
    _stand(
      spot,
      kit.things[random.nextInt(kit.things.length)],
      // The golden angle keeps neighbours apart.
      direction: number * 2.4 + random.nextDouble() * 0.6,
      turn: random.nextInt(8) * math.pi / 4,
      extra: _thingSpread * random.nextDouble(),
      depth: depth,
    );
  }

  /// Whether the halves of a door would slide through it.
  bool _isInDoorway(_Spot spot, GameState state) {
    final doors = state.doors;
    for (var i = 0; i < doors.length; i++) {
      final up = spot.depth - doors[i].depth;
      if (up > -1 && up < 3.5 && spot.x.abs() < 8 && spot.z.abs() < 4.5) {
        return true;
      }
    }
    return false;
  }

  /// Shows [spot] if something stands there, and finds out what with [choose]
  /// if that is new. [top] is how far below the camera it begins. [hidden] is
  /// asked about what stands there now.
  bool _show(
    _Spot spot,
    int number,
    Route route,
    RoomPlace at,
    void Function() choose, {
    required double top,
    required double camera,
    required Allowance allowance,
    bool Function()? hidden,
  }) {
    spot.slot.visible = false;
    if (at.idIn(route.seed) != world || top > reach) return false;
    if (spot.number != number || spot.at != at) {
      spot
        ..number = number
        ..at = at;
      choose();
    }
    final piece = spot.piece;
    if (piece == null || spot.depth < camera) return false;
    if (hidden?.call() ?? false) return false;
    if (!allowance.take(piece.model.triangleCount)) return false;
    spot.slot
      ..show(piece.model, piece.isBorrowed ? paint.borrowed : paint.near)
      ..visible = true;
    return true;
  }

  static void _stand(
    _Spot spot,
    KitPiece piece, {
    required double direction,
    required double turn,
    required double extra,
    required double depth,
  }) {
    final away = piece.standOff(turn) + extra;
    spot
      ..piece = piece
      ..x = away * math.cos(direction)
      ..z = away * math.sin(direction)
      ..depth = depth
      ..turn = turn - direction;
    spot.slot
      ..moveTo(x: spot.x, depth: depth, z: spot.z)
      ..turnTo(x: 0, y: spot.turn, z: 0);
  }

  void _wishHalos(_Spot spot, double camera, Halos halos) {
    final light = spot.piece!.halos;
    if (light.isEmpty) return;
    final (sin, cos) = (math.sin(spot.turn), math.cos(spot.turn));
    for (var i = 0; i < light.length; i++) {
      final halo = light[i];
      final down = spot.depth - halo.y - camera;
      if (down <= 0 || down > reach) continue;
      halos.add()
        ..x = spot.x + halo.x * cos + halo.z * sin
        ..z = spot.z + halo.z * cos - halo.x * sin
        ..depth = spot.depth - halo.y
        ..radius = halo.radius
        ..isFrame = false
        ..look = paint.halo
        ..strength = _haloPeak * paint.strength * _clear(down);
    }
  }
}

/// Where landmarks stand. The phone shows more above and below the middle than
/// beside it, so those that go on are there.
enum _Column {
  above(offset: 0, direction: -1.95, turn: 0.6),
  below(offset: 12, direction: 1.2, turn: 2.9),

  /// Single ones at both sides, between those.
  between(offset: 6, direction: 0, turn: 0);

  _Column({required this.offset, required this.direction, required this.turn});

  final double offset;
  final double direction;
  final double turn;
}
