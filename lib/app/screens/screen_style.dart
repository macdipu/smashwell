import 'dart:ui' show lerpDouble;

import 'package:material_ui/material_ui.dart';

/// The look every screen shares: see-through cut glass with thin bright edges.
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

  /// Behind text that stands above the running game. Dark enough that
  /// [text] and [low] can be read on white glass.
  static const shade = Color(0xDE0A1822);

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
    Theme.of(context).textTheme.bodyLarge!.copyWith(color: ScreenColors.glass);

/// The outline of a piece of cut glass: cut corners and a thin edge that
/// catches the light at the top.
class GlassEdge extends BeveledRectangleBorder {
  const GlassEdge({
    this.color = ScreenColors.text,
    this.cut = 12,
    this.width = 1.5,
  }) : super(borderRadius: BorderRadius.zero);

  final Color color;
  final double cut;
  final double width;

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) =>
      _outline(rect, cut);

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) =>
      _outline(rect.deflate(width), cut);

  static Path _outline(Rect rect, double cut) => Path()
    ..addPolygon([
      rect.topLeft + Offset(cut, 0),
      rect.topRight - Offset(cut, 0),
      rect.topRight + Offset(0, cut),
      rect.bottomRight - Offset(0, cut),
      rect.bottomRight - Offset(cut, 0),
      rect.bottomLeft + Offset(cut, 0),
      rect.bottomLeft - Offset(0, cut),
      rect.topLeft + Offset(0, cut),
    ], true);

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {
    Shader light(double top, double bottom) => LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [
        color.withValues(alpha: top),
        color.withValues(alpha: bottom),
        color.withValues(alpha: lerpDouble(bottom, top, 0.6)),
      ],
      stops: const [0, 0.6, 1],
    ).createShader(rect);
    final line = Paint()..style = PaintingStyle.stroke;
    canvas
      ..drawPath(
        _outline(rect.deflate(width / 2), cut),
        line
          ..strokeWidth = width
          ..shader = light(1, 0.35),
      )
      // The inner end of the bevel.
      ..drawPath(
        _outline(rect.deflate(width + 3), cut - 1.5),
        line
          ..strokeWidth = 0.75
          ..shader = light(0.35, 0.08),
      );
  }

  @override
  bool operator ==(Object other) =>
      other is GlassEdge &&
      other.color == color &&
      other.cut == cut &&
      other.width == width;

  @override
  int get hashCode => Object.hash(color, cut, width);
}

/// A panel for counters. It does not blur what is behind it, because that is
/// too slow above the running game.
class GlassPanel extends StatelessWidget {
  const GlassPanel({
    required this.child,
    this.edgeColor = ScreenColors.text,
    super.key,
  });

  final Widget child;
  final Color edgeColor;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: ShapeDecoration(
      color: ScreenColors.shade,
      shape: GlassEdge(color: edgeColor),
    ),
    child: child,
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
      fill: (states) => switch (states) {
        _ when states.contains(WidgetState.disabled) => const [
          Color(0x26A9D3EE),
          Color(0x4D0A1822),
        ],
        _ when states.contains(WidgetState.pressed) => const [
          Color(0xFFE0B878),
          Color(0xFFE8C28A),
        ],
        _ => const [Color(0xFFFFEBCB), ScreenColors.accent, Color(0xFFF6C27C)],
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
      fill: _quietFill,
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
          fill: _quietFill,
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

List<Color> _quietFill(Set<WidgetState> states) => [
  for (final light
      in states.contains(WidgetState.pressed)
          ? const [0.4, 0.25]
          : const [0.2, 0.08])
    Color.alphaBlend(
      ScreenColors.main.withValues(alpha: light),
      ScreenColors.shade,
    ),
];

ButtonStyle _style(
  BuildContext context, {
  required double height,
  required double fontSize,
  required Color textColor,
  required List<Color> Function(Set<WidgetState>) fill,
}) => ButtonStyle(
  minimumSize: WidgetStatePropertyAll(Size(88, height)),
  padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 20)),
  tapTargetSize: MaterialTapTargetSize.padded,
  shape: const WidgetStatePropertyAll(GlassEdge()),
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
  backgroundBuilder: (context, states, child) => DecoratedBox(
    decoration: ShapeDecoration(
      gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: fill(states),
      ),
      shape: const GlassEdge(),
    ),
    child: child,
  ),
);

/// Stays on one line at any font size.
class _Label extends StatelessWidget {
  const _Label(this.text);

  final String text;

  @override
  Widget build(BuildContext context) =>
      FittedBox(fit: BoxFit.scaleDown, child: Text(text, maxLines: 1));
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

/// Draws a ball of polished metal, lit from above.
void paintBall(Canvas canvas, Offset center, double radius) {
  final rect = Rect.fromCircle(center: center, radius: radius);
  canvas
    ..drawCircle(
      center,
      radius,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment(-0.35, -1),
          end: Alignment(0.35, 1),
          colors: [
            ScreenColors.text,
            ScreenColors.ball,
            ScreenColors.dark,
            Color(0xFF1B303F),
            Color(0xFF7FA3BB),
            ScreenColors.main,
          ],
          stops: [0, 0.34, 0.54, 0.62, 0.84, 1],
        ).createShader(rect),
    )
    // Darker towards the outline, which makes it round.
    ..drawCircle(
      center,
      radius,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(-0.25, -0.3),
          radius: 0.72,
          colors: [Color(0x000A1822), Color(0x000A1822), Color(0x8C0A1822)],
          stops: [0, 0.6, 1],
        ).createShader(rect),
    )
    ..drawOval(
      Rect.fromCenter(
        center: center + Offset(-radius * 0.32, -radius * 0.5),
        width: radius * 0.62,
        height: radius * 0.36,
      ),
      Paint()..color = const Color(0xF2FFFFFF),
    );
}
