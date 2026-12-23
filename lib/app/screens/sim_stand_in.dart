import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';
import 'package:smashwell/app/screens/whole_metres.dart';
import 'package:smashwell/l10n/app_localizations.dart';
import 'package:smashwell_core/smashwell_core.dart';

/// TEMPORARY: remove in T014b, with its use in main.dart, when the 3D view
/// takes its place. Steps the run and shows depth and balls as text.
class SimStandIn extends StatefulWidget {
  const SimStandIn(this.sim, this.onEvents, {super.key});

  final GameSim sim;
  final void Function(List<GameEvent>) onEvents;

  @override
  State<SimStandIn> createState() => _SimStandInState();
}

class _SimStandInState extends State<SimStandIn>
    with SingleTickerProviderStateMixin {
  static const _maxStepsPerFrame = 5;

  late final Ticker _ticker;
  Duration _lastFrame = Duration.zero;

  /// Time not yet played, in steps.
  double _waiting = 0;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_onFrame)..start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  void _onFrame(Duration now) {
    final passed = now - _lastFrame;
    _lastFrame = now;
    _waiting = math.min(
      _waiting +
          passed.inMicroseconds *
              stepsPerSecond /
              Duration.microsecondsPerSecond,
      _maxStepsPerFrame.toDouble(),
    );
    for (; _waiting >= 1; _waiting--) {
      final events = widget.sim.step();
      if (events.isNotEmpty) widget.onEvents(events);
    }
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final state = widget.sim.state;
    return SafeArea(
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(l10n.ballsLeft(state.ballCount), style: text.headlineMedium),
            Text(
              l10n.depthMetres(wholeMetres(state.cameraDepth)),
              style: text.headlineMedium,
            ),
          ],
        ),
      ),
    );
  }
}
