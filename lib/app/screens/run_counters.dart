import 'dart:math' as math;

import 'package:flutter/scheduler.dart' show Ticker;
import 'package:material_ui/material_ui.dart';
import 'package:smashwell/app/screens/screen_style.dart';
import 'package:smashwell/app/screens/whole_metres.dart';
import 'package:smashwell/l10n/app_localizations.dart';
import 'package:smashwell_core/smashwell_core.dart';

/// The ball count and the depth, at the top while playing. Touches go through.
///
/// It reads the state in every frame, but builds again only when a number
/// changes. The count turns red and pulses at [lowBalls] or fewer. It drops
/// into place after a gain and rises into place after a loss.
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
  /// A dark contour around the numbers, [width] wide and thicker below. It
  /// alone makes them readable on white glass, so the shade can be light.
  static List<Shadow> _contour(double width) => [
    for (var i = 0; i < 16; i++)
      Shadow(
        color: ScreenColors.contour,
        offset: Offset.fromDirection(i * math.pi / 8, width),
      ),
    Shadow(color: ScreenColors.contour, offset: Offset(0, width * 1.7)),
  ];

  static const _Motion _rest = (scale: 1, shift: 0);

  late final Ticker _ticker;
  final ValueNotifier<_Motion> _motion = ValueNotifier(_rest);
  late int _balls = widget.state.ballCount;
  late int _metres = wholeMetres(widget.state.cameraDepth);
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
    if (balls != _balls) {
      _changedAt = time;
      _nudgeFrom = balls > _balls ? -RunCounters._nudge : RunCounters._nudge;
    }
    if (balls != _balls || metres != _metres) {
      setState(() {
        _balls = balls;
        _metres = metres;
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
    final color = _low ? ScreenColors.low : ScreenColors.text;
    return IgnorePointer(
      child: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: RepaintBoundary(
              child: SoftShade(
                color: _low
                    ? ScreenColors.counterShadeLow
                    : ScreenColors.counterShade,
                fade: 40,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 2, 24, 6),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const DecoratedBox(
                              decoration: ShapeDecoration(
                                shape: CircleBorder(),
                                color: ScreenColors.contour,
                              ),
                              child: Padding(
                                padding: EdgeInsets.all(3),
                                child: DrawnBall(size: 38),
                              ),
                            ),
                            const SizedBox(width: 10),
                            ValueListenableBuilder(
                              valueListenable: _motion,
                              builder: (context, motion, child) =>
                                  Transform.translate(
                                    offset: Offset(0, motion.shift),
                                    child: Transform.scale(
                                      scale: motion.scale,
                                      child: child,
                                    ),
                                  ),
                              child: Text(
                                l10n.ballCount(_balls),
                                semanticsLabel: l10n.ballsLeft(_balls),
                                style: boldText(
                                  context,
                                  54,
                                  color: color,
                                ).copyWith(shadows: _contour(3)),
                              ),
                            ),
                          ],
                        ),
                        Text(
                          l10n.depthMetres(_metres),
                          style: boldText(
                            context,
                            20,
                            color: ScreenColors.accent,
                          ).copyWith(shadows: _contour(2.2)),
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
    );
  }
}
