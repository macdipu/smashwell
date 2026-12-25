import 'dart:math' as math;

import 'package:smashwell/render/scene_renderer.dart';
import 'package:smashwell/render/well/obstacle_looks.dart';
import 'package:smashwell_core/smashwell_core.dart';

/// Streaks of dust that drift across a wind zone, the way it blows.
///
/// Where a streak is follows from its depth in the well and the time alone. It
/// touches nothing, and the wind does the same to all balls wherever they are.
class WindDust {
  WindDust(
    SceneRenderer renderer,
    SceneModel model, {
    required this.viewEnd,
    required this.shaftRadius,
  }) : assert(
         _batches * model.partNames.length * _apart >= viewEnd,
         'a place for each streak in view',
       ),
       _parts = [
         for (var i = 0; i < _batches; i++)
           ...renderer.addBatched(model, ObstacleLooks.dust),
       ] {
    _hideAll();
  }

  /// Length of each streak of a batch in metres.
  static final List<double> lengths = [
    for (var i = 0; i < 32; i++) 0.45 + 0.4 * _mix(i, 0.618034),
  ];

  /// One draw call for each batch that has a streak in view.
  static const _batches = 4;

  // How it looks, chosen by eye. None of this changes the game.

  /// Metres of depth from one streak to the next.
  static const _apart = 0.5;
  static const _metresPerSecond = 4.0;

  /// How near the middle of a streak comes to the edge of the shaft.
  static const _wallGap = 0.15;

  /// Streaks closer to the camera than this are not drawn. They come into view
  /// over the next [_nearFade] metres.
  static const _nearest = 1.5;
  static const _nearFade = 1.5;

  /// Nothing further from the camera than this is drawn.
  final double viewEnd;
  final double shaftRadius;
  final List<ScenePart> _parts;

  /// Spread evenly from 0 to 1, and the same in every run.
  static double _mix(int number, double step) => (number + 1) * step % 1;

  void _hideAll() {
    for (var i = 0; i < _parts.length; i++) {
      _parts[i].visible = false;
    }
  }

  /// Places the dust for a time [now], seconds into the run.
  void draw(GameState state, double camera, {required double now}) {
    _hideAll();
    final winds = state.winds;
    final from = camera + _nearest;
    final to = camera + viewEnd;
    for (var i = 0; i < winds.length; i++) {
      final wind = winds[i];
      if (wind.depth >= to) break;
      final end = math.min(wind.bottomDepth, to);
      final cos = math.cos(wind.turn);
      final sin = math.sin(wind.turn);
      for (
        var number = (math.max(wind.depth, from) / _apart).ceil();
        number * _apart < end;
        number++
      ) {
        final depth = number * _apart;
        final most = shaftRadius - _wallGap;
        // It keeps this distance from the line through the axis.
        final beside = 0.92 * most * (2 * _mix(number, 0.618034) - 1);
        final way = math.sqrt(most * most - beside * beside);
        final gone = 2 * way * _mix(number, 0.7548777) + _metresPerSecond * now;
        final along = gone % (2 * way) - way;
        // The next streaks take the places of those that were passed.
        _parts[number % _parts.length]
          ..visible = true
          ..fade = math.min(1, (depth - camera - _nearest) / _nearFade)
          ..moveTo(
            x: along * cos - beside * sin,
            depth: depth,
            z: along * sin + beside * cos,
          )
          // The state turns from +x towards +z, the renderer the other way.
          ..turnTo(x: 0, y: -wind.turn, z: 0);
      }
    }
  }
}
