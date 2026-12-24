import 'dart:math' as math;
import 'dart:ui' show Color;

import 'package:smashwell/render/scene_renderer.dart';
import 'package:smashwell/render/well/world_look.dart';
import 'package:smashwell_core/smashwell_core.dart' show GemKind;

/// A colour as OKLCH: how light it looks from 0 to 1, how strong it is, and its
/// hue in degrees. The same maths as `tools/assets/lib/colours.py`.
typedef Oklch = ({double light, double strength, double hue});

Oklch oklchOf(Color color) {
  double linear(double v) =>
      v <= 0.04045 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
  double root(double v) => math.pow(v, 1 / 3).toDouble();
  final (r, g, b) = (linear(color.r), linear(color.g), linear(color.b));
  final l = root(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b);
  final m = root(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b);
  final s = root(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b);
  final a = 1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s;
  final c = 0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s;
  return (
    light: 0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s,
    strength: math.sqrt(a * a + c * c),
    hue: math.atan2(c, a) * 180 / math.pi % 360,
  );
}

/// If a screen cannot show the colour, it gets weaker until it can.
Color colorOf(double light, double strength, double hue) {
  final (cos, sin) = (
    math.cos(hue * math.pi / 180),
    math.sin(hue * math.pi / 180),
  );
  List<double> screen(double strength) {
    final (a, b) = (strength * cos, strength * sin);
    final l = math.pow(light + 0.3963377774 * a + 0.2158037573 * b, 3);
    final m = math.pow(light - 0.1055613458 * a - 0.0638541728 * b, 3);
    final s = math.pow(light - 0.0894841775 * a - 1.2914855480 * b, 3);
    return [
      for (final v in [
        4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s,
        -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s,
        -0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s,
      ])
        if (v <= 0.0031308) 12.92 * v else 1.055 * math.pow(v, 1 / 2.4) - 0.055,
    ];
  }

  bool shows(double strength) =>
      screen(strength).every((v) => v >= -1e-4 && v <= 1 + 1e-4);
  var least = strength;
  if (!shows(strength)) {
    least = 0;
    var most = strength;
    for (var i = 0; i < 19; i++) {
      final middle = (least + most) / 2;
      shows(middle) ? least = middle : most = middle;
    }
  }
  final [r, g, b] = screen(least);
  return Color.from(
    alpha: 1,
    red: r.clamp(0, 1),
    green: g.clamp(0, 1),
    blue: b.clamp(0, 1),
  );
}

/// The colours of one open world.
///
/// Five colours for each world are copied from `openWorlds` in
/// `tools/assets/style.json`, and the rest follows from them as in `looks.py`
/// beside it. A test compares both.
class OpenColors {
  OpenColors._(
    int light,
    int second,
    int ground,
    int ground2,
    int haze, [
    GemKind? rim,
  ]) : light = Color(light),
       second = Color(second),
       ground = Color(ground),
       ground2 = Color(ground2),
       haze = Color(haze),
       play = PlayLook(mirrored: Color(haze), gemNeedingRim: rim);

  /// The light of what glows, and the second one. In full, as on the screens.
  final Color light;
  final Color second;

  final Color ground;
  final Color ground2;

  /// What everything turns into with distance, and the middle of the view.
  final Color haze;

  /// For the ball, which mirrors the haze, and the gems.
  final PlayLook play;

  // `openWorlds.glow` in style.json.
  static const largeLight = 0.5;
  static const smallLight = 0.8;
  static const _strength = 0.17;
  static const _nearGem = 0.125;
  static const _yellowTurn = 22.0;
  static const _openingWhite = 0.6;

  // `openWorlds.kitColours` in style.json.
  static const mainTurn = 40.0;
  static const ({double light, double strength}) mainOwn = (
    light: 0.37,
    strength: 0.08,
  );
  static const ({double light, double strength}) plantOwn = (
    light: 0.34,
    strength: 0.06,
  );
  static const ({double light, double strength}) paleOwn = (
    light: 0.46,
    strength: 0.06,
  );
  static const ({double light, double strength}) waterOwn = (
    light: 0.42,
    strength: 0.07,
  );

  static double _hueGap(double a, double b) =>
      ((a - b + 180) % 360 - 180).abs();

  /// A light, no lighter than [most]. Yellow turns towards orange as it gets
  /// darker, or it would look like olive.
  static Color _lightAt(Color color, double most) {
    final own = oklchOf(color);
    final darker = ((own.light - most) / 0.3).clamp(0.0, 1.0);
    final turn =
        _yellowTurn * math.max(0, 1 - _hueGap(own.hue, 95) / 30) * darker;
    return colorOf(
      math.min(own.light, most),
      math.min(own.strength, _strength),
      own.hue - turn,
    );
  }

  static bool _isNearGem(Color color) {
    final shown = oklchOf(_lightAt(color, smallLight));
    return ItemLooks.gemColors.any((gem) {
      final other = oklchOf(gem);
      final turn = (shown.hue - other.hue) * math.pi / 180;
      final apart =
          math.pow(shown.light - other.light, 2) +
          math.pow(shown.strength, 2) +
          math.pow(other.strength, 2) -
          2 * shown.strength * other.strength * math.cos(turn);
      return apart < _nearGem * _nearGem;
    });
  }

  /// A light on large areas, such as a river.
  static Color wide(Color light) => _lightAt(light, largeLight);

  /// A light on spots, lines, rims and points. Bright, unless it looks like a
  /// gem then.
  static Color bright(Color light) =>
      _lightAt(light, _isNearGem(light) ? largeLight : smallLight);

  late final Color lightWide = wide(light);
  late final Color lightBright = bright(light);
  late final Color secondWide = wide(second);
  late final Color secondBright = bright(second);

  /// The ring at the opening of a gap pane.
  late final Color opening = !_isNearGem(light)
      ? lightBright
      : !_isNearGem(second)
      ? secondBright
      : Color.lerp(
          _lightAt(light, smallLight),
          const Color(0xFFFFFFFF),
          _openingWhite,
        )!;

  /// The far ground. Its third colour is water.
  late final SceneLook groundLook = _land(
    ground,
    ground2,
    _own(waterOwn, _turned(light, second)),
    clear: _groundClear,
  );

  /// Everything else of a kit that glows in the main light, and in the second.
  late final SceneLook firstLook = _things(light, second, SceneLight.first);
  late final SceneLook secondLook = _things(second, light, SceneLight.second);

  /// How clear the far ground is at the edge of the view.
  static const _groundClear = 0.85;

  static Color _own(({double light, double strength}) own, double hue) =>
      colorOf(own.light, own.strength, hue);

  /// The hue of [light], turned away from [other].
  static double _turned(Color light, Color other) {
    final hue = oklchOf(light).hue;
    final away = (oklchOf(other).hue - hue) % 360;
    return hue + (away <= 180 ? -mainTurn : mainTurn);
  }

  SceneLook _things(Color own, Color other, SceneLight light) => _land(
    _own(mainOwn, _turned(own, other)),
    _own(plantOwn, oklchOf(ground2).hue),
    _own(paleOwn, oklchOf(own).hue),
    light: light,
  );

  static SceneLook _land(
    Color main,
    Color second,
    Color third, {
    double clear = 0,
    SceneLight light = SceneLight.first,
  }) => SceneLook(
    color: main,
    finish: SceneFinish.land,
    shadeColor: second,
    edgeColor: third,
    edgeStrength: clear,
    light: light,
  );

  /// World [number], from 1 to 24.
  static OpenColors of(int number) => all[number - 1];

  static final List<OpenColors> all = [
    ._(0xFFFAC092, 0xFFAED7F5, 0xFF23344A, 0xFF172137, 0xFF1F243F),
    ._(0xFF63E9C4, 0xFFFCC270, 0xFF002826, 0xFF003839, 0xFF001B1C, .jade),
    ._(0xFFFFC75A, 0xFFE08256, 0xFF1F1A29, 0xFF3E2815, 0xFF140E1D),
    ._(0xFF7ADFF7, 0xFFC6DFCA, 0xFF132C3A, 0xFF223C45, 0xFF072232, .jade),
    ._(0xFFFF824F, 0xFFFED25F, 0xFF150A09, 0xFF291412, 0xFF1F0606),
    ._(0xFFB89EFF, 0xFF8CE9F4, 0xFF0A081B, 0xFF20133C, 0xFF08061B),
    ._(0xFFC2F2F8, 0xFF5AA3EC, 0xFF263B48, 0xFF112B40, 0xFF18313F, .jade),
    ._(0xFFE8B36A, 0xFF69D3C6, 0xFF231B13, 0xFF372C1D, 0xFF180F09, .jade),
    ._(0xFFFAB0D9, 0xFFD3E8F7, 0xFF1A1220, 0xFF322235, 0xFF1F1725),
    ._(0xFFF5F372, 0xFF92B3CB, 0xFF1F2730, 0xFF2D3A44, 0xFF0E141D),
    ._(0xFFDB8EF2, 0xFF70F1DA, 0xFF0A143A, 0xFF162152, 0xFF091235, .jade),
    ._(0xFFFFC2C3, 0xFFF1E4BF, 0xFF240A0D, 0xFF39131B, 0xFF1B050B),
    ._(0xFF68A5FF, 0xFFFFC299, 0xFF222741, 0xFF4C3522, 0xFF1F203E),
    ._(0xFFFFA153, 0xFFFC93AC, 0xFF1F183B, 0xFF302853, 0xFF20133C),
    ._(0xFFCDEE77, 0xFF99C9C5, 0xFF162110, 0xFF2D2D11, 0xFF11241C),
    ._(0xFFFA7090, 0xFFFDD990, 0xFF2B0A1C, 0xFF440F28, 0xFF1E0514),
    ._(0xFFECCD20, 0xFFD09ADD, 0xFF331F0A, 0xFF462D0B, 0xFF35190C),
    ._(0xFF64D1D7, 0xFFF2AB83, 0xFF142A31, 0xFF3C3423, 0xFF021922, .jade),
    ._(0xFFFF9B90, 0xFF72D0D0, 0xFF4D1B1E, 0xFF360E24, 0xFF501C2B, .jade),
    ._(0xFF7CF5A2, 0xFFE484D0, 0xFF19273A, 0xFF1D373F, 0xFF0A182F, .jade),
    ._(0xFFFF645F, 0xFF88D9A5, 0xFF18130E, 0xFF25211A, 0xFF130B08, .jade),
    ._(0xFFDBB4FF, 0xFFD6EA83, 0xFF102A1A, 0xFF3D2742, 0xFF301E37),
    ._(0xFF68D7A1, 0xFFDEB870, 0xFF2C160C, 0xFF3C3423, 0xFF051609, .jade),
    ._(0xFFF9E596, 0xFF6BCBF7, 0xFF241E4B, 0xFF26365C, 0xFF242454),
  ];
}
