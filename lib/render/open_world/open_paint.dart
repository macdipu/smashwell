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
    KitColours? own,
  }) {
    final light = _colours.light;
    final bright = OpenColours.shown(light, small: true);
    final lead = _leadOf(glow, second);
    Color leading({required bool small}) => between(
      OpenColours.shown(light, small: small),
      OpenColours.shown(_colours.second, small: small),
      lead,
    );
    strength = glow + (second - glow) * lead;
    final wide = leading(small: false);
    // Surfaces take less of the second light than halos.
    final held = own == null ? _heldMade : _heldKit;
    final onSurfaces = strength * (1 - lead + held * lead);
    large = between(_colours.haze, wide, onSurfaces);
    final received = between(const Color(0xFF000000), wide, 0.75 * onSurfaces);
    near = SceneLook(
      // The widest shapes, such as caps and leaves, near the main light.
      color: own?.near[0] ?? between(_colours.ground2, large, 0.25),
      finish: SceneFinish.land,
      land: LandColours(
        second: own?.near[1] ?? between(_colours.ground2, large, 0.12),
        // What carries: stems and wood, in the hue of the second light.
        third: own?.near[2] ?? between(_colours.ground2, _colours.second, 0.18),
        glow: bright,
        received: received,
      ),
    );
    _groundColour = own?.ground[0] ?? _colours.ground;
    _ground = LandColours(
      second: own?.ground[1] ?? _colours.ground2,
      third: own?.ground[2] ?? between(_colours.ground2, large, 0.5),
      glow: bright,
      received: received,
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
    final glowing = leading(small: true).withValues(alpha: 0.99);
    halo = SceneLook(color: glowing, finish: SceneFinish.halo);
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

  /// The second light leads completely when its share is this much larger than
  /// that of the main light, which is so in the Test room only.
  static const _fullLead = 0.5;

  /// How much of the light of large areas and halos is the second one, from 0
  /// to 1. None while the main light has at least the same share, so all rooms
  /// but Test keep the main light. It has no step, so nothing jumps while the
  /// shares change from room to room.
  static double _leadOf(double glow, double second) =>
      ((second - glow) / _fullLead).clamp(0.0, 1.0);

  /// How much of the second light surfaces take when it leads. With all of it
  /// they would be as light as in Calm and the edge of glass 7 m away under its
  /// limit of 0.25: 0.242 in world 2. The colours made for a world without a
  /// kit are lighter, so they take less until its kit brings its own.
  static const _heldKit = 0.6;
  static const _heldMade = 0.3;

  /// How strong halos are, from 0 to 1: the share of the light that leads.
  late final double strength;

  /// A large area in the light that leads. The colours made for a world without
  /// a kit have some of it.
  late final Color large;

  /// Frames, landmarks and props.
  late final SceneLook near;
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
