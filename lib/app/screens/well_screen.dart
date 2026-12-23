import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:smashwell/app/screens/screen_style.dart';

/// The layout of a screen without the game: [title] at the top, [button] at
/// the bottom and [middle] in the centre of a well seen from above.
class WellScreen extends StatelessWidget {
  const WellScreen({
    required this.broken,
    required this.title,
    required this.button,
    this.middle,
    super.key,
  });

  /// Whether the pane in the well is broken through. If not, a ball is just
  /// hitting it.
  final bool broken;
  final Widget title;
  final Widget button;

  /// Is made smaller if it does not fit in the hole of the broken pane.
  final Widget? middle;

  static double _paneRadius(Size size) =>
      math.min(size.width * 0.4, size.height * 0.23);

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final hole = _paneRadius(constraints.biggest) * 1.5;
      return Stack(
        fit: StackFit.expand,
        children: [
          RepaintBoundary(
            child: CustomPaint(painter: WellPainter(broken: broken)),
          ),
          if (middle != null)
            Center(
              child: SizedBox(
                width: hole,
                height: hole / 2,
                child: FittedBox(fit: BoxFit.scaleDown, child: middle),
              ),
            ),
          SafeArea(
            minimum: const EdgeInsets.all(24),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Flexible(
                      child: Padding(
                        padding: const EdgeInsets.only(top: 16),
                        child: title,
                      ),
                    ),
                    SizedBox(width: double.infinity, child: button),
                  ],
                ),
              ),
            ),
          ),
        ],
      );
    },
  );
}

/// A shaft of smooth blocks that fades into the deep, with one pane of glass.
/// It never moves, so it is drawn once.
class WellPainter extends CustomPainter {
  const WellPainter({required this.broken});

  final bool broken;

  static const _courses = 11;
  static const _blocks = 10;

  /// How much each course is further away than the one before.
  static const _step = 0.42;

  /// The nearest blocks. Light enough to be calm morning, dark enough for
  /// white text.
  static final Color _near = Color.lerp(
    ScreenColors.dark,
    ScreenColors.main,
    0.14,
  )!;

  /// Small differences between blocks and between cracks. Fixed, so that the
  /// picture is always the same.
  static const List<double> _uneven = [
    0.2,
    0.9,
    0.5,
    0.0,
    0.7,
    0.35,
    1.0,
    0.1,
    0.6,
    0.8,
    0.3,
  ];

  static double _vary(int i) => _uneven[i % _uneven.length];

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..clipRect(Offset.zero & size)
      ..drawColor(ScreenColors.deep, BlendMode.src)
      ..translate(size.width / 2, size.height / 2);
    _paintShaft(canvas, size.bottomRight(Offset.zero).distance / 2);
    _paintPane(canvas, WellScreen._paneRadius(size));
  }

  void _paintShaft(Canvas canvas, double reach) {
    final nearest = reach * 1.12;
    double radius(int course) => nearest / (1 + course * _step);
    // One shade per kind of block. Each fades smoothly from course to course.
    final shades = [
      for (final tone in const [0.8, 0.88, 1.0])
        RadialGradient(
          colors: [
            ScreenColors.deep,
            for (var course = _courses; course >= 0; course--)
              Color.lerp(ScreenColors.deep, _near, tone * _light(course))!,
          ],
          stops: [
            0,
            for (var course = _courses; course >= 0; course--)
              radius(course) / nearest,
          ],
        ).createShader(Rect.fromCircle(center: Offset.zero, radius: nearest)),
    ];
    for (var course = 0; course < _courses; course++) {
      final outer = radius(course);
      final inner = radius(course + 1);
      final light = _light(course);
      // The joints are dark, but not black.
      canvas.drawCircle(
        Offset.zero,
        outer,
        Paint()..color = Color.lerp(ScreenColors.deep, _near, 0.45 * light)!,
      );
      // Room for the joint, and for the line that rounds the corners.
      final gap = outer * 0.006;
      final round = (outer - inner) * 0.2;
      const turn = 2 * math.pi / _blocks;
      for (var block = 0; block < _blocks; block++) {
        final from = (block + (course.isEven ? 0 : 0.5)) * turn;
        final path = _sector(
          outer - gap - round / 2,
          inner + gap + round / 2,
          from,
          from + turn,
          gap + round / 2,
        );
        final paint = Paint()
          ..shader = shades[(_vary(course * 7 + block * 3) * 2.99).floor()];
        canvas
          ..drawPath(path, paint)
          ..drawPath(
            path,
            paint
              ..style = PaintingStyle.stroke
              ..strokeWidth = round
              ..strokeJoin = StrokeJoin.round,
          );
      }
      // The light on the lower edge of the course.
      canvas.drawCircle(
        Offset.zero,
        inner + gap,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(1, gap * 0.6)
          ..color = ScreenColors.main.withValues(alpha: 0.3 * light),
      );
    }
  }

  /// How much daylight reaches a course.
  static double _light(int course) => math.exp(-course * 0.36);

  static Path _sector(
    double outer,
    double inner,
    double from,
    double to,
    double inset,
  ) {
    final o = inset / outer;
    final i = inset / inner;
    return Path()
      ..arcTo(
        Rect.fromCircle(center: Offset.zero, radius: outer),
        from + o,
        to - from - 2 * o,
        true,
      )
      ..arcTo(
        Rect.fromCircle(center: Offset.zero, radius: inner),
        to - i,
        from - to + 2 * i,
        false,
      )
      ..close();
  }

  static Offset _at(double angle, double radius) =>
      Offset.fromDirection(angle, radius);

  void _paintPane(Canvas canvas, double radius) {
    const cracks = 13;
    final angles = [
      for (var i = 0; i < cracks; i++)
        (i + 0.55 * _vary(i)) * 2 * math.pi / cracks,
    ];
    // Where the pieces end inside: at the hole, or around the ball.
    final tips = [
      for (var i = 0; i < cracks; i++)
        _at(
          angles[i],
          radius * (broken ? 0.72 + 0.16 * _vary(i * 5 + 2) : 0.16),
        ),
    ];
    final bends = [
      for (var i = 0; i < cracks; i++)
        _at(
          angles[i] + 0.1 * (_vary(i * 3) - 0.5),
          radius * (broken ? 0.9 : 0.5 + 0.16 * _vary(i * 4)),
        ),
    ];
    final ends = [for (final angle in angles) _at(angle, radius)];
    final edge = Paint()
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round
      ..color = const Color(0xE6FFFFFF);

    for (var i = 0; i < cracks; i++) {
      final next = (i + 1) % cracks;
      final rim = Rect.fromCircle(center: Offset.zero, radius: radius);
      final sweep = (angles[next] - angles[i]) % (2 * math.pi);
      final piece = Path()
        ..moveTo(tips[i].dx, tips[i].dy)
        ..lineTo(bends[i].dx, bends[i].dy)
        ..lineTo(ends[i].dx, ends[i].dy)
        ..arcTo(rim, angles[i], sweep, false)
        ..lineTo(bends[next].dx, bends[next].dy)
        ..lineTo(tips[next].dx, tips[next].dy);
      if (broken) {
        // A notch between two points of glass.
        final notch = _at(angles[i] + sweep / 2, radius * 0.93);
        piece.lineTo(notch.dx, notch.dy);
      }
      piece.close();
      canvas
        ..drawPath(
          piece,
          Paint()
            ..color = ScreenColors.glass.withValues(
              alpha: 0.1 + 0.2 * _vary(i * 4 + 1),
            ),
        )
        ..drawPath(piece, edge..strokeWidth = 0.8 + 0.8 * _vary(i));
      if (!broken && i.isEven) {
        // Some cracks also run across.
        canvas.drawLine(bends[i], bends[next], edge..strokeWidth = 0.9);
      }
    }
    canvas
      ..drawCircle(Offset.zero, radius, edge..strokeWidth = 2.5)
      ..drawCircle(
        Offset.zero,
        radius * 1.035,
        edge
          ..strokeWidth = 1
          ..color = const Color(0x66FFFFFF),
      );
    if (!broken) {
      final ball = radius * 0.3;
      canvas.drawCircle(
        Offset(0, ball * 0.12),
        ball * 1.35,
        Paint()
          ..shader =
              const RadialGradient(
                colors: [
                  Color(0xCC0A1822),
                  Color(0xCC0A1822),
                  Color(0x000A1822),
                ],
                stops: [0, 0.7, 1],
              ).createShader(
                Rect.fromCircle(
                  center: Offset(0, ball * 0.12),
                  radius: ball * 1.35,
                ),
              ),
      );
      paintBall(canvas, Offset.zero, ball);
    }
  }

  @override
  bool shouldRepaint(WellPainter oldDelegate) => oldDelegate.broken != broken;
}
