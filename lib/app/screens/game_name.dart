import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:smashwell/app/screens/name_letters.dart';
import 'package:smashwell/app/screens/prepared_picture.dart';
import 'package:smashwell/app/screens/screen_look.dart';

/// The name of the game as thin glowing lines, in the letters of the world.
///
/// It is as large as the space allows, whatever the system font size.
class GameName extends StatefulWidget {
  const GameName({required this.name, this.shining = false, super.key});

  /// Read aloud. The letters are always those of "Smashwell".
  final String name;

  /// Whether light runs over the letters now and then. Not with reduced
  /// motion.
  final bool shining;

  /// From one run of the light to the next, and how much of it is the run.
  static const shineEvery = Duration(seconds: 7);
  static const _shineShare = 0.16;

  @override
  State<GameName> createState() => _GameNameState();
}

class _GameNameState extends State<GameName>
    with SingleTickerProviderStateMixin {
  late final AnimationController _shine = AnimationController(
    vsync: this,
    duration: GameName.shineEvery,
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
        (_shine.value - 1 + GameName._shineShare) / GameName._shineShare,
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
  void didUpdateWidget(GameName oldWidget) {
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
  Widget build(BuildContext context) {
    final look = LookScope.of(context);
    final letters = NameLetters.of(look.world);
    return Semantics(
      label: widget.name,
      child: AspectRatio(
        aspectRatio: letters.size.aspectRatio,
        child: Stack(
          fit: StackFit.expand,
          children: [
            PreparedPicture(painter: _NamePainter(look, letters), bleed: 24),
            // Of its own, so that nothing around it is painted again.
            RepaintBoundary(
              child: CustomPaint(painter: _ShinePainter(_run, letters)),
            ),
          ],
        ),
      ),
    );
  }
}

extension on Canvas {
  /// To the units of [letters], with the first letter at 0.
  void toLetters(NameLetters letters, Size size) {
    this
      ..scale(size.width / letters.size.width)
      ..translate(letters.origin.dx, letters.origin.dy);
  }
}

Paint _stroke(double width) => Paint()
  ..style = PaintingStyle.stroke
  ..strokeCap = StrokeCap.round
  ..strokeJoin = StrokeJoin.round
  ..strokeWidth = width;

class _NamePainter extends CustomPainter {
  const _NamePainter(this.look, this.letters);

  final ScreenLook look;
  final NameLetters letters;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.toLetters(letters, size);
    final lines = letters.lines;
    final weight = letters.weight;
    // Dark around the letters, so that they part from any picture.
    canvas.drawPath(
      lines,
      _stroke(weight + 26)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12)
        ..color = look.fill.withValues(alpha: 0.6),
    );
    for (final (blur, wider, opacity) in const [
      (16.0, 14.0, 0.5),
      (5.0, 6.0, 0.7),
    ]) {
      canvas.drawPath(
        lines,
        _stroke(weight + wider)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, blur)
          ..color = look.line.withValues(alpha: opacity),
      );
    }
    canvas
      ..drawPath(letters.rays, _stroke(3.5)..color = look.secondLine)
      ..drawPath(lines, _stroke(weight)..color = look.text);
    if (letters.isCarved) {
      canvas.drawPath(lines, _stroke(weight * 0.36)..color = look.fill);
    }
  }

  @override
  bool shouldRepaint(_NamePainter oldDelegate) => oldDelegate.look != look;
}

/// A band of light that crosses the letters.
class _ShinePainter extends CustomPainter {
  const _ShinePainter(this.run, this.letters) : super(repaint: run);

  /// From 0 to 1. At 0 there is no light.
  final ValueNotifier<double> run;
  final NameLetters letters;

  @override
  void paint(Canvas canvas, Size size) {
    if (run.value == 0) return;
    const band = 90.0;
    final x = -band + run.value * (letters.size.width + 2 * band);
    canvas
      ..toLetters(letters, size)
      ..drawPath(
        letters.lines,
        _stroke(letters.weight + 5)
          ..shader = ui.Gradient.linear(
            Offset(x - band / 2, 0),
            Offset(x + band / 2, 30),
            const [Color(0x00FFFFFF), Color(0xFFFFFFFF), Color(0x00FFFFFF)],
            const [0, 0.5, 1],
          ),
      );
  }

  @override
  bool shouldRepaint(_ShinePainter oldDelegate) =>
      oldDelegate.run != run || oldDelegate.letters != letters;
}
