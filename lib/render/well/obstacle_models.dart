import 'dart:math' as math;

import 'package:flutter/services.dart' show rootBundle;
import 'package:smashwell/render/scene_renderer.dart';
import 'package:smashwell/render/well/wind_dust.dart';
import 'package:smashwell_core/smashwell_core.dart';

/// The shapes of a door, its button and rods, and the lines on panes.
/// `docs/assets.md` says where the origin of each part of a file is.
class ObstacleModels {
  ObstacleModels._({
    required this.door,
    required this.button,
    required this.rods,
    required this.gapRing,
    required this.openingRing,
    required this.thickLine,
    required this.heartLines,
    required this.linkLines,
    required this.linkMarks,
    required this.dust,
  });

  /// `gapRingWidth` in `tools/assets/style.json`.
  static const _ringWidth = 0.05;

  // How the second line of thick glass looks, chosen by eye: far enough from
  // the bright rim to be seen apart from it 30 m away.
  static const _thickLineInside = 0.45;
  static const _thickLineWidth = 0.07;

  /// From one line of the Heart pane to the next one inside it.
  static const _heartLineStep = 0.45;

  // The lines between linked panes, chosen by eye. These directions are on the
  // screen from about 4 m on, on the narrowest phone too.
  static const _linkLineInside = 0.2;
  static const _linkLineWidth = 0.08;
  static const _linkLineDirections = <double>[
    math.pi / 3,
    2 * math.pi / 3,
    4 * math.pi / 3,
    5 * math.pi / 3,
  ];

  // The marks on the rims of linked panes, where the lines meet them. Most
  // groups are too short for their lines to be seen from afar. The marks are
  // broad and far apart, so that they never look like a ring.
  static const _linkMarkInside = 0.45;
  static const _linkMarkWidth = 0.37;
  static const _linkMarkSpan = 0.35;

  /// Metres of each part of [linkLines]. Each is twice the one before, so two
  /// of one length reach any height between. Linked panes are over 0.9 m apart.
  static const List<double> linkLineLengths = [0.9, 1.8, 3.6, 7.2, 14.4];

  static Future<ObstacleModels> load(SceneRenderer renderer) async {
    Future<SceneModel> model(String name) =>
        renderer.loadModel('assets/models/$name.glb');
    // The lines are as large as the glass that the rules play with.
    final balance = Balance.parse(
      await rootBundle.loadString(
        'assets/config/balance.json',
        // So that a retry after a failed load can work.
        cache: false,
      ),
    );
    final shaft = balance.physics.shaftRadius;
    return ObstacleModels._(
      door: await model('mech_door_01'),
      button: await model('mech_button_01'),
      rods: await model('mech_rods_01'),
      gapRing: renderer.ring(
        radius: balance.gapSize * shaft,
        width: _ringWidth,
      ),
      openingRing: renderer.ring(
        radius: balance.rotatingSize * shaft,
        width: _ringWidth,
      ),
      thickLine: renderer.ring(
        radius: shaft - _thickLineInside,
        width: _thickLineWidth,
      ),
      heartLines: [
        for (var i = 0; i < balance.heartPaneHits - 1; i++)
          renderer.ring(
            radius: shaft - _thickLineInside - i * _heartLineStep,
            width: _thickLineWidth,
          ),
      ],
      linkLines: renderer.hangingLines(
        linkLineLengths,
        radius: shaft - _linkLineInside,
        width: _linkLineWidth,
        directions: _linkLineDirections,
      ),
      linkMarks: renderer.arcs(
        radius: shaft - _linkMarkInside,
        width: _linkMarkWidth,
        span: _linkMarkSpan,
        directions: _linkLineDirections,
      ),
      dust: renderer.sparks(WindDust.lengths),
    );
  }

  /// Its half towards -x, then the one towards +x.
  final SceneModel door;

  /// Its glass, then the sign in it.
  final SceneModel button;

  /// Every rod is the same shape, so the first serves for all. In the file it
  /// has its hinge on +x and runs towards -x.
  final SceneModel rods;

  /// The ring at the opening of a gap pane.
  final SceneModel gapRing;

  /// The ring at the opening of a rotating pane.
  final SceneModel openingRing;

  /// The second line inside the rim of thick glass.
  final SceneModel thickLine;

  /// The lines inside the rim of the Heart pane, from the outside in: one for
  /// each hit but the last. The first is [thickLine].
  final List<SceneModel> heartLines;

  /// The lines between linked panes, one part for each length.
  final SceneModel linkLines;

  /// The marks on the rim of one linked pane, all in one part.
  final SceneModel linkMarks;

  /// One part for each streak of dust that shares a draw call.
  final SceneModel dust;
}
