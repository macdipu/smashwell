// Made from `endless`, `openWorlds` and the limits beside them in
// tools/assets/style.json. Do not edit it:
// test/render/open_world/endless_data_test.dart checks it and can write it
// again.

/// How light and strong the colours of a walled well can be.
typedef EndlessBand = ({
  (double, double) light,
  (double, double) strength,
  (double, double) darkLight,
});

/// The least distance in OKLab from what is behind. 0 where there is no limit.
typedef EndlessLimits = ({
  double glass,
  double gems,
  double ball,
  double powerUps,
});

/// How a colour of the screens is made: from the light, the second light or the
/// haze of the world, in OKLCH.
typedef ScreenRule = ({
  String from,
  double light,
  double strength,
  double most,
});

/// The numbers by which a seed makes a world. `docs/style-old.md` says what
/// they mean, and `EndlessWorld` uses them.
abstract final class EndlessData {
  static const worldCount = 24;
  static const runStream = 7000;
  static const worldStream = 7001;
  static const tries = 40;
  static const guestPercent = 50;
  static const List<int> kitSteps = [5, 7, 11, 13, 17, 19];
  static const hueFromLastWorld = 90.0;
  static const hueStep = 137.5;
  static const hueJitter = 12.0;
  static const darkHue = 280.0;
  static const accentFromMain = 0.15;
  static const darkStrength = (0.035, 0.09);
  static const accentLight = (0.82, 0.93);
  static const accentStrength = (0.08, 0.15);
  static const fogBrightness = (0.32, 0.42);
  static const darkTurns = [0.0, 0.35, 0.7];
  static const accentTurns = [120.0, 150.0, 180.0, 210.0, 240.0];
  static const List<EndlessBand> bands = [
    (light: (0.8, 0.88), strength: (0.07, 0.12), darkLight: (0.32, 0.4)),
    (light: (0.64, 0.73), strength: (0.1, 0.17), darkLight: (0.24, 0.32)),
    (light: (0.46, 0.54), strength: (0.09, 0.17), darkLight: (0.17, 0.23)),
  ];

  /// Hues that must not be too dark or too light.
  static const List<({double hue, double within, double least, double most})>
  zones = [
    (hue: 95.0, within: 35.0, least: 0.56, most: 1.0),
    (hue: 155.0, within: 42.0, least: 0.0, most: 0.7),
  ];

  /// Landmarks are borrowed only inside a family.
  static const families = [
    'soft',
    'stone',
    'built',
    'soft',
    'stone',
    'sharp',
    'stone',
    'built',
    'sharp',
    'sharp',
    'soft',
    'sharp',
    'soft',
    'sharp',
    'built',
    'soft',
    'built',
    'stone',
    'stone',
    'soft',
    'sharp',
    'built',
    'built',
    'sharp',
  ];

  // openWorlds.endless
  static const light = (0.76, 0.86);
  static const strength = (0.12, 0.17);
  static const secondLight = (0.76, 0.9);
  static const secondStrength = (0.05, 0.13);
  static const groundLight = (0.18, 0.31);
  static const groundStrength = (0.02, 0.07);
  static const hazeLight = (0.15, 0.28);
  static const hazeStrength = (0.03, 0.07);
  static const secondTurns = [120.0, 150.0, 180.0, 210.0, 240.0];
  static const groundTurns = [0.0, 40.0, -40.0, 180.0];
  static const groundStep = 0.055;

  /// Words for the light in the name of a world, as the translation file
  /// calls them. Each has the same share of the hues, from [nameHueStart].
  static const lightNames = [
    'coral',
    'gold',
    'moss',
    'fern',
    'lagoon',
    'azure',
    'violet',
    'orchid',
  ];
  static const nameHueStart = 10.0;

  /// In an open world, from large areas and from small lights.
  static const EndlessLimits standOut = (
    glass: 0.4,
    gems: 0.15,
    ball: 0.3,
    powerUps: 0.15,
  );
  static const EndlessLimits standOutSmall = (
    glass: 0.17,
    gems: 0.125,
    ball: 0.09,
    powerUps: 0.0,
  );

  /// In a walled well.
  static const EndlessLimits standOutInWell = (
    glass: 0.33,
    gems: 0.14,
    ball: 0.22,
    powerUps: 0.0,
  );

  /// Nearer than this to a wall, a gem gets a white rim.
  static const rimBelow = 0.15;

  /// openWorlds.screens
  static const Map<String, ScreenRule> screens = {
    'fill': (from: 'haze', light: 0.17, strength: 1.0, most: 0.04),
    'line': (from: 'light', light: 0.86, strength: 1.0, most: 0.16),
    'quietLine': (from: 'light', light: 0.68, strength: 0.7, most: 0.1),
    'secondLine': (from: 'second', light: 0.8, strength: 1.0, most: 0.14),
    'text': (from: 'light', light: 0.97, strength: 0.25, most: 0.025),
    'number': (from: 'light', light: 0.88, strength: 0.8, most: 0.12),
  };
}
