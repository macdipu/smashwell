import 'dart:math' as math;
import 'dart:ui' show Color;

/// Colour maths as in `tools/assets/lib/colours.py`. OKLab says how a colour
/// looks: equal steps in it look like equal steps. [light] is from 0 to 1.
class Oklab {
  const Oklab(this.light, this.a, this.b);

  /// From lightness, strength (0 is grey) and hue in degrees.
  Oklab.polar(this.light, double strength, double hue)
    : a = strength * math.cos(hue * math.pi / 180),
      b = strength * math.sin(hue * math.pi / 180);

  factory Oklab.of(Color color) {
    final (r, g, b) = (_linear(color.r), _linear(color.g), _linear(color.b));
    double root(double red, double green, double blue) =>
        math.pow(red * r + green * g + blue * b, 1 / 3).toDouble();
    final l = root(0.4122214708, 0.5363325363, 0.0514459929);
    final m = root(0.2119034982, 0.6806995451, 0.1073969566);
    final s = root(0.0883024619, 0.2817188376, 0.6299787005);
    return Oklab(
      0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s,
      1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
      0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s,
    );
  }

  final double light;
  final double a;
  final double b;

  double get strength => math.sqrt(a * a + b * b);
  double get hue => math.atan2(b, a) * 180 / math.pi % 360;

  /// Degrees between two hues, from 0 to 180.
  static double hueGap(double first, double second) =>
      ((first - second + 180) % 360 - 180).abs();

  double distanceTo(Oklab other) => math.sqrt(
    math.pow(light - other.light, 2) +
        math.pow(a - other.a, 2) +
        math.pow(b - other.b, 2),
  );

  static double _linear(double v) =>
      v <= 0.04045 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();

  /// Red, green and blue at this share of the strength. A screen cannot show
  /// values outside 0 to 1.
  List<double> _screen(double share) {
    double cube(double x, double y) =>
        math.pow(light + (x * a + y * b) * share, 3).toDouble();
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

  /// The colour, made weaker until a screen can show it, in 8 bits for each of
  /// red, green and blue, like the colours in the style file.
  Color toColor() {
    bool fits(double share) =>
        _screen(share).every((v) => v >= -1e-4 && v <= 1 + 1e-4);
    var low = 1.0;
    if (!fits(1)) {
      low = 0;
      var high = 1.0;
      // As many as colours.py takes, so that both find the same colour.
      for (var step = 0; step < 19; step++) {
        final middle = (low + high) / 2;
        fits(middle) ? low = middle : high = middle;
      }
    }
    final [r, g, b] = _screen(low);
    int byte(double v) => (v.clamp(0, 1) * 255).round();
    return Color.fromARGB(255, byte(r), byte(g), byte(b));
  }
}

/// How different two colours look. Black to white is 1.
double colourDistance(Color first, Color second) =>
    Oklab.of(first).distanceTo(Oklab.of(second));

/// Mixes two colours as `Color.lerp` does, and rounds like [Oklab.toColor].
Color between(Color first, Color second, double share) =>
    Color(Color.lerp(first, second, share)!.toARGB32());
