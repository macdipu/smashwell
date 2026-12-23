import 'package:material_ui/material_ui.dart';
import 'package:smashwell/app/screens/owner_hold.dart';
import 'package:smashwell/app/screens/screen_style.dart';
import 'package:smashwell/app/screens/well_screen.dart';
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

  /// A long hold on the title. Only the owner knows about it.
  final VoidCallback onShowReplayCounts;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      body: WellScreen(
        broken: false,
        title: OwnerHold(
          onHeld: onShowReplayCounts,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(l10n.appTitle, style: boldText(context, 64)),
          ),
        ),
        button: MainButton(
          label: l10n.play,
          onPressed: onPlay,
          height: 72,
          fontSize: 28,
        ),
      ),
    );
  }
}
