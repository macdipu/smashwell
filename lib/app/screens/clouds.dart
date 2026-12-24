import 'dart:math' as math;
import 'dart:ui';

import 'package:smashwell/app/screens/screen_look.dart';

/// The soft heaps of one cloud: middle, height above the flat lower side, and
/// radius. Those at the back come first.
typedef _Heaps = List<(double x, double y, double radius)>;

/// The banks of the cloud tower of world 1, the furthest first: how far to the
/// side and how high the lower side is, its half width, and its heaps. The
/// tower stands on 0,0 and is 100 high.
const List<(double x, double y, double half, _Heaps heaps)> _tower = [
  (
    9,
    -62,
    27,
    [(-13, 7, 9), (12, 8, 10), (-1, 15, 13), (-19, 3, 6), (21, 4, 7)],
  ),
  (
    -12,
    -34,
    37,
    [
      (17, 9, 12),
      (-6, 17, 15),
      (-20, 9, 12),
      (5, 7, 11),
      (28, 4, 7),
      (-31, 4, 7),
    ],
  ),
  (
    6,
    -5,
    50,
    [
      (-22, 12, 13),
      (24, 12, 14),
      (2, 16, 16),
      (-37, 6, 9),
      (39, 6, 9),
      (-10, 7, 12),
      (14, 6, 11),
    ],
  ),
];

/// Clouds before sunrise: soft heaps on a flat lower side, which the light
/// below the horizon makes warm. [far] is how much the haze hides, from 0 to 1.
void paintCloudTower(Canvas canvas, ScreenLook look, double far) {
  for (final (x, y, half, heaps) in _tower) {
    canvas
      ..save()
      ..translate(x, y);
    _paintCloud(canvas, look, half, heaps, far);
    canvas.restore();
  }
  // Morning stars.
  final near = 1 - far;
  for (final (x, y, radius) in const [
    (-40.0, -88.0, 0.9),
    (43.0, -92.0, 1.1),
    (-22.0, -98.0, 0.6),
  ]) {
    canvas
      ..drawCircle(
        Offset(x, y),
        radius * 2.4,
        Paint()
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2)
          ..color = look.second.withValues(alpha: 0.6 * near),
      )
      ..drawCircle(
        Offset(x, y),
        radius,
        Paint()..color = look.second.withValues(alpha: 0.9 * near),
      );
  }
}

void _paintCloud(
  Canvas canvas,
  ScreenLook look,
  double half,
  _Heaps given,
  double far,
) {
  // No heap hangs below the flat side.
  final heaps = [
    for (final (x, y, radius) in given) (x, math.max(y, radius - 1), radius),
  ];
  final air = Color.lerp(look.haze, look.light, 0.16)!;
  Color seen(Color color) => Color.lerp(color, air, far)!;
  final cool = seen(Color.lerp(look.haze, look.second, 0.34)!);
  final dusk = seen(Color.lerp(look.haze, look.second, 0.12)!);
  final warm = seen(Color.lerp(look.haze, look.light, 0.62)!);
  const soft = MaskFilter.blur(BlurStyle.normal, 0.9);
  final low = Rect.fromLTRB(-half, -7, half, 0);
  final high = heaps.map((it) => it.$2 + it.$3).reduce(math.max);

  // Its light on the air below.
  canvas.drawOval(
    Rect.fromLTRB(-half * 0.9, -3, half * 0.9, 6),
    Paint()
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5)
      ..color = look.light.withValues(alpha: 0.34 * (1 - far)),
  );
  final body = Path()
    ..addRRect(RRect.fromRectAndRadius(low, const Radius.circular(4)));
  for (final (x, y, radius) in heaps) {
    body.addOval(Rect.fromCircle(center: Offset(x, -y), radius: radius));
  }
  canvas
    ..drawPath(
      body,
      Paint()
        ..maskFilter = soft
        ..shader = Gradient.linear(
          Offset(0, -high),
          Offset.zero,
          [dusk, dusk, warm],
          const [0, 0.45, 1],
        ),
    )
    ..save()
    // Nothing of a heap below the flat side.
    ..clipRect(Rect.fromLTRB(-half * 2, -high * 2, half * 2, -1));
  // Each heap is cool above and fades into the cloud below, so it has no lower
  // edge as a stone would have.
  for (final (x, y, radius) in heaps) {
    final middle = Offset(x, -y);
    canvas.drawCircle(
      middle,
      radius,
      Paint()
        ..maskFilter = soft
        ..shader = Gradient.linear(
          middle.translate(-radius * 0.25, -radius),
          middle.translate(radius * 0.1, radius * 0.55),
          [cool, dusk.withValues(alpha: 0.75), dusk.withValues(alpha: 0)],
          const [0, 0.5, 1],
        ),
    );
  }
  canvas.restore();

  // The lit lower side: a thin glowing line that ends softly.
  final rim = Path()..moveTo(-half * 0.92, -1.2);
  const waves = 5;
  for (var i = 0; i < waves; i++) {
    final from = -half * 0.92 + half * 1.84 * i / waves;
    final to = -half * 0.92 + half * 1.84 * (i + 1) / waves;
    rim.quadraticBezierTo((from + to) / 2, i.isEven ? 1.6 : 0.8, to, -0.6);
  }
  Shader fading(double opacity) {
    final color = look.light.withValues(alpha: opacity * (1 - far * 0.8));
    return Gradient.linear(
      Offset(-half, 0),
      Offset(half, 0),
      [color.withValues(alpha: 0), color, color, color.withValues(alpha: 0)],
      const [0, 0.25, 0.75, 1],
    );
  }

  final line = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round;
  canvas
    ..drawPath(
      rim,
      line
        ..strokeWidth = 4
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.6)
        ..shader = fading(0.65),
    )
    ..drawPath(
      rim,
      line
        ..strokeWidth = 0.7
        ..maskFilter = null
        ..shader = fading(1),
    );
}

/// A sea of clouds in [area]: long banks with dark gaps, lit at their edges.
void paintCloudBanks(Canvas canvas, ScreenLook look, Rect area) {
  const rows = 6;
  for (var row = 0; row < rows; row++) {
    final near = math.pow(row / rows, 1.5).toDouble();
    final top = area.top + area.height * (0.03 + near);
    final heap = area.width * (0.05 + 0.13 * near);
    final edge = Path()..moveTo(area.left - heap, top + heap);
    // Heaps of different widths, out of line from row to row.
    var x = area.left - heap * (1 + (row * 0.37) % 1);
    for (var i = 0; x < area.right + heap; i++) {
      final wide = heap * (1.3 + 0.9 * ((i * 0.618 + row * 0.41) % 1));
      final low = top + heap * 0.16 * math.sin(i * 1.7 + row);
      if (i == 0) edge.lineTo(x, low);
      edge.quadraticBezierTo(x + wide / 2, low - wide * 0.34, x + wide, low);
      x += wide;
    }
    final body = Path.from(edge)
      ..lineTo(area.right + heap, top + heap * 4)
      ..lineTo(area.left - heap * 2, top + heap * 4)
      ..close();
    final bright = 0.5 * (1 - near);
    canvas
      ..drawPath(
        body,
        Paint()
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.5)
          ..shader = Gradient.linear(
            Offset(0, top - heap * 0.6),
            Offset(0, top + heap * 1.6),
            [
              Color.lerp(look.ground2, look.light, 0.1 + 0.4 * bright)!,
              look.ground2,
              look.ground2.withValues(alpha: 0),
            ],
            const [0, 0.5, 1],
          ),
      )
      ..drawPath(
        edge,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 5
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4)
          ..color = look.light.withValues(alpha: 0.1 + 0.5 * bright),
      )
      ..drawPath(
        edge,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2
          ..color = look.light.withValues(alpha: 0.16 + 0.7 * bright),
      );
  }
}
