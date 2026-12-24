import 'dart:math' as math;
import 'dart:ui' show Color;

import 'package:smashwell/render/open_world/halo_pool.dart';
import 'package:smashwell/render/open_world/kit_library.dart';
import 'package:smashwell/render/open_world/light_shapes.dart';
import 'package:smashwell/render/open_world/open_colors.dart';
import 'package:smashwell/render/open_world/open_world.dart';
import 'package:smashwell/render/open_world/world_span.dart';
import 'package:smashwell/render/scene_renderer.dart';
import 'package:smashwell/render/well/shaft.dart';
import 'package:smashwell/render/well/well_models.dart';
import 'package:smashwell/render/well/world_look.dart';
import 'package:smashwell_core/smashwell_core.dart';

/// Everything around the shaft: an open world where its kit is loaded, and the
/// walls of the old well where it is not. Sets the fog and the lights too.
class Surroundings {
  Surroundings(
    this._renderer,
    WellModels models,
    this._balance, {
    required this._kits,
    required this._worldsRepeat,
  }) : _shaft = Shaft(_renderer, models, ItemLooks.ball),
       _slope = math.tan(_balance.physics.verticalFovDegrees * math.pi / 360);

  /// Rule R1 needs a clear view of 30 m, so fog starts after that.
  static const fogStart = 34.0;

  /// Nothing of the game further away than this is drawn: fog hides it.
  static const fogEnd = 64.0;

  /// Metres on each side of the border between two worlds in which the haze and
  /// the lights change.
  static const crossing = 40.0;

  /// A world is built this many metres before anything of it is in view.
  static const double _ahead = OpenWorld.reach + OpenWorld.sectionMetres;

  /// The next kit is loaded from this room on.
  static const _loadFromRoom = 5;

  /// Metres over which the light of a room changes, about 3 seconds.
  static const _roomChange = 30.0;

  /// In the dark, flat glass is this much clearer, or it would look grey.
  static const _clearness = 0.65;

  /// The light around a frame.
  static const _bandInner = 2.55;
  static const _bandMiddle = 3.08;
  static const _bandOuter = 4.0;

  static const _openingWidth = 0.05;
  static const _openingsInBatch = 4;
  static const _openingLook = SceneLook(
    color: Color(0xFFFFFFFF),
    finish: SceneFinish.land,
    light: SceneLight.opening,
  );

  /// So that no light of a thing has the same key as that of a pane.
  static const int _paneKeys = 1 << 40;

  final SceneRenderer _renderer;
  final Balance _balance;
  final KitLibrary _kits;
  final bool _worldsRepeat;
  final Shaft _shaft;
  final double _slope;

  _Stretch? _here;
  _Stretch? _after;

  // Made with the first open world, because the old well has none.
  HaloPool? _halos;
  SceneModel? _band;
  final List<ScenePart> _openings = [];

  /// How strong each light is on large areas now.
  final List<double> _strengths = [1, 1];

  /// Forgets the last run.
  void restart() {
    _here?.open?.remove();
    _after?.open?.remove();
    _here = _after = null;
    _halos?.clear();
  }

  /// Places everything for a camera at depth [camera]. Returns the look of ball
  /// and gems.
  PlayLook draw(GameState state, double camera) {
    final span = WorldSpans.of(state);
    final here = _enter(span);
    final after = _lookAhead(state, span, camera);
    _loadKits(state, span, after?.span.world);
    _drawShaft(state, camera, here, after);
    if (here.open == null && after?.open == null) {
      _halos?.clear();
      _hideFrom(_openings, 0);
      final look = _wellLook(span.world, state.room);
      _renderer
        ..setFog(color: look.fog, start: fogStart, end: fogEnd)
        ..setGlassClearness(0);
      return look;
    }
    _setLight(state, camera, here, after);
    _drawOpen(state, camera, here, after);
    return here.open == null
        ? _wellLook(span.world, state.room)
        : OpenColors.of(span.world).play;
  }

  static WorldLook _wellLook(int world, int room) =>
      WorldLook.of(world: world, room: room);

  _Stretch _enter(WorldSpan span) {
    final here = _here;
    if (here != null && here.span == span) return here;
    here?.open?.remove();
    final after = _after;
    _after = null;
    if (after != null &&
        after.span.world == span.world &&
        (after.span.start - span.start).abs() < 1e-6) {
      return _here = _Stretch(span, after.open);
    }
    after?.open?.remove();
    return _here = _build(span);
  }

  /// The stretch below, once it is nearly in view. Whether it is open is
  /// decided then, and does not change while the player looks at it.
  _Stretch? _lookAhead(GameState state, WorldSpan span, double camera) {
    if (_after != null || span.end - camera > _ahead) return _after;
    final world = WorldSpans.after(state, repeats: _worldsRepeat);
    if (world == null) return null;
    final length = world == span.world
        ? span.end - span.start
        : _balance.roomDepth(world) * WorldSpans.roomsInWorld;
    return _after = _build((
      world: world,
      start: span.end,
      end: span.end + length,
    ));
  }

  _Stretch _build(WorldSpan span) {
    final kit = _kits[span.world];
    return _Stretch(span, kit == null ? null : OpenWorld(_renderer, kit, span));
  }

  /// Holds the kit of this world, and that of the next one near its end.
  void _loadKits(GameState state, WorldSpan span, int? after) {
    final room = (state.room - 1) % WorldSpans.roomsInWorld + 1;
    final next =
        after ??
        (room >= _loadFromRoom
            ? WorldSpans.after(state, repeats: _worldsRepeat)
            : null);
    _kits.keep(span.world, next);
  }

  void _drawShaft(
    GameState state,
    double camera,
    _Stretch here,
    _Stretch? after,
  ) {
    if (here.open == null) {
      _shaft.draw(
        camera,
        _wellLook(here.span.world, state.room).wall,
        to: after?.open == null ? double.infinity : here.span.end,
      );
    } else if (after != null && after.open == null) {
      _shaft.draw(
        camera,
        _wellLook(after.span.world, 1).wall,
        from: after.span.start,
      );
    } else {
      _shaft.hide();
    }
  }

  void _setLight(
    GameState state,
    double camera,
    _Stretch here,
    _Stretch? after,
  ) {
    // At the border, half of the colour is that of the other world.
    final toEnd = here.span.end - camera;
    final fromStart = camera - here.span.start;
    int? other;
    var share = 0.0;
    var isOtherOpen = false;
    if (toEnd < crossing && after != null) {
      other = after.span.world;
      isOtherOpen = after.open != null;
      share = (1 - toEnd / crossing) / 2;
    } else if (fromStart < crossing) {
      other = WorldSpans.before(here.span, repeats: _worldsRepeat);
      isOtherOpen = other != null && _kits.worlds.contains(other);
      share = other == null ? 0 : (1 - fromStart / crossing) / 2;
    }
    share = share.clamp(0, 0.5);

    final own = here.open == null ? null : OpenColors.of(here.span.world);
    final others = isOtherOpen ? OpenColors.of(other!) : null;
    final ownFog = own?.haze ?? _wellLook(here.span.world, state.room).fog;
    final otherFog = other == null
        ? ownFog
        : others?.haze ?? _wellLook(other, 1).fog;
    final fog = Color.lerp(ownFog, otherFog, share)!;

    // Beside the old well there is only one open world, so only its lights.
    final first = own ?? others ?? OpenColors.of(after!.span.world);
    final second = others ?? first;
    _strengthsAt(camera, here, after);
    Color mixed(Color a, Color b) => Color.lerp(a, b, share)!;
    Color dimmed(Color a, Color b, SceneLight light) =>
        Color.lerp(fog, mixed(a, b), _strengths[light.index])!;
    final opening = mixed(first.opening, second.opening);
    _renderer
      ..setFog(color: fog, start: fogStart, end: fogEnd)
      ..setGlassClearness(
        _clearness *
            ((own == null ? 0 : 1 - share) + (others == null ? 0 : share)),
      )
      ..setLight(
        SceneLight.first,
        bright: mixed(first.lightBright, second.lightBright),
        wide: dimmed(first.lightWide, second.lightWide, SceneLight.first),
      )
      ..setLight(
        SceneLight.second,
        bright: mixed(first.secondBright, second.secondBright),
        wide: dimmed(first.secondWide, second.secondWide, SceneLight.second),
      )
      ..setLight(SceneLight.opening, bright: opening, wide: opening);
  }

  /// The lights of the room, which change slowly at its start.
  void _strengthsAt(double camera, _Stretch here, _Stretch? after) {
    final world = here.open ?? after!.open!;
    final room = world.roomAt(camera);
    final before = world.roomAt(camera - _roomChange);
    var part = 1.0;
    if (!identical(room, before)) {
      final length =
          (world.span.end - world.span.start) / WorldSpans.roomsInWorld;
      part = (camera - world.span.start) % length / _roomChange;
    }
    _strengths[0] = before.glow + (room.glow - before.glow) * part;
    _strengths[1] = before.second + (room.second - before.second) * part;
  }

  void _drawOpen(
    GameState state,
    double camera,
    _Stretch here,
    _Stretch? after,
  ) {
    final open = here.open ?? after!.open!;
    final band = _band ??= _makePaneLights();
    final halos = (_halos ??= HaloPool(_renderer, band))
      ..begin(
        camera: camera,
        // The narrowest screen in use, 9 to 21.
        slopeX: _slope * 9 / 21,
        slopeZ: _slope,
        allowed: open.roomAt(camera).halos,
      );
    for (final stretch in [here, ?after]) {
      final world = stretch.open;
      if (world == null) continue;
      final (:start, :end, world: _) = stretch.span;
      final border = math.min(
        end - camera,
        start <= 0 ? double.infinity : camera - start,
      );
      world
        ..draw(
          camera,
          clear: (border / crossing).clamp(0.0, 1.0),
          seconds: state.step / stepsPerSecond,
        )
        ..offerHalos(halos, _strengths);
    }
    _drawPanes(state, camera, here, after, halos, band);
    here.open?.endFrames();
    after?.open?.endFrames();
    halos.end();
  }

  /// The frames, the light around them, and the rings of the openings.
  void _drawPanes(
    GameState state,
    double camera,
    _Stretch here,
    _Stretch? after,
    HaloPool halos,
    SceneModel band,
  ) {
    var openings = 0;
    final panes = state.panes;
    // They are in the state from top to bottom.
    for (var i = 0; i < panes.length; i++) {
      final pane = panes[i];
      final ahead = pane.depth - camera;
      if (ahead < 0 || ahead >= fogEnd) continue;
      final world = pane.depth < here.span.end ? here.open : after?.open;
      if (world == null) continue;
      world.drawFrame(pane, camera, fogEnd);
      halos.offer(
        key: _paneKeys + pane.id,
        model: band,
        light: SceneLight.first,
        x: 0,
        // Below the frame, which hides its brightest part.
        depth: pane.depth + 0.2,
        z: 0,
        radius: _bandOuter,
        hole: _bandInner,
        strength: _strengths[0],
      );
      if (pane.type != PaneType.gap ||
          !pane.isWhole ||
          openings == _openings.length) {
        continue;
      }
      _openings[openings++]
        ..visible = true
        ..fade = math.min(1, (fogEnd - ahead) / 12)
        // Above the glass, which would hide it.
        ..moveTo(x: 0, depth: pane.depth - 0.06, z: 0)
        ..turnTo(x: 0, y: -pane.angle, z: 0);
    }
    _hideFrom(_openings, openings);
  }

  SceneModel _makePaneLights() {
    final shaft = _balance.physics.shaftRadius;
    final hoop = _renderer.mesh(
      LightShapes.hoop(
        outer: _balance.gapSize * shaft,
        width: _openingWidth,
        x: _balance.gapDistance * shaft,
      ),
    );
    for (var i = 0; i < 2; i++) {
      _openings.addAll(
        _renderer.addBatched(hoop, _openingLook, copies: _openingsInBatch),
      );
    }
    return _renderer.mesh(
      LightShapes.band(
        inner: _bandInner,
        middle: _bandMiddle,
        outer: _bandOuter,
      ),
    );
  }

  static void _hideFrom(List<ScenePart> parts, int first) {
    for (var i = first; i < parts.length; i++) {
      parts[i].visible = false;
    }
  }
}

/// One world of the run, and what is drawn around it: null is the old well.
class _Stretch {
  const _Stretch(this.span, this.open);

  final WorldSpan span;
  final OpenWorld? open;
}
