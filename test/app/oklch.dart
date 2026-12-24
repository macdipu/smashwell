import 'dart:math' as math;
import 'dart:ui' show Color;

/// Colour maths as in `tools/assets/lib/colours.py`. OKLCH says how light a
/// colour looks (0 to 1), how strong it is and its hue in degrees.
typedef Oklch = ({double light, double strength, double hue});

Oklch toOklch(Color color) {
  double linear(double v) =>
      v <= 0.04045 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
  final (r, g, b) = (linear(color.r), linear(color.g), linear(color.b));
  double root(double red, double green, double blue) =>
      math.pow(red * r + green * g + blue * b, 1 / 3).toDouble();
  final l = root(0.4122214708, 0.5363325363, 0.0514459929);
  final m = root(0.2119034982, 0.6806995451, 0.1073969566);
  final s = root(0.0883024619, 0.2817188376, 0.6299787005);
  final x = 1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s;
  final y = 0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s;
  return (
    light: 0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s,
    strength: math.sqrt(x * x + y * y),
    hue: math.atan2(y, x) * 180 / math.pi % 360,
  );
}

/// The colour, made weaker until a screen can show it.
Color fromOklch(double light, double strength, double hue) {
  List<double> screen(double strength) {
    final x = strength * math.cos(hue * math.pi / 180);
    final y = strength * math.sin(hue * math.pi / 180);
    double cube(double a, double b) =>
        math.pow(light + a * x + b * y, 3).toDouble();
    final l = cube(0.3963377774, 0.2158037573);
    final m = cube(-0.1055613458, -0.0638541728);
    final s = cube(-0.0894841775, -1.2914855480);
    return [
      for (final v in [
        4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s,
        -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s,
        -0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s,
      ])
        if (v <= 0.0031308) 12.92 * v else 1.055 * math.pow(v, 1 / 2.4) - 0.055,
    ];
  }

  var (low, high) = (0.0, strength);
  for (var step = 0; step < 20; step++) {
    final middle = step == 0 ? high : (low + high) / 2;
    if (screen(middle).every((v) => v >= -1e-4 && v <= 1 + 1e-4)) {
      low = middle;
      if (step == 0) break;
    } else {
      high = middle;
    }
  }
  final [r, g, b] = [
    for (final v in screen(low)) (v.clamp(0, 1) * 255).round(),
  ];
  return Color.fromARGB(255, r, g, b);
}

double contrast(Color a, Color b) {
  final (x, y) = (a.computeLuminance(), b.computeLuminance());
  return (math.max(x, y) + 0.05) / (math.min(x, y) + 0.05);
}
