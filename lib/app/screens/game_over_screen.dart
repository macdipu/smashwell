import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:smashwell/app/screens/cut_glass.dart';
import 'package:smashwell/app/screens/owner_hold.dart';
import 'package:smashwell/app/screens/press_gate.dart';
import 'package:smashwell/app/screens/screen_style.dart';
import 'package:smashwell/app/screens/well_screen.dart';
import 'package:smashwell/app/screens/whole_metres.dart';
import 'package:smashwell/l10n/app_localizations.dart';

/// The depth of the run as its result, and how it compares with the best. World
/// reached and Home come in T027b.
class GameOverScreen extends StatefulWidget {
  const GameOverScreen({
    required this.depth,
    required this.bestDepth,
    required this.newBest,
    required this.onPlayAgain,
    required this.onShowReplayCounts,
    super.key,
  });

  /// A run often ends while the player is tapping fast, and such a tap is not
  /// a choice to play again. So nothing here reacts for [tapGuard], nor until
  /// [quietTime] after a finger last came down or lifted anywhere.
  static const tapGuard = Duration(milliseconds: 800);
  static const quietTime = Duration(milliseconds: 400);

  /// The score, in metres.
  final double depth;

  /// In metres. Not shown before the first whole metre.
  final double bestDepth;

  /// Whether this run is the deepest so far.
  final bool newBest;
  final VoidCallback onPlayAgain;

  /// A long hold on the title. Only the owner knows about it.
  final VoidCallback onShowReplayCounts;

  @override
  State<GameOverScreen> createState() => _GameOverScreenState();
}

class _GameOverScreenState extends State<GameOverScreen> {
  late final Timer _guard;
  Timer? _quietTimer;
  bool _guardOver = false;
  bool _quiet = true;

  @override
  void initState() {
    super.initState();
    _guard = Timer(
      GameOverScreen.tapGuard,
      () => setState(() => _guardOver = true),
    );
    // Sees every touch, even one that began before this screen was there.
    GestureBinding.instance.pointerRouter.addGlobalRoute(_onTouch);
  }

  void _onTouch(PointerEvent event) {
    // Not moves: a finger resting on the edge is never quite still, and would
    // keep Play again closed.
    if (event is! PointerDownEvent &&
        event is! PointerUpEvent &&
        event is! PointerCancelEvent) {
      return;
    }
    _quietTimer?.cancel();
    _quietTimer = Timer(
      GameOverScreen.quietTime,
      () => setState(() => _quiet = true),
    );
    if (_quiet) setState(() => _quiet = false);
  }

  @override
  void dispose() {
    GestureBinding.instance.pointerRouter.removeGlobalRoute(_onTouch);
    _guard.cancel();
    _quietTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final best = wholeMetres(widget.bestDepth);
    final ready = _guardOver && _quiet;
    return Scaffold(
      body: WellScreen(
        broken: true,
        warm: widget.newBest,
        title: SoftShade(
          fade: 28,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Spacer(),
              Flexible(
                flex: 5,
                child: PressGate(
                  ready: ready,
                  builder: ({required enabled}) => OwnerHold(
                    onHeld: enabled ? widget.onShowReplayCounts : null,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(l10n.gameOver, style: boldText(context, 40)),
                    ),
                  ),
                ),
              ),
              if (widget.newBest || best > 0)
                Flexible(
                  flex: 4,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: widget.newBest
                          ? _NewBest(l10n.newBestDepth)
                          : Text(
                              l10n.bestDepthIs(best),
                              style: boldText(
                                context,
                                20,
                                color: ScreenColors.glass,
                              ),
                            ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        middle: _Result(
          l10n.depthMetres(wholeMetres(widget.depth)),
          best: widget.newBest,
        ),
        button: PressGate(
          ready: ready,
          builder: ({required enabled}) => MainButton(
            label: l10n.playAgain,
            onPressed: enabled ? widget.onPlayAgain : null,
            height: 92,
            fontSize: 34,
          ),
        ),
      ),
    );
  }
}

/// The depth in light that comes up from the well, warm if it is the best.
class _Result extends StatelessWidget {
  const _Result(this.depth, {required this.best});

  final String depth;
  final bool best;

  @override
  Widget build(BuildContext context) => ShaderMask(
    // The default blend, modulate, keeps the thickness dark.
    shaderCallback: (bounds) => LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: best
          ? const [Color(0xFFFFFFFF), Color(0xFFFFE9C4), Color(0xFFFFC36B)]
          : const [Color(0xFFFFFFFF), Color(0xFFF1FAFF), Color(0xFFA6DBF6)],
      stops: const [0.2, 0.5, 0.82],
    ).createShader(bounds),
    child: Padding(
      padding: const EdgeInsets.only(bottom: 7),
      child: Text(
        depth,
        style: boldText(context, 80).copyWith(
          shadows: [
            for (var down = 1.0; down <= 6; down++)
              Shadow(
                color: best ? const Color(0xFF6B4726) : const Color(0xFF2C5A78),
                offset: Offset(0, down),
              ),
          ],
        ),
      ),
    ),
  );
}

/// Between two pieces of amber glass.
class _NewBest extends StatelessWidget {
  const _NewBest(this.label);

  final String label;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      const _Gem(),
      const SizedBox(width: 12),
      Text(label, style: boldText(context, 26, color: ScreenColors.accent)),
      const SizedBox(width: 12),
      const _Gem(),
    ],
  );
}

class _Gem extends StatelessWidget {
  const _Gem();

  @override
  Widget build(BuildContext context) =>
      const CustomPaint(size: Size.square(20), painter: _GemPainter());
}

class _GemPainter extends CustomPainter {
  const _GemPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final area = Offset.zero & size;
    final outline = [
      area.topCenter,
      area.centerRight,
      area.bottomCenter,
      area.centerLeft,
    ];
    canvas.drawPath(
      outlinePath([outline]),
      Paint()..color = const Color(0xFFFFD08A),
    );
    paintCut(canvas, outline, size.width * 0.2, GlassTone.amber);
  }

  @override
  bool shouldRepaint(_GemPainter oldDelegate) => false;
}
