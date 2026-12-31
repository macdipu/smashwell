import 'dart:math' as math;
import 'dart:ui' show Color;

import 'package:smashwell/render/scene_renderer.dart';

/// The colours that the corners of a model choose from: see [LandColours].
typedef LandPaint = ({Color first, Color second, Color third, Color glow});

/// How one place of the turned world looks. All of it is data, so that the
/// values of the style file can take the place of these.
///
/// See "The turned world" in `docs/architecture.md`.
class TurnedStyle {
  const TurnedStyle({
    required this.slopeDegrees,
    required this.metresAbove,
    required this.sky,
    required this.haze,
    required this.sunlight,
    required this.shade,
    required this.sunHeightDegrees,
    required this.sunTurnDegrees,
    required this.hazeEnd,
    required this.calm,
    required this.mirror,
    required this.paints,
  }) : assert(
         slopeDegrees >= 0 && slopeDegrees <= mostSlope,
         'the flight goes forward and not down',
       );

  /// A plain snowy valley on a clear day. It stands in until the kit and the
  /// colours of world 1 are made.
  const TurnedStyle.standIn({double slopeDegrees = 5})
    : this(
        slopeDegrees: slopeDegrees,
        metresAbove: 12,
        sky: const Color(0xFF3F7FC4),
        haze: const Color(0xFFA9C6E2),
        sunlight: const Color(0xFF8A8172),
        shade: const Color(0xFF757E8D),
        sunHeightDegrees: 34,
        sunTurnDegrees: -115,
        hazeEnd: 240,
        calm: 0.6,
        mirror: const Color(0xFFDCE8F4),
        paints: const {
          'ground': (
            first: Color(0xFFE4ECF5),
            second: Color(0xFFC3D2E4),
            third: Color(0xFF7FA9C9),
            glow: Color(0xFFFFFFFF),
          ),
          'peaks': (
            first: Color(0xFFEAF1F8),
            second: Color(0xFF73839A),
            third: Color(0xFF5C6B82),
            glow: Color(0xFFFFFFFF),
          ),
          'hills': (
            first: Color(0xFFD5E1EE),
            second: Color(0xFF5F7F86),
            third: Color(0xFF4F6D77),
            glow: Color(0xFFFFFFFF),
          ),
          'fir': (
            first: Color(0xFF2F5D50),
            second: Color(0xFFE9F0F7),
            third: Color(0xFF5B4636),
            glow: Color(0xFFFFFFFF),
          ),
          'house': (
            first: Color(0xFF9A6540),
            second: Color(0xFFEEF3F9),
            third: Color(0xFF6B452D),
            glow: Color(0xFFFFD98A),
          ),
          'rock': (
            first: Color(0xFF7D8798),
            second: Color(0xFFE9F0F7),
            third: Color(0xFF656F80),
            glow: Color(0xFFFFFFFF),
          ),
          'gate': (
            first: Color(0xFF6B452D),
            second: Color(0xFFEEF3F9),
            third: Color(0xFF8C6A48),
            glow: Color(0xFFFFFFFF),
          ),
        },
      );

  static const mostSlope = 10.0;

  static const _on = bool.fromEnvironment('TURNED');
  static const _slope = String.fromEnvironment('SLOPE', defaultValue: '5');

  /// The style of this build, or null for the game as it was. All worlds have
  /// the same one until their kits are made:
  ///
  ///     flutter run --enable-flutter-gpu --dart-define=TURNED=true
  ///         --dart-define=SLOPE=5
  static final TurnedStyle? ofBuild = _on
      ? TurnedStyle.standIn(
          slopeDegrees: (double.tryParse(_slope) ?? 5).clamp(0, mostSlope),
        )
      : null;

  /// How far the flight goes down below the horizon.
  final double slopeDegrees;
  double get slope => slopeDegrees * math.pi / 180;

  /// How far below the flight the ground is.
  final double metresAbove;

  /// High up. At the horizon the sky has the colour of the [haze].
  final Color sky;
  final Color haze;

  /// See [Daylight].
  final Color sunlight;
  final Color shade;
  final double sunHeightDegrees;
  final double sunTurnDegrees;
  final double hazeEnd;
  final double calm;

  /// What a ball mirrors.
  final Color mirror;

  /// By the name of the model.
  final Map<String, LandPaint> paints;

  Daylight get daylight => Daylight(
    slope: slope,
    sunHeight: sunHeightDegrees * math.pi / 180,
    sunTurn: sunTurnDegrees * math.pi / 180,
    sunlight: sunlight,
    shade: shade,
    hazeEnd: hazeEnd,
    calm: calm,
  );

  SceneLook get skyLook => SceneLook(color: sky, finish: SceneFinish.sky);

  /// The look of a model. A backdrop has [leastHaze] over its highest parts,
  /// and everything else gets more haze with its distance.
  SceneLook lookOf(String model, {double? leastHaze}) {
    final paint = paints[model]!;
    return SceneLook(
      color: paint.first,
      finish: SceneFinish.scenery,
      land: LandColours(
        second: paint.second,
        third: paint.third,
        glow: paint.glow,
        received: const Color(0xFF000000),
        hazeShare: leastHaze,
      ),
    );
  }
}
