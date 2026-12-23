import 'dart:async';

import 'package:material_ui/material_ui.dart';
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

  /// A run often ends while the player is tapping fast. Play again ignores
  /// touches for this long, so such a tap is not counted as a choice.
  static const tapGuard = Duration(milliseconds: 800);

  /// The score, in metres.
  final double depth;
  final VoidCallback onPlayAgain;

  /// A long press on the title. Only the owner knows about it.
  final VoidCallback onShowReplayCounts;

  @override
  State<GameOverScreen> createState() => _GameOverScreenState();
}

class _GameOverScreenState extends State<GameOverScreen> {
  late final Timer _guard;
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    _guard = Timer(
      GameOverScreen.tapGuard,
      () => setState(() => _ready = true),
    );
  }

  @override
  void dispose() {
    _guard.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              children: [
                GestureDetector(
                  onLongPress: widget.onShowReplayCounts,
                  excludeFromSemantics: true,
                  child: Text(
                    l10n.gameOver,
                    style: text.headlineMedium,
                    textAlign: TextAlign.center,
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
                FilledButton(
                  onPressed: _ready ? widget.onPlayAgain : null,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(88),
                    textStyle: text.headlineSmall,
                  ),
                  child: Text(l10n.playAgain, textAlign: TextAlign.center),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
