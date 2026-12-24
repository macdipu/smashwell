import 'dart:math' as math;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/scheduler.dart' show Ticker;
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
    this.moving = false,
    super.key,
  });

  /// Whether the well slides past.
  final bool moving;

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
          if (moving) const MovingShaft() else const StillShaft(),
          RepaintBoundary(
            child: CustomPaint(painter: PanePainter(broken: broken)),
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

/// The well from above, drawn once.
class StillShaft extends StatelessWidget {
  const StillShaft({super.key});

  @override
  Widget build(BuildContext context) => const RepaintBoundary(
    child: CustomPaint(size: Size.infinite, painter: ShaftPainter()),
  );
}

/// The well from above, slowly sinking and turning. Slower with reduced
/// motion.
class MovingShaft extends StatefulWidget {
  const MovingShaft({super.key});

  /// Courses of blocks per second.
  static const speed = 0.22;
  static const reducedSpeed = 0.05;

  @override
  State<MovingShaft> createState() => _MovingShaftState();
}

class _MovingShaftState extends State<MovingShaft>
    with SingleTickerProviderStateMixin {
  /// A longer frame, such as while the first run is prepared behind this
  /// screen, holds the picture instead of making it jump.
  static const _longestFrame = 0.05;

  final ValueNotifier<double> _travel = ValueNotifier(0);
  late final Ticker _ticker;
  Duration _last = Duration.zero;
  double _speed = 0;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_onFrame)..start();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _speed = MediaQuery.disableAnimationsOf(context)
        ? MovingShaft.reducedSpeed
        : MovingShaft.speed;
  }

  void _onFrame(Duration time) {
    final seconds =
        (time - _last).inMicroseconds / Duration.microsecondsPerSecond;
    _last = time;
    _travel.value += math.min(seconds, _longestFrame) * _speed;
  }

  @override
  void dispose() {
    _ticker.dispose();
    _travel.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: CustomPaint(
      size: Size.infinite,
      painter: ShaftPainter(travel: _travel),
    ),
  );
}

/// Small differences between blocks and between cracks. Fixed, so that the
/// picture is always the same.
const List<double> _uneven = [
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

double _vary(int i) => _uneven[i % _uneven.length];

/// A shaft of smooth blocks that fades into the deep.
class ShaftPainter extends CustomPainter {
  const ShaftPainter({this.travel}) : super(repaint: travel);

  /// How many courses the viewer has sunk. 0 if this is null.
  final ValueListenable<double>? travel;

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

  /// How far the well turns while one course goes past, in radians.
  static const _turnPerCourse = 0.09;

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..clipRect(Offset.zero & size)
      ..drawColor(ScreenColors.deep, BlendMode.src)
      ..translate(size.width / 2, size.height / 2);
    _paintShaft(canvas, size.bottomRight(Offset.zero).distance / 2);
  }

  void _paintShaft(Canvas canvas, double reach) {
    final nearest = reach * 1.12;
    double radius(num course) => nearest / (1 + course * _step);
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
    final travelled = travel?.value ?? 0;
    final first = travelled.floor();
    canvas.rotate(travelled * _turnPerCourse);
    for (var course = first; course < first + _courses; course++) {
      // The nearest course may be partly behind the viewer.
      final away = course - travelled;
      final outer = radius(away);
      final inner = radius(away + 1);
      final light = _light(math.max<double>(0, away));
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
      // One path per shade, because this may be drawn in every frame.
      final paths = [for (final _ in shades) Path()];
      for (var block = 0; block < _blocks; block++) {
        final from = (block + (course.isEven ? 0 : 0.5)) * turn;
        _addSector(
          paths[(_vary(course * 7 + block * 3) * 2.99).floor()],
          outer - gap - round / 2,
          inner + gap + round / 2,
          from,
          from + turn,
          gap + round / 2,
        );
      }
      for (final (shade, path) in paths.indexed) {
        final paint = Paint()..shader = shades[shade];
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
  static double _light(num course) => math.exp(-course * 0.36);

  static void _addSector(
    Path path,
    double outer,
    double inner,
    double from,
    double to,
    double inset,
  ) {
    final o = inset / outer;
    final i = inset / inner;
    path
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

  @override
  bool shouldRepaint(ShaftPainter oldDelegate) => oldDelegate.travel != travel;
}

/// One pane of glass in the middle of the well. It never moves.
class PanePainter extends CustomPainter {
  const PanePainter({required this.broken});

  /// If not, a ball is just hitting it.
  final bool broken;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.translate(size.width / 2, size.height / 2);
    _paintPane(canvas, WellScreen._paneRadius(size));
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
    final rim = Rect.fromCircle(center: Offset.zero, radius: radius);
    // The sky, mirrored in slanted bands with one sharp side.
    final reflection = Paint()
      ..shader = const LinearGradient(
        begin: Alignment(-0.9, -0.7),
        end: Alignment(0.9, 0.7),
        colors: [
          Color(0x00E6F7FF),
          Color(0x3DE6F7FF),
          Color(0x00E6F7FF),
          Color(0x00E6F7FF),
          Color(0x2EE6F7FF),
          Color(0x00E6F7FF),
        ],
        stops: [0.08, 0.34, 0.34, 0.56, 0.72, 0.72],
      ).createShader(rim);

    for (var i = 0; i < cracks; i++) {
      final next = (i + 1) % cracks;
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
        ..drawPath(piece, reflection)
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
  bool shouldRepaint(PanePainter oldDelegate) => oldDelegate.broken != broken;
}
