import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:smashwell/app/screens/cut_glass.dart';
import 'package:smashwell/app/screens/cut_letters.dart';
import 'package:smashwell/app/screens/screen_style.dart';

/// The glass that letters are cut from.
enum CutInk {
  ice(
    color: ScreenColors.text,
    face: [Color(0xFFFFFFFF), Color(0xFFF4FBFF), Color(0xFFCBE7F6)],
    tone: GlassTone(
      light: Color(0xFFFFFFFF),
      middle: Color(0xFFDDF0FA),
      shade: Color(0xFF93C3DF),
    ),
    side: [Color(0xFF1F5A82), Color(0xFF4E9CCB)],
  ),
  amber(
    color: ScreenColors.accent,
    face: [Color(0xFFFFF6E3), Color(0xFFFFDFAE), Color(0xFFFFC06A)],
    tone: GlassTone(
      light: Color(0xFFFFFFFF),
      middle: Color(0xFFFFE2B5),
      shade: Color(0xFFE29F52),
    ),
    side: [Color(0xFF7A4313), Color(0xFFC07A2C)],
  ),

  /// For what is nearly used up.
  red(
    color: ScreenColors.low,
    face: [Color(0xFFFFC2BB), Color(0xFFFF8A80), Color(0xFFFF6B5E)],
    tone: GlassTone(
      light: Color(0xFFFFE6E3),
      middle: Color(0xFFFFA097),
      shade: Color(0xFFE0584C),
    ),
    side: [Color(0xFF6B1D17), Color(0xFFB23A30)],
  );

  CutInk({
    required this.color,
    required this.face,
    required this.tone,
    required this.side,
  });

  /// For text in the font, which stands in for missing letters.
  final Color color;

  /// From top to bottom.
  final List<Color> face;
  final GlassTone tone;
  final List<Color> side;
}

/// A title or a large number in our own letters, like the name of the game. A
/// dark contour parts it from any background.
///
/// The font stands in for the whole text if a letter is missing, such as in a
/// translation. The size follows the system font size.
class CutText extends StatelessWidget {
  /// In capitals. Read aloud as [text] is written.
  const CutText.title(
    this.text, {
    required this.size,
    this.ink = CutInk.ice,
    super.key,
  }) : capitals = true,
       prepared = false,
       semanticsLabel = null;

  /// As it is written, because a unit such as m is not a capital.
  const CutText.number(
    this.text, {
    required this.size,
    this.ink = CutInk.ice,
    this.semanticsLabel,
    this.prepared = false,
    super.key,
  }) : capitals = false;

  final String text;

  /// Of a font with letters as high as these.
  final double size;
  final CutInk ink;
  final bool capitals;
  final String? semanticsLabel;

  /// Whether it is painted once into a picture, for text above the running
  /// game. The picture is made again only when it has to look different.
  final bool prepared;

  /// How high the capitals of the font are.
  static const _capitalHeight = 0.72;

  String get _written => capitals ? text.toUpperCase() : text;

  /// Whether all of it can be drawn.
  bool get isDrawn => _written.characters.every(
    (letter) => letter == ' ' || cutLetters.containsKey(letter),
  );

  @override
  Widget build(BuildContext context) {
    if (!isDrawn) {
      return Text(
        text,
        semanticsLabel: semanticsLabel,
        style: boldText(context, size, color: ink.color).copyWith(
          shadows: const [
            Shadow(color: ScreenColors.contour, blurRadius: 2),
            Shadow(color: ScreenColors.contour, blurRadius: 3),
            Shadow(color: ScreenColors.contour, offset: Offset(0, 2)),
          ],
        ),
      );
    }
    final painter = _CutTextPainter(
      _written,
      MediaQuery.textScalerOf(context).scale(size) * _capitalHeight,
      ink,
    );
    return Semantics(
      label: semanticsLabel ?? text,
      child: prepared
          ? SizedBox.fromSize(
              size: painter.size,
              child: PreparedPicture(painter: painter, detail: 2),
            )
          : CustomPaint(size: painter.size, painter: painter),
    );
  }
}

class _CutTextPainter extends CustomPainter {
  const _CutTextPainter(this.text, this.height, this.ink);

  final String text;

  /// Of a capital.
  final double height;
  final CutInk ink;

  // In the units of the letters.
  static const _between = 9.0;
  static const _space = 40.0;
  static const _cut = 5.5;
  static const _thickness = 11.0;

  double get _unit => height / cutLetterHeight;

  /// Wide enough on small letters too.
  double get _contour => math.max(9, 2 / _unit);

  static double _widthOf(String letter) =>
      letter == ' ' ? _space : cutLetterWidth(letter);

  Size get size {
    var width = -_between;
    for (final letter in text.characters) {
      width += _widthOf(letter) + _between;
    }
    return Size(
          math.max(0, width) + 2 * _contour,
          cutLetterHeight + _thickness + 2 * _contour,
        ) *
        _unit;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final outlines = <List<Offset>>[];
    var left = _contour;
    for (final letter in text.characters) {
      for (final outline in cutLetters[letter] ?? const <List<Offset>>[]) {
        outlines.add([
          for (final corner in outline) corner + Offset(left, _contour),
        ]);
      }
      left += _widthOf(letter) + _between;
    }
    final path = outlinePath(outlines);
    final around = Paint()
      ..color = ScreenColors.contour
      ..strokeWidth = 2 * _contour
      ..strokeJoin = StrokeJoin.round;
    canvas
      ..save()
      ..scale(_unit);
    for (final copy in [path, path.shift(const Offset(0, _thickness))]) {
      canvas
        ..drawPath(copy, around..style = PaintingStyle.stroke)
        ..drawPath(copy, around..style = PaintingStyle.fill);
    }
    for (final outline in outlines) {
      paintThickness(
        canvas,
        outline,
        (_) => const Offset(0, _thickness),
        front: ink.side.first,
        back: ink.side.last,
      );
    }
    canvas.drawPath(
      path,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: ink.face,
        ).createShader(Rect.fromLTWH(0, _contour, 1, cutLetterHeight)),
    );
    for (final outline in outlines) {
      paintCut(canvas, outline, _cut, ink.tone);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_CutTextPainter oldDelegate) =>
      oldDelegate.text != text ||
      oldDelegate.height != height ||
      oldDelegate.ink != ink;
}
