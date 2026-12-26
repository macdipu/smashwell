import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:smashwell/app/save/save_store.dart';
import 'package:smashwell/app/screens/screen_look_data.dart';
import 'package:smashwell/render/open_world/colour_maths.dart';
import 'package:smashwell/render/open_world/endless_data.dart';
import 'package:smashwell/render/open_world/endless_world.dart';
import 'package:smashwell/render/open_world/open_colours.dart';

/// How the screens look in one world: thin glowing lines on dark fills.
class ScreenLook {
  ScreenLook._(this.world, ScreenLookData data, this.homePicture)
    : light = Color(data.light),
      second = Color(data.second),
      ground = Color(data.ground),
      ground2 = Color(data.ground2),
      haze = Color(data.haze),
      fill = Color(data.fill),
      line = Color(data.line),
      quietLine = Color(data.quietLine),
      secondLine = Color(data.secondLine),
      text = Color(data.text),
      number = Color(data.number),
      button = ButtonShape._(
        data.aspect,
        _points(data.outline),
        data.strokes.split(' / ').map(_points).toList(),
      );

  /// The look of an endless world: its own [colours], with the button, the
  /// letters and the landmark of the [kit] that gives its ground. The colours
  /// are made as `open_screen` in `tools/assets/lib/looks.py` makes them.
  @visibleForTesting
  factory ScreenLook.madeFrom(OpenColours colours, {required int kit}) {
    int made(String name) {
      final rule = EndlessData.screens[name]!;
      final from = Oklab.of(switch (rule.from) {
        'light' => colours.light,
        'second' => colours.second,
        'haze' => colours.haze,
        final other => throw StateError('No colour $other'),
      });
      return Oklab.polar(
        rule.light,
        math.min(from.strength * rule.strength, rule.most),
        from.hue,
      ).toColor().toARGB32();
    }

    final button = screenLookData[kit - 1];
    return ScreenLook._(kit, (
      light: colours.light.toARGB32(),
      second: colours.second.toARGB32(),
      ground: colours.ground.toARGB32(),
      ground2: colours.ground2.toARGB32(),
      haze: colours.haze.toARGB32(),
      fill: made('fill'),
      line: made('line'),
      quietLine: made('quietLine'),
      secondLine: made('secondLine'),
      text: made('text'),
      number: made('number'),
      aspect: button.aspect,
      outline: button.outline,
      strokes: button.strokes,
      // The picture of Home of its kit has other colours.
    ), null);
  }

  /// The look of [world], from 1, or of the room [endless] if it is 0. Worlds
  /// without a look of their own have that of the last designed world, and so
  /// has Endless if nobody knows the room.
  factory ScreenLook.of(int world, {EndlessRoom? endless}) {
    if (world == 0 && endless != null) {
      final own = EndlessWorld.of(endless.seed, endless.room);
      if (_endless[own.id] case final known?) return known;
      if (_endless.length == _mostEndless) {
        _endless.remove(_endless.keys.first);
      }
      return _endless[own.id] = ScreenLook.madeFrom(
        own.colours,
        kit: own.kits.kit,
      );
    }
    final known = world >= 1 && world <= worldCount ? world : worldCount;
    return _looks[known] ??= ScreenLook._(
      known,
      screenLookData[known - 1],
      worldsWithHomePicture.contains(known)
          ? AssetImage(homePicturePath(known))
          : null,
    );
  }

  /// The same look with another picture of Home, for tests.
  @visibleForTesting
  ScreenLook withHomePicture(ImageProvider? picture) =>
      ScreenLook._(world, screenLookData[world - 1], picture);

  static int get worldCount => screenLookData.length;
  static final Map<int, ScreenLook> _looks = {};

  /// By the id of the world. Only the last ones are kept.
  static final Map<int, ScreenLook> _endless = {};
  static const _mostEndless = 4;

  /// The worlds whose picture of Home is in [homePictureFolder]. Add a world
  /// together with its file. All others get a drawing made in code.
  static const Set<int> worldsWithHomePicture = {2};
  static const homePictureFolder = 'assets/home/';

  static String homePicturePath(int world) =>
      '${homePictureFolder}w${'$world'.padLeft(2, '0')}_home_01.webp';

  /// How much of what is behind it a fill hides, on screens and above the
  /// running game.
  static const fillOpacity = 0.84;
  static const playOpacity = 0.82;

  /// What is nearly used up, and warnings. The same in every world.
  static const low = Color(0xFFFF8A80);

  /// From 1. For an endless world the one whose kit gives its ground.
  final int world;

  /// The two lights of the world and its dark places.
  final Color light;
  final Color second;
  final Color ground;
  final Color ground2;
  final Color haze;

  /// Under every text.
  final Color fill;

  /// Of the main button and of what is on.
  final Color line;
  final Color quietLine;
  final Color secondLine;
  final Color text;
  final Color number;
  final ButtonShape button;

  /// Null if the world has none yet.
  final ImageProvider? homePicture;

  /// The main light as the colour of a text on a panel, for the name of an
  /// endless world, which says what colour the light has. It is [text] if the
  /// light has less than 4.5 to 1 of contrast with pure white behind the panel.
  late final Color lightText = _readable(light) ? light : text;

  bool _readable(Color color) {
    final behind = Color.alphaBlend(screenFill, const Color(0xFFFFFFFF));
    return color.computeLuminance() + 0.05 >=
        4.5 * (behind.computeLuminance() + 0.05);
  }

  Color get screenFill => fill.withValues(alpha: fillOpacity);
  Color get playFill => fill.withValues(alpha: playOpacity);

  static List<Offset> _points(String text) => [
    for (final point in text.split(' '))
      if (point.split(',') case [final x, final y])
        Offset(double.parse(x), double.parse(y)),
  ];
}

/// Gives the [ScreenLook] to the screens below it.
class LookScope extends InheritedWidget {
  const LookScope({required this.look, required super.child, super.key});

  final ScreenLook look;

  static ScreenLook of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<LookScope>()!.look;

  @override
  bool updateShouldNotify(LookScope oldWidget) => oldWidget.look != look;
}

/// The outline of a world's main button. It stretches to any width, but its
/// ends keep their shape.
class ButtonShape {
  ButtonShape._(this.aspect, this.outline, this.strokes);

  /// The width for a height of 1.
  final double aspect;

  /// From -1 to 1 both ways.
  final List<Offset> outline;

  /// Thin extra strokes. They also reach outside -1 to 1.
  final List<List<Offset>> strokes;

  bool get isRound => aspect < 1.3;

  /// The box for the text, as shares of the outline. It is narrower where the
  /// outline comes near it, as on a dune.
  static const textHeight = 0.34;
  static const _widestText = 0.62;
  static const _besideText = 0.08;

  late final double textWidth = _roomBetweenSides();

  double _roomBetweenSides() {
    var nearest = _widestText + _besideText;
    void at(double x) => nearest = math.min(nearest, x.abs());
    for (var i = 0; i < outline.length; i++) {
      final (a, b) = (outline[i], outline[(i + 1) % outline.length]);
      if (a.dy.abs() <= textHeight) at(a.dx);
      for (final y in [-textHeight, textHeight]) {
        if ((a.dy - y) * (b.dy - y) < 0) {
          at(a.dx + (b.dx - a.dx) * (y - a.dy) / (b.dy - a.dy));
        }
      }
    }
    return nearest - _besideText;
  }

  /// Where the ends begin that keep their shape.
  static const _ends = 0.85;

  /// How far a place moves with its end when the button gets wider.
  static double _follow(double x) =>
      math.sin(math.pi / 2 * (x / _ends).clamp(-1, 1));

  Offset _place(Offset point, Size size) {
    final own = math.min(size.width, size.height * aspect);
    return Offset(
      size.width / 2 +
          point.dx * own / 2 +
          _follow(point.dx) * (size.width - own) / 2,
      size.height / 2 * (1 + point.dy),
    );
  }

  /// How wide the text can be on a button of [size].
  double roomForText(Size size) {
    final own = math.min(size.width, size.height * aspect);
    return textWidth * own + _follow(textWidth) * (size.width - own);
  }

  /// How wide a button of this [height] must be for a text of [width].
  double widthFor(double width, double height) {
    final own = height * aspect;
    return own + math.max(0, (width - textWidth * own) / _follow(textWidth));
  }

  Path outlineOn(Size size) =>
      Path()
        ..addPolygon([for (final point in outline) _place(point, size)], true);

  Path strokesOn(Size size) {
    final path = Path();
    for (final stroke in strokes) {
      path.addPolygon([for (final point in stroke) _place(point, size)], false);
    }
    return path;
  }

  /// How far the strokes reach outside a button of [size].
  EdgeInsets overhangOn(Size size) {
    final all = strokesOn(size).getBounds();
    return EdgeInsets.fromLTRB(
      math.max(0, -all.left),
      math.max(0, -all.top),
      math.max(0, all.right - size.width),
      math.max(0, all.bottom - size.height),
    );
  }
}
