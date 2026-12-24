import 'dart:math' as math;
import 'dart:ui' show Color;

import 'package:smashwell/render/open_world/mesh_maker.dart';
import 'package:smashwell/render/open_world/place.dart';
import 'package:smashwell/render/scene_renderer.dart';
import 'package:smashwell/render/well/surroundings.dart';
import 'package:smashwell/render/well/world_look.dart';
import 'package:smashwell_core/smashwell_core.dart';

/// Where one piece stands. Follows from its number alone.
typedef Standing = ({int piece, double depth, double x, double z, double turn});

/// Prototype: an open place around the shaft instead of its walls.
///
/// Four layers, from far to near: one ground that comes closer slowly, pieces
/// that stand alone, columns that go on, and the ring of each pane. All of them
/// are solid. They appear at [reach] in the plain colour of the haze, in front
/// of the middle of the ground, which has nearly the same colour.
class OpenWorld implements Surroundings {
  OpenWorld(this._renderer, List<Place Function(MeshRenderer)> places)
    : _places = [for (final place in places) place(_renderer)] {
    final any = _places.first;
    List<SceneSlot> slots(int count) =>
        _renderer.addSlots(count, any.ground.model, any.ground.look);
    _ground = slots(1).single;
    _rings = slots(16);
    final columns = _places.map((p) => p.columns.length).reduce(math.max);
    _columns = [
      for (var i = 0; i < columns; i++)
        _Row(slots((reach / Place.sectionMetres).ceil() + 1)),
    ];
    final scatters = _places.map((p) => p.scatters.length).reduce(math.max);
    _scatters = [
      for (var i = 0; i < scatters; i++)
        _Row(
          slots(
            _places
                    .where((p) => p.scatters.length > i)
                    .map((p) => (reach / p.scatters[i].spacing).ceil())
                    .reduce(math.max) +
                2,
          ),
        ),
    ];
  }

  /// How far down pieces are drawn. land in surface_color.glsl ends its haze
  /// here: at 1.5 times the end of the fog.
  static const reach = 96.0;

  /// How far below the camera the ground is, at the start and the end of a
  /// world. It comes closer by the same share for every metre.
  static const farGround = 330.0;
  static const nearGround = 150.0;

  static const roomsInWorld = 6;

  /// Metres on each side of the border between two worlds in which the ground
  /// is gone in the haze, and the haze changes its colour.
  static const crossing = 40.0;

  /// No part of the surroundings comes closer to the middle than this.
  static const free = 3.3;

  /// Rings come into view over this many metres.
  static const _ringFade = 12.0;

  final MeshRenderer _renderer;
  final List<Place> _places;
  late final SceneSlot _ground;
  late final List<SceneSlot> _rings;
  late final List<_Row> _columns;
  late final List<_Row> _scatters;

  Place _placeOf(int world) => _places[(world - 1) % _places.length];

  @override
  WorldLook look(GameState state) => _placeOf(state.world).look;

  /// Where piece [number] of [scatter] stands. Pieces go around the middle by
  /// the golden angle, so neighbours are never on the same side.
  static Standing standing(Scatter scatter, int layer, int number) {
    final random = SeededRandom(number, stream: 0x0e00 + layer);
    double next() => random.nextUint32() / 0x100000000;
    final piece = random.nextInt(scatter.pieces.length);
    final depth = (number + 0.2 + 0.6 * next()) * scatter.spacing;
    final angle = number * 2.399963 + layer * 1.3 + 0.7 * next();
    // Every ring of the same width gets the same share of the screen's height.
    final far = scatter.least + (scatter.most - scatter.least) * next();
    // The screen is less than half as wide as it is high.
    var x = 0.6 * far * math.cos(angle);
    var z = far * math.sin(angle);
    final away = math.sqrt(x * x + z * z);
    if (away < scatter.least) {
      x *= scatter.least / away;
      z *= scatter.least / away;
    }
    return (piece: piece, depth: depth, x: x, z: z, turn: next() * 2 * math.pi);
  }

  @override
  void draw(GameState state, double camera) {
    final room = state.roomEndDepth - state.roomStartDepth;
    final start = state.roomStartDepth - (state.room - 1) * room;
    final end = start + roomsInWorld * room;
    final here = _placeOf(state.world);
    final after = _placeOf(state.world + 1);
    final before = _placeOf(math.max(1, state.world - 1));

    // At the border both worlds have half of their colour in the haze.
    final toEnd = end - camera;
    final toStart = state.world == 1 ? double.infinity : camera - start;
    var haze = here.haze;
    if (toEnd < crossing) {
      haze = Color.lerp(after.haze, haze, 0.5 + toEnd / crossing / 2)!;
    } else if (toStart < crossing) {
      haze = Color.lerp(before.haze, haze, 0.5 + toStart / crossing / 2)!;
    }
    _renderer
      ..setFog(
        color: haze,
        start: Surroundings.fogStart,
        end: Surroundings.fogEnd,
      )
      ..setGlassContour(here.contour, here.contourStrength);

    final clear = (math.min(toEnd, toStart) / crossing).clamp(0.0, 1.0);
    final done = ((camera - start) / (end - start)).clamp(0.0, 1.0);
    _ground
      ..show(here.ground.model, here.ground.look)
      ..visible = clear > 0
      ..fade = clear
      ..moveTo(
        x: 0,
        depth: camera + farGround * math.pow(nearGround / farGround, done),
        z: 0,
      );

    Place placeAt(double depth) => depth < start
        ? before
        : depth < end
        ? here
        : after;
    for (final (i, row) in _columns.indexed) {
      row.draw(camera, Place.sectionMetres, (slot, number) {
        final depth = (number + 0.5) * Place.sectionMetres;
        final place = placeAt(depth);
        slot.visible = i < place.columns.length;
        if (!slot.visible) return;
        final column = place.columns[i];
        final piece = place.sections[(number + i * 2) % place.sections.length];
        slot
          ..show(piece.model, piece.look)
          ..moveTo(x: column.x, depth: depth, z: column.z)
          // Its better side looks at the shaft.
          ..turnTo(x: 0, y: -math.atan2(column.z, column.x), z: 0);
      });
    }
    for (final (i, row) in _scatters.indexed) {
      // Both worlds may have other spacings, so each piece asks for its own.
      final spacing = i < here.scatters.length ? here.scatters[i].spacing : 0.0;
      row.draw(camera, spacing, (slot, number) {
        final standing = OpenWorld.standing(here.scatters[i], i, number);
        final place = placeAt(standing.depth);
        slot.visible = i < place.scatters.length;
        if (!slot.visible) return;
        final pieces = place.scatters[i].pieces;
        final piece = pieces[standing.piece % pieces.length];
        slot
          ..show(piece.model, piece.look)
          ..moveTo(x: standing.x, depth: standing.depth, z: standing.z)
          ..turnTo(x: 0, y: standing.turn, z: 0);
      });
    }

    var used = 0;
    for (final pane in state.panes) {
      final ahead = pane.depth - camera;
      if (ahead < 0 || ahead > Surroundings.fogEnd || used == _rings.length) {
        continue;
      }
      final place = placeAt(pane.depth);
      _rings[used++]
        ..show(place.ring.model, place.ring.look)
        ..visible = true
        ..fade = math.min(1, (Surroundings.fogEnd - ahead) / _ringFade)
        ..moveTo(x: 0, depth: pane.depth, z: 0);
    }
    for (; used < _rings.length; used++) {
      _rings[used].visible = false;
    }
  }
}

/// A pool of slots for pieces with a number. Only a new number costs any work.
class _Row {
  _Row(this.slots) : _numbers = List.filled(slots.length, -1);

  final List<SceneSlot> slots;
  final List<int> _numbers;
  double _spacing = 0;

  void draw(
    double camera,
    double spacing,
    void Function(SceneSlot slot, int number) place,
  ) {
    if (spacing != _spacing) {
      _spacing = spacing;
      _numbers.fillRange(0, _numbers.length, -1);
      for (final slot in slots) {
        slot.visible = false;
      }
    }
    if (spacing == 0) return;
    // The last one has just passed the camera. Its lower part is still ahead.
    final first = math.max(0, (camera / spacing).floor() - 1);
    final last = ((camera + OpenWorld.reach) / spacing).floor();
    assert(last - first < slots.length, 'too few slots');
    for (var number = first; number <= last; number++) {
      final slot = number % slots.length;
      if (_numbers[slot] == number) continue;
      _numbers[slot] = number;
      place(slots[slot], number);
    }
  }
}
