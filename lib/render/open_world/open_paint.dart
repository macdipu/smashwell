import 'dart:ui' show Color;

import 'package:smashwell/render/open_world/colour_maths.dart';
import 'package:smashwell/render/open_world/open_colours.dart';
import 'package:smashwell/render/scene_renderer.dart';

/// The looks of the things in an open world, for how strong its two lights are
/// now. The own colours of a kit are given for a world that has one, and made
/// from the colours of the world for the others. `docs/architecture.md` says which part of a model has which colour.
class OpenPaint {
  OpenPaint(
    this._colours, {
    required this.glow,
    required this.second,
    KitColours? own,
  }) {
    final light = _colours.light;
    final wide = OpenColours.shown(light, small: false);
    final large = between(_colours.haze, wide, glow);
    final bright = OpenColours.shown(light, small: true);
    final received = between(const Color(0xFF000000), wide, 0.75 * glow);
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
    final glowing = bright.withValues(alpha: 0.99);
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
