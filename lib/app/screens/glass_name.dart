import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:smashwell/app/screens/cut_glass.dart';
import 'package:smashwell/app/screens/screen_style.dart';

/// The name of the game as our own lettering: heavy letters of cut glass that
/// stand around the well, so those at the ends are nearer and taller. A ball
/// has just gone through the A.
///
/// It is as large as the space allows, whatever the system font size.
class GlassName extends StatefulWidget {
  const GlassName({required this.name, this.shining = false, super.key});

  /// Read aloud. The letters are always those of "Smashwell".
  final String name;

  /// Whether light runs over the letters now and then. Not with reduced
  /// motion.
  final bool shining;

  /// From one run of the light to the next, and how much of it is the run.
  static const shineEvery = Duration(seconds: 7);
  static const _shineShare = 0.16;

  @override
  State<GlassName> createState() => _GlassNameState();
}

class _GlassNameState extends State<GlassName>
    with SingleTickerProviderStateMixin {
  late final AnimationController _shine = AnimationController(
    vsync: this,
    duration: GlassName.shineEvery,
  );

  void _startOrStop() {
    final on = widget.shining && !MediaQuery.disableAnimationsOf(context);
    if (on == _shine.isAnimating) return;
    if (on) {
      _shine.repeat();
    } else {
      _shine
        ..stop()
        ..value = 0;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _startOrStop();
  }

  @override
  void didUpdateWidget(GlassName oldWidget) {
    super.didUpdateWidget(oldWidget);
    _startOrStop();
  }

  @override
  void dispose() {
    _shine.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: widget.name,
    child: AspectRatio(
      aspectRatio: _Lettering.size.aspectRatio,
      child: Stack(
        fit: StackFit.expand,
        children: [
          const PreparedPicture(painter: _NamePainter(), bleed: 12),
          if (_shine.isAnimating) CustomPaint(painter: _ShinePainter(_shine)),
        ],
      ),
    ),
  );
}

/// One letter: its outline, then its holes, each hole the other way round.
typedef _Letter = List<List<Offset>>;

/// The shapes, in units of about 1/130 of the height of a letter.
abstract final class _Lettering {
  static const _height = 130.0;

  /// Around the letters, for the tall ends, the thickness and the shadow.
  static const _margin = EdgeInsets.fromLTRB(9, 32, 9, 44);

  /// How much taller the first and the last letter are than the middle.
  static const _bow = 0.36;

  /// Where the ball is, in the letter A.
  static const _hit = Offset(46, 66);

  static const List<(double, List<Offset>)> _drawn = [
    // The space before a letter, then its corners.
    (0, _s),
    (7, _m),
    (-4, _a),
    (-5, _s),
    (7, _h),
    (3, _w),
    (2, _e),
    (7, _l),
    (6, _l),
  ];

  static const _s = [
    Offset(14, 0),
    Offset(51, 0),
    Offset(65, 14),
    Offset(65, 43),
    Offset(39, 43),
    Offset(39, 30),
    Offset(35, 26),
    Offset(30, 26),
    Offset(26, 30),
    Offset(26, 44),
    Offset(31, 50),
    Offset(53, 54),
    Offset(65, 66),
    Offset(65, 116),
    Offset(51, 130),
    Offset(14, 130),
    Offset(0, 116),
    Offset(0, 87),
    Offset(26, 87),
    Offset(26, 100),
    Offset(30, 104),
    Offset(35, 104),
    Offset(39, 100),
    Offset(39, 86),
    Offset(34, 80),
    Offset(12, 76),
    Offset(0, 64),
    Offset(0, 14),
  ];

  static const _m = [
    Offset(8, 0),
    Offset(28, 0),
    Offset(46, 48),
    Offset(64, 0),
    Offset(84, 0),
    Offset(92, 8),
    Offset(92, 130),
    Offset(66, 130),
    Offset(66, 62),
    Offset(54, 94),
    Offset(38, 94),
    Offset(26, 62),
    Offset(26, 130),
    Offset(0, 130),
    Offset(0, 8),
  ];

  static const _a = [
    Offset(30, 0),
    Offset(62, 0),
    Offset(92, 130),
    Offset(66, 130),
    Offset(61, 109),
    Offset(31, 109),
    Offset(26, 130),
    Offset(0, 130),
  ];

  static const _h = [
    Offset(8, 0),
    Offset(26, 0),
    Offset(26, 50),
    Offset(45, 50),
    Offset(45, 0),
    Offset(63, 0),
    Offset(71, 8),
    Offset(71, 130),
    Offset(45, 130),
    Offset(45, 77),
    Offset(26, 77),
    Offset(26, 130),
    Offset(0, 130),
    Offset(0, 8),
  ];

  static const List<Offset> _w = [
    Offset.zero,
    Offset(26, 0),
    Offset(35, 76),
    Offset(43, 30),
    Offset(61, 30),
    Offset(69, 76),
    Offset(78, 0),
    Offset(104, 0),
    Offset(86, 130),
    Offset(61, 130),
    Offset(52, 86),
    Offset(43, 130),
    Offset(18, 130),
  ];

  static const _e = [
    Offset(10, 0),
    Offset(58, 0),
    Offset(58, 26),
    Offset(26, 26),
    Offset(26, 52),
    Offset(52, 52),
    Offset(52, 77),
    Offset(26, 77),
    Offset(26, 104),
    Offset(58, 104),
    Offset(58, 130),
    Offset(10, 130),
    Offset(0, 120),
    Offset(0, 10),
  ];

  static const _l = [
    Offset(8, 0),
    Offset(26, 0),
    Offset(26, 104),
    Offset(54, 104),
    Offset(54, 130),
    Offset(10, 130),
    Offset(0, 120),
    Offset(0, 8),
  ];

  /// The jagged hole that the ball made. It is small enough that the A stays
  /// an A.
  static final List<Offset> _hole = [
    for (var i = 13; i >= 0; i--)
      _hit + Offset.fromDirection(i * 2 * math.pi / 14, i.isEven ? 25 : 20.5),
  ];

  static final double _width = _drawn.fold(
    0,
    (width, letter) =>
        width +
        letter.$1 +
        letter.$2.fold(0, (most, corner) => math.max(most, corner.dx)),
  );

  static final Size size = _margin.inflateSize(Size(_width, _height));

  /// Puts a point of a letter in its place and bends the row around the well.
  static Offset _place(Offset point, double left) {
    final x = left + point.dx;
    final fromMiddle = 2 * x / _width - 1;
    final taller = 1 + _bow * fromMiddle * fromMiddle;
    return Offset(
      _margin.left + x,
      _margin.top + _height / 2 + (point.dy - _height / 2) * taller,
    );
  }

  static final (List<_Letter>, Offset) _placed = () {
    final letters = <_Letter>[];
    var left = 0.0;
    late Offset hit;
    for (final (space, corners) in _drawn) {
      left += space;
      final isHit = identical(corners, _a);
      letters.add([
        [for (final corner in corners) _place(corner, left)],
        if (isHit) [for (final corner in _hole) _place(corner, left)],
      ]);
      if (isHit) hit = _place(_hit, left);
      left += corners.fold(0, (most, corner) => math.max(most, corner.dx));
    }
    return (letters, hit);
  }();

  static List<_Letter> get letters => _placed.$1;
  static Offset get hit => _placed.$2;

  static final Path outline = outlinePath(letters.expand((letter) => letter));
}

class _NamePainter extends CustomPainter {
  const _NamePainter();

  static const _cut = 7.0;

  /// The back of the letters is further down the well, so closer to its
  /// middle.
  static Offset _toBack(Offset corner) =>
      Offset((_Lettering.size.width / 2 - corner.dx) * 0.02, 13);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / _Lettering.size.width);
    _paintShadow(canvas);
    for (final letter in _Lettering.letters) {
      for (final outline in letter) {
        paintThickness(
          canvas,
          outline,
          _toBack,
          front: const Color(0xFF0E3550),
          back: const Color(0xFF66B4DD),
        );
      }
    }
    _Lettering.letters.forEach(canvas.paintLetter);
    _paintHit(canvas);
  }

  /// Dark enough to lift the name off any wall.
  static void _paintShadow(Canvas canvas) {
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round
      ..color = const Color(0x24071119);
    canvas
      ..save()
      ..translate(0, 9);
    for (var width = 10.0; width <= 34; width += 4) {
      canvas.drawPath(_Lettering.outline, paint..strokeWidth = width);
    }
    canvas
      ..drawPath(_Lettering.outline, Paint()..color = const Color(0xFF071119))
      ..restore();
  }

  static void _paintHit(Canvas canvas) {
    final hit = _Lettering.hit;
    // The hit lights the glass around it from inside.
    canvas
      ..save()
      ..clipPath(_Lettering.outline)
      ..drawCircle(
        hit,
        120,
        Paint()
          ..shader = ui.Gradient.radial(
            hit,
            120,
            const [Color(0xF2FFD98F), Color(0xB3FFB64D), Color(0x00FFB64D)],
            const [0.15, 0.36, 0.8],
          ),
      );
    // Cracks run on into the letters beside it.
    const cracks = [
      [Offset(-20, -12), Offset(-34, -26), Offset(-52, -28), Offset(-72, -44)],
      [Offset(-22, 8), Offset(-40, 10), Offset(-56, 24), Offset(-78, 26)],
      [Offset(21, -10), Offset(38, -14), Offset(52, -30), Offset(74, -32)],
      [Offset(20, 12), Offset(36, 24), Offset(50, 24), Offset(76, 42)],
      [Offset(-3, -23), Offset(3, -40), Offset(-4, -52), Offset(0, -72)],
      [Offset(-34, -26), Offset(-38, -44)],
      [Offset(38, -14), Offset(50, -6), Offset(62, -8)],
      [Offset(-40, 10), Offset(-46, 0), Offset(-60, -2)],
    ];
    for (final crack in cracks) {
      final path = Path()
        ..addPolygon([for (final point in crack) hit + point], false);
      final line = Paint()
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round;
      canvas
        ..drawPath(
          path.shift(const Offset(0.9, 1.1)),
          line
            ..strokeWidth = 2.4
            ..color = const Color(0xB3123A56),
        )
        ..drawPath(
          path,
          line
            ..strokeWidth = 1.5
            ..color = const Color(0xFFFFFFFF),
        );
    }
    canvas.restore();
    _paintBall(canvas, hit);
  }

  static void _paintBall(Canvas canvas, Offset hit) {
    // Pieces that fly off, larger the nearer they are.
    const pieces = [
      (Offset(-46, -78), 11.7, 0.4),
      (Offset(-14, -88), 15.6, 2.1),
      (Offset(24, -80), 10.4, 1.2),
      (Offset(52, -76), 14.3, 3.0),
      (Offset(-72, -72), 7.8, 5.0),
      (Offset(82, -82), 7.8, 0.9),
      (Offset(-30, -26), 7.8, 2.6),
      (Offset(31, -28), 9.1, 4.1),
      (Offset(2, 74), 10.4, 0.2),
      (Offset(-20, 88), 6.5, 1.9),
    ];
    for (final (place, size, turn) in pieces) {
      final outline = [
        for (final (angle, reach) in const [(0.0, 1.5), (1.9, 0.9), (4.0, 1.1)])
          hit + place + Offset.fromDirection(turn + angle, size * reach),
      ];
      canvas.drawPath(
        outlinePath([outline]),
        Paint()..color = const Color(0xE6D8F2FF),
      );
      paintCut(canvas, outline, size * 0.32, GlassTone.ice);
    }
    canvas.drawCircle(
      hit + const Offset(0, 3),
      23,
      Paint()
        ..shader = ui.Gradient.radial(
          hit + const Offset(0, 3),
          23,
          const [Color(0xE6071119), Color(0xB3071119), Color(0x00071119)],
          const [0, 0.82, 1],
        ),
    );
    paintBall(canvas, hit, 19.5);
  }

  @override
  bool shouldRepaint(_NamePainter oldDelegate) => false;
}

extension on Canvas {
  void paintLetter(_Letter letter) {
    final path = outlinePath(letter);
    final box = path.getBounds();
    final face = outlinePath([
      for (final outline in letter) insetOutline(outline, _NamePainter._cut),
    ]);
    // Below the cuts, so nothing shows through where they meet.
    drawPath(path, Paint()..color = GlassTone.ice.middle);
    for (final outline in letter) {
      paintCut(this, outline, _NamePainter._cut, GlassTone.ice);
    }
    // Inside, the glass is bright above and below and deep in the middle.
    drawPath(
      face,
      Paint()
        ..shader = ui.Gradient.linear(
          box.topCenter,
          box.bottomCenter,
          const [
            Color(0xFFF4FCFF),
            Color(0xFFC3E7FA),
            Color(0xFF8FCBEC),
            Color(0xFF4E9CCB),
            Color(0xFF7CC0E6),
            Color(0xFFD9F2FF),
          ],
          const [0, 0.3, 0.52, 0.54, 0.76, 1],
        ),
    );
    // A slanted reflection with one sharp side.
    save();
    clipPath(face);
    final slant = box.height * 0.36;
    final left = box.left + box.width * 0.16;
    drawPath(
      Path()..addPolygon([
        Offset(left + slant, box.top),
        Offset(left + slant + box.width * 0.34, box.top),
        Offset(left + box.width * 0.34, box.bottom),
        Offset(left, box.bottom),
      ], true),
      Paint()..color = const Color(0x59FFFFFF),
    );
    restore();
    drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8
        ..strokeJoin = StrokeJoin.round
        ..color = const Color(0xF2FFFFFF),
    );
  }
}

/// A band of light that crosses the letters.
class _ShinePainter extends CustomPainter {
  const _ShinePainter(this.time) : super(repaint: time);

  final Animation<double> time;

  @override
  void paint(Canvas canvas, Size size) {
    // At the end of each round, so that the name first stands still.
    final run =
        (time.value - 1 + GlassName._shineShare) / GlassName._shineShare;
    if (run <= 0) return;
    const band = 110.0;
    const slant = 60.0;
    final whole = _Lettering.size;
    final x = -band - slant + run * (whole.width + 2 * (band + slant));
    canvas
      ..scale(size.width / whole.width)
      ..clipPath(_Lettering.outline)
      ..drawRect(
        Offset.zero & whole,
        Paint()
          ..shader = ui.Gradient.linear(
            Offset(x - band / 2, 0),
            Offset(x + band / 2, slant * 0.6),
            const [Color(0x00FFFFFF), Color(0xD9FFFFFF), Color(0x00FFFFFF)],
            const [0, 0.5, 1],
          ),
      );
  }

  @override
  bool shouldRepaint(_ShinePainter oldDelegate) => oldDelegate.time != time;
}
