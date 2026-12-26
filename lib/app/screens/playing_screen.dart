import 'dart:async';

import 'package:flutter/gestures.dart' show GestureBinding;
import 'package:material_ui/material_ui.dart';
import 'package:smashwell/app/audio/feedback_service.dart';
import 'package:smashwell/app/audio/menu_sounds.dart';
import 'package:smashwell/app/save/save_store.dart';
import 'package:smashwell/app/screens/page_guard.dart';
import 'package:smashwell/app/screens/paused_panel.dart';
import 'package:smashwell/app/screens/screen_look.dart';
import 'package:smashwell/app/screens/screen_style.dart';
import 'package:smashwell/l10n/app_localizations.dart';
import 'package:smashwell_core/smashwell_core.dart';

/// Builds the view that steps [GameSim], draws it and passes on its events.
///
/// The view must use a ticker that follows [TickerMode], or it will not stop
/// while the run is paused or another app is in front. Send events while a
/// frame is starting or from a tap, not while building. Call `onFailed`, also
/// not while building, if the run can never go on.
typedef PlayingViewBuilder = Widget Function(
  GameSim sim,
  void Function(List<GameEvent>) onEvents,
  VoidCallback onFailed,
);

/// One run, with its pause button, the panel above it while it is paused, and
/// the countdown before it goes on.
///
/// The run pauses with the button, with Android back, and whenever the app is
/// not in front.
class PlayingScreen extends StatefulWidget {
  const PlayingScreen({
    required this.sim,
    required this.buildView,
    required this.onEvents,
    required this.onFailed,
    required this.ended,
    required this.settings,
    required this.onSettingsChanged,
    required this.onRestart,
    required this.onHome,
    required this.seed,
    super.key,
  });

  /// Touches this soon after the run appeared do not reach it, so the second
  /// tap of a double tap on Play throws no ball. Later ones do, however fast
  /// the player taps.
  static const Duration tapGuard = PageGuard.time;

  final GameSim sim;

  /// The seed of [sim], which gives the looks of Endless.
  final int seed;
  final PlayingViewBuilder buildView;
  final void Function(List<GameEvent>) onEvents;
  final VoidCallback onFailed;

  /// Whether the run is over and only its end is still in view. It cannot be
  /// paused then.
  final bool ended;
  final Settings settings;
  final ChangeSettings onSettingsChanged;

  /// Both give up the run, and come from the panel only.
  final VoidCallback onRestart;
  final VoidCallback onHome;

  @override
  State<PlayingScreen> createState() => _PlayingScreenState();
}

enum _Run { going, paused, countdown }

class _PlayingScreenState extends State<PlayingScreen> {
  late final AppLifecycleListener _lifecycle;
  bool _inFront = true;
  _Run _run = _Run.going;
  late ScreenLook _look = _lookOf(
    widget.sim.state.world,
    widget.sim.state.room,
  );

  late final Timer _tapGuard;
  bool _takesTaps = false;

  /// The fingers on the run and its buttons.
  final Set<int> _fingers = {};

  Timer? _countdown;
  int _secondsLeft = 0;

  /// Runs while back does not end the pause, so that pressing it again and
  /// again leaves the run paused.
  Timer? _backGuard;

  @override
  void initState() {
    super.initState();
    _tapGuard = Timer(
      PlayingScreen.tapGuard,
      () => setState(() => _takesTaps = true),
    );
    _lifecycle = AppLifecycleListener(
      onStateChange: (state) {
        setState(() => _inFront = state == AppLifecycleState.resumed);
        if (!_inFront) _pause();
      },
    );
  }

  @override
  void didUpdateWidget(PlayingScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    // The last step of a run can come in the same frame as a pause.
    if (widget.ended && !oldWidget.ended) {
      _countdown?.cancel();
      _run = _Run.going;
    }
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _tapGuard.cancel();
    _countdown?.cancel();
    _backGuard?.cancel();
    super.dispose();
  }

  // As in GameFlow, the state changes at once, so that a second tap in the
  // same frame finds the wrong one and does nothing.

  void _pause() {
    if (widget.ended || _run == _Run.paused) return;
    _countdown?.cancel();
    _guardBack();
    // A press that began before the pause must not act when the finger lifts,
    // which may be after the countdown.
    _fingers.toList().forEach(GestureBinding.instance.cancelPointer);
    setState(() => _run = _Run.paused);
  }

  void _guardBack() {
    _backGuard?.cancel();
    _backGuard = Timer(PageGuard.time, () {});
  }

  void _resume() {
    if (_run != _Run.paused) return;
    _secondsLeft = ResumeCountdown.start;
    _countdown = Timer.periodic(const Duration(seconds: 1), (timer) {
      setState(() {
        _secondsLeft--;
        if (_secondsLeft > 0) return;
        timer.cancel();
        _run = _Run.going;
      });
    });
    setState(() => _run = _Run.countdown);
  }

  void _back() {
    if (_run != _Run.paused) {
      _pause();
    } else if (_backGuard?.isActive ?? false) {
      _guardBack();
    } else {
      MenuSounds.of(context)(MenuSound.back);
      _resume();
    }
  }

  /// Only from the panel. After a tap on Resume in the same frame, it is too
  /// late to give up the run.
  VoidCallback _ifPaused(VoidCallback leave) => () {
    if (_run == _Run.paused) leave();
  };

  ScreenLook _lookOf(int world, int room) =>
      ScreenLook.of(world, endless: (seed: widget.seed, room: room));

  void _onEvents(List<GameEvent> events) {
    for (final event in events) {
      if (event is! RoomEntered) continue;
      final look = _lookOf(event.world, event.room);
      if (look != _look) setState(() => _look = look);
    }
    widget.onEvents(events);
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) _back();
    },
    child: LookScope(
      look: _look,
      child: Scaffold(
        body: Stack(
          fit: StackFit.expand,
          children: [
            AbsorbPointer(
              absorbing: !_takesTaps || _run != _Run.going,
              child: Listener(
                onPointerDown: (event) => _fingers.add(event.pointer),
                onPointerUp: (event) => _fingers.remove(event.pointer),
                onPointerCancel: (event) => _fingers.remove(event.pointer),
                child: TickerMode(
                  enabled: _inFront && _run == _Run.going,
                  child: widget.buildView(
                    widget.sim,
                    _onEvents,
                    widget.onFailed,
                  ),
                ),
              ),
            ),
            if (_run != _Run.paused && !widget.ended)
              MenuSounds.onlyIf(
                () => _run != _Run.paused,
                context: context,
                child: PauseButton(onPressed: _pause),
              ),
            if (_run == _Run.countdown) ResumeCountdown(seconds: _secondsLeft),
            if (_run == _Run.paused)
              MenuSounds.onlyIf(
                () => _run == _Run.paused,
                context: context,
                child: PausedPanel(
                  settings: widget.settings,
                  onSettingsChanged: widget.onSettingsChanged,
                  onResume: _resume,
                  onRestart: _ifPaused(widget.onRestart),
                  onHome: _ifPaused(widget.onHome),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

/// The round button at the top right that pauses a run.
class PauseButton extends StatelessWidget {
  const PauseButton({required this.onPressed, super.key});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Align(
      alignment: Alignment.topRight,
      // A near miss must not throw a ball.
      child: Listener(
        behavior: HitTestBehavior.opaque,
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: RoundButton(
            label: AppLocalizations.of(context).pause,
            onPressed: onPressed,
            child: CustomPaint(
              size: const Size(15, 18),
              painter: _PausePainter(LookScope.of(context).text),
            ),
          ),
        ),
      ),
    ),
  );
}

class _PausePainter extends CustomPainter {
  const _PausePainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    const wide = 4.5;
    for (final left in [0.0, size.width - wide]) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(left, 0, wide, size.height),
          const Radius.circular(1.5),
        ),
        Paint()..color = color,
      );
    }
  }

  @override
  bool shouldRepaint(_PausePainter oldDelegate) => oldDelegate.color != color;
}
