import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/scheduler.dart' show Ticker;
import 'package:material_ui/material_ui.dart';
import 'package:smashwell/app/screens/page_guard.dart';
import 'package:smashwell/app/screens/press_gate.dart';
import 'package:smashwell/app/screens/run_counters.dart' show PreparedText;
import 'package:smashwell/app/screens/screen_look.dart';
import 'package:smashwell/app/screens/screen_style.dart';
import 'package:smashwell/l10n/app_localizations.dart';
import 'package:smashwell_core/smashwell_core.dart';

/// The button at the bottom right that uses the power-up the player holds. It
/// glows while one is held. While one works, a ring around it runs out and a
/// number counts the seconds.
///
/// It is only there while a power-up is held or works. Like the counters, it
/// reads the state in every frame and builds again only when it has to.
class PowerUpButton extends StatefulWidget {
  const PowerUpButton({required this.state, required this.onUse, super.key});

  final GameState state;
  final VoidCallback onUse;

  static const size = 72.0;

  /// Touches this close to it do not reach the well either.
  static const margin = 16.0;

  /// A player may be tapping where the button appears. A press that began this
  /// soon after a power-up was collected does not use it.
  static const Duration guard = PageGuard.time;

  @override
  State<PowerUpButton> createState() => _PowerUpButtonState();
}

class _PowerUpButtonState extends State<PowerUpButton>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  PowerUpKind? _held;
  PowerUpKind? _active;
  int _seconds = 0;
  int _stepsLeft = 0;

  /// The steps that the active one had when it was used.
  int _allSteps = 1;
  final ValueNotifier<double> _share = ValueNotifier(0);
  Timer? _guard;
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    _read();
    _ticker = createTicker((_) => _read())..start();
  }

  @override
  void dispose() {
    _guard?.cancel();
    _ticker.dispose();
    _share.dispose();
    super.dispose();
  }

  void _read() {
    final state = widget.state;
    // The rules send no PowerUpEnded if the run ends first.
    final over = state.phase == RunPhase.ended;
    final held = over ? null : state.heldPowerUp;
    final active = over ? null : state.activePowerUp;
    final left = active == null ? 0 : state.activePowerUpStepsLeft;
    if (left > _stepsLeft || active != _active) _allSteps = math.max(1, left);
    _stepsLeft = left;
    _share.value = left / _allSteps;
    final seconds = (left / stepsPerSecond).ceil();
    if (held == _held && active == _active && seconds == _seconds) return;
    if (held != null && _held == null) {
      _ready = false;
      _guard?.cancel();
      _guard = Timer(PowerUpButton.guard, () => setState(() => _ready = true));
    }
    setState(() {
      _held = held;
      _active = active;
      _seconds = seconds;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final (held, active) = (_held, _active);
    final shown = held ?? active;
    if (shown == null) return const SizedBox.shrink();
    return SafeArea(
      child: Align(
        alignment: Alignment.bottomRight,
        // A near miss must not throw a ball.
        child: Listener(
          behavior: HitTestBehavior.opaque,
          child: Padding(
            padding: const EdgeInsets.all(PowerUpButton.margin),
            child: RepaintBoundary(
              child: PressGate(
                ready: _ready && held != null,
                builder: ({required enabled}) => RoundButton(
                  label: [
                    if (held != null) l10n.usePowerUp(held.name),
                    if (active != null)
                      l10n.powerUpActive(active.name, _seconds),
                  ].join('. '),
                  onPressed: enabled ? widget.onUse : null,
                  size: PowerUpButton.size,
                  glowing: held != null,
                  child: _Face(
                    kind: shown,
                    seconds: active == null ? null : _seconds,
                    share: _share,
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

/// What is drawn on the button.
class _Face extends StatelessWidget {
  const _Face({required this.kind, required this.seconds, required this.share});

  final PowerUpKind kind;

  /// Null while none works.
  final int? seconds;

  /// Of the time that is left.
  final ValueNotifier<double> share;

  @override
  Widget build(BuildContext context) {
    final look = LookScope.of(context);
    final seconds = this.seconds;
    return SizedBox.square(
      dimension: PowerUpButton.size,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (seconds != null)
            RepaintBoundary(
              child: CustomPaint(painter: _RingPainter(share, look.secondLine)),
            ),
          Padding(
            padding: const EdgeInsets.all(13),
            child: FittedBox(
              child: Column(
                children: [
                  PowerUpMark(kind: kind, size: seconds == null ? 42 : 25),
                  if (seconds != null)
                    PreparedText(
                      AppLocalizations.of(context).secondsLeft(seconds),
                      size: 20,
                      color: look.text,
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Just inside the line of the button. Runs out clockwise from the top.
class _RingPainter extends CustomPainter {
  _RingPainter(this.share, this.color) : super(repaint: share);

  final ValueNotifier<double> share;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final left = share.value.clamp(0.0, 1.0) * 2 * math.pi;
    canvas.drawArc(
      (Offset.zero & size).deflate(6),
      1.5 * math.pi - left,
      left,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..strokeCap = StrokeCap.round
        ..color = color,
    );
  }

  @override
  bool shouldRepaint(_RingPainter oldDelegate) =>
      oldDelegate.share != share || oldDelegate.color != color;
}

/// The drawing of a power-up, with the outline of its model: a feather, a ball
/// with spikes or a drop.
class PowerUpMark extends StatelessWidget {
  const PowerUpMark({required this.kind, required this.size, super.key});

  final PowerUpKind kind;
  final double size;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.square(size),
    painter: _MarkPainter(kind, LookScope.of(context).text),
  );
}

class _MarkPainter extends CustomPainter {
  const _MarkPainter(this.kind, this.color);

  final PowerUpKind kind;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width, size.height);
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2 / size.width
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = color;
    final fill = Paint()..color = color.withValues(alpha: 0.28);
    switch (kind) {
      case PowerUpKind.feather:
        _paintFeather(canvas, line, fill);
      case PowerUpKind.burst:
        _paintBurst(canvas, line, fill);
      case PowerUpKind.rain:
        _paintRain(canvas, line, fill);
    }
  }

  static void _paintBurst(Canvas canvas, Paint line, Paint fill) {
    const middle = Offset(0.5, 0.5);
    const core = 0.23;
    const spikes = 8;
    const step = 2 * math.pi / spikes;
    // Half of the foot of a spike, on the core.
    const foot = 0.3 * step;
    final path = Path();
    for (var i = 0; i < spikes; i++) {
      final way = i * step;
      final tip = middle + Offset.fromDirection(way, 0.48);
      i == 0 ? path.moveTo(tip.dx, tip.dy) : path.lineTo(tip.dx, tip.dy);
      path.arcTo(
        Rect.fromCircle(center: middle, radius: core),
        way + foot,
        step - 2 * foot,
        false,
      );
    }
    path.close();
    canvas
      ..drawPath(path, fill)
      ..drawPath(path, line);
  }

  static void _paintRain(Canvas canvas, Paint line, Paint fill) {
    final drop = Path()
      ..moveTo(0.5, 0.04)
      ..cubicTo(0.56, 0.24, 0.8, 0.42, 0.8, 0.65)
      ..arcToPoint(const Offset(0.2, 0.65), radius: const Radius.circular(0.3))
      ..cubicTo(0.2, 0.42, 0.44, 0.24, 0.5, 0.04)
      ..close();
    canvas
      ..drawPath(drop, fill)
      ..drawPath(drop, line);
  }

  static void _paintFeather(Canvas canvas, Paint line, Paint fill) {
    // With two splits on its lower right side, like the model.
    final vane = Path()
      ..moveTo(0.27, 0.8)
      ..cubicTo(0.12, 0.5, 0.4, 0.1, 0.9, 0.05)
      ..cubicTo(0.93, 0.18, 0.92, 0.3, 0.87, 0.41)
      ..lineTo(0.7, 0.41)
      ..lineTo(0.83, 0.5)
      ..cubicTo(0.79, 0.57, 0.74, 0.62, 0.68, 0.67)
      ..lineTo(0.53, 0.62)
      ..lineTo(0.6, 0.73)
      ..cubicTo(0.5, 0.79, 0.38, 0.82, 0.27, 0.8)
      ..close();
    canvas
      ..drawPath(vane, fill)
      ..drawPath(vane, line)
      ..drawPath(
        Path()
          ..moveTo(0.1, 0.96)
          ..cubicTo(0.26, 0.72, 0.42, 0.46, 0.7, 0.24),
        line,
      );
  }

  @override
  bool shouldRepaint(_MarkPainter oldDelegate) =>
      oldDelegate.kind != kind || oldDelegate.color != color;
}
