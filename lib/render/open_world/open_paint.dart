import 'dart:ui' show Color;

import 'package:smashwell/render/open_world/colour_maths.dart';
import 'package:smashwell/render/open_world/open_colours.dart';
import 'package:smashwell/render/scene_renderer.dart';

/// The looks of the things in an open world, for how strong its two lights are
/// now. The own colours of a kit are given for a world that has one, and made
/// from the colours of the world for the others. `docs/architecture.md` says
/// which part of a model has which colour.
class OpenPaint {
  OpenPaint(
    this._colours, {
    required this.glow,
    required this.second,
    required this.lead,
    KitColours? own,
  }) {
    final light = _colours.light;
    final bright = OpenColours.shown(light, small: true);
    strength = glow + (second - glow) * lead;
    // On surfaces the main light goes out before the second one comes in. Both
    // together would be too light behind the edges of glass.
    final isMain = lead < 0.5;
    final wide = OpenColours.shown(
      isMain ? light : _colours.second,
      small: false,
    );
    final share = isMain
        ? glow * (1 - 2 * lead)
        : second * (own == null ? _heldMade : _heldKit) * (2 * lead - 1);
    large = between(_colours.haze, wide, share);
    const dark = Color(0xFF000000);
    final dim = mainSurfaces + (1 - mainSurfaces) * lead;
    // The widest shapes, such as caps and leaves, near the main light.
    final caps = own?.near[0] ?? between(_colours.ground2, large, 0.25);
    final sides = own?.near[1] ?? between(_colours.ground2, large, 0.12);
    // What carries: stems and wood, in the hue of the second light.
    final stems =
        own?.near[2] ?? between(_colours.ground2, _colours.second, 0.18);
    SceneLook lit(double part) => SceneLook(
      color: between(dark, caps, part),
      finish: SceneFinish.land,
      land: LandColours(
        second: between(dark, sides, part),
        third: between(dark, stems, part),
        glow: bright,
        received: between(dark, wide, 0.75 * share * part),
      ),
    );
    near = lit(dim);
    frame = lit(1);
    borrowed = SceneLook(
      color: near.color,
      finish: SceneFinish.land,
      land: LandColours(
        second: near.land!.second,
        third: near.land!.third,
        glow: near.land!.second,
        received: dark,
      ),
    );
    _groundColour = own?.ground[0] ?? _colours.ground;
    _ground = LandColours(
      second: own?.ground[1] ?? _colours.ground2,
      third: own?.ground[2] ?? between(_colours.ground2, large, 0.5),
      glow: bright,
      // It fills most of the picture, so the second light does not reach it.
      received: isMain ? near.land!.received : dark,
    );
    grains = [
      for (final own in [light, _colours.second])
        SceneLook(
          color: bright,
          finish: SceneFinish.land,
          land: LandColours(
            second: bright,
            third: bright,
            glow: OpenColours.shown(own, small: true),
            received: bright,
          ),
        ),
    ];
    // Always see-through, so that it is drawn with the glass.
    final glowing = between(
      bright,
      OpenColours.shown(_colours.second, small: true),
      lead,
    ).withValues(alpha: 0.99);
    halo = SceneLook(
      // Darker, but not weaker: which halos are shown follows from [strength].
      color: between(
        dark,
        glowing,
        mainHalos + (1 - mainHalos) * lead,
      ).withValues(alpha: 0.99),
      finish: SceneFinish.halo,
    );
    frameHalo = SceneLook(
      color: glowing,
      finish: SceneFinish.halo,
      haloRing: frameRing / frameHaloRadius,
    );
  }

  /// The light around a frame is brightest just outside its pane.
  static const frameHaloRadius = 4.4;
  static const frameRing = 3.2;

  final OpenColours _colours;

  /// How strong the lights are, from 0 to 1.
  final double glow;
  final double second;

  /// How much of the light of large areas and halos is the second one, from 0
  /// to 1. See [RoomLight.lead].
  final double lead;

  /// How bright landmarks and props are while the main light leads, and the
  /// light on the far ground. In full they are too light behind the edges of
  /// glass. The same share for all keeps their colours. In the second light
  /// only [_heldKit] and [_heldMade] hold them back.
  static const mainSurfaces = 0.75;

  /// The same for halos, which add to what is behind them. Those of frames keep
  /// their light: they begin 12 m away, inside the edge of a pane that is near.
  static const mainHalos = 0.6;

  /// How much of the second light things nearby take when it leads. With all of
  /// it the edge of glass 7 m away does not stand out from stems and caps. The
  /// colours made for a world without a kit are lighter, so they take less
  /// until its kit brings its own.
  static const _heldKit = 0.5;
  static const _heldMade = 0.3;

  /// How strong halos are, from 0 to 1: the share of the light that leads.
  late final double strength;

  /// A large area in the light that leads. The colours made for a world without
  /// a kit have some of it.
  late final Color large;

  /// Landmarks and props.
  late final SceneLook near;

  /// Things that an endless world has from another kit: dark shapes without any
  /// light of their own.
  late final SceneLook borrowed;

  /// Frames, which stay as bright as the room has them. A frame comes with its
  /// pane and shows where the edge is, so a darker one would weaken the edge.
  late final SceneLook frame;
  late final Color _groundColour;
  late final LandColours _ground;

  /// The points of the main light, then those of the second.
  late final List<SceneLook> grains;
  late final SceneLook halo;
  late final SceneLook frameHalo;

  /// The far ground under this much haze, from 0 to 1.
  SceneLook ground(double haze) => SceneLook(
    color: _groundColour,
    finish: SceneFinish.land,
    land: LandColours(
      second: _ground.second,
      third: _ground.third,
      glow: _ground.glow,
      received: _ground.received,
      hazeShare: haze,
    ),
  );
}
