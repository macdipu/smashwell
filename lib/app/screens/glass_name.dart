import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:smashwell/app/screens/cut_glass.dart';
import 'package:smashwell/app/screens/cut_letters.dart';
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

  /// Where a point of one of the letters is on a name of [size].
  @visibleForTesting
  static Offset placeOf(int letter, Offset point, Size size) =>
      _Lettering.placeOf(letter, point) * (size.width / _Lettering.size.width);

  @override
  State<GlassName> createState() => _GlassNameState();
}

class _GlassNameState extends State<GlassName>
    with SingleTickerProviderStateMixin {
  late final AnimationController _shine = AnimationController(
    vsync: this,
    duration: GlassName.shineEvery,
  );

  /// How far the light has run, from 0 to 1. It only tells its listeners when
  /// that changes, so nothing is painted while the name stands still.
  final ValueNotifier<double> _run = ValueNotifier(0);

  @override
  void initState() {
    super.initState();
    // At the end of each round, so that the name first stands still.
    _shine.addListener(
      () => _run.value = math.max(
        0,
        (_shine.value - 1 + GlassName._shineShare) / GlassName._shineShare,
      ),
    );
  }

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
    _run.dispose();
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
          // Of its own, so that nothing around it is painted again.
          RepaintBoundary(child: CustomPaint(painter: _ShinePainter(_run))),
        ],
      ),
    ),
  );
}

/// Where each letter stands, in the units of [cutLetters].
abstract final class _Lettering {
  /// Around the letters, for the tall ends, the thickness and the shadow.
  static const _margin = EdgeInsets.fromLTRB(9, 32, 9, 44);

  /// How much taller the first and the last letter are than the middle.
  static const _bow = 0.36;

  /// Where the ball is, in the letter A.
  static const _hit = Offset(46, 66);

  /// The space before each letter, and the letter.
  static const List<(double, String)> _drawn = [
    (0, 'S'),
    (7, 'M'),
    (-4, 'A'),
    (-5, 'S'),
    (7, 'H'),
    (3, 'W'),
    (2, 'E'),
    (7, 'L'),
    (6, 'L'),
  ];

  /// The jagged hole that the ball made. It is small enough that the A stays
  /// an A.
  static final List<Offset> _hole = [
    for (var i = 13; i >= 0; i--)
      _hit + Offset.fromDirection(i * 2 * math.pi / 14, i.isEven ? 27 : 22.5),
  ];

  static final double _width = _drawn.fold(
    0,
    (width, letter) =>
        width + letter.$1 + cutLetterWidth(cutLetters[letter.$2]!),
  );

  static final Size size = _margin.inflateSize(Size(_width, cutLetterHeight));

  /// Puts a point of a letter in its place and bends the row around the well.
  static Offset _place(Offset point, double left) {
    final x = left + point.dx;
    final fromMiddle = 2 * x / _width - 1;
    final taller = 1 + _bow * fromMiddle * fromMiddle;
    return Offset(
      _margin.left + x,
      _margin.top +
          cutLetterHeight / 2 +
          (point.dy - cutLetterHeight / 2) * taller,
    );
  }

  static final (List<CutLetter>, Offset) _placed = () {
    final letters = <CutLetter>[];
    var left = 0.0;
    late Offset hit;
    for (final (space, name) in _drawn) {
      left += space;
      final isHit = name == 'A';
      final letter = cutLetters[name]!;
      letters.add([
        [for (final corner in letter.first) _place(corner, left)],
        if (isHit) [for (final corner in _hole) _place(corner, left)],
      ]);
      if (isHit) hit = _place(_hit, left);
      left += cutLetterWidth(letter);
    }
    return (letters, hit);
  }();

  static Offset placeOf(int letter, Offset point) {
    var left = 0.0;
    for (final (space, name) in _drawn.take(letter)) {
      left += space + cutLetterWidth(cutLetters[name]!);
    }
    return _place(point, left + _drawn[letter].$1);
  }

  static List<CutLetter> get letters => _placed.$1;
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
    // The hit lights the A from inside, and the letters beside it a little.
    void light(Path glass, double reach, List<Color> colors) => canvas
      ..save()
      ..clipPath(glass)
      ..drawCircle(
        hit,
        reach,
        Paint()
          ..shader = ui.Gradient.radial(hit, reach, colors, const [
            0.2,
            0.55,
            1,
          ]),
      )
      ..restore();
    light(_Lettering.outline, 74, const [
      Color(0x99FFC976),
      Color(0x40FFC976),
      Color(0x00FFC976),
    ]);
    light(outlinePath(_Lettering.letters[2]), 105, const [
      Color(0xF2FFD590),
      Color(0xBFFFB64D),
      Color(0x33FFB64D),
    ]);
    canvas
      ..save()
      ..clipPath(_Lettering.outline);
    // Cracks run on into the letters beside it.
    const cracks = [
      [Offset(-20, -12), Offset(-34, -26), Offset(-52, -30)],
      [Offset(-22, 8), Offset(-36, 12), Offset(-50, 24)],
      [Offset(21, -10), Offset(38, -14), Offset(52, -30), Offset(74, -32)],
      [Offset(20, 12), Offset(36, 24), Offset(50, 24), Offset(76, 42)],
      [Offset(-3, -23), Offset(3, -40), Offset(-4, -52), Offset(0, -72)],
      [Offset(38, -14), Offset(50, -6), Offset(62, -8)],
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
    // The well shows through the hole around the ball.
    canvas.drawCircle(
      hit + const Offset(1, 5),
      18,
      Paint()
        ..shader = ui.Gradient.radial(
          hit + const Offset(1, 5),
          18,
          const [Color(0xE6071119), Color(0xB3071119), Color(0x00071119)],
          const [0, 0.82, 1],
        ),
    );
    paintBall(canvas, hit + const Offset(1, 2), 15.5);
  }

  @override
  bool shouldRepaint(_NamePainter oldDelegate) => false;
}

extension on Canvas {
  void paintLetter(CutLetter letter) {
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
  const _ShinePainter(this.run) : super(repaint: run);

  /// From 0 to 1. At 0 there is no light.
  final ValueNotifier<double> run;

  @override
  void paint(Canvas canvas, Size size) {
    if (run.value == 0) return;
    const band = 110.0;
    const slant = 60.0;
    final whole = _Lettering.size;
    final x = -band - slant + run.value * (whole.width + 2 * (band + slant));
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
  bool shouldRepaint(_ShinePainter oldDelegate) => oldDelegate.run != run;
}
