import 'dart:math' as math;
import 'dart:ui' show Color;

import 'package:smashwell/render/open_world/halos.dart';
import 'package:smashwell/render/open_world/kit_library.dart';
import 'package:smashwell/render/open_world/open_colours.dart';
import 'package:smashwell/render/open_world/open_place.dart';
import 'package:smashwell/render/open_world/route.dart';
import 'package:smashwell/render/scene_renderer.dart';
import 'package:smashwell/render/well/shaft.dart';
import 'package:smashwell/render/well/well_models.dart';
import 'package:smashwell/render/well/world_look.dart';
import 'package:smashwell_core/smashwell_core.dart';

/// Everything around the play zone: open worlds from their kits, and the walled
/// well for all worlds without one.
class Surroundings {
  Surroundings(
    this._renderer,
    WellModels models,
    this._balance,
    this._kits, {
    required this.fogStart,
    required this.fogEnd,
  }) : _shaft = Shaft(_renderer, models, ItemLooks.ball),
       _route = Route(_balance.worldCount) {
    if (_kits.isEmpty) return;
    _halos = Halos(
      _renderer,
      fovDegrees: _balance.physics.verticalFovDegrees,
      aspect: _balance.levels.narrowestScreen,
    );
  }

  /// The lights and the haze of a new room come in over this time.
  static const _changeSeconds = 3.0;

  /// From here on, the kit of the next world is loaded.
  static const RoomPurpose _loadFrom = RoomPurpose.push;

  final SceneRenderer _renderer;
  final Balance _balance;
  final KitLibrary _kits;
  final double fogStart;
  final double fogEnd;
  final Shaft _shaft;
  final Route _route;
  Halos? _halos;
  final Map<int, OpenPlace> _places = {};
  final Allowance _allowance = Allowance();
  Color? _fog;

  /// How glass, gems and balls look now.
  WorldLook get look => _look!;
  WorldLook? _look;

  /// The gem that has a rim now, if any. Nothing has one before the first
  /// [draw].
  GemKind? get gemNeedingRim => _look?.gemNeedingRim;

  /// What the last [draw] left of the triangles for open worlds.
  int get trianglesLeft => _allowance.triangles;

  /// Whether [depth] is in an open world.
  bool isOpenAt(double depth) => _kits.has(_route.at(depth).world);

  /// The halos on screen, for tests and pictures.
  List<String> get shownHalos => [
    for (final h in _halos?.shown ?? const <HaloWish>[])
      '${h.isFrame ? 'frame' : 'piece'} ${h.strength.toStringAsFixed(2)}',
  ];

  /// The look of the room that the camera of [state] is in.
  static WorldLook lookOf(GameState state, KitLibrary kits) =>
      _lookOf((world: state.world, room: state.room), kits);

  static WorldLook _lookOf(RoomPlace place, KitLibrary kits) =>
      kits.has(place.world)
      ? WorldLook.open(place.world)
      : WorldLook.of(world: place.world, room: place.room);

  /// Makes the world ready in which the run of [state] begins. Null if it is
  /// ready already. Call it before each run: what failed in the last one is
  /// tried again.
  Future<void>? prepare(GameState state, {required Duration limit}) {
    if (_kits.isEmpty) return null;
    _kits.forgetFailures();
    final ready = _kits.isReady(state.world);
    final done = _kits.prepare(_renderer, state.world, limit: limit);
    return ready ? null : done;
  }

  void draw(GameState state, double camera, {required double now}) {
    if (_kits.isEmpty) {
      final look = _look = lookOf(state, _kits);
      _setFog(look.fog);
      _shaft.draw(camera, look.wall);
      return;
    }
    _route.follow(state);
    _loadAndFree(state.roomEndDepth - camera);
    final look = _look = lookOf(state, _kits);
    // From 0 to 1 at the beginning of a room.
    final change = _share(camera - state.roomStartDepth);
    _setFog(_fogNow(look, change));
    _shaft.draw(
      camera,
      // From an open world, any walls in view are those of the next one.
      isOpenAt(camera) ? _lookOf(_route.after, _kits).wall : look.wall,
      isWalled: (depth) => !isOpenAt(depth),
    );
    final halos = _halos!..begin();
    _allowance.triangles = Allowance.mostTriangles;
    final here = _places[_route.here.world];
    final next = _places[_route.after.world];
    if (here != null) {
      final now = RoomLight.of(_route.here.room);
      final before = _route.before;
      final from = before?.world == here.world
          ? RoomLight.of(before!.room)
          : now;
      here
        ..light(
          from.glow + (now.glow - from.glow) * change,
          from.second + (now.second - from.second) * change,
          from.lead + (now.lead - from.lead) * change,
        )
        ..drawGround(
          camera,
          _allowance,
          progress: _progress(state, camera),
          extraHaze: _groundHaze(state, camera, change),
        );
    }
    if (next != null && !identical(next, here)) {
      final light = RoomLight.of(_route.after.room);
      next.light(light.glow, light.second, light.lead);
      // Seen past the end of a well. From one open place to the next, both
      // grounds hide in the haze at the border instead.
      final away = state.roomEndDepth - camera;
      next.drawGround(
        camera,
        _allowance,
        progress: 0,
        extraHaze: _kits.has(_route.here.world)
            ? 1
            : ((away - 20) / 40).clamp(0, 1),
      );
    }
    for (final place in _places.values) {
      if (identical(place, here) || identical(place, next)) {
        place.draw(state, _route, camera, _allowance, halos, now: now);
      } else {
        place.hide();
      }
    }
    halos.end(camera, RoomLight.of(_route.here.room).halos);
  }

  /// How much of the time after the start of a room, or before its end, the
  /// camera needs for these [metres].
  double _share(double metres) =>
      (metres / (_changeSeconds * _speed)).clamp(0.0, 1.0);

  /// The usual speed in the world of the camera. Not the one in the state,
  /// which a Feather changes, or colours would jump.
  double get _speed {
    final (:world, :room) = _route.here;
    return world == 0
        ? _balance.endlessSpeed(room)
        : _balance.worldSpeed(math.min(world, _balance.worldCount));
  }

  /// One colour for the whole picture. Between two walled wells it changes at
  /// once, as it always has.
  Color _fogNow(WorldLook look, double change) {
    final before = _route.before;
    if (change == 1 || before == null) return look.fog;
    if (!_kits.has(before.world) && !_kits.has(_route.here.world)) {
      return look.fog;
    }
    return Color.lerp(_lookOf(before, _kits).fog, look.fog, change)!;
  }

  void _setFog(Color color) {
    if (color == _fog) return;
    _fog = color;
    _renderer.setFog(color: color, start: fogStart, end: fogEnd);
  }

  double _progress(GameState state, double camera) {
    final room = math.min(_route.here.room, roomsPerWorld);
    final share =
        (camera - state.roomStartDepth) /
        (state.roomEndDepth - state.roomStartDepth);
    return ((room - 1 + share) / roomsPerWorld).clamp(0, 1);
  }

  /// Hides the ground where that of another world takes its place.
  double _groundHaze(GameState state, double camera, double change) {
    var haze = 0.0;
    final (:world, room: _) = _route.here;
    if (_route.after.world != world) {
      haze = 1 - _share(state.roomEndDepth - camera);
    }
    final before = _route.before;
    if (before != null && before.world != world && _kits.has(before.world)) {
      haze = math.max(haze, 1 - change);
    }
    return haze;
  }

  /// Keeps the kits near the camera: that of the next world from room 5 on, and
  /// that of the last world until room 2. The room ends [left] metres below.
  void _loadAndFree(double left) {
    final (:world, :room) = _route.here;
    final last = _route.before?.world;
    _wanted
      ..clear()
      ..add(world);
    if (room > _loadFrom.index && room <= roomsPerWorld) {
      _wanted.add(world == 0 || world == _balance.worldCount ? 0 : world + 1);
    }
    if (room == 1 && last != null) _wanted.add(last);
    _kits
      ..want(_renderer, _wanted)
      ..uploadOne(_renderer);
    // Too late: what is in view now stays walled.
    if (!_kits.isReady(world)) _kits.giveUp(world);
    final next = _route.after.world;
    if (left < fogEnd && !_kits.isReady(next)) _kits.giveUp(next);
    _places.removeWhere((world, place) {
      final gone =
          !_wanted.contains(world) || !identical(_kits[world], place.kit);
      if (gone) place.remove();
      return gone;
    });
    for (final world in _wanted) {
      final kit = _kits[world];
      if (kit != null) {
        _places[world] ??= OpenPlace(_renderer, kit, _balance);
      }
    }
  }

  final Set<int> _wanted = {};
}
