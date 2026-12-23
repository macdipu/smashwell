import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:smashwell/app/screens/owner_hold.dart';
import 'package:smashwell/app/screens/press_gate.dart';
import 'package:smashwell/app/screens/whole_metres.dart';
import 'package:smashwell/l10n/app_localizations.dart';

/// A simple game over for the fun test. Best depth, world reached and Home
/// come in T027b.
class GameOverScreen extends StatefulWidget {
  const GameOverScreen({
    required this.depth,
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
    final text = Theme.of(context).textTheme;
    final ready = _guardOver && _quiet;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              children: [
                PressGate(
                  ready: ready,
                  builder: ({required enabled}) => OwnerHold(
                    onHeld: enabled ? widget.onShowReplayCounts : null,
                    child: Text(
                      l10n.gameOver,
                      style: text.headlineMedium,
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    l10n.depthMetres(wholeMetres(widget.depth)),
                    style: text.displayLarge,
                  ),
                ),
                const SizedBox(height: 48),
                PressGate(
                  ready: ready,
                  builder: ({required enabled}) => FilledButton(
                    onPressed: enabled ? widget.onPlayAgain : null,
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(88),
                      textStyle: text.headlineSmall,
                    ),
                    child: Text(l10n.playAgain, textAlign: TextAlign.center),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
