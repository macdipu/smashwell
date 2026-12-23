import 'package:material_ui/material_ui.dart';
import 'package:smashwell/l10n/app_localizations.dart';

/// Stands in until the Home screen is built (T027a). A run needs a start that
/// is not Play again, or a player's first run would count as a replay.
class StartScreen extends StatelessWidget {
  const StartScreen({
    required this.onPlay,
    required this.onShowReplayCounts,
    super.key,
  });

  final VoidCallback onPlay;

  /// A long press on the title. Only the owner knows about it.
  final VoidCallback onShowReplayCounts;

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
                  onLongPress: onShowReplayCounts,
                  excludeFromSemantics: true,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(l10n.appTitle, style: text.displayMedium),
                  ),
                ),
                const SizedBox(height: 48),
                FilledButton(
                  onPressed: onPlay,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(72),
                    textStyle: text.headlineSmall,
                  ),
                  child: Text(l10n.play),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
