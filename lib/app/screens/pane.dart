import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:smashwell/app/screens/cut_glass.dart';
import 'package:smashwell/app/screens/screen_style.dart';

/// Small differences between pieces of glass. Fixed, so that the picture is
/// always the same.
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

/// One pane of thick glass in the middle of the well. It never moves.
class PanePainter extends CustomPainter {
  const PanePainter({required this.broken, this.warm = false});

  /// If not, a ball is just hitting it.
  final bool broken;

  /// Whether warm light comes up through the hole, for a good result.
  final bool warm;

  /// The size of the picture, for a pane with a radius of 1. Pieces fly outside
  /// the pane.
  static const extent = 2.8;

  static const _cracks = 13;
  static const _shadow = Color(0xFF07131C);

  static Offset _at(double angle, double radius) =>
      Offset.fromDirection(angle, radius);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.translate(size.width / 2, size.height / 2);
    final radius = size.shortestSide / extent;
    _paintDeep(canvas, radius);
    _paintPieces(canvas, radius);
    _paintRim(canvas, radius);
    _paintLoose(canvas, radius);
    if (!broken) _paintBall(canvas, radius);
  }

  static Paint _round(double radius, List<Color> colors, List<double> stops) =>
      Paint()..shader = ui.Gradient.radial(Offset.zero, radius, colors, stops);

  /// The pane keeps light off the well below it, and glows a little itself.
  void _paintDeep(Canvas canvas, double radius) {
    canvas
      ..drawCircle(
        Offset.zero,
        radius * 1.3,
        _round(
          radius * 1.3,
          const [Color(0xB307131C), Color(0xB307131C), Color(0x0007131C)],
          const [0, 0.74, 1],
        ),
      )
      ..drawCircle(
        Offset.zero,
        radius,
        _round(
          radius,
          warm
              ? const [Color(0xFF0B0A0A), Color(0xFF2A1D12), Color(0xFFC07A2C)]
              : broken
              ? const [Color(0xFF050D14), Color(0xFF0A1C29), Color(0xFF1D4A66)]
              : const [Color(0xFF0E2A3C), Color(0xFF123449), Color(0xFF2F6B8E)],
          const [0, 0.62, 1],
        ),
      );
  }

  void _paintPieces(Canvas canvas, double radius) {
    final angles = [
      for (var i = 0; i < _cracks; i++)
        (i + 0.55 * _vary(i)) * 2 * math.pi / _cracks,
    ];
    double tip(int i) =>
        radius *
        (broken
            ? 0.7 + 0.15 * _vary(i * 5 + 2)
            : 0.36 + 0.1 * _vary(i * 5 + 2));
    final outer = radius * 0.94;
    for (var i = 0; i < _cracks; i++) {
      final from = angles[i];
      final sweep = (angles[(i + 1) % _cracks] - from) % (2 * math.pi);
      List<Offset> arc(double radius, double start, double end) {
        final parts = math.max(2, (sweep / 0.12).ceil());
        return [
          for (var part = 0; part <= parts; part++)
            _at(from + sweep * (start + (end - start) * part / parts), radius),
        ];
      }

      final near = tip(i);
      final far = tip(i + 1);
      final split = 0.36 + 0.3 * _vary(i * 3);
      final bend = radius * (0.54 + 0.2 * _vary(i * 4));
      final notch = _at(
        from + sweep * split,
        radius * (broken ? 0.86 : 0.6 + 0.24 * _vary(i * 7 + 3)),
      );
      final lean = 0.05 * (_vary(i * 3) - 0.5);
      final pieces = broken
          ? [
              [
                _at(from, near),
                ...arc(outer, 0, 1),
                _at(from + sweep, far),
                notch,
              ],
            ]
          : [
              // An outer piece, and one or two that point at the ball.
              [
                _at(from + lean, bend),
                ...arc(outer, 0, 1),
                _at(from + sweep, bend * 1.02),
                notch,
              ],
              [
                _at(from, near),
                _at(from + lean, bend),
                notch,
                _at(from + sweep * 0.5, near * 1.08),
              ],
              [
                _at(from + sweep * 0.5, near * 1.08),
                notch,
                _at(from + sweep, bend * 1.02),
                _at(from + sweep, far),
              ],
            ];
      for (final (index, piece) in pieces.indexed) {
        _paintPiece(canvas, piece, radius, i * 4 + index);
      }
    }
  }

  static void _paintPiece(
    Canvas canvas,
    List<Offset> corners,
    double radius,
    int kind,
  ) {
    // A dark gap around each piece, then its cut edge, then its face.
    final outline = insetOutline(corners, radius * 0.007);
    final cut = radius * 0.024;
    final path = outlinePath([outline]);
    final tilt = _vary(kind + 1);
    canvas
      ..drawPath(
        path,
        Paint()
          ..shader = ui.Gradient.linear(
            Offset(-radius * 0.5, -radius),
            Offset(radius * 0.5, radius),
            [
              Color.lerp(
                const Color(0x8CDDF3FF),
                const Color(0xE6E9F8FF),
                tilt,
              )!,
              Color.lerp(
                const Color(0x4D5C9CC0),
                const Color(0xA67FC0E2),
                tilt,
              )!,
              const Color(0x66A9D3EE),
            ],
            const [0, 0.55, 1],
          ),
      )
      ..save()
      ..clipPath(path);
    // The sky, mirrored in slanted bands. Each piece shows another part of it.
    final shift = radius * (0.5 * _vary(kind * 3) - 0.25);
    for (final (from, wide) in const [(-0.55, 0.3), (0.35, 0.12)]) {
      final x = radius * from + shift;
      canvas.drawPath(
        Path()..addPolygon([
          Offset(x + radius * 0.6, -radius),
          Offset(x + radius * (0.6 + wide), -radius),
          Offset(x + radius * (wide - 0.6), radius),
          Offset(x - radius * 0.6, radius),
        ], true),
        Paint()..color = const Color(0x2EFFFFFF),
      );
    }
    canvas.restore();
    paintCut(canvas, outline, cut, _pieceEdge);
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(0.7, radius * 0.006)
        ..color = const Color(0xE6FFFFFF),
    );
  }

  static const _pieceEdge = GlassTone(
    light: Color(0xF2FFFFFF),
    middle: Color(0xA68CCBEE),
    shade: Color(0xB31F5A82),
  );

  /// The edge of the pane is a band of glass: a bright line, a dark inside with
  /// a tint, and a bright line again.
  static void _paintRim(Canvas canvas, double radius) {
    final rim = Rect.fromCircle(center: Offset.zero, radius: radius);
    void ring(double at, double width, Paint paint) => canvas.drawCircle(
      Offset.zero,
      radius * at,
      paint
        ..style = PaintingStyle.stroke
        ..strokeWidth = radius * width,
    );
    ring(1.075, 0.03, Paint()..color = const Color(0x9907131C));
    // The outer side of the glass, seen past its edge.
    ring(
      1.035,
      0.065,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment(-0.4, -1),
          end: Alignment(0.4, 1),
          colors: [
            Color(0xFF2B6C93),
            Color(0xFF123E59),
            Color(0xFF1B5474),
            Color(0xFF7CC4E8),
          ],
          stops: [0, 0.35, 0.7, 1],
        ).createShader(rim),
    );
    ring(
      0.965,
      0.07,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment(-0.45, -0.95),
          end: Alignment(0.45, 0.95),
          colors: [
            Color(0xFFFFFFFF),
            Color(0xFFB5E0F7),
            Color(0xFF4E9CCB),
            Color(0xFF2B6C93),
            Color(0xFFA5D8F2),
          ],
          stops: [0, 0.22, 0.5, 0.76, 1],
        ).createShader(rim),
    );
    ring(1.002, 0.016, Paint()..color = const Color(0xFFFFFFFF));
    ring(0.932, 0.008, Paint()..color = const Color(0xCCFFFFFF));
    ring(1.066, 0.006, Paint()..color = const Color(0x99A9D3EE));
  }

  /// Pieces that have come off. They get larger as they fly at the viewer.
  void _paintLoose(Canvas canvas, double radius) {
    final pieces = broken
        ? const [
            (2.7, 0.99, 0.09, 0.3),
            (4.15, 1.12, 0.12, 1.4),
            (5.2, 1.04, 0.08, 2.0),
            (0.35, 1.14, 0.1, 4.0),
            (1.95, 1.13, 0.11, 0.9),
          ]
        : const [
            (3.75, 0.64, 0.12, 0.6),
            (4.75, 0.7, 0.09, 2.2),
            (5.65, 0.72, 0.15, 1.1),
            (0.45, 0.62, 0.1, 3.1),
            (1.35, 0.74, 0.12, 4.4),
            (2.45, 0.66, 0.14, 5.2),
            (3.3, 1.07, 0.12, 0.7),
            (5.2, 1.16, 0.13, 3.6),
            (0.95, 1.16, 0.18, 2.4),
            (2.15, 1.2, 0.08, 1.7),
            (4.25, 1.12, 0.07, 5.0),
          ];
    for (final (angle, away, size, turn) in pieces) {
      final middle = _at(angle, radius * away);
      final outline = [
        for (final (side, reach) in const [
          (0.0, 1.25),
          (1.5, 0.75),
          (2.7, 0.95),
          (4.3, 0.8),
        ])
          middle + _at(turn + side, radius * size * reach),
      ];
      final path = outlinePath([outline]);
      canvas
        ..drawPath(
          path.shift(Offset(-middle.dx, -middle.dy) * 0.04),
          Paint()..color = const Color(0x8007131C),
        )
        ..drawPath(
          path,
          Paint()
            ..shader = ui.Gradient.linear(
              middle - Offset(radius * size, radius * size),
              middle + Offset(radius * size, radius * size),
              const [
                Color(0xF2F4FCFF),
                Color(0xD97FC0E2),
                Color(0xD92F6B8E),
                Color(0xE6C3E7FA),
              ],
              const [0, 0.42, 0.44, 1],
            ),
        );
      paintCut(canvas, outline, radius * size * 0.2, GlassTone.ice);
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(0.7, radius * 0.006)
          ..color = const Color(0xFFFFFFFF),
      );
    }
  }

  static void _paintBall(Canvas canvas, double radius) {
    final ball = radius * 0.31;
    // Warm light where the glass gives way.
    canvas.drawCircle(
      Offset.zero,
      radius * 0.9,
      _round(
        radius * 0.9,
        const [Color(0xFFFFB347), Color(0xA6D9822B), Color(0x00B06A24)],
        const [0.3, 0.52, 1],
      )..blendMode = BlendMode.plus,
    );
    for (var i = 0; i < 14; i++) {
      final angle = (i + 0.7 * _vary(i * 2)) * 2 * math.pi / 14;
      final from = _at(angle, radius * (0.36 + 0.08 * _vary(i)));
      final to = _at(angle, radius * (0.56 + 0.32 * _vary(i * 3 + 1)));
      canvas.drawPath(
        // Thin at both ends, like the sparks in the game.
        Path()..addPolygon([
          from,
          (from + to) / 2 + _at(angle + math.pi / 2, radius * 0.011),
          to,
          (from + to) / 2 - _at(angle + math.pi / 2, radius * 0.011),
        ], true),
        Paint()..color = const Color(0xFFFFF0C8),
      );
    }
    canvas.drawCircle(
      Offset.zero,
      ball * 1.16,
      _round(
        ball * 1.16,
        const [_shadow, Color(0xB307131C), Color(0x0007131C)],
        const [0, 0.86, 1],
      ),
    );
    paintBall(canvas, Offset.zero, ball);
  }

  @override
  bool shouldRepaint(PanePainter oldDelegate) =>
      oldDelegate.broken != broken || oldDelegate.warm != warm;
}
