import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:smashwell/app/audio/menu_sounds.dart';
import 'package:smashwell/app/screens/prepared_picture.dart';
import 'package:smashwell/app/screens/screen_look.dart';

/// Bold text with digits of equal width, so that a counter does not jump
/// about. The size still follows the system font size.
TextStyle boldText(BuildContext context, double size, {Color? color}) =>
    Theme.of(context).textTheme.displayLarge!.copyWith(
      color: color ?? LookScope.of(context).text,
      fontSize: size,
      fontWeight: FontWeight.w700,
      height: 1.1,
      letterSpacing: 0,
      fontFeatures: const [FontFeature.tabularFigures()],
    );

/// Text to read, not to glance at.
TextStyle quietText(BuildContext context) =>
    Theme.of(context).textTheme.bodyLarge!
        .copyWith(color: LookScope.of(context).text, letterSpacing: 0);

/// The style of a title or button: capitals that stand a little apart.
TextStyle _capitals(BuildContext context, double size, {Color? color}) =>
    boldText(context, size, color: color).copyWith(letterSpacing: size * 0.06);

/// A title in capitals. Read aloud as it is written.
class TitleText extends StatelessWidget {
  const TitleText(this.text, {required this.size, this.color, super.key});

  final String text;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) => Text(
    text.toUpperCase(),
    semanticsLabel: text,
    style: _capitals(context, size, color: color),
  );
}

/// The corners of a rectangle whose corners are cut off by [cut].
List<Offset> cutCorners(Rect rect, double cut) => [
  rect.topLeft + Offset(cut, 0),
  rect.topRight - Offset(cut, 0),
  rect.topRight + Offset(0, cut),
  rect.bottomRight - Offset(0, cut),
  rect.bottomRight - Offset(cut, 0),
  rect.bottomLeft + Offset(cut, 0),
  rect.bottomLeft - Offset(0, cut),
  rect.topLeft + Offset(0, cut),
];

/// A dark fill with a thin line, and a glow outside the line if [glow] is set.
/// The glow never lies under the fill, so it does not brighten what is behind
/// a text.
class LinePainter extends CustomPainter {
  const LinePainter({
    required this.shape,
    required this.fill,
    required this.line,
    this.width = 1.5,
    this.glow = 0,
    this.strokes,
    this.strokeColor = const Color(0x00000000),
  });

  /// Always the same function for the same kind of shape.
  final Path Function(Size size) shape;
  final Color fill;
  final Color line;
  final double width;

  /// From 0 to 1.
  final double glow;

  /// Thin extra strokes.
  final Path Function(Size size)? strokes;
  final Color strokeColor;

  /// How far the glow reaches outside.
  static const glowReach = 26.0;

  @override
  void paint(Canvas canvas, Size size) {
    final outline = shape(size);
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;
    final extra = strokes?.call(size);
    if (glow > 0) {
      canvas
        ..save()
        ..clipPath(
          Path.combine(
            PathOperation.difference,
            Path()..addRect((Offset.zero & size).inflate(200)),
            outline,
          ),
        );
      for (final (blur, wide, opacity) in const [
        (9.0, 12.0, 0.5),
        (3.0, 5.0, 0.75),
      ]) {
        canvas.drawPath(
          outline,
          stroke
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, blur)
            ..strokeWidth = wide
            ..color = line.withValues(alpha: opacity * glow),
        );
      }
      if (extra != null) {
        canvas.drawPath(
          extra,
          stroke
            ..strokeWidth = 4
            ..color = strokeColor.withValues(alpha: 0.55 * glow),
        );
      }
      canvas.restore();
      stroke.maskFilter = null;
    }
    canvas.drawPath(outline, Paint()..color = fill);
    if (extra != null) {
      canvas.drawPath(
        extra,
        stroke
          ..strokeWidth = 1.6
          ..color = strokeColor,
      );
    }
    canvas.drawPath(
      outline,
      stroke
        ..strokeWidth = width
        ..color = line,
    );
  }

  @override
  bool shouldRepaint(LinePainter oldDelegate) =>
      oldDelegate.shape != shape ||
      oldDelegate.fill != fill ||
      oldDelegate.line != line ||
      oldDelegate.width != width ||
      oldDelegate.glow != glow ||
      oldDelegate.strokes != strokes ||
      oldDelegate.strokeColor != strokeColor;
}

Path _pill(Size size) => Path()
  ..addRRect(
    RRect.fromRectAndRadius(
      (Offset.zero & size).deflate(0.75),
      Radius.circular(size.shortestSide / 2),
    ),
  );

/// The outline of a panel, with its line inside the size.
Path panelShape(Size size) => Path()
  ..addPolygon(
    cutCorners(
      (Offset.zero & size).deflate(0.75),
      math.min(14, size.shortestSide * 0.3),
    ),
    true,
  );

/// A dark panel for text and rows.
class DarkPanel extends StatelessWidget {
  const DarkPanel({
    required this.child,
    this.line,
    this.glowing = false,
    super.key,
  });

  /// Around a warning.
  const DarkPanel.warning({required this.child, super.key})
    : line = ScreenLook.low,
      glowing = false;

  final Widget child;

  /// The quiet line of the world if this is null.
  final Color? line;
  final bool glowing;

  @override
  Widget build(BuildContext context) {
    final look = LookScope.of(context);
    final painter = LinePainter(
      shape: panelShape,
      fill: look.screenFill,
      line: line ?? look.quietLine,
      width: glowing ? 2.5 : 1.5,
      glow: glowing ? 1 : 0,
    );
    if (!glowing) return CustomPaint(painter: painter, child: child);
    return Stack(
      // As without the glow: the child has the constraints of the panel.
      fit: StackFit.passthrough,
      children: [
        Positioned.fill(
          child: PreparedPicture(
            painter: painter,
            bleed: LinePainter.glowReach,
          ),
        ),
        child,
      ],
    );
  }
}

/// Bold text with a glow around it. The glow is painted once into a picture.
class GlowingText extends StatelessWidget {
  const GlowingText(
    this.text, {
    required this.size,
    required this.color,
    super.key,
  });

  final String text;
  final double size;
  final Color color;

  /// How far the glow reaches.
  static const _reach = 20.0;

  @override
  Widget build(BuildContext context) {
    final style = boldText(context, size, color: color);
    return Stack(
      children: [
        Positioned.fill(
          child: PreparedPicture(
            painter: _GlowPainter(
              text,
              style,
              MediaQuery.textScalerOf(context),
              Directionality.of(context),
            ),
            bleed: _reach,
          ),
        ),
        Text(text, style: style),
      ],
    );
  }
}

class _GlowPainter extends CustomPainter {
  const _GlowPainter(this.text, this.style, this.scaler, this.direction);

  final String text;
  final TextStyle style;
  final TextScaler scaler;
  final TextDirection direction;

  /// The most that the glow covers. More would leave the text less than 4.5
  /// to 1 of contrast.
  static const _opacity = 0.27;

  @override
  void paint(Canvas canvas, Size size) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: style.copyWith(
          shadows: [
            for (final blur in const [3.0, 6.0, 14.0])
              Shadow(color: style.color!, blurRadius: blur),
          ],
        ),
      ),
      textScaler: scaler,
      textDirection: direction,
    )..layout(maxWidth: size.width + 1);
    canvas.saveLayer(
      (Offset.zero & size).inflate(GlowingText._reach),
      Paint()..color = const Color(0xFFFFFFFF).withValues(alpha: _opacity),
    );
    painter
      ..paint(canvas, Offset.zero)
      ..dispose();
    canvas.restore();
  }

  @override
  bool shouldRepaint(_GlowPainter oldDelegate) =>
      oldDelegate.text != text ||
      oldDelegate.style != style ||
      oldDelegate.scaler != scaler ||
      oldDelegate.direction != direction;
}

/// How large a main button and its text are.
typedef _Fit = ({Size size, double fontSize});

/// The one button of a screen that the player should see first, in the shape
/// of the world.
///
/// It grows with its text: first wider, then with two lines. Only a text that
/// still has no room gets smaller, down to 16 dp. The extra strokes of the
/// shape are part of its size.
class MainButton extends StatelessWidget {
  const MainButton({
    required this.label,
    required this.onPressed,
    this.fontSize = 30,
    super.key,
  });

  final String label;

  /// The button looks and is off if this is null.
  final VoidCallback? onPressed;
  final double fontSize;

  static const _least = Size(200, 80);
  static const _round = 136.0;
  static const _highest = 150.0;
  static const _leastFont = 16.0;

  /// How high the capitals of the font are.
  static const _capital = 0.72;

  static _Fit _fit(
    ButtonShape shape,
    double most,
    double wanted,
    Size Function(double fontSize, double room) measure,
  ) {
    final height = shape.isRound ? _round : _least.height;
    final least = shape.isRound ? _round : _least.width;
    for (var font = wanted; ; font = math.max(_leastFont, font - 1)) {
      final line = measure(font, double.infinity);
      final high = math.max(height, _capital * font / ButtonShape.textHeight);
      final wide = math.max(least, shape.widthFor(line.width, high));
      if (wide <= most) return (size: Size(wide, high), fontSize: font);

      // On two lines, as wide as there is room.
      final widest = Size(most, high);
      final text = measure(font, shape.roomForText(widest));
      final lines = text.height / line.height;
      final both = math.max(
        height,
        (_capital + 1.1 * (lines - 1)) * font / ButtonShape.textHeight,
      );
      final smallest = font <= _leastFont;
      if (smallest || lines <= 2.1 && both <= _highest) {
        return (size: Size(most, math.min(both, _highest)), fontSize: font);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final look = LookScope.of(context);
    final shape = look.button;
    final direction = Directionality.of(context);
    final scaled = MediaQuery.textScalerOf(context).scale(fontSize);
    final style = _capitals(context, 1);
    TextStyle styleOf(double size) =>
        style.copyWith(fontSize: size, letterSpacing: size * 0.06);
    final text = label.toUpperCase();

    Size measure(double fontSize, double room) {
      final painter = TextPainter(
        text: TextSpan(text: text, style: styleOf(fontSize)),
        textDirection: direction,
        textAlign: TextAlign.center,
      )..layout();
      // A word is never broken, so it needs its whole width.
      final enough = painter.width <= room || painter.minIntrinsicWidth <= room;
      if (!enough) {
        painter.dispose();
        return Size.infinite;
      }
      painter.layout(maxWidth: room);
      final size = painter.size;
      painter.dispose();
      return size;
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        // The strokes beside the outline need room too.
        final beside = shape.overhangOn(
          Size(_least.width, shape.isRound ? _round : _least.height),
        );
        final most = constraints.maxWidth - beside.horizontal;
        final (:size, fontSize: font) = _fit(shape, most, scaled, measure);
        final reach = shape.overhangOn(size);
        // The same above and below, so that the button is in the middle.
        final overhang = EdgeInsets.fromLTRB(
          reach.left,
          math.max(reach.top, reach.bottom),
          reach.right,
          math.max(reach.top, reach.bottom),
        );
        return Padding(
          padding: overhang,
          // For the context right above the button.
          child: Builder(
            builder: (context) => FilledButton(
              onPressed: MenuSounds.tap(context, onPressed),
              style: ButtonStyle(
                // No click of Android beside our own sounds.
                enableFeedback: false,
                fixedSize: WidgetStatePropertyAll(size),
                minimumSize: const WidgetStatePropertyAll(Size.zero),
                maximumSize: const WidgetStatePropertyAll(Size.infinite),
                padding: const WidgetStatePropertyAll(EdgeInsets.zero),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                shape: const WidgetStatePropertyAll(RoundedRectangleBorder()),
                elevation: const WidgetStatePropertyAll(0),
                backgroundColor: const WidgetStatePropertyAll(
                  Colors.transparent,
                ),
                overlayColor: const WidgetStatePropertyAll(Colors.transparent),
                splashFactory: NoSplash.splashFactory,
                // The fill changes at once, so the label must too.
                animationDuration: Duration.zero,
                foregroundColor: WidgetStatePropertyAll(look.text),
                // The painted line shows the state.
                backgroundBuilder: (context, states, child) => Stack(
                  fit: StackFit.expand,
                  clipBehavior: Clip.none,
                  children: [
                    PreparedPicture(
                      painter: mainButtonPainter(look, states),
                      bleed: math.max(
                        LinePainter.glowReach,
                        [
                              overhang.left,
                              overhang.top,
                              overhang.right,
                              overhang.bottom,
                            ].reduce(math.max) +
                            8,
                      ),
                    ),
                    child!,
                  ],
                ),
              ),
              child: SizedBox(
                width: shape.roomForText(size),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: shape.roomForText(size) + 0.5,
                    ),
                    child: Text(
                      text,
                      semanticsLabel: label,
                      textAlign: TextAlign.center,
                      textScaler: TextScaler.noScaling,
                      style: styleOf(font),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Dimmer and without glow while it is off, and lit from inside while a finger
/// is on it.
@visibleForTesting
LinePainter mainButtonPainter(ScreenLook look, Set<WidgetState> states) {
  final off = states.contains(WidgetState.disabled);
  final pressed = states.contains(WidgetState.pressed);
  return LinePainter(
    shape: look.button.outlineOn,
    strokes: look.button.strokesOn,
    fill: pressed ? _pressed(look) : look.screenFill,
    line: off ? look.quietLine : look.line,
    width: off ? 1.5 : 2.5,
    glow: off ? 0 : 1,
    strokeColor: off ? look.secondLine.withValues(alpha: 0.5) : look.secondLine,
  );
}

Color _pressed(ScreenLook look) =>
    Color.lerp(look.fill, look.line, 0.22)!.withValues(alpha: 0.92);

/// Any other button: a pill with a thin line.
class QuietButton extends StatelessWidget {
  const QuietButton({
    required this.label,
    required this.onPressed,
    this.height = 48,
    this.fontSize = 16,
    this.strong = false,
    super.key,
  });

  final String label;
  final VoidCallback? onPressed;
  final double height;
  final double fontSize;

  /// Whether it is the first choice in a dialog, which has no room for a
  /// [MainButton].
  final bool strong;

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: MenuSounds.tap(context, onPressed),
    style: _quietStyle(
      context,
      size: Size(120, height),
      line: strong ? LookScope.of(context).line : null,
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: TitleText(label, size: fontSize),
      ),
    ),
  );
}

/// A round button with an arrow that points back. Silent: the page that
/// closes has the sound.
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
  Widget build(BuildContext context) => RoundButton(
    label: label,
    onPressed: onPressed,
    child: const Arrow(back: true),
  );
}

/// A round button with a drawing instead of a word. Silent, because those
/// of a run have no menu sound.
class RoundButton extends StatelessWidget {
  const RoundButton({
    required this.label,
    required this.onPressed,
    required this.child,
    this.size = 48,
    this.glowing = false,
    super.key,
  });

  /// Only read aloud.
  final String label;

  /// The button is off if this is null.
  final VoidCallback? onPressed;
  final Widget child;
  final double size;

  /// Whether it has the bright line of a main button.
  final bool glowing;

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: MenuSounds.silent(context, onPressed),
    // Or the glow would be cut off.
    clipBehavior: Clip.none,
    style: _quietStyle(
      context,
      size: Size.square(size),
      glowing: glowing,
    ).copyWith(fixedSize: WidgetStatePropertyAll(Size.square(size))),
    child: Semantics(
      label: label,
      child: ExcludeSemantics(child: child),
    ),
  );
}

ButtonStyle _quietStyle(
  BuildContext context, {
  required Size size,
  Color? line,
  bool glowing = false,
}) {
  final look = LookScope.of(context);
  return ButtonStyle(
    // No click of Android, least of all in a run.
    enableFeedback: false,
    minimumSize: WidgetStatePropertyAll(size),
    padding: const WidgetStatePropertyAll(EdgeInsets.zero),
    tapTargetSize: MaterialTapTargetSize.padded,
    shape: const WidgetStatePropertyAll(StadiumBorder()),
    elevation: const WidgetStatePropertyAll(0),
    backgroundColor: const WidgetStatePropertyAll(Colors.transparent),
    overlayColor: const WidgetStatePropertyAll(Colors.transparent),
    splashFactory: NoSplash.splashFactory,
    animationDuration: Duration.zero,
    foregroundColor: WidgetStatePropertyAll(look.text),
    backgroundBuilder: (context, states, child) {
      final painter = LinePainter(
        shape: _pill,
        fill: states.contains(WidgetState.pressed)
            ? _pressed(look)
            : look.screenFill,
        line: glowing ? look.line : line ?? look.quietLine,
        width: glowing ? 2.5 : 1.5,
        glow: glowing ? 1 : 0,
      );
      if (!glowing) return CustomPaint(painter: painter, child: child);
      return Stack(
        fit: StackFit.expand,
        clipBehavior: Clip.none,
        children: [
          PreparedPicture(painter: painter, bleed: LinePainter.glowReach),
          child!,
        ],
      );
    },
  );
}

/// A small arrow head that points on, or [back].
class Arrow extends StatelessWidget {
  const Arrow({this.back = false, super.key});

  final bool back;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: const Size(9, 16),
    painter: _ArrowPainter(LookScope.of(context).text, back: back),
  );
}

class _ArrowPainter extends CustomPainter {
  const _ArrowPainter(this.color, {required this.back});

  final Color color;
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
        ..strokeWidth = 2.5
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = color,
    );
  }

  @override
  bool shouldRepaint(_ArrowPainter oldDelegate) =>
      oldDelegate.back != back || oldDelegate.color != color;
}

/// The ball of [paintBall] as a widget.
class DrawnBall extends StatelessWidget {
  const DrawnBall({required this.size, super.key});

  final double size;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.square(size),
    painter: _BallPainter(LookScope.of(context)),
  );
}

class _BallPainter extends CustomPainter {
  const _BallPainter(this.look);

  final ScreenLook look;

  @override
  void paint(Canvas canvas, Size size) =>
      paintBall(canvas, size.center(Offset.zero), size.shortestSide / 2, look);

  @override
  bool shouldRepaint(_BallPainter oldDelegate) => oldDelegate.look != look;
}

/// Draws a ball of polished metal that mirrors the world: its light above, a
/// dark band across the middle, and its second light from below.
void paintBall(Canvas canvas, Offset center, double radius, ScreenLook look) {
  final rect = Rect.fromCircle(center: center, radius: radius);
  const white = Color(0xFFFFFFFF);
  Color tint(double share) => Color.lerp(white, look.light, share)!;
  final dark = Color.lerp(look.fill, const Color(0xFF000000), 0.4)!;
  // The horizon bends down over the ball.
  final sky = Path.combine(
    PathOperation.intersect,
    Path()..addOval(rect),
    Path()..addOval(
      Rect.fromCenter(
        center: center + Offset(-radius * 0.12, -radius * 0.98),
        width: radius * 3.6,
        height: radius * 2.3,
      ),
    ),
  );
  canvas
    ..drawCircle(
      center,
      radius,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [dark, dark, tint(0.75), tint(0.35)],
          stops: const [0, 0.6, 0.78, 1],
        ).createShader(rect),
    )
    ..drawPath(
      sky,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [tint(0.8), tint(0.25), white],
          stops: const [0, 0.35, 0.56],
        ).createShader(rect),
    )
    // Darker towards the outline, which makes it round.
    ..drawCircle(
      center,
      radius,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.15, -0.2),
          radius: 0.62,
          colors: [
            look.fill.withValues(alpha: 0),
            look.fill.withValues(alpha: 0),
            look.fill.withValues(alpha: 0.6),
          ],
          stops: const [0, 0.7, 1],
        ).createShader(rect),
    );
  final sun = Rect.fromCircle(
    center: center + Offset(-radius * 0.36, -radius * 0.5),
    radius: radius * 0.3,
  );
  canvas.drawOval(
    sun,
    Paint()
      ..shader = const RadialGradient(
        colors: [white, Color(0xE6FFFFFF), Color(0x00FFFFFF)],
        stops: [0, 0.4, 1],
      ).createShader(sun),
  );
}
