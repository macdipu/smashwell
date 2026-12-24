import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/scheduler.dart' show Ticker;
import 'package:material_ui/material_ui.dart';
import 'package:smashwell/app/screens/clouds.dart';
import 'package:smashwell/app/screens/landmarks.dart';
import 'package:smashwell/app/screens/prepared_picture.dart';
import 'package:smashwell/app/screens/screen_look.dart';
import 'package:smashwell/app/screens/screen_style.dart';

/// The world behind a screen: its picture of Home, or a drawing made in code
/// if it has none.
class WorldBackdrop extends StatefulWidget {
  const WorldBackdrop({
    this.moving = false,
    this.ball = false,
    this.veil = 0,
    super.key,
  });

  /// Whether the picture moves slowly, with points of light above it. With
  /// reduced motion both stand still.
  final bool moving;

  /// Whether the ball floats in front of the landmark.
  final bool ball;

  /// How much the colour of the haze covers, for a screen to read on.
  final double veil;

  /// The veil behind Settings, its pages and Game over.
  static const pageVeil = 0.7;

  /// How far the picture moves to each side, and how long that takes.
  static const reach = 7.0;
  static const period = 24.0;

  @override
  State<WorldBackdrop> createState() => WorldBackdropState();
}

@visibleForTesting
class WorldBackdropState extends State<WorldBackdrop>
    with SingleTickerProviderStateMixin {
  /// A longer frame, such as while the first run is prepared behind this
  /// screen, holds the picture instead of making it jump.
  static const _longestFrame = 0.05;

  /// Seconds that the picture has moved.
  final ValueNotifier<double> time = ValueNotifier(0);
  late final Ticker _ticker;
  Duration _last = Duration.zero;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_onFrame);
  }

  void _startOrStop() {
    final on = widget.moving && !MediaQuery.disableAnimationsOf(context);
    if (on == _ticker.isActive) return;
    if (on) {
      _last = Duration.zero;
      _ticker.start();
    } else {
      _ticker.stop();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _startOrStop();
  }

  @override
  void didUpdateWidget(WorldBackdrop oldWidget) {
    super.didUpdateWidget(oldWidget);
    _startOrStop();
  }

  void _onFrame(Duration now) {
    final seconds =
        (now - _last).inMicroseconds / Duration.microsecondsPerSecond;
    _last = now;
    time.value += math.min(seconds, _longestFrame);
  }

  @override
  void dispose() {
    _ticker.dispose();
    time.dispose();
    super.dispose();
  }

  /// Moves [child] with the picture, times [far].
  Widget _drifting(double far, Widget child) => AnimatedBuilder(
    animation: time,
    builder: (context, child) {
      final turn = time.value / WorldBackdrop.period * 2 * math.pi;
      return Transform.translate(
        offset:
            Offset(math.sin(turn), math.sin(turn * 2) * 0.4) *
            WorldBackdrop.reach *
            far,
        child: child,
      );
    },
    child: RepaintBoundary(child: child),
  );

  @override
  Widget build(BuildContext context) {
    final look = LookScope.of(context);
    final picture = look.homePicture;
    final drawing = PreparedPicture(painter: SketchPainter(look));
    return ExcludeSemantics(
      // What moves here must not paint the rest of the screen again.
      child: RepaintBoundary(
        child: ClipRect(
          child: ColoredBox(
            color: look.haze,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final size = constraints.biggest;
                final ball = math.min(size.width * 0.17, size.height * 0.1);
                return Stack(
                  fit: StackFit.expand,
                  children: [
                    // Larger than the screen, so that no edge comes into view.
                    Positioned.fill(
                      left: -WorldBackdrop.reach,
                      top: -WorldBackdrop.reach,
                      right: -WorldBackdrop.reach,
                      bottom: -WorldBackdrop.reach,
                      child: _drifting(
                        1,
                        picture == null
                            ? drawing
                            : Image(
                                image: picture,
                                fit: BoxFit.cover,
                                gaplessPlayback: true,
                                errorBuilder: (_, _, _) => drawing,
                              ),
                      ),
                    ),
                    if (widget.moving)
                      RepaintBoundary(
                        child: CustomPaint(painter: _PointsPainter(look, time)),
                      ),
                    if (widget.ball)
                      Positioned(
                        left: size.width * 0.8 - ball / 2,
                        top: size.height * 0.58 - ball / 2,
                        child: _drifting(
                          -1.6,
                          SizedBox.square(
                            dimension: ball,
                            child: PreparedPicture(
                              painter: _FloatingBallPainter(look),
                              bleed: 12,
                            ),
                          ),
                        ),
                      ),
                    if (widget.veil > 0)
                      ColoredBox(
                        color: look.haze.withValues(alpha: widget.veil),
                      ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _FloatingBallPainter extends CustomPainter {
  const _FloatingBallPainter(this.look);

  final ScreenLook look;

  @override
  void paint(Canvas canvas, Size size) {
    final middle = size.center(Offset.zero);
    canvas.drawCircle(
      middle,
      size.width / 2 + 2,
      Paint()
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5)
        ..color = look.light.withValues(alpha: 0.35),
    );
    paintBall(canvas, middle, size.width / 2, look);
  }

  @override
  bool shouldRepaint(_FloatingBallPainter oldDelegate) =>
      oldDelegate.look != look;
}

/// A few points of light that rise slowly and swing a little.
class _PointsPainter extends CustomPainter {
  const _PointsPainter(this.look, this.time) : super(repaint: time);

  final ScreenLook look;
  final ValueNotifier<double> time;

  static const _count = 16;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint();
    for (var i = 0; i < _count; i++) {
      // Spread evenly, without a random generator.
      final across = (i * 0.618 + 0.1) % 1;
      final start = (i * 0.382 + 0.05) % 1;
      final up = (start + time.value * (0.006 + 0.002 * (i % 3))) % 1;
      final place = Offset(
        size.width * across + 6 * math.sin(time.value * 0.5 + i),
        size.height * (0.9 - 0.62 * up),
      );
      // They come and go at the ends of their way.
      final shown = math.min(1, 6 * math.min(up, 1 - up));
      final color = i.isEven ? look.second : look.light;
      final radius = 1.0 + 0.45 * (i % 3);
      canvas
        ..drawCircle(
          place,
          radius * 3,
          paint..color = color.withValues(alpha: 0.16 * shown),
        )
        ..drawCircle(
          place,
          radius,
          paint..color = color.withValues(alpha: 0.9 * shown),
        );
    }
  }

  @override
  bool shouldRepaint(_PointsPainter oldDelegate) =>
      oldDelegate.look != look || oldDelegate.time != time;
}

/// The open place of a world in flat shapes: sky, ground, and the first
/// landmark, near and further away. It is painted once into a picture.
///
/// It is dark where the name and the buttons of Home lie.
class SketchPainter extends CustomPainter {
  const SketchPainter(this.look);

  final ScreenLook look;

  /// Where the ground begins, as a share of the height.
  static const _horizon = 0.6;

  @override
  void paint(Canvas canvas, Size size) {
    final landmark = Landmark.of(look.world);
    final all = Offset.zero & size;
    final horizon = size.height * _horizon;
    _paintSky(canvas, size, horizon);
    // Far ones first.
    final unit = math.min(size.height * 0.45, size.width * 0.88) / 100;
    for (final (x, y, scale, far) in const [
      (0.14, 0.02, 0.3, 0.8),
      (0.93, 0.03, 0.34, 0.76),
      (0.69, 0.015, 0.24, 0.84),
    ]) {
      _paintLandmark(
        canvas,
        landmark,
        Offset(size.width * x, horizon + size.height * y),
        unit * scale,
        far,
      );
    }
    _paintGround(canvas, size, horizon, landmark.ground);
    for (final (x, y, scale, far) in const [
      (1.04, 0.13, 0.62, 0.42),
      (-0.03, 0.1, 0.5, 0.52),
    ]) {
      _paintLandmark(
        canvas,
        landmark,
        Offset(size.width * x, horizon + size.height * y),
        unit * scale,
        far,
      );
    }
    _paintLandmark(
      canvas,
      landmark,
      Offset(size.width * 0.46, horizon + size.height * 0.105),
      unit,
      0,
    );
    // Dark below, so that the buttons stand out.
    canvas.drawRect(
      all,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(0, size.height * 0.6),
          Offset(0, size.height),
          [look.fill.withValues(alpha: 0), look.fill.withValues(alpha: 0.72)],
        ),
    );
  }

  void _paintSky(Canvas canvas, Size size, double horizon) {
    final all = Offset.zero & size;
    canvas.drawRect(
      all,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset.zero,
          Offset(0, horizon),
          [look.fill, look.haze, Color.lerp(look.haze, look.light, 0.24)!],
          const [0, 0.45, 1],
        ),
    );
    // Small stars, more of them above.
    final star = Paint();
    for (var i = 0; i < 46; i++) {
      final high = (i * 0.7549 + 0.2) % 1;
      star.color = Color.lerp(
        look.second,
        const Color(0xFFFFFFFF),
        0.4,
      )!.withValues(alpha: 0.12 + 0.3 * ((i * 0.37) % 1));
      canvas.drawCircle(
        Offset(size.width * ((i * 0.5698 + 0.35) % 1), horizon * high * high),
        0.5 + 0.7 * ((i * 0.31) % 1),
        star,
      );
    }
    if (look.world == 20) _paintVeils(canvas, size, horizon);
    // The light of the landmark on the air around it.
    final middle = Offset(size.width * 0.46, size.height * 0.45);
    canvas.drawRect(
      all,
      Paint()
        ..shader = ui.Gradient.radial(
          middle,
          size.height * 0.28,
          [
            look.light.withValues(alpha: 0.3),
            look.light.withValues(alpha: 0.11),
            look.light.withValues(alpha: 0),
          ],
          const [0, 0.5, 1],
        ),
    );
  }

  /// Northern lights.
  void _paintVeils(Canvas canvas, Size size, double horizon) {
    for (final (top, high, color, opacity) in [
      (0.25, 0.13, look.light, 0.36),
      (0.34, 0.12, look.second, 0.24),
      (0.4, 0.14, look.light, 0.3),
    ]) {
      final upper = Path();
      for (var i = 0; i <= 40; i++) {
        final x = i / 40;
        final y = top + 0.035 * math.sin(x * 6 + top * 30);
        final place = Offset(size.width * x, size.height * y);
        i == 0
            ? upper.moveTo(place.dx, place.dy)
            : upper.lineTo(place.dx, place.dy);
      }
      final low = size.height * high;
      canvas.drawPath(
        Path.from(upper)
          ..lineTo(size.width, size.height * top + low)
          ..lineTo(0, size.height * top + low)
          ..close(),
        Paint()
          ..shader = ui.Gradient.linear(
            Offset(0, size.height * (top - 0.035)),
            Offset(0, size.height * top + low),
            [color.withValues(alpha: opacity), color.withValues(alpha: 0)],
          ),
      );
    }
  }

  void _paintGround(Canvas canvas, Size size, double horizon, Ground kind) {
    final area = Rect.fromLTRB(0, horizon, size.width, size.height);
    canvas
      ..save()
      ..clipRect(area)
      ..drawRect(
        area,
        Paint()
          ..shader = ui.Gradient.linear(
            area.topCenter,
            area.bottomCenter,
            [
              Color.lerp(look.ground2, look.light, 0.16)!,
              look.ground2,
              look.ground,
            ],
            const [0, 0.3, 1],
          ),
      );
    final wide = area.width;
    final high = area.height;

    /// A place on the ground: [x] from -1 to 1, and [near] from 0 at the
    /// horizon to 1 at the lower edge of the picture.
    Offset on(double x, double near) => Offset(
      wide / 2 + x * wide * (0.35 + 1.1 * near),
      horizon + high * near,
    );

    final lines = Path();
    void draw(List<Offset> points, {bool close = false}) =>
        lines.addPolygon(points, close);
    // How far down each row of a pattern is. They are closer further away.
    List<double> rows(int count) => [
      for (var i = 1; i <= count; i++) math.pow(i / count, 1.8).toDouble(),
    ];
    switch (kind) {
      case Ground.clouds:
        paintCloudBanks(canvas, look, area);
      case Ground.river:
        final left = <Offset>[];
        final right = <Offset>[];
        for (var i = 0; i <= 30; i++) {
          final near = i / 30;
          final x = 0.3 * math.sin(3.2 * near + 0.4) + 0.12;
          final half = 0.03 + 0.13 * near;
          left.add(on(x - half, near));
          right.add(on(x + half, near));
        }
        canvas.drawPath(
          Path()..addPolygon([...left, ...right.reversed], true),
          Paint()
            ..shader = ui.Gradient.linear(area.topCenter, area.bottomCenter, [
              look.light.withValues(alpha: 0.34),
              look.light.withValues(alpha: 0.12),
            ]),
        );
      case Ground.waves:
        for (final near in rows(9)) {
          draw([
            for (var i = 0; i <= 40; i++)
              on(
                i / 20 - 1,
                near +
                    (0.012 + 0.03 * near) *
                        math.sin(i * 0.5 + near * 21) *
                        math.cos(i * 0.17 + near * 9),
              ),
          ]);
        }
      case Ground.cracks:
        final depths = [0.0, ...rows(6)];
        // The corners of plates, a little out of line.
        Offset corner(int row, int column) => on(
          (column -
                  3 +
                  (row.isEven ? 0.5 : 0) +
                  0.3 * math.sin(row * 5.0 + column * 3)) /
              3,
          (depths[row] + 0.05 * depths[row] * math.sin(column * 7.0 + row))
              .clamp(0, 1.1),
        );
        for (var row = 0; row < depths.length; row++) {
          draw([for (var i = -1; i <= 8; i++) corner(row, i)]);
          if (row == 0) continue;
          for (var i = -1; i <= 8; i++) {
            draw([corner(row - 1, i), corner(row, i)]);
          }
        }
      case Ground.rings:
        for (var i = 1; i <= 7; i++) {
          lines.addOval(
            Rect.fromCenter(
              center: Offset(wide * 0.46, horizon + high * 0.27),
              width: wide * 0.36 * i,
              height: high * 0.13 * i,
            ),
          );
        }
      case Ground.rays:
        final from = Offset(wide * 0.46, horizon - high * 0.05);
        for (var i = 1; i < 16; i++) {
          final way = Offset.fromDirection(math.pi * i / 16);
          draw([from + way * high * 0.2, from + way * high * 2]);
        }
      case Ground.boards:
        for (final near in rows(8)) {
          draw([on(-2, near), on(2, near)]);
        }
        for (var i = -8; i <= 8; i++) {
          draw([on(i / 4, 0), on(i / 4, 1)]);
        }
      case Ground.dots:
        for (var i = 0; i < 70; i++) {
          final near = math.pow((i * 0.618) % 1, 1.6).toDouble();
          lines.addOval(
            Rect.fromCenter(
              center: on(((i * 0.7549) % 1) * 2.4 - 1.2, near),
              width: 2 + 7 * near,
              height: 1.4 + 4 * near,
            ),
          );
        }
    }
    final stroke = Paint()
      ..style = kind == Ground.dots ? PaintingStyle.fill : PaintingStyle.stroke
      ..strokeWidth = 5
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4);
    // Bright near the landmark, and calm behind the buttons.
    Shader fading(double opacity) =>
        ui.Gradient.linear(area.topCenter, area.bottomCenter, [
          look.light.withValues(alpha: opacity),
          look.light.withValues(alpha: opacity * 0.3),
        ]);
    canvas
      ..drawPath(lines, stroke..shader = fading(0.3))
      ..drawPath(
        lines,
        stroke
          ..maskFilter = null
          ..strokeWidth = 1.3
          ..shader = fading(0.6),
      )
      ..restore();
  }

  /// [far] is how much the haze hides, from 0 to 1.
  void _paintLandmark(
    Canvas canvas,
    Landmark landmark,
    Offset base,
    double unit,
    double far,
  ) {
    if (landmark.ground == Ground.clouds) {
      canvas
        ..save()
        ..translate(base.dx, base.dy)
        ..scale(unit);
      paintCloudTower(canvas, look, far);
      canvas.restore();
      return;
    }
    const box = Rect.fromLTRB(-50, -100, 50, 0);
    final air = Color.lerp(look.haze, look.light, 0.16)!;
    Color seen(Color color) => Color.lerp(color, air, far)!;
    final top = Color.lerp(look.ground2, look.light, 0.2)!;
    final low = Color.lerp(look.ground, look.fill, 0.45)!;
    final near = 1 - far;
    canvas
      ..save()
      ..translate(base.dx, base.dy)
      ..scale(unit)
      // Its light on the ground.
      ..drawOval(
        const Rect.fromLTRB(-46, -5, 46, 7),
        Paint()
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5)
          ..color = look.light.withValues(alpha: 0.2 * near),
      )
      ..drawPath(
        landmark.body,
        Paint()
          ..shader = ui.Gradient.linear(
            box.topCenter,
            box.bottomCenter,
            [seen(top), seen(Color.lerp(top, low, 0.7)!), seen(low)],
            const [0, 0.55, 1],
          ),
      )
      // Light from above on one side makes the shape round.
      ..drawPath(
        landmark.body,
        Paint()
          ..shader = ui.Gradient.linear(
            box.centerLeft,
            box.centerRight,
            [
              look.light.withValues(alpha: 0.16 * near),
              look.light.withValues(alpha: 0),
              look.fill.withValues(alpha: 0.35 * near),
            ],
            const [0, 0.45, 1],
          ),
      )
      ..drawPath(
        landmark.glow,
        Paint()
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6)
          ..color = look.light.withValues(alpha: 0.5 * near),
      );
    if (!landmark.isSoft) {
      canvas.drawPath(
        landmark.glow,
        Paint()
          ..shader = ui.Gradient.radial(
            landmark.glow.getBounds().center,
            math.max(1, landmark.glow.getBounds().longestSide * 0.6),
            [
              seen(Color.lerp(look.light, const Color(0xFFFFFFFF), 0.25)!),
              seen(Color.lerp(look.light, look.ground2, 0.45)!),
            ],
          ),
      );
    }
    for (final (path, dots, color) in [
      (landmark.lines, landmark.dots, look.light),
      (landmark.second, landmark.secondDots, look.second),
    ]) {
      final stroke = Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;
      canvas
        ..drawPath(
          path,
          stroke
            ..strokeWidth = 3
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.4)
            ..color = color.withValues(alpha: 0.6 * near),
        )
        ..drawPath(
          path,
          stroke
            ..strokeWidth = 0.75
            ..maskFilter = null
            ..color = seen(Color.lerp(color, const Color(0xFFFFFFFF), 0.25)!),
        )
        ..drawPath(
          dots,
          Paint()..color = seen(Color.lerp(color, look.ground2, 0.2)!),
        );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(SketchPainter oldDelegate) => oldDelegate.look != look;
}
