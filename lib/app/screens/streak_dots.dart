import 'package:material_ui/material_ui.dart';
import 'package:smashwell/app/screens/prepared_picture.dart';
import 'package:smashwell/app/screens/run_counters.dart' show PreparedText;
import 'package:smashwell/app/screens/screen_look.dart';
import 'package:smashwell/l10n/app_localizations.dart';

/// One dot for each gem in a row that the next level needs, filled for those
/// that were broken. From 2 balls per throw on, their number stands in front.
/// At the highest level all dots stay filled.
class StreakDots extends StatelessWidget {
  const StreakDots({
    required this.streak,
    required this.ballsPerThrow,
    required this.levels,
    super.key,
  });

  final int streak;
  final int ballsPerThrow;

  /// The streaks that give one more ball per throw. Not empty.
  final List<int> levels;

  static const _textSize = 16.0;

  /// How high it is with the font size of the phone.
  static double heightIn(BuildContext context) =>
      (MediaQuery.textScalerOf(context).scale(_textSize) * 1.1 + 6)
          .ceilToDouble();

  /// How many dots there are, and how many are filled.
  @visibleForTesting
  static ({int dots, int filled}) dotsOf(int streak, List<int> levels) {
    var start = 0;
    for (final level in levels) {
      if (streak < level) return (dots: level - start, filled: streak - start);
      start = level;
    }
    final before = levels.length > 1 ? levels[levels.length - 2] : 0;
    return (dots: start - before, filled: start - before);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final look = LookScope.of(context);
    final (:dots, :filled) = dotsOf(streak, levels);
    return Semantics(
      label: l10n.streak(streak, ballsPerThrow),
      child: ExcludeSemantics(
        child: DecoratedBox(
          // Solid, because it lies on the line of the counters.
          decoration: ShapeDecoration(
            color: look.fill,
            shape: StadiumBorder(
              side: BorderSide(color: look.quietLine, width: 1.5),
            ),
          ),
          child: SizedBox(
            height: heightIn(context),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 11),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (ballsPerThrow > 1) ...[
                    PreparedText(
                      l10n.ballsPerThrow(ballsPerThrow),
                      size: _textSize,
                      color: look.text,
                    ),
                    const SizedBox(width: 7),
                  ],
                  SizedBox(
                    width: dots * _DotsPainter.step - _DotsPainter.gap,
                    height: _DotsPainter.size,
                    child: PreparedPicture(
                      painter: _DotsPainter(
                        dots: dots,
                        filled: filled,
                        line: look.line,
                        quietLine: look.quietLine,
                      ),
                      detail: 2,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DotsPainter extends CustomPainter {
  const _DotsPainter({
    required this.dots,
    required this.filled,
    required this.line,
    required this.quietLine,
  });

  final int dots;
  final int filled;
  final Color line;
  final Color quietLine;

  static const size = 8.0;
  static const gap = 4.0;
  static const double step = size + gap;

  @override
  void paint(Canvas canvas, Size area) {
    for (var i = 0; i < dots; i++) {
      final center = Offset(i * step + size / 2, area.height / 2);
      canvas.drawCircle(
        center,
        i < filled ? size / 2 : size / 2 - 1,
        i < filled
            ? (Paint()..color = line)
            : (Paint()
                ..style = PaintingStyle.stroke
                ..strokeWidth = 1.2
                ..color = quietLine),
      );
    }
  }

  @override
  bool shouldRepaint(_DotsPainter oldDelegate) =>
      oldDelegate.dots != dots ||
      oldDelegate.filled != filled ||
      oldDelegate.line != line ||
      oldDelegate.quietLine != quietLine;
}
