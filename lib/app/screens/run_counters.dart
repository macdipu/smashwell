import 'dart:math' as math;

import 'package:flutter/scheduler.dart' show Ticker;
import 'package:material_ui/material_ui.dart';
import 'package:smashwell/app/screens/whole_metres.dart';
import 'package:smashwell/l10n/app_localizations.dart';
import 'package:smashwell_core/smashwell_core.dart';

/// The ball count and the depth, at the top while playing. Touches go through.
///
/// It reads the state in every frame, but builds again only when a number
/// changes. The count turns red and pulses at [lowBalls] or fewer.
class RunCounters extends StatefulWidget {
  const RunCounters({required this.state, required this.lowBalls, super.key});

  final GameState state;
  final int lowBalls;

  /// Dark enough that the text can be read on white glass.
  static const shade = Color(0xC7000000);
  static const textColor = Color(0xFFFFFFFF);
  static const lowColor = Color(0xFFFF7B72);

  static const _pulseSeconds = 0.8;
  static const _pulseSize = 0.12;

  @override
  State<RunCounters> createState() => _RunCountersState();
}

class _RunCountersState extends State<RunCounters>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  final ValueNotifier<double> _scale = ValueNotifier(1);
  late int _balls = widget.state.ballCount;
  late int _metres = wholeMetres(widget.state.cameraDepth);
  bool _still = false;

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
    _scale.dispose();
    super.dispose();
  }

  void _onFrame(Duration time) {
    final balls = widget.state.ballCount;
    final metres = wholeMetres(widget.state.cameraDepth);
    if (balls != _balls || metres != _metres) {
      setState(() {
        _balls = balls;
        _metres = metres;
      });
    }
    final turn =
        time.inMicroseconds /
        Duration.microsecondsPerSecond /
        RunCounters._pulseSeconds;
    _scale.value = _low && !_still
        ? 1 + RunCounters._pulseSize * math.sin(turn * math.pi).abs()
        : 1;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    // Digits of equal width, so the text does not jump about.
    const digits = [FontFeature.tabularFigures()];
    return IgnorePointer(
      child: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: RepaintBoundary(
              child: DecoratedBox(
                decoration: const BoxDecoration(
                  color: RunCounters.shade,
                  borderRadius: BorderRadius.all(Radius.circular(20)),
                  boxShadow: [
                    BoxShadow(color: Color(0x66000000), blurRadius: 12),
                  ],
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 6,
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        ValueListenableBuilder(
                          valueListenable: _scale,
                          builder: (context, scale, child) =>
                              Transform.scale(scale: scale, child: child),
                          child: Text(
                            l10n.ballsLeft(_balls),
                            style: text.headlineLarge?.copyWith(
                              color: _low
                                  ? RunCounters.lowColor
                                  : RunCounters.textColor,
                              fontWeight: FontWeight.bold,
                              fontFeatures: digits,
                            ),
                          ),
                        ),
                        Text(
                          l10n.depthMetres(_metres),
                          style: text.titleLarge?.copyWith(
                            color: RunCounters.textColor,
                            fontFeatures: digits,
                          ),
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
