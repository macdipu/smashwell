import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:smashwell/app/screens/cut_glass.dart';

/// The look every screen shares: see-through cut glass with thick edges
/// that catch the light.
///
/// The colours are those of world 1, copied from `tools/assets/style.json`. A
/// test fails if they differ.
abstract final class ScreenColors {
  static const main = Color(0xFFA9D3EE);
  static const dark = Color(0xFF35566E);
  static const accent = Color(0xFFFFD9A0);
  static const ball = Color(0xFFD9DDE2);
  static const glass = Color(0xFFE6F7FF);

  /// The bottom of the well: the dark colour with little light left.
  static const Color deep = Color(0xFF0A1822);

  static const text = Color(0xFFFFFFFF);

  /// On [accent].
  static const Color textOnAccent = deep;

  /// Behind text that stands above a picture, without an edge.
  static const shade = Color(0x73071119);

  /// Behind the counters of a run, and behind them when the balls are nearly
  /// used up.
  static const counterShade = Color(0x4D071119);
  static const counterShadeLow = Color(0x733A0A10);

  /// Around the numbers above the running game.
  static const contour = Color(0xFF0A1822);

  /// Not see-through: text of the screen behind would show between its lines.
  static const dialog = Color(0xFF0F2432);

  /// The ball count when it is nearly used up.
  static const low = Color(0xFFFF8A80);
}

/// Bold text with digits of equal width, so that a counter does not jump
/// about. The size still follows the system font size.
TextStyle boldText(
  BuildContext context,
  double size, {
  Color color = ScreenColors.text,
}) => Theme.of(context).textTheme.displayLarge!.copyWith(
  color: color,
  fontSize: size,
  fontWeight: FontWeight.w900,
  height: 1.1,
  letterSpacing: -size / 50,
  fontFeatures: const [FontFeature.tabularFigures()],
);

/// Text to read, not to glance at.
TextStyle quietText(BuildContext context) =>
    Theme.of(context).textTheme.bodyLarge!
        .copyWith(color: ScreenColors.glass, letterSpacing: 0);

/// The outline of a piece of cut glass: cut corners, and a slanted edge whose
/// sides catch the light in their own way.
class GlassEdge extends BeveledRectangleBorder {
  const GlassEdge({
    this.tone = GlassTone.smoke,
    this.cut = 13,
    this.width = 4.5,
  }) : super(borderRadius: BorderRadius.zero);

  final GlassTone tone;
  final double cut;

  /// Of the slanted edge.
  final double width;

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) =>
      outlinePath([cutCorners(rect, cut)]);

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) =>
      outlinePath([insetOutline(cutCorners(rect, cut), width)]);

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {
    final outline = cutCorners(rect, cut);
    paintCut(canvas, outline, width, tone);
    canvas.drawPath(
      outlinePath([insetOutline(outline, 0.5)]),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [tone.light, tone.middle],
        ).createShader(rect),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is GlassEdge &&
      other.tone == tone &&
      other.cut == cut &&
      other.width == width;

  @override
  int get hashCode => Object.hash(tone, cut, width);
}

/// A slab of cut glass that lies on the well. It does not blur what is behind
/// it, because that is slow.
class GlassSlab extends CustomPainter {
  const GlassSlab({
    required this.colors,
    required this.side,
    required this.edge,
    this.thickness = 5,
    this.gloss = 0.1,
    this.sunk = 0,
  });

  /// The dark glass under text.
  static const panel = GlassSlab(
    colors: [Color(0xE61B3E54), Color(0xEB0E2230), Color(0xEB0A1A26)],
    side: [Color(0xFF0B2130), Color(0xFF3F7796)],
    edge: GlassEdge(cut: 16),
  );

  /// The face, from top to bottom.
  final List<Color> colors;

  /// The side towards the viewer, from the face down.
  final List<Color> side;
  final GlassEdge edge;

  /// How high the side is. It is part of the size.
  final double thickness;

  /// How strongly the face mirrors the sky.
  final double gloss;

  /// How far a finger pushes it down.
  final double sunk;

  @override
  void paint(Canvas canvas, Size size) {
    final face = Rect.fromLTRB(
      0,
      sunk,
      size.width,
      size.height - thickness + sunk,
    );
    // A small slab has smaller corners.
    final edge = GlassEdge(
      tone: this.edge.tone,
      cut: math.min(this.edge.cut, face.shortestSide * 0.26),
      width: math.min(this.edge.width, face.shortestSide * 0.1),
    );
    final outline = cutCorners(face, edge.cut);
    paintThickness(
      canvas,
      outline,
      (_) => Offset(0, thickness - sunk),
      front: side.first,
      back: side.last,
    );
    final path = outlinePath([outline]);
    canvas
      ..drawPath(
        path,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: colors,
          ).createShader(face),
      )
      ..save()
      ..clipPath(path);
    // The sky in it, with one sharp slanted side.
    final reach = face.width * 0.62;
    final slant = face.height * 0.35;
    canvas
      ..drawPath(
        Path()..addPolygon([
          face.topLeft,
          face.topLeft + Offset(reach + slant, 0),
          face.bottomLeft + Offset(reach - slant, 0),
          face.bottomLeft,
        ], true),
        Paint()
          ..shader = LinearGradient(
            colors: [
              Color.fromRGBO(255, 255, 255, gloss * 0.1),
              Color.fromRGBO(255, 255, 255, gloss),
            ],
          ).createShader(Rect.fromLTWH(0, 0, reach, face.height)),
      )
      ..restore();
    edge.paint(canvas, face);
  }

  @override
  bool shouldRepaint(GlassSlab oldDelegate) =>
      oldDelegate.colors != colors ||
      oldDelegate.side != side ||
      oldDelegate.edge != edge ||
      oldDelegate.thickness != thickness ||
      oldDelegate.gloss != gloss ||
      oldDelegate.sunk != sunk;
}

/// A soft dark place without an edge, for text that stands on a bright picture.
/// It is dark over the whole of [child] and fades out around it.
class SoftShade extends StatelessWidget {
  const SoftShade({
    required this.child,
    this.color = ScreenColors.shade,
    this.fade = 26,
    super.key,
  });

  final Widget child;
  final Color color;

  /// How far around [child] it reaches.
  final double fade;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(painter: _SoftShadePainter(color, fade), child: child);
}

class _SoftShadePainter extends CustomPainter {
  const _SoftShadePainter(this.color, this.fade);

  final Color color;
  final double fade;

  @override
  void paint(Canvas canvas, Size size) {
    // The fade is made of a middle, four sides and four corners.
    final round = size.shortestSide / 2;
    final inner = (Offset.zero & size).deflate(round);
    final reach = round + fade;
    // An even fade shows a line where it begins and ends. This one does not.
    final colors = [
      for (final part in const [1.0, 1.0, 0.86, 0.5, 0.14, 0.0])
        color.withValues(alpha: color.a * part),
    ];
    final start = round / reach;
    final stops = [
      0.0,
      for (final part in const [0.0, 0.25, 0.5, 0.75, 1.0])
        start + (1 - start) * part,
    ];
    for (final (side, x) in [(-1, inner.left), (1, inner.right)]) {
      final middle = Offset(x, size.height / 2);
      canvas
        ..save()
        ..clipRect(
          Rect.fromLTRB(
            side < 0 ? x - reach : x,
            middle.dy - reach,
            side < 0 ? x : x + reach,
            middle.dy + reach,
          ),
          doAntiAlias: false,
        )
        ..drawCircle(
          middle,
          reach,
          Paint()..shader = ui.Gradient.radial(middle, reach, colors, stops),
        )
        ..restore();
    }
    final between = Rect.fromLTRB(
      inner.left,
      size.height / 2 - reach,
      inner.right,
      size.height / 2 + reach,
    );
    if (between.width <= 0) return;
    canvas.drawRect(
      between,
      Paint()
        ..isAntiAlias = false
        ..shader = ui.Gradient.linear(
          between.topCenter,
          between.bottomCenter,
          [...colors.reversed, ...colors.skip(1)],
          [
            for (final stop in stops.reversed) (1 - stop) / 2,
            for (final stop in stops.skip(1)) (1 + stop) / 2,
          ],
        ),
    );
  }

  @override
  bool shouldRepaint(_SoftShadePainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.fade != fade;
}

/// A panel of dark glass for text and rows.
class GlassPanel extends StatelessWidget {
  const GlassPanel({required this.child, this.warning = false, super.key});

  final Widget child;
  final bool warning;

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: warning
        ? const GlassSlab(
            colors: [Color(0xF0401E22), Color(0xF0241217)],
            side: [Color(0xFF33161A), Color(0xFFA2433C)],
            edge: GlassEdge(cut: 16, tone: GlassTone.red),
          )
        : GlassSlab.panel,
    child: Padding(
      padding: EdgeInsets.only(bottom: GlassSlab.panel.thickness),
      child: child,
    ),
  );
}

/// The one button of a screen that the player should see first.
class MainButton extends StatelessWidget {
  const MainButton({
    required this.label,
    required this.onPressed,
    this.height = 48,
    this.fontSize = 16,
    super.key,
  });

  final String label;

  /// The button looks and is off if this is null.
  final VoidCallback? onPressed;
  final double height;
  final double fontSize;

  @override
  Widget build(BuildContext context) => FilledButton(
    onPressed: onPressed,
    style: _style(
      context,
      height: height,
      fontSize: fontSize,
      textColor: ScreenColors.textOnAccent,
      slab: (states) => switch (states) {
        _ when states.contains(WidgetState.disabled) => const GlassSlab(
          colors: [Color(0xB3234A61), Color(0xCC0F2636)],
          side: [Color(0xFF0A1D2A), Color(0xFF356A87)],
          edge: _buttonEdge,
          thickness: 7,
        ),
        _ => GlassSlab(
          colors: const [
            Color(0xFFFFEBC6),
            Color(0xFFFFD08A),
            Color(0xFFF3AA52),
          ],
          side: const [Color(0xFF8A4E17), Color(0xFFE39A48)],
          edge: const GlassEdge(tone: GlassTone.amber, cut: 16, width: 6),
          thickness: 7,
          gloss: 0.42,
          sunk: states.contains(WidgetState.pressed) ? 4 : 0,
        ),
      },
    ),
    child: _Label(label),
  );
}

/// Any other button. Dark enough to be read above the well.
class QuietButton extends StatelessWidget {
  const QuietButton({
    required this.label,
    required this.onPressed,
    this.height = 48,
    this.fontSize = 16,
    super.key,
  });

  final String label;
  final VoidCallback? onPressed;
  final double height;
  final double fontSize;

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: onPressed,
    style: _style(
      context,
      height: height,
      fontSize: fontSize,
      textColor: ScreenColors.text,
      slab: _quietSlab,
    ),
    child: _Label(label),
  );
}

/// A square button with an arrow that points back.
class BackArrowButton extends StatelessWidget {
  const BackArrowButton({
    required this.label,
    required this.onPressed,
    super.key,
  });

  /// Only read aloud.
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: onPressed,
    style:
        _style(
          context,
          height: 48,
          fontSize: 16,
          textColor: ScreenColors.text,
          slab: _quietSlab,
        ).copyWith(
          fixedSize: const WidgetStatePropertyAll(Size.square(48)),
          minimumSize: const WidgetStatePropertyAll(Size.square(48)),
          padding: const WidgetStatePropertyAll(EdgeInsets.zero),
        ),
    child: Semantics(label: label, child: const Arrow(back: true)),
  );
}

/// A small arrow head that points on, or [back].
class Arrow extends StatelessWidget {
  const Arrow({this.back = false, super.key});

  final bool back;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: const Size(10, 18),
    painter: _ArrowPainter(back: back),
  );
}

class _ArrowPainter extends CustomPainter {
  const _ArrowPainter({required this.back});

  final bool back;

  @override
  void paint(Canvas canvas, Size size) {
    final tail = back ? size.width : 0.0;
    final tip = size.width - tail;
    canvas.drawPath(
      Path()
        ..moveTo(tail, 0)
        ..lineTo(tip, size.height / 2)
        ..lineTo(tail, size.height),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = ScreenColors.text,
    );
  }

  @override
  bool shouldRepaint(_ArrowPainter oldDelegate) => oldDelegate.back != back;
}

const _buttonEdge = GlassEdge(cut: 16, width: 6);

GlassSlab _quietSlab(Set<WidgetState> states) {
  final pressed = states.contains(WidgetState.pressed);
  return GlassSlab(
    colors: pressed
        ? const [Color(0xF0335C75), Color(0xF0244559)]
        : const [Color(0xE62A566F), Color(0xEB143244), Color(0xEB102836)],
    side: const [Color(0xFF0B2130), Color(0xFF4C8AAC)],
    edge: const GlassEdge(cut: 14, width: 5),
    gloss: 0.12,
    sunk: pressed ? 3 : 0,
  );
}

ButtonStyle _style(
  BuildContext context, {
  required double height,
  required double fontSize,
  required Color textColor,
  required GlassSlab Function(Set<WidgetState>) slab,
}) => ButtonStyle(
  minimumSize: WidgetStatePropertyAll(Size(88, height)),
  padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 20)),
  tapTargetSize: MaterialTapTargetSize.padded,
  shape: const WidgetStatePropertyAll(
    BeveledRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(14))),
  ),
  side: const WidgetStatePropertyAll(BorderSide.none),
  elevation: const WidgetStatePropertyAll(0),
  backgroundColor: const WidgetStatePropertyAll(Colors.transparent),
  overlayColor: const WidgetStatePropertyAll(Colors.transparent),
  splashFactory: NoSplash.splashFactory,
  // The fill changes at once, so the label must too, or it cannot be read.
  animationDuration: Duration.zero,
  textStyle: WidgetStatePropertyAll(boldText(context, fontSize)),
  foregroundColor: WidgetStateProperty.resolveWith(
    (states) =>
        states.contains(WidgetState.disabled) ? ScreenColors.text : textColor,
  ),
  backgroundBuilder: (context, states, child) {
    final painter = slab(states);
    return CustomPaint(
      painter: painter,
      child: Padding(
        // The label stands in the middle of the face and sinks with it.
        padding: EdgeInsets.only(
          top: painter.sunk,
          bottom: painter.thickness - painter.sunk,
        ),
        child: child,
      ),
    );
  },
);

/// Stays on one line at any font size.
class _Label extends StatelessWidget {
  const _Label(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    // Clear of the slanted edge at any font size.
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: FittedBox(fit: BoxFit.scaleDown, child: Text(text, maxLines: 1)),
  );
}

/// The ball of [paintBall] as a widget.
class DrawnBall extends StatelessWidget {
  const DrawnBall({required this.size, super.key});

  final double size;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.square(size), painter: const _BallPainter());
}

class _BallPainter extends CustomPainter {
  const _BallPainter();

  @override
  void paint(Canvas canvas, Size size) =>
      paintBall(canvas, size.center(Offset.zero), size.shortestSide / 2);

  @override
  bool shouldRepaint(_BallPainter oldDelegate) => false;
}

/// Draws a ball of polished metal in the well: bright sky above, the dark well
/// as a curved band around it, and warm light from below.
void paintBall(Canvas canvas, Offset center, double radius) {
  final rect = Rect.fromCircle(center: center, radius: radius);
  final sky = Rect.fromCenter(
    center: center + Offset(radius * 0.05, -radius * 0.72),
    width: radius * 3,
    height: radius * 2,
  );
  canvas
    ..drawCircle(
      center,
      radius,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment(-0.3, -1),
          end: Alignment(0.3, 1),
          colors: [
            Color(0xFF6D93AC),
            Color(0xFFB4CBD9),
            Color(0xFFEFF6FA),
            Color(0xFFFFFFFF),
            Color(0xFF2A4A5F),
            Color(0xFF0A1822),
            Color(0xFF1F4A66),
            Color(0xFF6FA5C6),
          ],
          stops: [0, 0.16, 0.36, 0.45, 0.52, 0.6, 0.76, 1],
        ).createShader(rect),
    )
    ..save()
    ..clipPath(Path()..addOval(rect))
    // The horizon bends down over the ball.
    ..drawOval(
      sky,
      Paint()
        ..shader = const RadialGradient(
          colors: [
            Color(0xFF6D93AC),
            Color(0xFFA9C4D4),
            Color(0xFFF4F9FC),
            Color(0xFFFFFFFF),
            Color(0x80C9DCE7),
            Color(0x00203C50),
          ],
          stops: [0, 0.4, 0.78, 0.87, 0.93, 1],
        ).createShader(sky),
    )
    ..restore()
    // Darker towards the outline, which makes it round, with a warm light from
    // below.
    ..drawCircle(
      center,
      radius,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(-0.1, -0.12),
          radius: 0.6,
          colors: [Color(0x0007131C), Color(0x0007131C), Color(0xB307131C)],
          stops: [0, 0.72, 1],
        ).createShader(rect),
    )
    ..drawCircle(
      center,
      radius,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(-0.12, -0.42),
          radius: 0.74,
          colors: [Color(0x00FFB64D), Color(0x00FFB64D), Color(0xD9FFC976)],
          stops: [0, 0.84, 1],
        ).createShader(rect),
    )
    // The sun, and its soft glow.
    ..drawCircle(
      center + Offset(-radius * 0.34, -radius * 0.5),
      radius * 0.34,
      Paint()
        ..shader =
            const RadialGradient(
              colors: [Color(0xFFFFFFFF), Color(0xE6FFFFFF), Color(0x00FFFFFF)],
              stops: [0, 0.38, 1],
            ).createShader(
              Rect.fromCircle(
                center: center + Offset(-radius * 0.34, -radius * 0.5),
                radius: radius * 0.34,
              ),
            ),
    );
}
