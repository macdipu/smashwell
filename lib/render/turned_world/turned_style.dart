import 'dart:math' as math;
import 'dart:ui' show Color;

/// How one place of the turned world looks, without the colours of its models,
/// which are in its `wNN_place.json`. Copied from `daylight` in
/// `tools/assets/style.json`. A test fails if they differ.
///
/// See "The turned world" in `docs/architecture.md`.
class TurnedStyle {
  const TurnedStyle({
    required this.slopeDegrees,
    required this.skyTop,
    required this.skyMiddle,
    required this.skyHorizon,
    required this.haze,
    required this.sunHeightDegrees,
    required this.sunTurnDegrees,
    this.metresAbove = 12,
    this.hazeEnd = 240,
    this.calm = 0.6,
    this.ballGravity = 18,
    this.mostRise = 0.2,
  }) : assert(
         slopeDegrees >= 0 && slopeDegrees <= mostSlope,
         'the flight goes forward and not down',
       );

  /// World 1, on a clear morning.
  static const snowVillage = TurnedStyle(
    slopeDegrees: 5,
    skyTop: Color(0xFF2F78C8),
    skyMiddle: Color(0xFF69A8E3),
    skyHorizon: Color(0xFFCFE4F4),
    haze: Color(0xFFBCD6EE),
    sunHeightDegrees: 27,
    sunTurnDegrees: -130,
  );

  /// The worlds whose turned land is in `assets/models/`. Add a world together
  /// with its files.
  static const Map<int, TurnedStyle> made = {1: snowVillage};

  static const mostSlope = 10.0;

  static const _on = bool.fromEnvironment('TURNED');
  static const _slope = String.fromEnvironment('SLOPE');

  /// The worlds that this build shows as turned land. None in the game as it
  /// was. All others look as before:
  ///
  ///     flutter run --enable-flutter-gpu --dart-define=TURNED=true
  ///
  /// `--dart-define=SLOPE=8` takes another slope for all of them.
  static final Map<int, TurnedStyle> ofBuild = _on
      ? {
          for (final MapEntry(:key, :value) in made.entries)
            key: switch (double.tryParse(_slope)) {
              final slope? => value.atSlope(slope.clamp(0, mostSlope)),
              null => value,
            },
        }
      : const {};

  /// How far the flight goes down below the horizon.
  final double slopeDegrees;
  double get slope => slopeDegrees * math.pi / 180;

  /// The sky from 45 degrees up, at 15 degrees and just over the horizon. At
  /// the horizon itself it has the colour of the [haze].
  final Color skyTop;
  final Color skyMiddle;
  final Color skyHorizon;
  final Color haze;

  /// Over the horizon, and to the right of the way ahead.
  final double sunHeightDegrees;
  final double sunTurnDegrees;

  /// How far below the flight the ground is.
  final double metresAbove;

  /// All is haze from this many metres on.
  final double hazeEnd;

  /// How much more haze the middle of the picture gets, from 0 to 1.
  final double calm;

  /// How fast balls fall to the ground in the picture, in metres a second each
  /// second. Not by the rules, so this is no balance value: see "Balls" in
  /// `docs/architecture.md`. Real gravity is 9.8.
  final double ballGravity;

  /// How far over its target a ball is thrown at most, in metres for each metre
  /// ahead. So it stays near the place that was tapped.
  final double mostRise;

  TurnedStyle atSlope(double degrees) => TurnedStyle(
    slopeDegrees: degrees,
    skyTop: skyTop,
    skyMiddle: skyMiddle,
    skyHorizon: skyHorizon,
    haze: haze,
    sunHeightDegrees: sunHeightDegrees,
    sunTurnDegrees: sunTurnDegrees,
    metresAbove: metresAbove,
    hazeEnd: hazeEnd,
    calm: calm,
    ballGravity: ballGravity,
    mostRise: mostRise,
  );
}
