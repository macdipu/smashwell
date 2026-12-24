import 'dart:math' as math;

import 'package:flutter/scheduler.dart' show Ticker;
import 'package:material_ui/material_ui.dart';
import 'package:smashwell/app/screens/prepared_picture.dart';
import 'package:smashwell/app/screens/screen_look.dart';
import 'package:smashwell/app/screens/screen_style.dart';
import 'package:smashwell/app/screens/whole_metres.dart';
import 'package:smashwell/l10n/app_localizations.dart';
import 'package:smashwell_core/smashwell_core.dart';

/// The ball count and the depth, at the top while playing. Touches go through.
///
/// They lie on one dark fill, in the look of the world that the run is in. The
/// widget reads the state in every frame, but builds again only when a number
/// or the world changes. The count turns red and pulses at [lowBalls] or fewer.
/// It drops into place after a gain and rises into place after a loss.
class RunCounters extends StatefulWidget {
  const RunCounters({required this.state, required this.lowBalls, super.key});

  final GameState state;
  final int lowBalls;

  static const _pulseSeconds = 0.8;
  static const _pulseSize = 0.12;

  /// How long the count is out of its place after a change, and how far.
  static const _nudgeSeconds = 0.16;
  static const _nudge = 6.0;

  @override
  State<RunCounters> createState() => _RunCountersState();
}

/// How the count is drawn in one frame.
typedef _Motion = ({double scale, double shift});

class _RunCountersState extends State<RunCounters>
    with SingleTickerProviderStateMixin {
  static const _Motion _rest = (scale: 1, shift: 0);

  late final Ticker _ticker;
  final ValueNotifier<_Motion> _motion = ValueNotifier(_rest);
  late int _balls = widget.state.ballCount;
  late int _metres = wholeMetres(widget.state.cameraDepth);
  late int _world = widget.state.world;
  bool _still = false;

  /// When the ball count last changed, and where the count was put then.
  Duration? _changedAt;
  double _nudgeFrom = 0;

  bool get _low => _balls <= widget.lowBalls;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_onFrame)..start();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _still = MediaQuery.disableAnimationsOf(context);
  }

  @override
  void dispose() {
    _ticker.dispose();
    _motion.dispose();
    super.dispose();
  }

  void _onFrame(Duration time) {
    final balls = widget.state.ballCount;
    final metres = wholeMetres(widget.state.cameraDepth);
    final world = widget.state.world;
    if (balls != _balls) {
      _changedAt = time;
      _nudgeFrom = balls > _balls ? -RunCounters._nudge : RunCounters._nudge;
    }
    if (balls != _balls || metres != _metres || world != _world) {
      setState(() {
        _balls = balls;
        _metres = metres;
        _world = world;
      });
    }
    _motion.value = _still ? _rest : _motionAt(time);
  }

  _Motion _motionAt(Duration time) {
    double seconds(Duration time) =>
        time.inMicroseconds / Duration.microsecondsPerSecond;
    final changedAt = _changedAt;
    final left = changedAt == null
        ? 0.0
        : 1 - seconds(time - changedAt) / RunCounters._nudgeSeconds;
    final turn = seconds(time) / RunCounters._pulseSeconds;
    return (
      scale: _low
          ? 1 + RunCounters._pulseSize * math.sin(turn * math.pi).abs()
          : 1,
      shift: left > 0 ? _nudgeFrom * left * left : 0,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final look = ScreenLook.of(_world);
    return LookScope(
      look: look,
      child: IgnorePointer(
        child: SafeArea(
          child: Align(
            alignment: Alignment.topCenter,
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: RepaintBoundary(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: CustomPaint(
                    painter: LinePainter(
                      shape: panelShape,
                      fill: look.playFill,
                      line: look.quietLine,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(18, 7, 18, 8),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _count(l10n, look),
                          const SizedBox(height: 1),
                          PreparedText(
                            l10n.depthMetres(_metres),
                            size: 20,
                            color: look.number,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _count(AppLocalizations l10n, ScreenLook look) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      // The ball gets a red ring with the red count.
      DecoratedBox(
        decoration: ShapeDecoration(
          shape: CircleBorder(
            side: BorderSide(
              color: _low ? ScreenLook.low : look.fill,
              width: 2.5,
            ),
          ),
        ),
        child: const Padding(
          padding: EdgeInsets.all(4.5),
          child: DrawnBall(size: 30),
        ),
      ),
      const SizedBox(width: 10),
      // Of its own, so that its pulse does not paint the ball and the depth
      // again.
      RepaintBoundary(
        child: ValueListenableBuilder(
          valueListenable: _motion,
          builder: (context, motion, child) => Transform.translate(
            offset: Offset(0, motion.shift),
            child: Transform.scale(scale: motion.scale, child: child),
          ),
          child: PreparedText(
            l10n.ballCount(_balls),
            semanticsLabel: l10n.ballsLeft(_balls),
            size: 44,
            color: _low ? ScreenLook.low : look.text,
          ),
        ),
      ),
    ],
  );
}

/// Bold text that is painted once into a picture, for numbers above the
/// running game. The picture is made again only when it has to look different.
class PreparedText extends StatelessWidget {
  const PreparedText(
    this.text, {
    required this.size,
    required this.color,
    this.semanticsLabel,
    super.key,
  });

  final String text;
  final double size;
  final Color color;
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) {
    final painter = _TextPainter(
      text,
      boldText(context, size, color: color),
      MediaQuery.textScalerOf(context),
      Directionality.of(context),
    );
    return Semantics(
      label: semanticsLabel ?? text,
      child: SizedBox.fromSize(
        size: painter.measure(),
        child: PreparedPicture(painter: painter, detail: 2),
      ),
    );
  }
}

class _TextPainter extends CustomPainter {
  const _TextPainter(this.text, this.style, this.scaler, this.direction);

  final String text;
  final TextStyle style;
  final TextScaler scaler;
  final TextDirection direction;

  TextPainter _layout() => TextPainter(
    text: TextSpan(text: text, style: style),
    textScaler: scaler,
    textDirection: direction,
    maxLines: 1,
  )..layout();

  Size measure() {
    final painter = _layout();
    final size = painter.size;
    painter.dispose();
    return size;
  }

  @override
  void paint(Canvas canvas, Size size) => _layout()
    ..paint(canvas, Offset.zero)
    ..dispose();

  @override
  bool shouldRepaint(_TextPainter oldDelegate) =>
      oldDelegate.text != text ||
      oldDelegate.style != style ||
      oldDelegate.scaler != scaler ||
      oldDelegate.direction != direction;
}
